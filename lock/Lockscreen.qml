import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services

// The session lock. While Lock.locked is true the compositor hides everything
// else and shows one LockSurface per monitor. Lock it from the hub's lock
// button, by itself after the auto-lock time (Config), or from a key binding with:
//
//     qs -c NewBar ipc call lock lock
//
// The overall look (huge stacked clock on the left; status chips, a login card,
// player and notifications on the right; session buttons bottom-left) follows a
// reference screenshot the user picked; the code is original.
Scope {
    WlSessionLock {
        locked: Lock.locked

        LockSurface {}
    }

    // locks by itself after a while without input. Players and browsers that are
    // showing video hold the screen awake through the idle-inhibit protocol, which
    // this respects unless the setting says otherwise. (No suspend, no screen-off:
    // just the lock.)
    //
    // The monitor is built fresh whenever the time changes or the screen is unlocked,
    // and only once the settings have been read, so it never runs with a time of 0.
    Instantiator {
        model: Config.loaded && Config.autoLockMinutes > 0 && !Lock.locked ? [Config.autoLockMinutes * 60] : []

        delegate: IdleMonitor {
            required property real modelData

            timeout: modelData
            respectInhibitors: Config.autoLockRespectsVideo > 0
            // these lines in the shell's log show what the monitor is doing
            onIsIdleChanged: {
                console.log("NewBar auto-lock: idle = " + isIdle + " (timeout " + timeout + " s)");
                if (isIdle)
                    Lock.lock();
            }
            Component.onCompleted: console.log("NewBar auto-lock: watching, locks after " + timeout + " s idle")
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): void {
            Lock.lock();
        }
    }
}
