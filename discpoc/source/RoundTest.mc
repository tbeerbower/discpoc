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
    // A hole cannot end before a throw is marked.
    Test.assert(!r.endHole());
    r.addMark(40.0d, -105.0d, 4, 100);
    Test.assertEqual(r.throwsThisHole(), 0);
    Test.assert(!r.endHole());
    r.addMark(40.001d, -105.0d, 4, 200);
    r.addMark(40.0012d, -105.0d, 4, 300);
    Test.assertEqual(r.marksThisHole(), 3);
    Test.assertEqual(r.throwsThisHole(), 2);
    Test.assertEqual(r.totalThrows, 2);
    Test.assert(r.endHole());
    Test.assertEqual(r.hole, 2);
    Test.assertEqual(r.throwsOnHole(1), 2);
    Test.assertEqual(r.marksThisHole(), 0);
    // The tee of the next hole is not a throw.
    r.addMark(40.002d, -105.0d, 4, 400);
    Test.assertEqual(r.totalThrows, 2);
    Test.assertEqual(r.marks[3][1], 1);
    return true;
}

(:test)
function testUndoAndReopen(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    Test.assert(!r.undoMark());
    Test.assert(!r.reopenHole());
    r.addMark(40.0d, -105.0d, 4, 100);
    r.addMark(40.001d, -105.0d, 4, 200);
    Test.assert(r.undoMark());
    Test.assertEqual(r.totalThrows, 0);
    Test.assert(r.undoMark());
    Test.assertEqual(r.marks.size(), 0);
    r.addMark(40.0d, -105.0d, 4, 100);
    r.addMark(40.001d, -105.0d, 4, 200);
    r.endHole();
    // Ended without marking the basket: reopen, mark it, end again.
    Test.assert(r.reopenHole());
    Test.assertEqual(r.hole, 1);
    r.addMark(40.0011d, -105.0d, 4, 300);
    Test.assertEqual(r.throwsThisHole(), 2);
    Test.assert(r.endHole());
    r.addMark(40.002d, -105.0d, 4, 400);
    // Once the next tee is marked the hole cannot be reopened.
    Test.assert(!r.reopenHole());
    return true;
}

(:test)
function testDistances(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    Test.assert(r.lastThrowFeet() == null);
    r.addMark(40.0d, -105.0d, 4, 100);
    Test.assert(r.lastThrowFeet() == null);
    // 0.001 degrees of latitude is 364.8 ft.
    r.addMark(40.001d, -105.0d, 4, 200);
    var last = r.lastThrowFeet();
    Test.assert(last != null && (last - 364.81f).abs() < 0.2f);
    r.addMark(40.0011d, -105.0d, 4, 300);
    r.endHole();
    // The last throw of the hole stays until the next tee is marked.
    last = r.lastThrowFeet();
    Test.assert(last != null && (last - 36.48f).abs() < 0.2f);
    var length = r.holeLengthFeet(1);
    Test.assert(length != null && (length - 401.29f).abs() < 0.2f);
    r.addMark(40.002d, -105.0d, 4, 400);
    Test.assert(r.lastThrowFeet() == null);
    Test.assert(r.holeLengthFeet(2) == null);
    return true;
}

(:test)
function testSaveAndLoad(logger as Logger) as Boolean {
    var r = new Round();
    r.start();
    r.addMark(40.0d, -105.0d, 4, 100);
    r.addMark(40.001d, -105.0d, 4, 200);
    r.endHole();
    r.addMark(40.002d, -105.0d, 3, 300);
    r.save();
    var restored = new Round();
    Test.assert(restored.load());
    Test.assertEqual(restored.hole, 2);
    Test.assertEqual(restored.marksThisHole(), 1);
    Test.assertEqual(restored.totalThrows, 1);
    Test.assertEqual(restored.marks.size(), 3);
    restored.clearStored();
    Test.assert(!(new Round()).load());
    return true;
}

(:test)
function testOrdinal(logger as Logger) as Boolean {
    Test.assertEqual(Round.ordinal(1), "1st");
    Test.assertEqual(Round.ordinal(2), "2nd");
    Test.assertEqual(Round.ordinal(3), "3rd");
    Test.assertEqual(Round.ordinal(4), "4th");
    Test.assertEqual(Round.ordinal(11), "11th");
    Test.assertEqual(Round.ordinal(12), "12th");
    Test.assertEqual(Round.ordinal(13), "13th");
    Test.assertEqual(Round.ordinal(21), "21st");
    Test.assertEqual(Round.ordinal(22), "22nd");
    return true;
}

(:test)
function testFixAverage(logger as Logger) as Boolean {
    var fixes = [
        new Fix(40.0d, -105.0d, 4, 1),
        new Fix(40.0002d, -105.0002d, 3, 2),
        new Fix(40.0004d, -105.0004d, 4, 3),
        new Fix(41.0d, -106.0d, 4, 4)
    ] as Array<Fix>;
    var avg = Fix.average(fixes, 3);
    Test.assert((avg.lat - 40.0002d).abs() < 0.0000001d);
    Test.assert((avg.lon + 105.0002d).abs() < 0.0000001d);
    Test.assertEqual(avg.quality, 3);
    Test.assertEqual(avg.ts, 3);
    return true;
}

(:test)
function testMarkLine(logger as Logger) as Boolean {
    var base = new Fix(40.1782825d, -75.0336045d, 4, 1000);
    var fixes = [
        new Fix(40.1782993d, -75.0336044d, 4, 1001),
        new Fix(40.1782828d, -75.0336554d, 3, 1002)
    ] as Array<Fix>;
    var line = Spike.markLine(8, 2, base);
    logger.debug(line);
    Test.assertEqualMessage(line, "M,8,2,1000,40.1782825,-75.0336045,4", line);
    line = Spike.fixLine(8, 2, base, fixes);
    logger.debug(line);
    Test.assertEqualMessage(line, "F,8,2,168 1,3 -509", line);
    return true;
}
