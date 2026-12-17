//@ pragma UseQApplication
import Quickshell
import qs.bar
import qs.lock
import qs.popups
import qs.services

// Entry point: only wiring lives here. One Bar per connected screen, plus the
// single now-playing popup.
ShellRoot {
    // singletons start when first used; these two have to run from the start
    // (the dependency check, and the clipboard watcher that records history)
    readonly property bool started: {
        Deps.check();
        Clipboard.start();
        Recording.start();
        Capture.start();
        Lyrics.start();
        Night.start();
        return true;
    }

    Variants {
        model: Quickshell.screens

        Bar {}
    }

    NowPlayingPopup {}

    CalendarPopup {}

    MediaPanel {}

    TrayMenu {}

    AudioPopup {}

    Hub {}

    WallpaperSwitcher {}

    Launcher {}

    Overview {}

    CaptureOverlay {}
    CaptureCountdown {}

    NotificationToasts {}
    ClickCatcher {}
    ScreenshotToast {}

    OsdWindow {}

    Lockscreen {}
}
