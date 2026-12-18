import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorLogging;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Ties the round, the GPS, the throw detector and the activity recording
// together, and writes the log lines the field test needs.
//
// START starts the round; during it, START pauses it and the delegate offers
// Resume, Save and Discard, as in the watch's own activities. The watch
// detects each throw from wrist motion, records it where it was thrown from
// with a type guessed from the wrist angle, and alerts as strongly as it
// can. Three fist-into-palm bumps add a throw the watch missed, or confirm
// the throw it caught last if no bump confirmed it yet and it started less
// than CONFIRM_MS (CONFIRM_HARD_MS after a hard throw) before. LAP or three
// hip slaps at the basket mark it, end the hole and close its lap. DOWN undoes the last
// throw or basket. Save ends the last hole the same way without opening a
// new lap.
//
// The watch caps the log file at about 5 KB and keeps one older .BAK of the
// same size, so a round must stay well under 5 KB to survive whole. Lines are
// kept short: times are seconds since STARTED, and positions are metres east
// and north of the first fix of the round, which O gives once.
//   E,<event: LAUNCH STARTED PAUSED RESUMED SAVED DISCARDED>,<epoch>,<hole>,<total throws>,<battery %>,<free bytes>,<raw sensor log 1/0>,<samples/s>,<samples/s asked for>
//   O,<lat>,<lon>
//   T,<hole>,<throw>,<s>,<east m>,<north m>,<gps quality>,<peak mg>,<gx gy gz>,<peak deg/s>,<axis>,<ms over 2 g>,<type>
//   A,<hole>,<throw>,<s>,<east m>,<north m>,<gps quality>
//   G,<s>,<gesture: M mark that added a throw, C mark that confirmed one, B basket>
//   H,<hole ended>,<throws on it>,<total throws>,<east m>,<north m>,<gps quality>,<battery %>,<putts>
//   R,<hole reopened>
//   D,<hole>,<throw deleted>
// T is a detected throw, with its type 1 backhand, 2 forehand or 4 other, and
// A a backhand added with the fist gesture. In T, g is the
// gravity vector just before the spike in milli-g in the watch's axes; axis
// is the axis the wrist turned around fastest, with its sign. H marks the
// basket. An empty position means there was no GPS fix.
//
// The activity file carries the round too, so it can be read without the log:
//   record (every second): hole, hole_throws (throws on that hole so far) and
//     throw_type (type of the hole's latest throw: 1 backhand, 2 forehand,
//     4 other, plus 16 when added by gesture), throw_lat and throw_lon
//     (where the hole's latest throw was made, in semicircles like the
//     record's own position; invalid without a fix). A throw is where
//     hole_throws goes up; where it goes down, the hole's latest throws were
//     removed. The watch may save a record only every few seconds (smart
//     recording), so the throw's own position is kept rather than relying
//     on the record's.
//   lap (one per LAP): hole, throws and putts.
//   session: total_throws and total_putts.
class Spike {
    const LAP_THROWS_FIELD_ID = 0;
    const TOTAL_THROWS_FIELD_ID = 1;
    const REC_HOLE_FIELD_ID = 2;
    const REC_THROWS_FIELD_ID = 3;
    const REC_TYPE_FIELD_ID = 4;
    const LAP_HOLE_FIELD_ID = 5;
    const LAP_PUTTS_FIELD_ID = 6;
    const TOTAL_PUTTS_FIELD_ID = 7;
    const REC_LAT_FIELD_ID = 8;
    const REC_LON_FIELD_ID = 9;
    // The FIT invalid value for a signed 32-bit field.
    const NO_POSITION = 0x7FFFFFFF;
    // Added to throw_type for a throw added by gesture.
    const ADDED_FLAG = 16;
    // A fix older than this is not used as a position.
    const FIX_MAX_AGE_S = 5;
    // The first fist gesture this soon after a detected throw started
    // confirms that throw instead of adding one; any later gesture adds a
    // throw. Bumps that came 8-13 s after an approach, from the spot it was
    // thrown from, were counted twice with the old 8 s window (Dec 17 2026).
    // Real throws after an unconfirmed approach came 40 s or more later,
    // after the walk to the lie; a putt is confirmed by its own bump, so the
    // next putt's bump adds however quickly it follows.
    const CONFIRM_MS = 20000;
    // After a hard throw the walk to the lie is longer still.
    const CONFIRM_HARD_MS = 30000;
    const HARD_THROW_MG = 9000;
    const NO_THROW = -1000000;

    var round as Round;
    var tracker as Tracker;
    var detector as MotionDetector;
    // A short note for the screen between rounds, e.g. "Saved: 18 holes".
    var status as String = "";
    // Raw accelerometer and gyroscope data always go into the activity file,
    // so the web app can check the round again after upload.
    const rawLogging = true;
    // Recording paused with START, waiting for Resume, Save or Discard.
    var paused as Boolean = false;

    private var _session as ActivityRecording.Session?;
    private var _lapThrows as FitContributor.Field?;
    private var _totalThrows as FitContributor.Field?;
    private var _recHole as FitContributor.Field?;
    private var _recThrows as FitContributor.Field?;
    private var _recType as FitContributor.Field?;
    private var _recLat as FitContributor.Field?;
    private var _recLon as FitContributor.Field?;
    private var _lapHole as FitContributor.Field?;
    private var _lapPutts as FitContributor.Field?;
    private var _totalPutts as FitContributor.Field?;
    // Throws on the current hole already counted in an earlier lap. Nonzero
    // only after a hole is reopened, since its LAP has already closed a lap.
    private var _lapBase as Number = 0;
    // Epoch seconds when the round started; log times count from it.
    private var _startS as Number = 0;
    // First fix of the round; log positions are metres from it.
    private var _originLat as Double?;
    private var _originLon as Double?;
    // When the latest detected throw started, on the detector's clock, while
    // a fist gesture can still confirm it; NO_THROW once it was confirmed,
    // undone or its hole ended.
    private var _lastThrowAt as Number = NO_THROW;
    // How long after _lastThrowAt a fist gesture confirms it.
    private var _confirmMs as Number = 0;

    function initialize() {
        round = new Round();
        tracker = new Tracker(method(:onFix));
        detector = new MotionDetector(method(:onMotion));
        logEvent("LAUNCH");
    }

    function isRecording() as Boolean {
        return _session != null;
    }

    function onFix() as Void {
        WatchUi.requestUpdate();
    }

    // START: begins the round, or pauses it. Returns true when it paused, so
    // the caller shows the Resume / Save / Discard menu.
    function onStartPressed() as Boolean {
        if (_session == null) {
            beginSession();
            return false;
        }
        if (!paused) {
            pause();
        }
        return true;
    }

    function pause() as Void {
        var session = _session;
        if (session == null || paused) {
            return;
        }
        detector.stop();
        session.stop();
        paused = true;
        logEvent("PAUSED");
        buzz(300);
        WatchUi.requestUpdate();
    }

    function resume() as Void {
        var session = _session;
        if (session == null || !paused) {
            return;
        }
        session.start();
        detector.throwsOnHole = round.throwsThisHole();
        detector.start();
        paused = false;
        logEvent("RESUMED");
        buzz(200);
        WatchUi.requestUpdate();
    }

    // Adds a throw the watch missed, where the wearer stands. Its style is
    // unknown; most missed throws are putts, usually backhand.
    private function addThrow() as Void {
        var fix = freshFix();
        recordThrow(fix, null, Round.TYPE_BACKHAND);
        System.println("A," + round.hole + "," + round.throwsThisHole() + "," + seconds() + "," + position(fix));
    }

    // BACK/LAP, pressed at the basket: marks it and ends the hole. Returns
    // false to let the app exit.
    function onBackPressed() as Boolean {
        if (_session == null) {
            return false;
        }
        endHole();
        return true;
    }

    // At the basket, from LAP or the hip-slap gesture: marks it, ends the hole
    // and closes its lap. Nothing happens on a hole without throws.
    private function endHole() as Void {
        if (paused) {
            return;
        }
        if (round.throwsThisHole() == 0) {
            buzz(400);
            return;
        }
        markBasket();
        _lastThrowAt = NO_THROW;
        var session = _session;
        if (session != null) {
            session.addLap();
        }
        _lapBase = 0;
        setField(_lapPutts, 0);
        updateFields();
        buzz(500);
        WatchUi.requestUpdate();
    }

    // Ends the current hole with the basket where the wearer stands, sets the
    // lap's throw count and logs H. The caller closes the lap. Returns the fix
    // used, or null without one.
    private function markBasket() as Fix? {
        var ended = round.hole;
        var throws = round.throwsThisHole();
        var fix = freshFix();
        updateFields();
        round.endHole(fix == null ? null : fix.lat, fix == null ? null : fix.lon);
        detector.throwsOnHole = 0;
        setField(_lapPutts, round.puttsOnHole(ended));
        setField(_totalPutts, round.totalPutts());
        System.println("H," + ended + "," + throws + "," + round.totalThrows() + "," + position(fix)
            + "," + System.getSystemStats().battery.format("%.0f") + "," + round.puttsOnHole(ended));
        return fix;
    }

    // A throw or gesture from the detector.
    function onMotion(kind as Motion.Kind, atMs as Number, s as Swing?) as Void {
        if (_session == null || paused) {
            return;
        }
        if (kind == Motion.BASKET) {
            System.println("G," + seconds() + ",B");
            endHole();
            return;
        }
        if (kind == Motion.MARK) {
            if (_lastThrowAt != NO_THROW && atMs - _lastThrowAt <= _confirmMs) {
                // The watch already caught this throw. Only once: the next
                // gesture adds a throw.
                _lastThrowAt = NO_THROW;
                System.println("G," + seconds() + ",C");
                buzz(200);
                return;
            }
            System.println("G," + seconds() + ",M");
            addThrow();
            // Two short pulses: added.
            if (Attention has :vibrate) {
                Attention.vibrate([
                    new Attention.VibeProfile(100, 250),
                    new Attention.VibeProfile(0, 150),
                    new Attention.VibeProfile(100, 250)
                ]);
            }
            WatchUi.requestUpdate();
            return;
        }
        if (s == null) {
            return;
        }
        _lastThrowAt = atMs;
        _confirmMs = s.peakMg >= HARD_THROW_MG ? CONFIRM_HARD_MS : CONFIRM_MS;
        var fix = freshFix();
        var type = detector.typeOf(s);
        recordThrow(fix, s, type);
        System.println("T," + round.hole + "," + round.throwsThisHole() + "," + seconds()
            + "," + position(fix) + "," + s.peakMg + "," + s.gx + " " + s.gy + " " + s.gz
            + "," + s.peakDps + "," + s.axis + "," + s.durMs + "," + type);
        alert();
        WatchUi.requestUpdate();
    }

    // Stores a throw on the current hole.
    private function recordThrow(fix as Fix?, s as Swing?, type as Number) as Void {
        var i = round.addThrow(fix == null ? null : fix.lat, fix == null ? null : fix.lon,
            fix == null ? 0 : fix.quality, Time.now().value(),
            s == null ? 0 : s.peakMg, s == null ? 0 : s.peakDps, 0);
        round.setType(i, type);
        setField(_recType, type + (s == null ? ADDED_FLAG : 0));
        setField(_recLat, fix == null ? NO_POSITION : semicircles(fix.lat));
        setField(_recLon, fix == null ? NO_POSITION : semicircles(fix.lon));
        updateFields();
    }

    // DOWN: undoes the last action, a throw on this hole, or else the basket
    // that ended the previous hole (which reopens it).
    function undo() as Void {
        if (_session == null || paused) {
            return;
        }
        var hole = round.hole;
        var n = round.throwsThisHole();
        _lastThrowAt = NO_THROW;
        if (round.removeLastThrow()) {
            System.println("D," + hole + "," + n);
            updateFields();
            buzz(200);
        } else if (round.reopenHole()) {
            // Its LAP already closed a lap; this lap counts only new throws.
            _lapBase = round.throwsThisHole();
            System.println("R," + round.hole);
            updateFields();
            buzz(200);
        } else {
            buzz(400);
        }
        WatchUi.requestUpdate();
    }

    // Ends the round. With save, a hole that has throws is ended first, with
    // the basket where the wearer stands, so the last hole needs no LAP and the
    // activity has no empty lap at the end.
    function endRound(save as Boolean) as Void {
        detector.stop();
        var session = _session;
        if (session != null) {
            if (save && round.throwsThisHole() > 0) {
                // The lap keeps the ended hole's values: no updateFields(),
                // which would move them on to the next hole.
                markBasket();
            } else {
                updateFields();
            }
            session.stop();
            if (save) {
                session.save();
            } else {
                session.discard();
            }
        }
        _session = null;
        paused = false;
        _lapBase = 0;
        _lapThrows = null;
        _totalThrows = null;
        _recHole = null;
        _recThrows = null;
        _recType = null;
        _recLat = null;
        _recLon = null;
        _lapHole = null;
        _lapPutts = null;
        _totalPutts = null;
        logEvent(save ? "SAVED" : "DISCARDED");
        status = (save ? "Saved: " : "Discarded: ") + round.holesCompleted() + " holes";
        round.active = false;
        buzz(600);
        WatchUi.requestUpdate();
    }

    // Called when the app closes.
    function shutdown() as Void {
        detector.stop();
        tracker.disable();
    }

    private function beginSession() as Void {
        round.start();
        var sport = Activity.SPORT_GENERIC;
        if (Activity has :SPORT_DISC_GOLF) {
            sport = Activity.SPORT_DISC_GOLF;
        }
        var options = {
            :name => "Disc Golf",
            :sport => sport,
            :subSport => Activity.SUB_SPORT_GENERIC
        };
        if (rawLogging) {
            var sensors = { :accelerometer => { :enabled => true } };
            if (detector.gyro) {
                sensors[:gyroscope] = { :enabled => true };
            }
            options[:sensorLogger] = new SensorLogging.SensorLogger(sensors);
        }
        var session = ActivityRecording.createSession(options);
        _lapThrows = session.createField("throws", LAP_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "throws" });
        _totalThrows = session.createField("total_throws", TOTAL_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT16,
            { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "throws" });
        _recHole = session.createField("hole", REC_HOLE_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_RECORD });
        _recThrows = session.createField("hole_throws", REC_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "throws" });
        _recType = session.createField("throw_type", REC_TYPE_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_RECORD });
        _recLat = session.createField("throw_lat", REC_LAT_FIELD_ID, FitContributor.DATA_TYPE_SINT32,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "semicircles" });
        _recLon = session.createField("throw_lon", REC_LON_FIELD_ID, FitContributor.DATA_TYPE_SINT32,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "semicircles" });
        _lapHole = session.createField("hole", LAP_HOLE_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_LAP });
        _lapPutts = session.createField("putts", LAP_PUTTS_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "putts" });
        _totalPutts = session.createField("total_putts", TOTAL_PUTTS_FIELD_ID, FitContributor.DATA_TYPE_UINT16,
            { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "putts" });
        setField(_recType, 0);
        setField(_recLat, NO_POSITION);
        setField(_recLon, NO_POSITION);
        setField(_lapPutts, 0);
        setField(_totalPutts, 0);
        updateFields();
        session.start();
        _session = session;
        _startS = Time.now().value();
        _originLat = null;
        _originLon = null;
        detector.throwsOnHole = 0;
        detector.start();
        status = "";
        paused = false;
        _lastThrowAt = NO_THROW;
        logEvent("STARTED");
        buzz(200);
        WatchUi.requestUpdate();
    }

    // Brings the throw counts in the activity file up to date.
    private function updateFields() as Void {
        var n = round.throwsThisHole();
        detector.throwsOnHole = n;
        setField(_lapThrows, n - _lapBase < 0 ? 0 : n - _lapBase);
        setField(_totalThrows, round.totalThrows());
        setField(_recHole, round.hole);
        setField(_recThrows, n);
        setField(_lapHole, round.hole);
    }

    // Degrees to FIT semicircles (2^31 per 180 degrees).
    private static function semicircles(deg as Double) as Number {
        return (deg * 2147483648.0d / 180.0d).toNumber();
    }

    private static function setField(field as FitContributor.Field?, value as Number) as Void {
        if (field != null) {
            field.setData(value);
        }
    }

    // The latest fix, if it is recent enough to use as a position.
    private function freshFix() as Fix? {
        var fix = tracker.last;
        if (fix == null || fix.quality < Position.QUALITY_POOR
                || Time.now().value() - fix.ts > FIX_MAX_AGE_S) {
            return null;
        }
        return fix;
    }

    // Seconds since the round started, for the log.
    private function seconds() as Number {
        return Time.now().value() - _startS;
    }

    // "east,north,quality" for the log: whole metres from the round's first
    // fix, which is logged once as O. ",,0" without a fix.
    private function position(fix as Fix?) as String {
        if (fix == null) {
            return ",,0";
        }
        var lat0 = _originLat;
        var lon0 = _originLon;
        if (lat0 == null || lon0 == null) {
            lat0 = fix.lat;
            lon0 = fix.lon;
            _originLat = lat0;
            _originLon = lon0;
            System.println("O," + lat0.format("%.7f") + "," + lon0.format("%.7f"));
        }
        var east = (fix.lon - lon0) * 111320.0d * Math.cos(Math.toRadians(lat0));
        var north = (fix.lat - lat0) * 110574.0d;
        return Math.round(east).toNumber() + "," + Math.round(north).toNumber() + "," + fix.quality;
    }

    // Simulator and debug builds only: feeds a made-up motion through the
    // detector, as if the wrist had made it, so the whole path runs: the
    // gesture check, the 1.8 s hold and the buzz. kind is :throw, :mark or
    // :basket.
    (:debug)
    function simulate(kind as Symbol) as Void {
        if (_session == null || paused) {
            return;
        }
        if (kind == :throw) {
            detector.simulateThrow();
        } else if (kind == :mark) {
            detector.simulateBumps(0, 8000, 1000);
        } else {
            detector.simulateBumps(-8000, 0, -8000);
        }
    }

    private function logEvent(event as String) as Void {
        var stats = System.getSystemStats();
        System.println("E," + event + "," + Time.now().value() + "," + round.hole + "," + round.totalThrows()
            + "," + stats.battery.format("%.1f") + "," + stats.freeMemory + "," + (rawLogging ? 1 : 0)
            + "," + detector.measuredRate + "," + detector.requestedRate);
    }

    private function buzz(ms as Number) as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(75, ms)]);
        }
    }

    // As strong as the watch allows, since a buzz during play is easy to
    // miss: four long full-strength pulses, the backlight, and three high
    // beeps (or the loud system beep on watches without custom tones). The
    // beeps need the watch's alert tones turned on.
    private function alert() as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([
                new Attention.VibeProfile(100, 500),
                new Attention.VibeProfile(0, 200),
                new Attention.VibeProfile(100, 500),
                new Attention.VibeProfile(0, 200),
                new Attention.VibeProfile(100, 500),
                new Attention.VibeProfile(0, 200),
                new Attention.VibeProfile(100, 500)
            ]);
        }
        if (Attention has :backlight) {
            try {
                Attention.backlight(true);
            } catch (e) {
                // Some watches refuse the backlight while it is restricted.
            }
        }
        if (Attention has :playTone) {
            if (Attention has :ToneProfile) {
                Attention.playTone({ :toneProfile => [
                    new Attention.ToneProfile(3000, 200),
                    new Attention.ToneProfile(0, 100),
                    new Attention.ToneProfile(3000, 200),
                    new Attention.ToneProfile(0, 100),
                    new Attention.ToneProfile(3000, 200)
                ] });
            } else {
                Attention.playTone(Attention.TONE_LOUD_BEEP);
            }
        }
    }

}
