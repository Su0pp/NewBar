pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Session actions: log out, restart, power off. Done through systemd/logind so
// they work whichever compositor config is in use.
Singleton {
    id: root

    function logout() {
        // Ask the compositor (or its session manager) to exit, so it shuts down
        // cleanly and hands back to the login screen. loginctl terminate-session
        // alone kills the shell but can leave Hyprland running, which is what
        // left the screen stuck. The loginctl line is only a last resort.
        const script = [
            "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then uwsm stop; exit; fi",
            "if [ -n \"$NIRI_SOCKET\" ]; then niri msg action quit --skip-confirmation; fi",
            "hyprctl dispatch 'hl.dsp.exit()' >/dev/null 2>&1",
            "hyprctl dispatch exit >/dev/null 2>&1",
            "sleep 3",
            "loginctl terminate-session \"$XDG_SESSION_ID\""
        ].join("\n");
        runner.command = ["sh", "-c", script];
        runner.running = true;
    }

    function reboot() {
        runner.command = ["systemctl", "reboot"];
        runner.running = true;
    }

    function poweroff() {
        runner.command = ["systemctl", "poweroff"];
        runner.running = true;
    }

    Process {
        id: runner
    }
}
