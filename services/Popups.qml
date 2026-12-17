pragma Singleton
import QtQuick
import Quickshell

// Which popup is open. Only one at a time, so opening one closes the other and
// nothing stacks on top of anything else. Later popups (audio, hub) use the same
// names-as-strings approach: Popups.toggle("audio").
//
// A popup that belongs to one particular thing (a tray icon's menu) is opened
// with Popups.open(name, data): `payload` carries the data, and `payload.key`
// tells two triggers of the same popup apart.
Singleton {
    id: root

    // "" means nothing is open
    property string active: ""
    // data handed over by open(); null for plain toggle()
    property var payload: null

    property string _lastOutside: ""
    property double _lastOutsideAt: 0

    function _keyOf(data) {
        return data && data.key !== undefined ? String(data.key) : "";
    }

    function toggle(name) {
        if (root.active === name) {
            root.active = "";
            return;
        }
        // clicking the button that opens a popup also counts as a click outside
        // it, which closes it a moment before this runs; don't reopen it
        if (root._lastOutside === name && Date.now() - root._lastOutsideAt < 250)
            return;
        root.payload = null;
        root.active = name;
    }

    // open a popup that carries data; opening it again for the same key closes it
    function open(name, data) {
        const key = name + ":" + root._keyOf(data);
        if (root.active === name && root._keyOf(root.payload) === root._keyOf(data)) {
            root.active = "";
            return;
        }
        if (root._lastOutside === key && Date.now() - root._lastOutsideAt < 250)
            return;
        root.payload = data;
        root.active = name;
    }

    function close(name) {
        if (root.active === name)
            root.active = "";
    }

    // the popup lost focus because the user clicked somewhere else
    function closedFromOutside(name) {
        root._lastOutside = name + ":" + root._keyOf(root.payload);
        root._lastOutsideAt = Date.now();
        // plain popups are checked against the bare name in toggle()
        if (root._keyOf(root.payload) === "")
            root._lastOutside = name;
        root.close(name);
    }
}
