import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;

// One stored mark: [hole, mark number on the hole, latDeg, lonDeg, quality, epochSeconds]
// Mark 1 on a hole is the tee and every later mark is where a throw landed,
// so the last mark before the hole is ended is the basket.
typedef Mark as Array<Number or Double>;

// Round state with no display or sensor calls, so it can be unit tested.
class Round {
    const STORAGE_KEY = "round";
    const SCHEMA_VERSION = 2;

    var active as Boolean = false;
    var hole as Number = 1;
    var totalThrows as Number = 0;
    var marks as Array<Mark> = [] as Array<Mark>;

    function initialize() {
    }

    function start() as Void {
        active = true;
        hole = 1;
        totalThrows = 0;
        marks = [] as Array<Mark>;
    }

    // Marks on the given hole, the tee included.
    function marksOnHole(h as Number) as Number {
        var count = 0;
        for (var i = 0; i < marks.size(); i++) {
            if (marks[i][0] == h) {
                count += 1;
            }
        }
        return count;
    }

    function marksThisHole() as Number {
        return marksOnHole(hole);
    }

    // Throws made on a hole: one per mark after the tee.
    function throwsOnHole(h as Number) as Number {
        var n = marksOnHole(h);
        return n == 0 ? 0 : n - 1;
    }

    function throwsThisHole() as Number {
        return throwsOnHole(hole);
    }

    function holesCompleted() as Number {
        return hole - 1;
    }

    function addMark(lat as Double, lon as Double, quality as Number, ts as Number) as Void {
        var n = marksThisHole();
        marks.add([hole, n + 1, lat, lon, quality, ts] as Mark);
        if (n > 0) {
            totalThrows += 1;
        }
    }

    // Ends the current hole. Its last mark is taken to be the basket.
    function endHole() as Boolean {
        if (throwsThisHole() == 0) {
            return false;
        }
        hole += 1;
        return true;
    }

    // Removes the last mark on the current hole.
    function undoMark() as Boolean {
        if (marksThisHole() == 0) {
            return false;
        }
        marks = marks.slice(0, marks.size() - 1) as Array<Mark>;
        if (marksThisHole() > 0) {
            totalThrows -= 1;
        }
        return true;
    }

    // Reopens the hole just ended, while the next tee is not yet marked.
    function reopenHole() as Boolean {
        if (hole == 1 || marksThisHole() > 0) {
            return false;
        }
        hole -= 1;
        return true;
    }

    // Distance in feet of the most recent throw: between the last two marks,
    // on the current hole or, before its tee is marked, the hole just ended.
    function lastThrowFeet() as Float? {
        var n = marks.size();
        if (n < 2) {
            return null;
        }
        var a = marks[n - 2];
        var b = marks[n - 1];
        if (a[0] != b[0]) {
            return null;
        }
        if (b[0] != hole && !(b[0] == hole - 1 && marksThisHole() == 0)) {
            return null;
        }
        return metersToFeet(distanceM(a[2] as Double, a[3] as Double, b[2] as Double, b[3] as Double));
    }

    // Straight-line distance in feet from the tee to the basket of a hole.
    function holeLengthFeet(h as Number) as Float? {
        var first = null;
        var last = null;
        for (var i = 0; i < marks.size(); i++) {
            if (marks[i][0] == h) {
                if (first == null) {
                    first = marks[i];
                }
                last = marks[i];
            }
        }
        if (first == null || last == null || first == last) {
            return null;
        }
        return metersToFeet(distanceM(first[2] as Double, first[3] as Double, last[2] as Double, last[3] as Double));
    }

    function save() as Void {
        var data = {
            "v" => SCHEMA_VERSION,
            "active" => active,
            "hole" => hole,
            "total" => totalThrows,
            "marks" => marks
        };
        Storage.setValue(STORAGE_KEY, data as Dictionary<Storage.KeyType, Storage.ValueType>);
    }

    // Returns true when a round in progress was restored.
    function load() as Boolean {
        var data = Storage.getValue(STORAGE_KEY);
        if (!(data instanceof Dictionary)) {
            return false;
        }
        var version = data["v"];
        var wasActive = data["active"];
        if (!(version instanceof Number) || version != SCHEMA_VERSION) {
            return false;
        }
        if (!(wasActive instanceof Boolean) || !wasActive) {
            return false;
        }
        active = true;
        hole = data["hole"] as Number;
        totalThrows = data["total"] as Number;
        marks = data["marks"] as Array<Mark>;
        return true;
    }

    function clearStored() as Void {
        Storage.deleteValue(STORAGE_KEY);
    }

    // Distance in meters between two points given in degrees. Uses a flat-earth
    // approximation on the coordinate differences, which is accurate to well
    // under a centimeter at disc golf ranges and avoids float precision loss.
    static function distanceM(lat1 as Double, lon1 as Double, lat2 as Double, lon2 as Double) as Float {
        var earthRadiusM = 6371008.8d;
        var toRad = Math.PI / 180.0d;
        var dLat = (lat2 - lat1) * toRad;
        var dLon = (lon2 - lon1) * toRad;
        var meanLat = (lat1 + lat2) / 2.0d * toRad;
        var x = dLon * Math.cos(meanLat) * earthRadiusM;
        var y = dLat * earthRadiusM;
        return Math.sqrt(x * x + y * y).toFloat();
    }

    static function metersToFeet(m as Float) as Float {
        return m * 3.28084f;
    }

    // 1st, 2nd, 3rd, 4th, ... 11th, 12th, 13th, ... 21st.
    static function ordinal(n as Number) as String {
        var suffix = "th";
        var tens = n % 100;
        if (tens < 11 || tens > 13) {
            var ones = n % 10;
            if (ones == 1) {
                suffix = "st";
            } else if (ones == 2) {
                suffix = "nd";
            } else if (ones == 3) {
                suffix = "rd";
            }
        }
        return n + suffix;
    }
}
