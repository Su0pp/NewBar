pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs.services

// What the on-screen display (popups/OsdWindow.qml) shows, and the watchers that
// decide when to show it: volume, brightness, caps lock, Bluetooth and USB devices
// coming and going, and the network connecting or dropping. Everything shown
// is either a "level" (an icon, a label and a bar) or an "event" (an icon, a
// title and a line under it).
//
// Nothing is announced for the first moment after start-up, when services are
// still learning the current state, nor while the wallpaper switcher is open
// (it sits where the display would).
Singleton {
    id: root

    // ---- what is shown now ----------------------------------------------
    property bool shown: false
    // "level" or "event"
    property string kind: "event"
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    // level only: 0..1, and whether it is muted
    property real value: 0
    property bool muted: false
    // bumps with every announcement, so the window can follow it to the right monitor
    property int serial: 0

    // false for the first seconds, while services settle
    property bool ready: false

    function show(kind, icon, title, subtitle, value, muted) {
        root.kind = kind;
        root.icon = icon;
        root.title = title;
        root.subtitle = subtitle;
        root.value = value;
        root.muted = muted;
        root.serial++;
        root.shown = true;
        hide.interval = kind === "level" ? 1500 : 2400;
        hide.restart();
    }

    function glyph(cp) {
        return String.fromCodePoint(cp);
    }

    // the hub's slider owns the brightness value while it is open
    readonly property bool controlsOpen: Popups.active === "hub" || Popups.active === "audio"
    // the wallpaper switcher sits where the display would
    readonly property bool blocked: Popups.active === "wallpaper"

    Timer {
        id: hide
        onTriggered: root.shown = false
    }

    Timer {
        interval: 2500
        running: true
        onTriggered: {
            root.ready = true;
            root.netBaseline();
        }
    }

    // ---- volume --------------------------------------------------------------
    function volumeEvent() {
        if (!root.ready || root.blocked)
            return;
        root.show("level", Audio.volumeGlyph(Audio.volume, Audio.muted), Audio.muted ? "Muted" : "Volume", "", Audio.volume, Audio.muted);
    }

    Connections {
        target: Audio

        function onVolumeChanged() {
            root.volumeEvent();
        }
        function onMutedChanged() {
            root.volumeEvent();
        }
    }

    // ---- brightness and caps lock -----------------------------------------------
    // One small shell loop watches the kernel's own files (no polling process per
    // read: it only uses shell built-ins) and prints a line when something changes:
    // "caps:1" / "caps:0", "bright:73".
    property bool capsOn: false
    property bool capsKnown: false
    property int brightPercent: -1

    // One bash loop watches the kernel's own files and prints a line when something
    // changes: "caps:1" / "caps:0", "bright:73", and "usb:1-2=Keyboard;1-4=Mouse;"
    // (the whole USB list, compared with the previous one below). It uses only
    // built-ins and waits with `read -t` on a pipe it opened once, so it starts no
    // new process per tick. USB is looked at every fourth tick.
    Process {
        running: true
        command: ["bash", "-c", `
            exec 3<> <(:)
            pc=x; pb=x; pu=x; n=0
            while :; do
                c=0
                for f in /sys/class/leds/*capslock/brightness; do
                    [ -r "$f" ] || continue
                    read -r x < "$f"
                    [ "$x" != "0" ] && c=1
                done
                if [ "$c" != "$pc" ]; then echo "caps:$c"; pc=$c; fi
                b=
                for d in /sys/class/backlight/*; do
                    [ -r "$d/brightness" ] || continue
                    read -r cur < "$d/brightness"; read -r max < "$d/max_brightness"
                    [ "$max" -gt 0 ] 2>/dev/null && b=$(( cur * 100 / max ))
                    break
                done
                if [ -n "$b" ] && [ "$b" != "$pb" ]; then echo "bright:$b"; pb=$b; fi
                if [ $(( n % 4 )) -eq 0 ]; then
                    u=
                    for d in /sys/bus/usb/devices/*; do
                        [ -r "$d/product" ] || continue
                        read -r p < "$d/product"
                        u="$u\${d##*/}=$p;"
                    done
                    if [ "$u" != "$pu" ]; then echo "usb:$u"; pu=$u; fi
                fi
                n=$(( n + 1 ))
                read -r -t 0.25 -u 3 _ || :
            done
        `]
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("caps:"))
                    root.capsChanged(line.substring(5) === "1");
                else if (line.startsWith("bright:"))
                    root.brightnessChanged(parseInt(line.substring(7)));
                else if (line.startsWith("usb:"))
                    root.usbListChanged(line.substring(4));
            }
        }
    }

    function capsChanged(on) {
        const first = !root.capsKnown;
        root.capsOn = on;
        root.capsKnown = true;
        if (first || !root.ready || root.blocked)
            return;
        root.show("event", on ? root.glyph(0xF0632) : root.glyph(0xF0632), "Caps Lock", on ? "On" : "Off", 0, false);
    }

    function brightnessChanged(pct) {
        const first = root.brightPercent < 0;
        root.brightPercent = pct;
        // the hub's slider owns the value while it is open
        if (!root.controlsOpen)
            Brightness.value = pct / 100;
        if (first || !root.ready || root.blocked)
            return;
        root.show("level", root.glyph(0xF00DF), "Brightness", "", pct / 100, false);
    }

    // ---- Bluetooth devices ---------------------------------------------------------
    function btEvent(dev) {
        if (!root.ready || root.blocked || !dev)
            return;
        const name = String(dev.name || dev.deviceName || "Bluetooth device");
        root.show("event", dev.connected ? root.glyph(0xF00B1) : root.glyph(0xF00B2), name, dev.connected ? "Connected" : "Disconnected", 0, false);
    }

    Instantiator {
        model: Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.devices : null

        delegate: Connections {
            required property var modelData

            target: modelData

            function onConnectedChanged() {
                root.btEvent(modelData);
            }
        }
    }

    // ---- USB devices -----------------------------------------------------------------
    // The kernel lists every USB device with its product name under
    // /sys/bus/usb/devices. A small loop prints the whole list whenever it changes
    // ("usb:1-2=Keyboard;1-4=Mouse;"), and the list is compared with the one before:
    // what is new just arrived, what is gone left (its name is known from the
    // earlier list, which is why disconnections can still be named).
    property var usbDevices: ({})
    property bool usbKnown: false

    function usbListChanged(text) {
        const now = {};
        for (const part of text.split(";")) {
            const i = part.indexOf("=");
            if (i > 0)
                now[part.substring(0, i)] = part.substring(i + 1).trim();
        }
        const before = root.usbDevices;
        const first = !root.usbKnown;
        root.usbDevices = now;
        root.usbKnown = true;
        if (first || !root.ready || root.blocked)
            return;
        // one announcement per change; with several at once the last one wins
        for (const k in now) {
            if (!(k in before) && !/root hub/i.test(now[k]))
                root.show("event", root.glyph(0xF0553), now[k] !== "" ? now[k] : "USB device", "Connected", 0, false);
        }
        for (const k in before) {
            if (!(k in now) && !/root hub/i.test(before[k]))
                root.show("event", root.glyph(0xF0553), before[k] !== "" ? before[k] : "USB device", "Disconnected", 0, false);
        }
    }

    // ---- network ------------------------------------------------------------------------
    // announces joining a network, switching to another one, and losing the connection
    property bool lastConnected: false
    property string lastName: ""

    function netBaseline() {
        root.lastConnected = Network.connected;
        root.lastName = Network.name;
    }

    function netCheck() {
        if (!root.ready)
            return;
        const conn = Network.connected;
        const name = Network.name;
        if (conn === root.lastConnected && (!conn || name === root.lastName))
            return;
        root.lastConnected = conn;
        root.lastName = name;
        if (root.blocked)
            return;
        if (conn)
            root.show("event", Network.wifi ? root.glyph(0xF05A9) : root.glyph(0xF0200), "Connected", name, 0, false);
        else
            root.show("event", root.glyph(0xF05AA), "Disconnected", "No network", 0, false);
    }

    // settle for a moment: joining a network flips several values one after another
    Timer {
        id: netSettle
        interval: 700
        onTriggered: root.netCheck()
    }

    Connections {
        target: Network

        function onConnectedChanged() {
            netSettle.restart();
        }
        function onNameChanged() {
            netSettle.restart();
        }
    }
}
