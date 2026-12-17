pragma Singleton
import QtQuick
import Quickshell

// The current time, updated when the minute changes. Used instead of Quickshell's
// SystemClock, which works out the time to the next minute from the local clock and
// spammed "negative intervals aren't allowed" when the clocks went back an hour.
// This one ticks at a fixed rate and compares minutes since 1970, so it does not
// care about time-zone or daylight-saving changes.
Singleton {
    id: root

    property date date: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            const now = new Date();
            if (Math.floor(now.getTime() / 60000) !== Math.floor(root.date.getTime() / 60000))
                root.date = now;
        }
    }
}
