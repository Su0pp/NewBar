pragma Singleton
import QtQuick
import Quickshell

// Screenshot toast state. rishot announces a copied screenshot with a plain
// "Copied to clipboard" notification and no picture, so Notifs hands those over
// to notified(); the picture itself is the clipboard history's newest image,
// which turns up a moment before or after the notification.
Singleton {
    id: root

    // { path, id } of the screenshot being shown
    property var shot: null
    property bool shown: false
    // the line under the picture
    property string label: "Screenshot copied"

    property double _pendingAt: 0
    property int _counter: 0

    function notified() {
        root._pendingAt = Date.now();
        root.label = "Screenshot copied";
        root.check();
    }

    // a screenshot taken here (services/Capture.qml): show it
    function show(path, label) {
        root.label = label;
        root.shot = {
            path: path,
            id: ++root._counter
        };
        root.shown = true;
    }

    function check() {
        if (root._pendingAt === 0)
            return;
        if (Date.now() - root._pendingAt > 5000) {
            root._pendingAt = 0;
            return;
        }
        const e = Clipboard.entries.length > 0 ? Clipboard.entries[0] : null;
        if (e && e.kind === "image" && e.time && e.time >= root._pendingAt - 5000) {
            root._pendingAt = 0;
            root.shot = {
                path: e.path,
                id: ++root._counter
            };
            root.shown = true;
        }
    }

    Connections {
        target: Clipboard

        function onEntriesChanged() {
            root.check();
        }
    }
}
