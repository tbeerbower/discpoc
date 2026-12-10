import Toybox.Lang;
import Toybox.Math;
import Toybox.Sensor;
import Toybox.System;

// What was measured during one spike of wrist motion.
class Swing {
    var isThrow as Boolean = false;
    // System timer (ms) at the acceleration peak.
    var peakMs as Number = 0;
    // Largest acceleration magnitude, milli-g, and the vector at that moment.
    var peakMg as Number = 0;
    var ax as Number = 0;
    var ay as Number = 0;
    var az as Number = 0;
    // Gravity direction just before the spike (which way the watch face
    // pointed), milli-g.
    var gx as Number = 0;
    var gy as Number = 0;
    var gz as Number = 0;
    // Largest rotation rate, deg/s, and the axis it was mostly around with
    // its sign, e.g. "-z".
    var peakDps as Number = 0;
    var axis as String = "";
    // Time above 2 g, ms.
    var durMs as Number = 0;
    // Hand speed estimate from integrating the acceleration, tenths of mph.
    var mphX10 as Number = 0;
    // Largest single-axis readings, to spot a sensor hitting its limit.
    var maxAxisMg as Number = 0;
    var maxAxisDps as Number = 0;

    function initialize() {
    }
}

// Watches the accelerometer and gyroscope for the sharp spike of a throw.
// When either crosses its start level, it keeps reading for WINDOW_MS and
// reports the whole window as one spike: a throw if it reached the throw
// level with some wrist rotation, otherwise a near miss that is only logged.
// A jolt with little rotation, such as setting a bag down, is not a throw.
// Without a gyroscope only acceleration is measured, so a throw is a spike
// that reaches ACCEL_ONLY_MG, or LATER_ACCEL_MG once the hole has a throw.
// After a throw it ignores
// motion for REFRACTORY_MS, so a run-up hitch or follow-through is not a
// second throw.
class ThrowDetector {
    const RATE = 100;
    const START_MG = 2000;
    const START_DPS = 500;
    const THROW_MG = 3000;
    const THROW_DPS = 800;
    // A throw over THROW_MG must also turn the wrist at least this fast.
    // On the Dec 1 round, putts the old 500 missed turned at 359 to 496
    // deg/s; jolts with that much acceleration turned at 250 or less.
    const MIN_THROW_DPS = 350;
    // And every throw stays over 2 g at least this long. On the Dec 1 round
    // every real throw and putt lasted 240 ms or more, while 15 of 16 false
    // throws (wrist flicks, follow-throughs, steps) lasted 180 or less. On
    // Dec 2 a 220 ms spike while walking to the disc (3.2 g, 480 deg/s)
    // would otherwise have counted.
    const MIN_THROW_MS = 230;
    // The first throw on a hole, almost always a drive, must last longer.
    // On the Dec 1 round every drive stayed over 2 g for 600 ms or more,
    // while a practice swing on the tee lasted 280. A soft tee shot on a
    // short hole may be missed; add it with START.
    const FIRST_THROW_MS = 400;
    // Without a gyroscope only drives can be told from jogging: on the
    // Forerunner 55 drives peaked at 8250 mg or more, while jogging reached
    // 5550 and putts 3750 to 4720. So the first throw on a hole needs 7 g.
    const ACCEL_ONLY_MG = 7000;
    // Later throws on a hole, often putts, need less. On an 18-hole round,
    // missed putts reached 4700 to 5900 while walking and handling the disc
    // after holing out reached 4600 once; below 4500 false throws grow and
    // no more putts are caught. Tap-ins (under 2.5 g) are added with START.
    const LATER_ACCEL_MG = 4500;
    // Style from the gravity z reading just before the throw: below -SIDE_MG
    // is a backhand, above it a forehand, between is Other. All 24 field
    // drives were at least 259 mg from zero.
    const SIDE_MG = 150;
    // With a gyroscope, a throw turning slower than this is putt-like and its
    // wrist angle says little, so it is taken as a backhand.
    const PUTT_DPS = 1000;
    const WINDOW_MS = 800;
    const REFRACTORY_MS = 5000;
    // Near misses are logged at most this often, to save log space.
    const NEAR_MISS_GAP_MS = 5000;

    // Whether rotation is measured. Tests may change it before start().
    var gyro as Boolean = hasGyro();
    // Throws already on the current hole, kept up to date by the app. Sets
    // the acceleration-only threshold.
    var throwsOnHole as Number = 0;

    private var _onSpike as Method(spike as Swing) as Void;
    private var _running as Boolean = false;
    private var _rate as Number = 100;
    private var _dtMs as Number = 10;
    // Samples per second the watch actually delivers, from the latest
    // one-second batch; 0 until data arrives.
    var measuredRate as Number = 0;

    // Low-passed acceleration: the gravity direction while the wrist is calm.
    private var _lpX as Float = 0.0f;
    private var _lpY as Float = 0.0f;
    private var _lpZ as Float = 1000.0f;

    private var _spike as Swing?;
    private var _windowEndMs as Number = 0;
    private var _quietUntilMs as Number = 0;
    private var _nearMissAfterMs as Number = 0;
    private var _speedSum as Float = 0.0f;

    function initialize(onSpike as Method(spike as Swing) as Void) {
        _onSpike = onSpike;
    }

    // The acceleration a throw needs without a gyroscope.
    function accelOnlyMg() as Number {
        return throwsOnHole == 0 ? ACCEL_ONLY_MG : LATER_ACCEL_MG;
    }

    function isRunning() as Boolean {
        return _running;
    }

    function start() as Void {
        if (_running) {
            return;
        }
        _rate = RATE;
        if (Sensor has :getMaxSampleRate) {
            var max = Sensor.getMaxSampleRate();
            if (max != null && max < _rate) {
                _rate = max;
            }
        }
        _dtMs = 1000 / _rate;
        var options = {
            :period => 1,
            :accelerometer => { :enabled => true, :sampleRate => _rate }
        };
        if (gyro) {
            options[:gyroscope] = { :enabled => true, :sampleRate => _rate };
        }
        Sensor.registerSensorDataListener(method(:onData), options);
        _running = true;
    }

    function stop() as Void {
        if (_running) {
            Sensor.unregisterSensorDataListener();
        }
        _running = false;
        _spike = null;
    }

    function onData(data as Sensor.SensorData) as Void {
        var accel = data.accelerometerData;
        if (accel == null) {
            return;
        }
        var gyro = data has :gyroscopeData ? data.gyroscopeData : null;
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
        _dtMs = 1000 / n;
        var now = System.getTimer();
        for (var i = 0; i < n; i++) {
            var gxv = 0.0f;
            var gyv = 0.0f;
            var gzv = 0.0f;
            if (gyro != null && i < gyro.x.size()) {
                gxv = gyro.x[i].toFloat();
                gyv = gyro.y[i].toFloat();
                gzv = gyro.z[i].toFloat();
            }
            sample(now - (n - 1 - i) * _dtMs, xs[i], ys[i], zs[i], gxv, gyv, gzv);
        }
    }

    // One sample: acceleration in milli-g, rotation in deg/s.
    function sample(t as Number, x as Number, y as Number, z as Number,
            rx as Float, ry as Float, rz as Float) as Void {
        var mg = Math.sqrt(x * x + y * y + z * z).toNumber();
        var dps = Math.sqrt(rx * rx + ry * ry + rz * rz).toNumber();
        var s = _spike;
        if (s == null) {
            if (t < _quietUntilMs || (mg < START_MG && dps < START_DPS)) {
                // Track gravity only while calm.
                _lpX += (x - _lpX) * 0.05f;
                _lpY += (y - _lpY) * 0.05f;
                _lpZ += (z - _lpZ) * 0.05f;
                return;
            }
            s = new Swing();
            s.gx = _lpX.toNumber();
            s.gy = _lpY.toNumber();
            s.gz = _lpZ.toNumber();
            _spike = s;
            _windowEndMs = t + WINDOW_MS;
            _speedSum = 0.0f;
        }
        if (mg > s.peakMg) {
            s.peakMg = mg;
            s.peakMs = t;
            s.ax = x;
            s.ay = y;
            s.az = z;
        }
        if (dps > s.peakDps) {
            s.peakDps = dps;
            s.axis = dominantAxis(rx, ry, rz);
        }
        if (mg > 2000) {
            s.durMs += _dtMs;
        }
        if (mg > 1500) {
            _speedSum += (mg - 1000).toFloat();
        }
        s.maxAxisMg = maxOf(s.maxAxisMg, maxAbs3(x.toFloat(), y.toFloat(), z.toFloat()));
        s.maxAxisDps = maxOf(s.maxAxisDps, maxAbs3(rx, ry, rz));
        if (t >= _windowEndMs) {
            finish(s);
        }
    }

    private function finish(s as Swing) as Void {
        _spike = null;
        // m/s from milli-g over the samples, then mph.
        var ms = _speedSum * 9.81f / 1000.0f * _dtMs / 1000.0f;
        s.mphX10 = (ms * 2.23694f * 10.0f).toNumber();
        if (gyro) {
            s.isThrow = s.durMs >= (throwsOnHole == 0 ? FIRST_THROW_MS : MIN_THROW_MS)
                && (s.peakDps >= THROW_DPS || (s.peakMg >= THROW_MG && s.peakDps >= MIN_THROW_DPS));
        } else {
            s.isThrow = s.peakMg >= accelOnlyMg();
        }
        if (s.isThrow) {
            _quietUntilMs = s.peakMs + REFRACTORY_MS;
        } else if (s.peakMs < _nearMissAfterMs) {
            return;
        } else {
            _nearMissAfterMs = s.peakMs + NEAR_MISS_GAP_MS;
        }
        _onSpike.invoke(s);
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

    private static function maxAbs3(a as Float, b as Float, c as Float) as Number {
        var m = a.abs();
        if (b.abs() > m) {
            m = b.abs();
        }
        if (c.abs() > m) {
            m = c.abs();
        }
        return m.toNumber();
    }

    private static function maxOf(a as Number, b as Number) as Number {
        return a > b ? a : b;
    }
}
