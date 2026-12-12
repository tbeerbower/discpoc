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
    // The fastest turn around the watch's y axis from the start of the throw
    // to its end, deg/s, with its sign: positive for a backhand, negative
    // for a forehand.
    var turnY as Number = 0;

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
// Gesture: 3 sharp hits (above 3 g for at most 120 ms, peak 5 g or more),
//   0.15-0.6 s apart. A fist-into-palm bump drives +Y to its +8 g limit; a
//   hip slap drives Z to -8 g with X negative. Two hip-slap hits are enough
//   (see HIP_X_MG). Tamanend had no chance gestures at all. Hip slaps are
//   only 10-20 ms wide, so they need 100 Hz: on the Dec 11 test the watch
//   ran at 50 Hz and caught 2 of 8 (the two-hit rule makes it 7 of 8).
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
    // A forehand is short (230-270 ms above 2 g, less than a hole's first
    // throw needs) but extreme: 11-12 g while the wrist turns the forehand way
    // (-y) at the gyroscope's 1000 deg/s limit. So a throw also counts with
    // 150 ms above 2 g, 9 g and -850 deg/s around y. The swings on Tamanend
    // tees that were not throws turned at -550 or the other way.
    const CAND_MIN_MS = 150;
    const FH_PEAK_MG = 9000;
    const FH_SPIN_DPS = 850.0f;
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
    const IMPACT_PEAK_MG = 5000;
    const IMPACT_MAX_MS = 120;
    const TAP_GAP_MIN_MS = 150;
    const TAP_GAP_MAX_MS = 600;
    const AXIS_MG = 4000;
    // A hip slap hit: X below -1.5 g and Z below -5 g, Y not up like a fist
    // bump. Two in a row are a basket: at 50 Hz a 10-20 ms slap often falls
    // between samples, so the third may never be seen. Tamanend's one
    // chance pair of hits had X near 0.
    const HIP_X_MG = 1500;
    const HIP_Z_MG = 5000;
    const HIP_PAIR_MAX_MS = 1000;
    const GESTURE_GUARD_MS = 1000;
    // Throw style with a gyroscope: the way the wrist turns around y. On
    // every drive and approach of the Dec 8-12 rounds a backhand turned to
    // +998 deg/s and a forehand to -900 or past, the other way staying under
    // 600. Gravity before the throw, used before, was wrong on 3 of 8 Dec 12
    // tee shots: the reach-back moves the watch just before the swing.
    // Slower than TURN_DPS is a putt, taken as a backhand.
    const TURN_DPS = 600;
    // Without a gyroscope: the gravity z reading just before the throw, below
    // -SIDE_MG a backhand, above it a forehand, between is Other.
    const SIDE_MG = 150;

    // Whether rotation is measured. Tests may change it before start().
    var gyro as Boolean = hasGyro();
    // Throws already on the current hole, kept up to date by the app.
    var throwsOnHole as Number = 0;
    // Samples per second the watch actually delivers, from the latest
    // one-second batch; 0 until data arrives.
    var measuredRate as Number = 0;
    // The rate asked for, after the watch's limit.
    var requestedRate as Number = 0;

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
    private var _lastFh as Number = -1000000;
    private var _candRun as Number = 0;
    private var _candFh as Boolean = false;
    private var _cand as Swing?;
    private var _candStart as Number = -1;
    private var _candDeadline as Number = 0;
    private var _candPeak2 as Number = 0;
    private var _candSpin as Boolean = false;
    private var _runGx as Number = 0;
    private var _runGy as Number = 0;
    private var _runGz as Number = 0;
    private var _minGy as Float = 0.0f;
    private var _maxGy as Float = 0.0f;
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
        // getMaxSampleRate() gave 50 on the Fenix 7 Pro, and at 50 Hz most hip
        // slaps were missed (Dec 11). The per-sensor maximum can be 100.
        var rate = RATE;
        var max = null as Number?;
        if (Sensor has :getMaxSampleRateForSensorType) {
            max = Sensor.getMaxSampleRateForSensorType(:accelerometer);
            if (gyro) {
                var gmax = Sensor.getMaxSampleRateForSensorType(:gyroscope);
                if (gmax != null && (max == null || gmax < max)) {
                    max = gmax;
                }
            }
        } else if (Sensor has :getMaxSampleRate) {
            max = Sensor.getMaxSampleRate();
        }
        if (max != null && max < rate) {
            rate = max;
        }
        requestedRate = rate;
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
        if (ry <= -FH_SPIN_DPS) {
            _lastFh = t;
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
                if (_cand == null) {
                    _minGy = ry;
                    _maxGy = ry;
                }
            }
            _hiMs += dt;
            if (m2 > _runPeak) {
                _runPeak = m2;
            }
        } else {
            if (_hiStart >= 0 && _hiMs >= CAND_MIN_MS && _cand == null) {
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
                _candFh = _lastFh >= _hiStart - SPIN_WINDOW_MS;
                _candRun = _hiMs;
            }
            _hiStart = -1;
            if (r2 < 500.0f * 500.0f) {
                // Track gravity only while calm.
                _lpX += (x - _lpX) * 0.05f;
                _lpY += (y - _lpY) * 0.05f;
                _lpZ += (z - _lpZ) * 0.05f;
            }
        }
        if (_hiStart >= 0 || _cand != null) {
            if (ry < _minGy) {
                _minGy = ry;
            }
            if (ry > _maxGy) {
                _maxGy = ry;
            }
        }
        var c = _cand;
        if (c != null) {
            if (m2 > _candPeak2) {
                _candPeak2 = m2;
            }
            if (_lastFh == t) {
                _candFh = true;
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
                c.turnY = (-_minGy > _maxGy ? _minGy : _maxGy).toNumber();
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
            return _candRun >= THROW_MIN_MS
                && c.peakMg >= (throwsOnHole == 0 ? ACCEL_ONLY_MG : LATER_ACCEL_MG);
        }
        var normal = _candRun >= THROW_MIN_MS && _candSpin && c.peakMg >= THROW_PEAK_MG
            && (throwsOnHole > 0 || c.durMs >= FIRST_THROW_MS);
        var forehand = _candFh && c.peakMg >= FH_PEAK_MG;
        return normal || forehand;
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
        if (count >= 2) {
            var p = (count - 2) * 4;
            var q = p + 4;
            var gap = _taps[q] - _taps[p];
            if (gap >= TAP_GAP_MIN_MS && gap <= HIP_PAIR_MAX_MS && isHipHit(p) && isHipHit(q)) {
                gesture(_taps[p], t, Motion.BASKET);
                return;
            }
        }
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
        if (my >= AXIS_MG) {
            gesture(_taps[a], t, Motion.MARK);
        } else if (mx <= -HIP_X_MG && mz <= -AXIS_MG) {
            gesture(_taps[a], t, Motion.BASKET);
        } else {
            gesture(_taps[a], t, null);
        }
    }

    // The hit stored at index i of _taps looks like a hip slap.
    private function isHipHit(i as Number) as Boolean {
        return _taps[i + 1] <= -HIP_X_MG && _taps[i + 3] <= -HIP_Z_MG && _taps[i + 2] < AXIS_MG;
    }

    // A gesture from first to last (ms): clears the hits, drops throws around
    // it and reports kind, if any.
    private function gesture(first as Number, last as Number, kind as Motion.Kind?) as Void {
        _taps = [] as Array<Number>;
        _gestureStart = first;
        _gestureEnd = last;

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

        if (kind != null) {
            _callback.invoke(kind, first, null);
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
        if (gyro) {
            if (s.turnY <= -TURN_DPS) {
                return Round.TYPE_FOREHAND;
            }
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
