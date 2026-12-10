import Toybox.Lang;
import Toybox.Sensor;

// What MotionDetector found. Times are milliseconds on the detector's own
// sample clock (sample count / sample rate), starting at 0 when it starts.
module Motion {
    enum Kind {
        THROW = 0,      // a throw (or putt) from the throw's acceleration and spin
        MARK = 1,       // 3 fist-into-palm bumps: "I threw, count it"
        BASKET = 2      // 3 hip slaps: "in the basket, hole done"
    }
}

typedef MotionCallback as Method(kind as Motion.Kind, atMs as Number) as Void;

// Reads the accelerometer and gyroscope live and reports throws and gestures.
//
// The rules come from the Dec 8 Tamanend round (62 min, 46 real throws) and the
// Dec 9 backyard gesture test (16 shots, 16 gestures), both recorded at 100 Hz.
// A Python model of this class with the same constants is in the project files
// (watch-analysis/motion_model.py); change both together.
//
// Throw: total acceleration stays above 2 g for at least 150 ms, peaks at 3.5 g
//   or more, and the wrist spins faster than 400 deg/s within half a second of it.
//   Putts are slow (2-3 g for 300-450 ms, a 3.5-8 g snap at release); full throws
//   hit 10-14 g and 1000+ deg/s. Walking and button presses stay under 220 ms.
// Gesture: 3 sharp impacts (above 3 g for at most 120 ms, peak 6 g or more),
//   0.15-0.6 s apart. A fist-into-palm bump drives +Y to its +8 g limit; a hip
//   slap drives X and Z to -8 g. The Tamanend round had no chance triples at all.
// A hip slap swing can itself look like a throw, so throw shapes that start
//   within 1 s of a gesture are dropped, and a throw is only reported 1.8 s after
//   it starts, when any gesture around it has been seen.
class MotionDetector {
    const RATE_HZ = 100;
    // Throw shape
    const THROW_MG = 2000;
    const THROW_MIN_MS = 150;
    const THROW_PEAK_MG = 3500;
    const THROW_SPIN_DPS = 400.0;
    const SPIN_WINDOW_MS = 500;
    const RELEASE_MS = 1800;
    const THROW_LOCK_MS = 2500;
    // Gesture taps
    const IMPACT_MG = 3000;
    const IMPACT_PEAK_MG = 6000;
    const IMPACT_MAX_MS = 120;
    const TAP_GAP_MIN_MS = 150;
    const TAP_GAP_MAX_MS = 600;
    const AXIS_MG = 4000;
    const GESTURE_GUARD_MS = 1000;

    private var _callback as MotionCallback;
    private var _rate as Number = RATE_HZ;
    private var _samples as Number = 0;
    private var _muteUntil as Number = -1;
    private var _running as Boolean = false;

    // Throw state
    private var _hiStart as Number = -1;
    private var _runPeak as Number = 0;
    private var _lastSpin as Number = -1000000;
    private var _candStart as Number = -1;
    private var _candDeadline as Number = 0;
    private var _candPeak as Number = 0;
    private var _candSpin as Boolean = false;
    private var _pending as Array<Number> = [] as Array<Number>;
    private var _lastThrow as Number = -1000000;

    // Gesture state
    private var _impStart as Number = -1;
    private var _impPeak as Number = 0;
    private var _impX as Number = 0;
    private var _impY as Number = 0;
    private var _impZ as Number = 0;
    // Last taps, 4 numbers each: time, x, y, z (mg at the tap's peak)
    private var _taps as Array<Number> = [] as Array<Number>;
    private var _gestureStart as Number = -1000000;
    private var _gestureEnd as Number = -1000000;

    function initialize(callback as MotionCallback) {
        _callback = callback;
    }

    // True if this watch can give the 100 Hz accelerometer and gyroscope the
    // gestures need (Fenix 7 and newer). At 25-50 Hz the 30-60 ms taps fall
    // between samples.
    static function isSupported() as Boolean {
        if (!(Sensor has :registerSensorDataListener) || !(Sensor has :getMaxSampleRateForSensorType)) {
            return false;
        }
        return Sensor.getMaxSampleRateForSensorType(:accelerometer) >= 100;
    }

    function start() as Void {
        if (_running) {
            return;
        }
        var options = {
            :period => 1,
            :accelerometer => { :enabled => true, :sampleRate => RATE_HZ },
            :gyroscope => { :enabled => true, :sampleRate => RATE_HZ }
        };
        Sensor.registerSensorDataListener(method(:onSensorData), options);
        _running = true;
    }

    function stop() as Void {
        if (_running) {
            Sensor.unregisterSensorDataListener();
            _running = false;
        }
    }

    function isRunning() as Boolean {
        return _running;
    }

    // Current time on the sample clock.
    function nowMs() as Number {
        return _samples * 1000 / _rate;
    }

    // Ignore the sensors for a while, e.g. while the watch vibrates (a buzz
    // shows up in the accelerometer as 2-3 g ripples).
    function muteFor(ms as Number) as Void {
        _muteUntil = nowMs() + ms;
    }

    function onSensorData(data as Sensor.SensorData) as Void {
        var accel = data.accelerometerData;
        if (accel == null) {
            return;
        }
        var gyro = data.gyroscopeData;
        var ax = accel.x;
        var ay = accel.y;
        var az = accel.z;
        var n = ax.size();
        for (var i = 0; i < n; i++) {
            var gx = 0.0;
            var gy = 0.0;
            var gz = 0.0;
            if (gyro != null && i < gyro.x.size()) {
                gx = gyro.x[i];
                gy = gyro.y[i];
                gz = gyro.z[i];
            }
            feed(ax[i], ay[i], az[i], gx, gy, gz);
        }
    }

    // One sample: acceleration in mg, rotation in deg/s. Public for tests.
    function feed(x as Number, y as Number, z as Number, gx as Float, gy as Float, gz as Float) as Void {
        var t = nowMs();
        _samples++;
        if (t < _muteUntil) {
            _hiStart = -1;
            _impStart = -1;
            return;
        }
        var m2 = x * x + y * y + z * z;
        if (gx * gx + gy * gy + gz * gz >= THROW_SPIN_DPS * THROW_SPIN_DPS) {
            _lastSpin = t;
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
        if (m2 >= THROW_MG * THROW_MG) {
            if (_hiStart < 0) {
                _hiStart = t;
                _runPeak = 0;
            }
            if (m2 > _runPeak) {
                _runPeak = m2;
            }
        } else {
            if (_hiStart >= 0 && t - _hiStart >= THROW_MIN_MS && _candStart < 0) {
                _candStart = _hiStart;
                _candDeadline = t + SPIN_WINDOW_MS;
                _candPeak = _runPeak;
                _candSpin = _lastSpin >= _hiStart - SPIN_WINDOW_MS;
            }
            _hiStart = -1;
        }
        if (_candStart >= 0) {
            if (m2 > _candPeak) {
                _candPeak = m2;
            }
            if (_lastSpin == t) {
                _candSpin = true;
            }
            if (t >= _candDeadline) {
                var start = _candStart;
                _candStart = -1;
                if (_candSpin && _candPeak >= THROW_PEAK_MG * THROW_PEAK_MG && !nearGesture(start)) {
                    _pending.add(start);
                }
            }
        }

        // Report throws once no gesture can still claim them
        while (_pending.size() > 0 && t >= _pending[0] + RELEASE_MS) {
            var s = _pending[0];
            _pending = _pending.slice(1, null);
            if (s - _lastThrow >= THROW_LOCK_MS) {
                _lastThrow = s;
                _callback.invoke(Motion.THROW, s);
            }
        }
    }

    private function nearGesture(start as Number) as Boolean {
        return start >= _gestureStart - GESTURE_GUARD_MS && start <= _gestureEnd + GESTURE_GUARD_MS;
    }

    private function onTap(t as Number) as Void {
        // Keep only taps that could still be part of a triple.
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
        var keep = [] as Array<Number>;
        for (var i = 0; i < _pending.size(); i++) {
            if (!nearGesture(_pending[i])) {
                keep.add(_pending[i]);
            }
        }
        _pending = keep;
        if (_candStart >= 0 && nearGesture(_candStart)) {
            _candStart = -1;
        }

        if (my >= AXIS_MG) {
            _callback.invoke(Motion.MARK, first);
        } else if (mx <= -AXIS_MG && mz <= -AXIS_MG) {
            _callback.invoke(Motion.BASKET, first);
        }
    }
}
