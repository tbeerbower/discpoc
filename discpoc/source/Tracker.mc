import Toybox.Lang;
import Toybox.Position;
import Toybox.Time;

class Fix {
    var lat as Double;
    var lon as Double;
    var quality as Number;
    var ts as Number;

    function initialize(lat_ as Double, lon_ as Double, quality_ as Number, ts_ as Number) {
        lat = lat_;
        lon = lon_;
        quality = quality_;
        ts = ts_;
    }
}

// Owns the GPS and keeps the latest fix.
class Tracker {
    var last as Fix?;
    var multiBand as Boolean = true;
    var modeLabel as String = "--";

    private var _onFix as (Method() as Void)?;

    function initialize(onFix as Method() as Void) {
        _onFix = onFix;
    }

    function enable() as Void {
        var options = {
            :acquisitionType => Position.LOCATION_CONTINUOUS
        } as { :acquisitionType as Position.LocationAcquisitionType, :configuration as Position.Configuration };
        modeLabel = "default";
        if (Position has :hasConfigurationSupport) {
            if (multiBand && Position.hasConfigurationSupport(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5)) {
                options[:configuration] = Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5;
                modeLabel = "multi-band";
            } else if (multiBand && Position.hasConfigurationSupport(Position.CONFIGURATION_SAT_IQ)) {
                options[:configuration] = Position.CONFIGURATION_SAT_IQ;
                modeLabel = "SatIQ";
            } else if (!multiBand && Position.hasConfigurationSupport(Position.CONFIGURATION_GPS)) {
                options[:configuration] = Position.CONFIGURATION_GPS;
                modeLabel = "GPS only";
            }
        }
        Position.enableLocationEvents(options, method(:onPosition));
    }

    function disable() as Void {
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
    }

    function onPosition(info as Position.Info) as Void {
        var position = info.position;
        var accuracy = info.accuracy;
        if (position != null && accuracy != null) {
            var deg = position.toDegrees();
            var fix = new Fix(deg[0], deg[1], accuracy as Number, Time.now().value());
            last = fix;
        }
        var cb = _onFix;
        if (cb != null) {
            cb.invoke();
        }
    }
}
