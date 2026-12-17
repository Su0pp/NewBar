pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower

// The laptop battery, for the lock screen's status cluster. `present` is false
// on a desktop, and the cluster hides the battery then.
Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool present: root.device !== null && root.device.ready && root.device.isPresent
    // 0..100
    readonly property int percent: root.present ? Math.round(root.device.percentage * 100) : 0
    readonly property bool charging: root.present && (root.device.state === UPowerDeviceState.Charging || root.device.state === UPowerDeviceState.FullyCharged)

    // battery icon for the charge level
    readonly property string glyph: {
        if (root.charging)
            return String.fromCodePoint(0xF0084);
        const step = Math.max(0, Math.min(10, Math.round(root.percent / 10)));
        // mdi battery-outline, battery-10 ... battery-90, battery
        if (step === 0)
            return String.fromCodePoint(0xF008E);
        return step >= 10 ? String.fromCodePoint(0xF0079) : String.fromCodePoint(0xF0079 + step);
    }
}
