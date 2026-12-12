import Toybox.Lang;
import Toybox.Test;

(:test)
function testDistanceNorth(logger as Logger) as Boolean {
    // 0.001 degrees of latitude is 111.195 m.
    var d = Round.distanceM(40.0d, -105.0d, 40.001d, -105.0d);
    logger.debug("north: " + d);
    return (d - 111.195f).abs() < 0.05f;
}

(:test)
function testDistanceEast(logger as Logger) as Boolean {
    // 0.001 degrees of longitude at 40 N is 85.180 m.
    var d = Round.distanceM(40.0d, -105.0d, 40.0d, -104.999d);
    logger.debug("east: " + d);
    return (d - 85.180f).abs() < 0.05f;
}

(:test)
function testShortDistance(logger as Logger) as Boolean {
    // 15 ft is 4.572 m: about 0.00004112 degrees of latitude.
    var d = Round.metersToFeet(Round.distanceM(40.0d, -105.0d, 40.00004112d, -105.0d));
    logger.debug("short ft: " + d);
    return (d - 15.0f).abs() < 0.05f;
}

(:test)
function testRoundFlow(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    // A hole cannot end before a throw.
    Test.assert(!r.endHole(40.0d, -105.0d));
    r.addThrow(40.0d, -105.0d, 4, 100, 6000, 1400, 200);
    r.addThrow(40.001d, -105.0d, 4, 200, 3000, 600, 80);
    Test.assertEqual(r.throwsThisHole(), 2);
    Test.assert(r.endHole(40.0012d, -105.0d));
    Test.assertEqual(r.hole, 2);
    Test.assertEqual(r.throwsThisHole(), 0);
    Test.assertEqual(r.throwsOnHole(1), 2);
    Test.assertEqual(r.holesCompleted(), 1);
    r.addThrow(40.01d, -105.0d, 4, 300, 6000, 1400, 200);
    Test.assertEqual(r.totalThrows(), 3);
    return true;
}

(:test)
function testReopenAndDelete(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    // Nothing to reopen on hole 1 or delete before a throw.
    Test.assert(!r.reopenHole());
    Test.assert(!r.removeLastThrow());
    r.addThrow(40.0d, -105.0d, 4, 100, 0, 0, 0);
    r.endHole(40.001d, -105.0d);
    r.addThrow(40.01d, -105.0d, 4, 200, 0, 0, 0);
    // A throw on hole 2 blocks reopening hole 1 until it is deleted.
    Test.assert(!r.reopenHole());
    Test.assert(r.removeLastThrow());
    Test.assert(r.reopenHole());
    Test.assertEqual(r.hole, 1);
    Test.assert(r.basketOf(1) == null);
    // The last throw of hole 1 is now on the current hole again.
    Test.assert(r.removeLastThrow());
    Test.assertEqual(r.totalThrows(), 0);
    return true;
}

(:test)
function testThrowDistances(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    r.addThrow(40.0d, -105.0d, 4, 100, 0, 0, 0);
    r.addThrow(40.001d, -105.0d, 4, 200, 0, 0, 0);
    r.addThrow(40.0011d, -105.0d, 4, 300, 0, 0, 0);
    // 0.001 degrees of latitude is 364.81 ft, 0.0001 is 36.48 ft.
    var d0 = r.throwFeet(0) as Float;
    var d1 = r.throwFeet(1) as Float;
    logger.debug("throws: " + d0 + " " + d1);
    Test.assert((d0 - 364.81f).abs() < 0.1f);
    Test.assert((d1 - 36.48f).abs() < 0.1f);
    // The last throw has no end point until the basket is marked.
    Test.assert(r.throwFeet(2) == null);
    Test.assert(r.holeLengthFeet(1) == null);
    r.endHole(40.0012d, -105.0d);
    var d2 = r.throwFeet(2) as Float;
    var length = r.holeLengthFeet(1) as Float;
    logger.debug("putt " + d2 + ", length " + length);
    Test.assert((d2 - 36.48f).abs() < 0.1f);
    Test.assert((length - 437.77f).abs() < 0.1f);
    return true;
}

(:test)
function testNoFix(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    r.addThrow(null, null, 0, 100, 0, 0, 0);
    r.addThrow(40.001d, -105.0d, 4, 200, 0, 0, 0);
    r.endHole(null, null);
    // Distances need both ends.
    Test.assert(r.throwFeet(0) == null);
    Test.assert(r.throwFeet(1) == null);
    Test.assert(r.holeLengthFeet(1) == null);
    return true;
}

(:test)
function testTypes(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    var a = r.addThrow(40.0d, -105.0d, 4, 100, 0, 0, 0);
    var b = r.addThrow(40.001d, -105.0d, 4, 200, 0, 0, 0);
    var c = r.addThrow(40.002d, -105.0d, 4, 300, 0, 0, 0);
    Test.assertEqual(r.throws[a][5] as Number, Round.TYPE_UNCONFIRMED);
    r.setType(a, Round.TYPE_BACKHAND);
    r.setType(c, Round.TYPE_PUTT);
    // "Not a throw" removes it; the next throw now follows the first.
    r.removeThrow(b);
    Test.assertEqual(r.throwsThisHole(), 2);
    Test.assertEqual(r.throws[1][5] as Number, Round.TYPE_PUTT);
    Test.assert(((r.throwFeet(0) as Float) - 729.62f).abs() < 0.2f);
    Test.assertEqual(Round.typeName(Round.TYPE_BACKHAND), "BH");
    Test.assertEqual(Round.typeName(Round.TYPE_UNCONFIRMED), "?");
    return true;
}

// Collects what the detector reports.
class MotionSink {
    var kinds as Array<Number> = [] as Array<Number>;
    var swings as Array<Swing?> = [] as Array<Swing?>;

    function initialize() {
    }

    function onMotion(kind as Motion.Kind, atMs as Number, swing as Swing?) as Void {
        kinds.add(kind as Number);
        swings.add(swing);
    }
}

// Feeds `count` samples 10 ms apart.
function feed(d as MotionDetector, count as Number, x as Number, y as Number, z as Number,
        rz as Float) as Void {
    for (var i = 0; i < count; i++) {
        d.sample(10, x, y, z, 0.0f, 0.0f, rz);
    }
}

// Face up and still for ms.
function calm(d as MotionDetector, ms as Number) as Void {
    feed(d, ms / 10, 0, 0, 1000, 0.0f);
}

// Three 40 ms hits 300 ms apart, each with the given vector.
function bumps(d as MotionDetector, x as Number, y as Number, z as Number) as Void {
    for (var i = 0; i < 3; i++) {
        feed(d, 4, x, y, z, 0.0f);
        calm(d, 260);
    }
}

(:test)
function testThrows(logger as Logger) as Boolean {
    var sink = new MotionSink();
    var d = new MotionDetector(sink.method(:onMotion));
    d.gyro = true;
    calm(d, 2000);
    Test.assertEqual(sink.kinds.size(), 0);
    // A drive: 6 g along x for 500 ms, turning fast around -z. Reported
    // once it is 1.8 s old.
    feed(d, 50, 6000, 0, 1000, -1500.0f);
    calm(d, 1000);
    Test.assertEqual(sink.kinds.size(), 0);
    calm(d, 1000);
    Test.assertEqual(sink.kinds.size(), 1);
    Test.assertEqual(sink.kinds[0], Motion.THROW as Number);
    var s = sink.swings[0] as Swing;
    logger.debug("peak " + s.peakMg + " mg, " + s.peakDps + " deg/s " + s.axis + ", g " + s.gx + " " + s.gy + " "
        + s.gz + ", " + s.durMs + " ms");
    Test.assert(s.peakMg >= 6000);
    Test.assertEqual(s.peakDps, 1500);
    Test.assertEqual(s.axis, "-z");
    Test.assert(s.gz > 900 && s.gx.abs() < 50);
    Test.assertEqual(s.durMs, 500);
    d.throwsOnHole = 1;
    // A 100 ms flick, however hard and fast, is not a throw.
    feed(d, 10, 9000, 0, 1000, 1500.0f);
    calm(d, 3000);
    // Nor is a 4 g jolt for 300 ms with little rotation.
    feed(d, 30, 4000, 0, 1000, 100.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 1);
    // A putt: 3.6 g for 300 ms, turning at 450 deg/s.
    feed(d, 30, 3600, 0, 1000, 450.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 2);
    // A 200 ms putt is too soft to be sure of: left to the fist gesture.
    feed(d, 20, 3600, 0, 1000, 450.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 2);
    // As a hole's first throw, a 300 ms swing is a practice swing.
    d.throwsOnHole = 0;
    feed(d, 30, 6000, 0, 1000, 1500.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 2);
    // A forehand: short, but 10 g while turning hard around -y. Counts even
    // as a hole's first throw.
    d.sample(10, 0, 0, 1000, 0.0f, 0.0f, 0.0f);
    for (var i = 0; i < 20; i++) {
        d.sample(10, 10000, 0, 1000, 0.0f, -1000.0f, 0.0f);
    }
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 3);
    Test.assertEqual((sink.swings[2] as Swing).turnY, -1000);
    Test.assertEqual(d.typeOf(sink.swings[2] as Swing), Round.TYPE_FOREHAND);
    Test.assertEqual(MotionDetector.dominantAxis(1.0f, -5.0f, 2.0f), "-y");
    return true;
}

(:test)
function testGestures(logger as Logger) as Boolean {
    var sink = new MotionSink();
    var d = new MotionDetector(sink.method(:onMotion));
    d.gyro = true;
    calm(d, 2000);
    // Fist into palm: +Y at its limit.
    bumps(d, 0, 8000, 1000);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 1);
    Test.assertEqual(sink.kinds[0], Motion.MARK as Number);
    // Hip slap: X and Z at their limits.
    bumps(d, -8000, 0, -8000);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 2);
    Test.assertEqual(sink.kinds[1], Motion.BASKET as Number);
    // Two hip slaps are enough: at 50 Hz the third is often missed.
    feed(d, 2, -3000, 0, -8000, 0.0f);
    calm(d, 300);
    feed(d, 2, -3000, 0, -8000, 0.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 3);
    Test.assertEqual(sink.kinds[2], Motion.BASKET as Number);
    // Two fist bumps are not a gesture.
    feed(d, 4, 0, 8000, 1000, 0.0f);
    calm(d, 260);
    feed(d, 4, 0, 8000, 1000, 0.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 3);
    // The swing into a hip slap looks like a throw but is dropped.
    d.throwsOnHole = 1;
    feed(d, 30, 6000, 0, 1000, 1500.0f);
    calm(d, 500);
    bumps(d, -8000, 0, -8000);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 4);
    Test.assertEqual(sink.kinds[3], Motion.BASKET as Number);
    return true;
}

(:test)
function testNoGyro(logger as Logger) as Boolean {
    var sink = new MotionSink();
    var d = new MotionDetector(sink.method(:onMotion));
    d.gyro = false;
    calm(d, 2000);
    // 5.5 g for 300 ms, like jogging, is not a hole's first throw.
    feed(d, 30, 5500, 0, 1000, 0.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 0);
    // 7.5 g, like a drive, is.
    feed(d, 50, 7500, 0, 1000, 0.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 1);
    // Once the hole has a throw, a 5 g putt counts but 4 g does not.
    d.throwsOnHole = 1;
    feed(d, 30, 4000, 0, 1000, 0.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 1);
    feed(d, 30, 5000, 0, 1000, 0.0f);
    calm(d, 3000);
    Test.assertEqual(sink.kinds.size(), 2);
    return true;
}

(:test)
function testTypeGuess(logger as Logger) as Boolean {
    var d = new MotionDetector(new MotionSink().method(:onMotion));
    d.gyro = true;
    var s = new Swing();
    // With a gyroscope the turn around y decides, whatever the tilt.
    s.turnY = 998;
    s.gz = 500;
    Test.assertEqual(d.typeOf(s), Round.TYPE_BACKHAND);
    s.turnY = -950;
    s.gz = -800;
    Test.assertEqual(d.typeOf(s), Round.TYPE_FOREHAND);
    // A slow, putt-like turn is a backhand.
    s.turnY = -400;
    Test.assertEqual(d.typeOf(s), Round.TYPE_BACKHAND);
    // Without a gyroscope the tilt before the throw decides.
    d.gyro = false;
    s.gz = -700;
    Test.assertEqual(d.typeOf(s), Round.TYPE_BACKHAND);
    s.gz = 500;
    Test.assertEqual(d.typeOf(s), Round.TYPE_FOREHAND);
    s.gz = 50;
    Test.assertEqual(d.typeOf(s), Round.TYPE_OTHER);
    return true;
}

(:test)
function testPutts(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    // A drive about 365 ft out, then a putt from about 20 ft.
    r.addThrow(40.0d, -75.0d, 4, 0, 0, 0, 0);
    r.addThrow(40.001d, -75.0d, 4, 10, 0, 0, 0);
    Test.assert(!r.isPutt(1));
    r.endHole(40.001055d, -75.0d);
    Test.assert(!r.isPutt(0));
    Test.assert(r.isPutt(1));
    Test.assertEqual(r.puttsOnHole(1), 1);
    // Without a basket position there are no putts.
    r.addThrow(40.0d, -75.0d, 4, 20, 0, 0, 0);
    r.endHole(null, null);
    Test.assertEqual(r.puttsOnHole(2), 0);
    return true;
}
