import Toybox.Lang;
import Toybox.Math;
import Toybox.Sensor;

// What MotionDetector found.
module Motion {
    enum Kind {
        THROW = 0,      // a throw (or putt) from the throw's acceleration and spin
        MARK = 1,       // 3 fist-into-palm bumps: "I threw, count it"
        BASKET = 2      // 3 hip slaps: "in the basket, hole done"
    }
}

// What was measured for one detected throw.
class Swing {
    // Largest acceleration magnitude, milli-g.
    var peakMg as Number = 0;
    // Gravity direction just before the throw (which way the watch face
    // pointed), milli-g.
    var gx as Number = 0;
    var gy as Number = 0;
    var gz as Number = 0;
    // Largest rotation rate, deg/s, and the axis it was mostly around with
    // its sign, e.g. "-z".
    var peakDps as Number = 0;
    var axis as String = "";
    // Time above 2 g in the first FIRST_WINDOW_MS, ms.
    var durMs as Number = 0;

    function initialize() {
    }
}

// kind, when it started in ms on the detector's clock (see nowMs), and for a
// THROW what was measured.
typedef MotionCallback as Method(kind as Motion.Kind, atMs as Number, swing as Swing?) as Void;

// Reads the accelerometer and gyroscope live and reports throws and the two
// gestures. It is the app's only sensor listener (the watch allows one).
//
// The rules come from the Dec 8 Tamanend round (62 min, 46 real throws) and
// the Dec 9 backyard gesture test (16 shots, 16 gestures), both recorded at
// 100 Hz. tools/motion_model.py is a Python copy with the same constants,
// for checking a change against recorded rounds; change both together.
//
// Throw: acceleration stays above 2 g for at least 230 ms, peaks at 3.5 g or
//   more, and the wrist turns faster than 400 deg/s within half a second of
//   it. Drives reach 10-14 g and 1000+ deg/s. Walking, button presses and
//   wrist flicks stay at 220 ms or less, so the rule is kept strict and the
//   softest putts (150-220 ms) are left to the fist gesture. A hole's first throw must also spend 400 ms
//   of its first 800 above 2 g: drives did 580 or more, while the swings on
//   a tee or walking to it that were not throws did 310-350. A soft first
//   throw may be missed; mark it with the fist gesture.
//   On Tamanend this finds 43 of 46 throws (3 soft putts missed) plus the
//   hole 11 false tee throw, which looked like a real throw.
// Gesture: 3 sharp hits (above 3 g for at most 120 ms, peak 6 g or more),
//   0.15-0.6 s apart. A fist-into-palm bump drives +Y to its +8 g limit; a
//   hip slap drives X and Z to -8 g. Tamanend had no chance triples at all.
//   Gestures need 100 Hz: at 50 Hz, 5 of the 16 test gestures were missed.
// The swing into a hip slap can look like a throw, so a throw that starts
//   within 1 s of a gesture is dropped, and a throw is only reported 1.8 s
//   after it starts, once any gesture around it has been seen.
//
// Without a gyroscope (Forerunner 55) there is no spin check, so a throw
// needs ACCEL_ONLY_MG, or LATER_ACCEL_MG once the hole has a throw.
class MotionDetector {
    const RATE = 100;
    // Throw shape
    const THROW_MG = 2000;
    const THROW_MIN_MS = 230;
    const THROW_PEAK_MG = 3500;
    const THROW_SPIN_DPS = 400.0f;
    const SPIN_WINDOW_MS = 500;
    const FIRST_THROW_MS = 400;
    const FIRST_WINDOW_MS = 800;
    const RELEASE_MS = 1800;
    const THROW_LOCK_MS = 2500;
    // From the Forerunner 55 field tests: drives peaked at 8250 mg or more,
    // jogging at 5550 and putts at 3750 to 4720.
    const ACCEL_ONLY_MG = 7000;
    const LATER_ACCEL_MG = 4500;
    // Gesture hits
    const IMPACT_MG = 3000;
    const IMPACT_PEAK_MG = 6000;
    const IMPACT_MAX_MS = 120;
    const TAP_GAP_MIN_MS = 150;
    const TAP_GAP_MAX_MS = 600;
    const AXIS_MG = 4000;
    const GESTURE_GUARD_MS = 1000;
    // Throw style from the gravity z reading just before the throw: below
    // -SIDE_MG is a backhand, above it a forehand, between is Other. All 24
    // field drives were at least 259 mg from zero.
    const SIDE_MG = 150;
    // With a gyroscope, a throw turning slower than this is putt-like and
    // its wrist angle says little, so it is taken as a backhand.
    const PUTT_DPS = 1000;

    // Whether rotation is measured. Tests may change it before start().
    var gyro as Boolean = hasGyro();
    // Throws already on the current hole, kept up to date by the app.
    var throwsOnHole as Number = 0;
    // Samples per second the watch actually delivers, from the latest
    // one-second batch; 0 until data arrives.
    var measuredRate as Number = 0;

    private var _callback as MotionCallback;
    private var _running as Boolean = false;
    // The detector's clock: ms of samples seen since it was created.
    private var _clockMs as Number = 0;
    private var _muteUntil as Number = -1;

    // Low-passed acceleration: the gravity direction while the wrist is calm.
    private var _lpX as Float = 0.0f;
    private var _lpY as Float = 0.0f;
    private var _lpZ as Float = 1000.0f;

    // Throw state
    private var _hiStart as Number = -1;
    private var _hiMs as Number = 0;
    private var _runPeak as Number = 0;
    private var _lastSpin as Number = -1000000;
    private var _cand as Swing?;
    private var _candStart as Number = -1;
    private var _candDeadline as Number = 0;
    private var _candPeak2 as Number = 0;
    private var _candSpin as Boolean = false;
    private var _runGx as Number = 0;
    private var _runGy as Number = 0;
    private var _runGz as Number = 0;
    private var _maxDps as Float = 0.0f;
    private var _maxAxis as String = "";
    private var _maxDpsAt as Number = -1000000;
    // Throws waiting out RELEASE_MS: start times and swings, in order.
    private var _pendingAt as Array<Number> = [] as Array<Number>;
    private var _pendingSwing as Array<Swing> = [] as Array<Swing>;
    private var _lastThrow as Number = -1000000;

    // Gesture state
    private var _impStart as Number = -1;
    private var _impPeak as Number = 0;
    private var _impX as Number = 0;
    private var _impY as Number = 0;
    private var _impZ as Number = 0;
    // Recent hits, 4 numbers each: time, x, y, z (mg at the hit's peak).
    private var _taps as Array<Number> = [] as Array<Number>;
    private var _gestureStart as Number = -1000000;
    private var _gestureEnd as Number = -1000000;

    function initialize(callback as MotionCallback) {
        _callback = callback;
    }

    function isRunning() as Boolean {
        return _running;
    }

    function start() as Void {
        if (_running) {
            return;
        }
        var rate = RATE;
        if (Sensor has :getMaxSampleRate) {
            var max = Sensor.getMaxSampleRate();
            if (max != null && max < rate) {
                rate = max;
            }
        }
        var options = {
            :period => 1,
            :accelerometer => { :enabled => true, :sampleRate => rate }
        };
        if (gyro) {
            options[:gyroscope] = { :enabled => true, :sampleRate => rate };
        }
        Sensor.registerSensorDataListener(method(:onData), options);
        _running = true;
    }

    // Stops reading and forgets anything half seen. Throws still waiting
    // out RELEASE_MS are dropped.
    function stop() as Void {
        if (_running) {
            Sensor.unregisterSensorDataListener();
        }
        _running = false;
        _hiStart = -1;
        _impStart = -1;
        _cand = null;
        _candStart = -1;
        _pendingAt = [] as Array<Number>;
        _pendingSwing = [] as Array<Swing>;
        _taps = [] as Array<Number>;
    }

    // Now on the detector's clock.
    function nowMs() as Number {
        return _clockMs;
    }

    // Ignores the sensors for ms, e.g. while the watch vibrates: a buzz
    // shows up in the accelerometer as 2-3 g ripples.
    function muteFor(ms as Number) as Void {
        _muteUntil = _clockMs + ms;
    }

    function onData(data as Sensor.SensorData) as Void {
        var accel = data.accelerometerData;
        if (accel == null) {
            return;
        }
        var g = data has :gyroscopeData ? data.gyroscopeData : null;
        var xs = accel.x;
        var ys = accel.y;
        var zs = accel.z;
        var n = xs.size();
        if (n == 0) {
            return;
        }
        // Batches come once a second, so the batch size is the real rate,
        // which may be lower than the rate asked for.
        measuredRate = n;
        var dt = 1000 / n;
        for (var i = 0; i < n; i++) {
            var rx = 0.0f;
            var ry = 0.0f;
            var rz = 0.0f;
            if (g != null && i < g.x.size()) {
                rx = g.x[i].toFloat();
                ry = g.y[i].toFloat();
                rz = g.z[i].toFloat();
            }
            sample(dt, xs[i], ys[i], zs[i], rx, ry, rz);
        }
    }

    // One sample, dt ms after the last: acceleration in milli-g, rotation in
    // deg/s. Public for tests.
    function sample(dt as Number, x as Number, y as Number, z as Number,
            rx as Float, ry as Float, rz as Float) as Void {
        var t = _clockMs;
        _clockMs += dt;
        if (t < _muteUntil) {
            _hiStart = -1;
            _impStart = -1;
            return;
        }
        var m2 = x * x + y * y + z * z;
        var r2 = rx * rx + ry * ry + rz * rz;
        if (r2 >= THROW_SPIN_DPS * THROW_SPIN_DPS) {
            _lastSpin = t;
        }
        // The fastest turn of the last half second or so, for the swing.
        if (r2 > _maxDps * _maxDps || t - _maxDpsAt > SPIN_WINDOW_MS + FIRST_WINDOW_MS) {
            _maxDps = Math.sqrt(r2).toFloat();
            _maxAxis = dominantAxis(rx, ry, rz);
            _maxDpsAt = t;
        }

        // Short sharp hits, for gestures
        if (m2 >= IMPACT_MG * IMPACT_MG) {
            if (_impStart < 0) {
                _impStart = t;
                _impPeak = 0;
            }
            if (m2 > _impPeak) {
                _impPeak = m2;
                _impX = x;
                _impY = y;
                _impZ = z;
            }
        } else if (_impStart >= 0) {
            var width = t - _impStart;
            _impStart = -1;
            if (width <= IMPACT_MAX_MS && _impPeak >= IMPACT_PEAK_MG * IMPACT_PEAK_MG) {
                onTap(t);
            }
        }

        // Throw shape
        var above = m2 >= THROW_MG * THROW_MG;
        if (above) {
            if (_hiStart < 0) {
                _hiStart = t;
                _hiMs = 0;
                _runPeak = 0;
                _runGx = _lpX.toNumber();
                _runGy = _lpY.toNumber();
                _runGz = _lpZ.toNumber();
            }
            _hiMs += dt;
            if (m2 > _runPeak) {
                _runPeak = m2;
            }
        } else {
            if (_hiStart >= 0 && _hiMs >= THROW_MIN_MS && _cand == null) {
                var s = new Swing();
                s.gx = _runGx;
                s.gy = _runGy;
                s.gz = _runGz;
                s.durMs = _hiMs;
                _cand = s;
                _candStart = _hiStart;
                _candDeadline = t + SPIN_WINDOW_MS;
                if (_candDeadline < _hiStart + FIRST_WINDOW_MS) {
                    _candDeadline = _hiStart + FIRST_WINDOW_MS;
                }
                _candPeak2 = _runPeak;
                _candSpin = _lastSpin >= _hiStart - SPIN_WINDOW_MS;
            }
            _hiStart = -1;
            if (r2 < 500.0f * 500.0f) {
                // Track gravity only while calm.
                _lpX += (x - _lpX) * 0.05f;
                _lpY += (y - _lpY) * 0.05f;
                _lpZ += (z - _lpZ) * 0.05f;
            }
        }
        var c = _cand;
        if (c != null) {
            if (m2 > _candPeak2) {
                _candPeak2 = m2;
            }
            if (_lastSpin == t) {
                _candSpin = true;
            }
            if (above && t < _candStart + FIRST_WINDOW_MS) {
                c.durMs += dt;
            }
            if (t >= _candDeadline) {
                _cand = null;
                c.peakMg = Math.sqrt(_candPeak2).toNumber();
                c.peakDps = _maxDps.toNumber();
                c.axis = _maxAxis;
                if (isThrow(c) && !nearGesture(_candStart)) {
                    _pendingAt.add(_candStart);
                    _pendingSwing.add(c);
                }
            }
        }

        // Report throws once no gesture can still claim them.
        while (_pendingAt.size() > 0 && t >= _pendingAt[0] + RELEASE_MS) {
            var at = _pendingAt[0];
            var swing = _pendingSwing[0];
            _pendingAt = _pendingAt.slice(1, null);
            _pendingSwing = _pendingSwing.slice(1, null);
            if (at - _lastThrow >= THROW_LOCK_MS) {
                _lastThrow = at;
                _callback.invoke(Motion.THROW, at, swing);
            }
        }
    }

    private function isThrow(c as Swing) as Boolean {
        if (!gyro) {
            return c.peakMg >= (throwsOnHole == 0 ? ACCEL_ONLY_MG : LATER_ACCEL_MG);
        }
        return _candSpin && c.peakMg >= THROW_PEAK_MG
            && (throwsOnHole > 0 || c.durMs >= FIRST_THROW_MS);
    }

    private function nearGesture(start as Number) as Boolean {
        return start >= _gestureStart - GESTURE_GUARD_MS && start <= _gestureEnd + GESTURE_GUARD_MS;
    }

    private function onTap(t as Number) as Void {
        // Keep only hits that could still be part of a triple.
        var kept = [] as Array<Number>;
        for (var i = 0; i < _taps.size(); i += 4) {
            if (t - _taps[i] <= TAP_GAP_MAX_MS * 2) {
                kept.addAll(_taps.slice(i, i + 4));
            }
        }
        _taps = kept;
        var count = _taps.size() / 4;
        if (count > 0 && t - _taps[(count - 1) * 4] < TAP_GAP_MIN_MS) {
            return;
        }
        _taps.addAll([t, _impX, _impY, _impZ]);
        count++;
        if (count < 3) {
            return;
        }
        var a = (count - 3) * 4;
        var b = a + 4;
        var c = b + 4;
        var gap1 = _taps[b] - _taps[a];
        var gap2 = _taps[c] - _taps[b];
        if (gap1 < TAP_GAP_MIN_MS || gap1 > TAP_GAP_MAX_MS || gap2 < TAP_GAP_MIN_MS || gap2 > TAP_GAP_MAX_MS) {
            return;
        }
        var mx = (_taps[a + 1] + _taps[b + 1] + _taps[c + 1]) / 3;
        var my = (_taps[a + 2] + _taps[b + 2] + _taps[c + 2]) / 3;
        var mz = (_taps[a + 3] + _taps[b + 3] + _taps[c + 3]) / 3;
        var first = _taps[a];
        _taps = [] as Array<Number>;
        _gestureStart = first;
        _gestureEnd = t;

        // The swing into a gesture can look like a throw: drop those.
        var keepAt = [] as Array<Number>;
        var keepSwing = [] as Array<Swing>;
        for (var i = 0; i < _pendingAt.size(); i++) {
            if (!nearGesture(_pendingAt[i])) {
                keepAt.add(_pendingAt[i]);
                keepSwing.add(_pendingSwing[i]);
            }
        }
        _pendingAt = keepAt;
        _pendingSwing = keepSwing;
        if (_cand != null && nearGesture(_candStart)) {
            _cand = null;
        }

        if (my >= AXIS_MG) {
            _callback.invoke(Motion.MARK, first, null);
        } else if (mx <= -AXIS_MG && mz <= -AXIS_MG) {
            _callback.invoke(Motion.BASKET, first, null);
        }
    }

    // Simulator and debug builds only. Made-up samples: 1 s still with the
    // face down (so the type guess is backhand), a drive of 6 g for 650 ms
    // turning at 1500 deg/s, then 2.5 s still so it is reported at once.
    (:debug)
    function simulateThrow() as Void {
        simFeed(100, 0, 0, -1000, 0.0f);
        simFeed(65, 6000, 0, -1000, -1500.0f);
        simFeed(250, 0, 0, -1000, 0.0f);
    }

    // Three 40 ms hits 300 ms apart with the given vector (mg), then 2.5 s
    // still: (0, 8000, 1000) is a fist bump, (-8000, 0, -8000) a hip slap.
    (:debug)
    function simulateBumps(x as Number, y as Number, z as Number) as Void {
        for (var i = 0; i < 3; i++) {
            simFeed(4, x, y, z, 0.0f);
            simFeed(26, 0, 0, -1000, 0.0f);
        }
        simFeed(250, 0, 0, -1000, 0.0f);
    }

    (:debug)
    private function simFeed(count as Number, x as Number, y as Number, z as Number, rz as Float) as Void {
        for (var i = 0; i < count; i++) {
            sample(10, x, y, z, 0.0f, 0.0f, rz);
        }
    }

    // The throw type guessed from a detected throw.
    function typeOf(s as Swing) as Number {
        if (gyro && s.peakDps < PUTT_DPS) {
            return Round.TYPE_BACKHAND;
        }
        if (s.gz <= -SIDE_MG) {
            return Round.TYPE_BACKHAND;
        } else if (s.gz >= SIDE_MG) {
            return Round.TYPE_FOREHAND;
        }
        return Round.TYPE_OTHER;
    }

    // Set per watch in monkey.jungle.
    (:gyro)
    static function hasGyro() as Boolean {
        return true;
    }

    (:nogyro)
    static function hasGyro() as Boolean {
        return false;
    }

    static function dominantAxis(x as Float, y as Float, z as Float) as String {
        var ax = x.abs();
        var ay = y.abs();
        var az = z.abs();
        if (ax >= ay && ax >= az) {
            return (x < 0 ? "-" : "+") + "x";
        } else if (ay >= az) {
            return (y < 0 ? "-" : "+") + "y";
        }
        return (z < 0 ? "-" : "+") + "z";
    }
}
