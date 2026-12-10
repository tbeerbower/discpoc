import Toybox.Lang;
import Toybox.Math;

// One stored throw: [hole, latDeg, lonDeg, quality, epochSeconds, type,
// peak acceleration in milli-g, peak rotation in deg/s, hand speed estimate
// in tenths of a mph]. The position is where the throw was made from;
// lat/lon are null when there was no GPS fix.
typedef Throw as Array<Number or Double or Null>;

// One stored basket: [hole, latDeg, lonDeg]. lat/lon are null when there was
// no GPS fix as the hole was ended.
typedef Basket as Array<Number or Double or Null>;

// Round state with no display or sensor calls, so it can be unit tested.
class Round {
    // Throw types. UNCONFIRMED is a throw nobody picked a type for before the
    // next one was detected.
    static const TYPE_UNCONFIRMED = 0;
    static const TYPE_BACKHAND = 1;
    static const TYPE_FOREHAND = 2;
    // No longer offered: a putt is a throw made close to the basket, see
    // isPutt. Kept so earlier logs read the same.
    static const TYPE_PUTT = 3;
    static const TYPE_OTHER = 4;
    // A throw from this close to the basket is a putt (circle 1, 10 m).
    static const PUTT_FEET = 33.0f;

    var active as Boolean = false;
    var hole as Number = 1;
    var throws as Array<Throw> = [] as Array<Throw>;
    var baskets as Array<Basket> = [] as Array<Basket>;

    function initialize() {
    }

    function start() as Void {
        active = true;
        hole = 1;
        throws = [] as Array<Throw>;
        baskets = [] as Array<Basket>;
    }

    // Indexes into `throws` of the throws on a hole, in order.
    function throwsOn(h as Number) as Array<Number> {
        var list = [] as Array<Number>;
        for (var i = 0; i < throws.size(); i++) {
            if (throws[i][0] == h) {
                list.add(i);
            }
        }
        return list;
    }

    function throwsOnHole(h as Number) as Number {
        return throwsOn(h).size();
    }

    function throwsThisHole() as Number {
        return throwsOnHole(hole);
    }

    function totalThrows() as Number {
        return throws.size();
    }

    function holesCompleted() as Number {
        return hole - 1;
    }

    // Adds a throw on the current hole and returns its index.
    function addThrow(lat as Double?, lon as Double?, quality as Number, ts as Number,
            peakMg as Number, peakDps as Number, mphX10 as Number) as Number {
        throws.add([hole, lat, lon, quality, ts, TYPE_UNCONFIRMED, peakMg, peakDps, mphX10] as Throw);
        return throws.size() - 1;
    }

    function setType(i as Number, type as Number) as Void {
        if (i >= 0 && i < throws.size()) {
            throws[i][5] = type;
        }
    }

    function removeThrow(i as Number) as Void {
        if (i < 0 || i >= throws.size()) {
            return;
        }
        var kept = [] as Array<Throw>;
        for (var j = 0; j < throws.size(); j++) {
            if (j != i) {
                kept.add(throws[j]);
            }
        }
        throws = kept;
    }

    // Removes the last throw if it is on the current hole.
    function removeLastThrow() as Boolean {
        var n = throws.size();
        if (n == 0 || throws[n - 1][0] != hole) {
            return false;
        }
        removeThrow(n - 1);
        return true;
    }

    // Ends the current hole with the basket at lat/lon (null without a fix).
    function endHole(lat as Double?, lon as Double?) as Boolean {
        if (throwsThisHole() == 0) {
            return false;
        }
        baskets.add([hole, lat, lon] as Basket);
        hole += 1;
        return true;
    }

    // Reopens the hole just ended, while no throw is recorded on the next.
    function reopenHole() as Boolean {
        if (hole == 1 || throwsThisHole() > 0) {
            return false;
        }
        hole -= 1;
        var kept = [] as Array<Basket>;
        for (var i = 0; i < baskets.size(); i++) {
            if (baskets[i][0] != hole) {
                kept.add(baskets[i]);
            }
        }
        baskets = kept;
        return true;
    }

    function basketOf(h as Number) as Basket? {
        for (var i = 0; i < baskets.size(); i++) {
            if (baskets[i][0] == h) {
                return baskets[i];
            }
        }
        return null;
    }

    // Distance in feet of throw i: from where it was thrown to where the next
    // throw on the hole was thrown, or to the basket for the last throw.
    // Null while that end point is not known yet.
    function throwFeet(i as Number) as Float? {
        var t = throws[i];
        for (var j = i + 1; j < throws.size(); j++) {
            if (throws[j][0] == t[0]) {
                return feetBetween(t[1], t[2], throws[j][1], throws[j][2]);
            }
        }
        var b = basketOf(t[0] as Number);
        return b == null ? null : feetBetween(t[1], t[2], b[1], b[2]);
    }

    // True when throw i was made within PUTT_FEET of its hole's basket. Known
    // only once the hole has ended with a basket position.
    function isPutt(i as Number) as Boolean {
        var t = throws[i];
        var b = basketOf(t[0] as Number);
        if (b == null) {
            return false;
        }
        var feet = feetBetween(t[1], t[2], b[1], b[2]);
        return feet != null && feet <= PUTT_FEET;
    }

    function puttsOnHole(h as Number) as Number {
        var list = throwsOn(h);
        var n = 0;
        for (var k = 0; k < list.size(); k++) {
            if (isPutt(list[k])) {
                n += 1;
            }
        }
        return n;
    }

    function totalPutts() as Number {
        var n = 0;
        for (var h = 1; h <= hole; h++) {
            n += puttsOnHole(h);
        }
        return n;
    }

    // Straight-line distance in feet from the first throw of a hole (the
    // tee) to its basket.
    function holeLengthFeet(h as Number) as Float? {
        var list = throwsOn(h);
        var b = basketOf(h);
        if (list.size() == 0 || b == null) {
            return null;
        }
        var t = throws[list[0]];
        return feetBetween(t[1], t[2], b[1], b[2]);
    }

    private function feetBetween(lat1 as Number or Double or Null, lon1 as Number or Double or Null,
            lat2 as Number or Double or Null, lon2 as Number or Double or Null) as Float? {
        if (lat1 == null || lon1 == null || lat2 == null || lon2 == null) {
            return null;
        }
        return metersToFeet(distanceM(lat1 as Double, lon1 as Double, lat2 as Double, lon2 as Double));
    }

    // Short name of a throw type for lists and logs.
    static function typeName(type as Number) as String {
        if (type == TYPE_BACKHAND) {
            return "BH";
        } else if (type == TYPE_FOREHAND) {
            return "FH";
        } else if (type == TYPE_PUTT) {
            return "Putt";
        } else if (type == TYPE_OTHER) {
            return "Other";
        }
        return "?";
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
}
