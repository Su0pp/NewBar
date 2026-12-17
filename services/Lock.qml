pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Lock state and password checking. The lock screen's surfaces call
// Lock.submit(password); PAM answers through the signals below.
//
// The password only ever lives in `_pending`, from submit() until PAM asks for
// it a moment later; it is cleared as soon as it has been handed over, and is
// never logged or kept.
Singleton {
    id: root

    // true while the session is locked (drives the WlSessionLock)
    property bool locked: false
    // "idle", "checking" or "failed"
    property string state: "idle"
    // what to tell the user after a failure
    property string message: ""

    signal unlocked
    signal failed

    property string _pending: ""

    function lock() {
        root.state = "idle";
        root.message = "";
        root.locked = true;
    }

    function submit(password) {
        if (root.state === "checking" || password === "")
            return;
        root._pending = password;
        root.state = "checking";
        root.message = "";
        pam.abort();
        if (!pam.start())
            root._fail("Could not start authentication");
    }

    function _fail(text) {
        root._pending = "";
        root.state = "failed";
        root.message = text;
        root.failed();
    }

    PamContext {
        id: pam

        // our own one-line PAM stack (pam/password.conf) rather than /etc/pam.d/login,
        // which can refuse a session that is not on a tty
        configDirectory: "../pam"
        config: "password.conf"

        onResponseRequiredChanged: {
            if (pam.responseRequired && root._pending !== "") {
                const p = root._pending;
                root._pending = "";
                pam.respond(p);
            }
        }

        onCompleted: result => {
            root._pending = "";
            if (result === PamResult.Success) {
                root.state = "idle";
                root.locked = false;
                root.unlocked();
            } else if (result === PamResult.MaxTries) {
                root._fail("Too many attempts");
            } else if (result === PamResult.Error) {
                root._fail("Authentication error");
            } else {
                root._fail("Wrong password");
            }
        }
    }
}
