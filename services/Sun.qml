pragma Singleton
import QtQuick
import Quickshell

// Where the sun is, from the location in Config (latitude and longitude, set in
// :settings). isNight is true while the sun is below the horizon, and is worked out
// again every minute; night mode follows it. The maths is the NOAA solar position
// formulas, good to a minute or so, which is plenty here.
Singleton {
    id: root

    // bumped every minute so the bindings below are worked out again
    property int tick: 0

    readonly property bool isNight: {
        const _t = root.tick;
        return root.elevation(Date.now(), Config.latitude, Config.longitude) < -0.833;
    }

    // the sun's height above the horizon in degrees (negative = below), at a moment
    // given in milliseconds since 1970, for a place in degrees (east is positive)
    function elevation(ms, lat, lon) {
        const rad = Math.PI / 180;
        const jd = ms / 86400000 + 2440587.5;
        const T = (jd - 2451545) / 36525;
        const L0 = (((280.46646 + T * (36000.76983 + T * 0.0003032)) % 360) + 360) % 360;
        const M = 357.52911 + T * (35999.05029 - 0.0001537 * T);
        const e = 0.016708634 - T * (0.000042037 + 0.0000001267 * T);
        const C = Math.sin(M * rad) * (1.914602 - T * (0.004817 + 0.000014 * T)) + Math.sin(2 * M * rad) * (0.019993 - 0.000101 * T) + Math.sin(3 * M * rad) * 0.000289;
        const trueLong = L0 + C;
        const omega = 125.04 - 1934.136 * T;
        const lambda = trueLong - 0.00569 - 0.00478 * Math.sin(omega * rad);
        const eps0 = 23 + (26 + (21.448 - T * (46.815 + T * (0.00059 - T * 0.001813))) / 60) / 60;
        const eps = eps0 + 0.00256 * Math.cos(omega * rad);
        const decl = Math.asin(Math.sin(eps * rad) * Math.sin(lambda * rad));
        const y = Math.pow(Math.tan(eps * rad / 2), 2);
        const eqTime = 4 / rad * (y * Math.sin(2 * L0 * rad) - 2 * e * Math.sin(M * rad) + 4 * e * y * Math.sin(M * rad) * Math.cos(2 * L0 * rad) - 0.5 * y * y * Math.sin(4 * L0 * rad) - 1.25 * e * e * Math.sin(2 * M * rad));
        const d = new Date(ms);
        const minutesUtc = d.getUTCHours() * 60 + d.getUTCMinutes() + d.getUTCSeconds() / 60;
        const solarTime = (((minutesUtc + eqTime + 4 * lon) % 1440) + 1440) % 1440;
        const hourAngle = solarTime / 4 - 180;
        const cosZenith = Math.sin(lat * rad) * Math.sin(decl) + Math.cos(lat * rad) * Math.cos(decl) * Math.cos(hourAngle * rad);
        return 90 - Math.acos(Math.max(-1, Math.min(1, cosZenith))) / rad;
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.tick++
    }
}
