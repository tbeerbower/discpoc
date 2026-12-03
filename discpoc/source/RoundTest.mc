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
class SwingSink {
    var swings as Array<Swing> = [] as Array<Swing>;

    function initialize() {
    }

    function onSwing(s as Swing) as Void {
        swings.add(s);
    }
}

// Feeds `count` samples 10 ms apart from time t and returns the next time.
function feed(d as ThrowDetector, t as Number, count as Number, x as Number, y as Number, z as Number,
        rz as Float) as Number {
    for (var i = 0; i < count; i++) {
        d.sample(t, x, y, z, 0.0f, 0.0f, rz);
        t += 10;
    }
    return t;
}

(:test)
function testDetector(logger as Logger) as Boolean {
    var sink = new SwingSink();
    var d = new ThrowDetector(sink.method(:onSwing));
    // Calm, face up.
    var t = feed(d, 0, 200, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 0);
    // A drive: 6 g along x for 500 ms, turning fast around -z.
    t = feed(d, t, 50, 6000, 0, 1000, -1500.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 1);
    var s = sink.swings[0];
    logger.debug("peak " + s.peakMg + " mg, " + s.peakDps + " deg/s " + s.axis + ", g " + s.gx + " " + s.gy + " " + s.gz
        + ", " + s.durMs + " ms, " + s.mphX10);
    Test.assert(s.isThrow);
    Test.assert(s.peakMg >= 6000);
    Test.assertEqual(s.peakDps, 1500);
    Test.assertEqual(s.axis, "-z");
    Test.assert(s.gz > 900 && s.gx.abs() < 50);
    Test.assertEqual(s.durMs, 500);
    d.throwsOnHole = 1;
    // A follow-through two seconds later is ignored.
    t = feed(d, t, 5, 6000, 0, 1000, 0.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 1);
    // Later, a smaller spike is reported as a near miss, not a throw.
    t = feed(d, t + 5000, 5, 2500, 0, 1000, 0.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 2);
    Test.assert(!sink.swings[1].isThrow);
    // A jolt over 3 g with little rotation is not a throw.
    t = feed(d, t + 6000, 5, 4000, 0, 1000, 100.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 3);
    Test.assert(!sink.swings[2].isThrow);
    // A putt: 3.5 g for 300 ms, turning at 400 deg/s.
    t = feed(d, t + 6000, 30, 3500, 0, 1000, 400.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 4);
    Test.assert(sink.swings[3].isThrow);
    // A 100 ms flick, however hard and fast, is not.
    t = feed(d, t + 6000, 10, 9000, 0, 1000, 1500.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 5);
    Test.assert(!sink.swings[4].isThrow);
    // As a hole's first throw, a 300 ms swing is a practice swing, not a
    // throw, though it would be one later on the hole.
    d.throwsOnHole = 0;
    t = feed(d, t + 6000, 30, 6000, 0, 1000, 1500.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 6);
    Test.assert(!sink.swings[5].isThrow);
    Test.assertEqual(ThrowDetector.dominantAxis(1.0f, -5.0f, 2.0f), "-y");
    return true;
}

(:test)
function testDetectorNoGyro(logger as Logger) as Boolean {
    var sink = new SwingSink();
    var d = new ThrowDetector(sink.method(:onSwing));
    d.gyro = false;
    var t = feed(d, 0, 200, 0, 0, 1000, 0.0f);
    // 5.5 g, like jogging, is not a throw without rotation to back it up.
    t = feed(d, t, 5, 5500, 0, 1000, 0.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 1);
    Test.assert(!sink.swings[0].isThrow);
    // 7.5 g, like a drive, is.
    t = feed(d, t + 6000, 5, 7500, 0, 1000, 0.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 2);
    Test.assert(sink.swings[1].isThrow);
    // Once the hole has a throw, a 5 g putt counts but 4 g does not.
    d.throwsOnHole = 1;
    t = feed(d, t + 6000, 5, 4000, 0, 1000, 0.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 3);
    Test.assert(!sink.swings[2].isThrow);
    t = feed(d, t + 6000, 5, 5000, 0, 1000, 0.0f);
    t = feed(d, t, 100, 0, 0, 1000, 0.0f);
    Test.assertEqual(sink.swings.size(), 4);
    Test.assert(sink.swings[3].isThrow);
    return true;
}

(:test)
function testTypeGuess(logger as Logger) as Boolean {
    var d = new ThrowDetector(new SwingSink().method(:onSwing));
    d.gyro = true;
    var s = new Swing();
    s.peakDps = 1500;
    s.gz = -700;
    Test.assertEqual(d.typeOf(s), Round.TYPE_BACKHAND);
    s.gz = 500;
    Test.assertEqual(d.typeOf(s), Round.TYPE_FOREHAND);
    s.gz = 50;
    Test.assertEqual(d.typeOf(s), Round.TYPE_OTHER);
    // A slow, putt-like throw is a backhand whatever the angle.
    s.peakDps = 700;
    s.gz = 500;
    Test.assertEqual(d.typeOf(s), Round.TYPE_BACKHAND);
    // Without a gyroscope only the angle counts.
    d.gyro = false;
    s.peakDps = 0;
    Test.assertEqual(d.typeOf(s), Round.TYPE_FOREHAND);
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
