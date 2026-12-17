pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Taking screenshots and recording the screen, for the capture overlay (popups/CaptureOverlay.qml).
//   screenshots   grim, with the area picked in the overlay. Saved in Pictures/Screenshots and/or
//                 copied to the clipboard, then the "Screenshot copied" card shows it.
//   recordings    wf-recorder, else wl-screenrec, else gpu-screen-recorder: whichever is installed.
//                 Saved in Videos/Recordings. The recorder runs on its own (it survives a shell
//                 restart); Recording notices it, shows the timer in the bar and says when it ends.
//   recents       the newest files in those two folders.
Singleton {
    id: root

    // what the overlay is set to, kept while the shell runs
    property string mode: "region"   // region, window, screen
    property string kind: "shot"     // shot, record

    // ---- what is installed, and where the files go -----------------------------------------
    property bool hasGrim: true
    property bool hasOcr: false
    // read the text in the picture instead of saving it
    property bool ocr: false
    // languages tesseract has, "eng+deu" style (all it has except the orientation one)
    property string ocrLangs: "eng"
    // the recorders that are installed: wf-recorder, wl-screenrec, gpu-screen-recorder and
    // gsr-flatpak (the Flatpak build of gpu-screen-recorder)
    property var available: []
    // the one used: the one picked in the settings if it is installed, else the first of them
    readonly property string recorder: {
        const a = root.available;
        const pref = ["", "wf-recorder", "wl-screenrec", "gpu-screen-recorder"][Config.captureRecorder] || "";
        if (pref === "gpu-screen-recorder") {
            if (a.indexOf("gsr-flatpak") !== -1)
                return "gsr-flatpak";
            if (a.indexOf("gpu-screen-recorder") !== -1)
                return "gpu-screen-recorder";
        } else if (pref !== "" && a.indexOf(pref) !== -1) {
            return pref;
        }
        for (const n of ["wf-recorder", "wl-screenrec", "gsr-flatpak", "gpu-screen-recorder"]) {
            if (a.indexOf(n) !== -1)
                return n;
        }
        return "";
    }
    readonly property string home: Quickshell.env("HOME") || ""
    property string shotDir: root.home + "/Pictures/Screenshots"
    property string recDir: root.home + "/Videos/Recordings"

    // the newest captures: [{ path, name, video, time (ms), size }]
    property var recents: []

    // the recording started from here (the file), until it has ended
    property string recPath: ""
    property string recMode: "direct"

    // ---- audio of recordings ----------------------------------------------------------------
    // the applications whose sound is recorded (gpu-screen-recorder), by the names it lists
    property var audioApps: []
    // the applications that are playing sound now
    property var audioListed: []
    readonly property var audioChoices: {
        const out = root.audioListed.slice();
        root.audioApps.forEach(a => {
            if (out.indexOf(a) === -1)
                out.push(a);
        });
        return out;
    }
    readonly property bool gsr: root.recorder === "gpu-screen-recorder" || root.recorder === "gsr-flatpak"
    readonly property string audioSummary: {
        const n = (Config.captureAudioDesktop === 1 ? 1 : 0) + (Config.captureAudioMic === 1 ? 1 : 0) + (root.gsr ? root.audioApps.length : 0);
        return n === 0 ? "Audio off" : "Audio · " + n;
    }

    function toggleApp(name) {
        const i = root.audioApps.indexOf(name);
        root.audioApps = i === -1 ? root.audioApps.concat([name]) : root.audioApps.filter(a => a !== name);
    }

    // asks gpu-screen-recorder which applications are playing sound, for the audio list
    function refreshApps() {
        if (!root.gsr || listApps.running)
            return;
        listApps.command = root.recorder === "gsr-flatpak" ? ["flatpak", "run", "--command=gpu-screen-recorder", "com.dec05eba.gpu_screen_recorder", "--list-application-audio"] : ["gpu-screen-recorder", "--list-application-audio"];
        listApps.running = true;
    }

    Process {
        id: listApps
        stdout: StdioCollector {
            onStreamFinished: root.audioListed = text.split("\n").map(l => l.trim()).filter(l => l !== "" && l.indexOf("gsr ") !== 0)
        }
    }

    // seconds left before a delayed capture, 0 = none waiting
    property int countdown: 0
    property var pending: null

    // nothing to do: asking for Capture is what starts the checks
    function start() {
    }

    // ---- opening the overlay on a frozen picture of the screen ------------------------------------
    // the screen is taken first (grim) and the overlay shows that picture, so what you pick from is
    // what was there when you asked; a screenshot is cut out of it. Without grim it opens live.
    property string frozen: ""
    property bool freezing: false
    property int _freezeId: 0
    readonly property string cacheDir: root.home + "/.cache/newbar"

    function open() {
        if (Popups.active === "capture") {
            Popups.close("capture");
            return;
        }
        if (root.freezing)
            return;
        if (!root.hasGrim) {
            root.frozen = "";
            Popups.toggle("capture");
            return;
        }
        const mon = Compositor.focusedMonitor;
        root._freezeId = (root._freezeId + 1) % 2;
        root.freezing = true;
        freeze.path = root.cacheDir + "/frozen-" + root._freezeId + ".png";
        freeze.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" 2>/dev/null\n" + "args=\"\"; [ \"$3\" = 1 ] && args=\"-c\"\n" + "if [ -n \"$2\" ]; then grim $args -o \"$2\" \"$1\"; else grim $args \"$1\"; fi && echo ok", "sh", freeze.path, mon ? mon.name : "", Config.captureCursor === 1 ? "1" : "0"];
        freeze.running = true;
    }

    // the overlay has closed: the picture is not needed any more
    function dropFrozen() {
        if (root.frozen !== "")
            Quickshell.execDetached(["rm", "-f", "--", root.frozen]);
        root.frozen = "";
    }

    Process {
        id: freeze
        property string path: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.freezing = false;
                root.frozen = text.trim() === "ok" ? freeze.path : "";
                Popups.toggle("capture");
            }
        }
    }

    function _pad(n) {
        return (n < 10 ? "0" : "") + n;
    }

    function _stamp() {
        const d = new Date();
        return d.getFullYear() + "-" + root._pad(d.getMonth() + 1) + "-" + root._pad(d.getDate()) + "_" + root._pad(d.getHours()) + "-" + root._pad(d.getMinutes()) + "-" + root._pad(d.getSeconds());
    }

    // ---- starting a capture ----------------------------------------------------------------
    // spec: { geom: "x,y wxh" (the compositor's coordinates), out: monitor name for a whole screen
    // or "" }. The overlay has been closed; wait for the compositor to stop drawing it (and for
    // the delay, if one is set) so it does not end up in the picture.
    function begin(spec) {
        root.pending = Object.assign({
            kind: root.kind
        }, spec);
        const d = Config.captureDelay;
        if (d > 0) {
            root.countdown = d;
            tick.restart();
        } else {
            fire.restart();
        }
    }

    function cancel() {
        tick.stop();
        fire.stop();
        root.countdown = 0;
        root.pending = null;
    }

    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown--;
            if (root.countdown <= 0) {
                tick.stop();
                fire.restart();
            }
        }
    }

    // gives the overlay (and its fade-out animation in the compositor) time to be gone
    Timer {
        id: fire
        interval: 350
        onTriggered: root._go()
    }

    function _go() {
        const p = root.pending;
        root.pending = null;
        if (!p)
            return;
        if (p.kind === "record")
            root._record(p);
        else
            root._shoot(p);
    }

    // ---- screenshots -----------------------------------------------------------------------
    property bool shooting: false

    // where a screenshot goes: saved (and maybe copied), or only copied (kept in the cache)
    function planShot() {
        if (root.ocr)
            return {
                save: false,
                copy: false,
                ocr: true,
                file: root.cacheDir + "/ocr.png"
            };
        const save = Config.captureSave === 1;
        return {
            save: save,
            copy: Config.captureCopy === 1 || !save,
            file: save ? root.shotDir + "/Screenshot_" + root._stamp() + ".png" : root.cacheDir + "/last-shot.png"
        };
    }

    // a screenshot cut from the frozen picture has been written: copy it, show it
    function finishShot(plan) {
        if (plan.ocr) {
            root.readText(plan.file);
            return;
        }
        if (plan.copy)
            Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < \"$1\"", "sh", plan.file]);
        Screenshot.show(plan.file, plan.save && plan.copy ? "Screenshot saved and copied" : plan.save ? "Screenshot saved" : "Screenshot copied");
        root.refresh();
    }

    function _shoot(p) {
        if (root.shooting)
            return;
        const plan = root.planShot();
        shootOcr = !!plan.ocr;
        const save = plan.save;
        const copy = plan.copy;
        const file = plan.file;
        root.shooting = true;
        shoot.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" 2>/dev/null\n" + "args=\"\"; [ \"$5\" = 1 ] && args=\"-c\"\n" + "if [ -n \"$3\" ]; then grim $args -o \"$3\" \"$1\"; else grim $args -g \"$2\" \"$1\"; fi || { echo err; exit 0; }\n" + "[ \"$4\" = 1 ] && wl-copy --type image/png < \"$1\" >/dev/null 2>&1\n" + "echo \"ok $1\"", "sh", file, p.geom || "", p.out || "", copy ? "1" : "0", Config.captureCursor === 1 ? "1" : "0"];
        shootSave = save;
        shootCopy = copy;
        shoot.running = true;
    }

    property bool shootOcr: false
    property bool shootSave: true
    property bool shootCopy: true

    Process {
        id: shoot
        stdout: StdioCollector {
            onStreamFinished: {
                root.shooting = false;
                const line = text.trim();
                if (line.indexOf("ok ") === 0) {
                    const path = line.slice(3);
                    if (root.shootOcr) {
                        root.readText(path);
                        return;
                    }
                    const how = root.shootSave && root.shootCopy ? "Screenshot saved and copied" : root.shootSave ? "Screenshot saved" : "Screenshot copied";
                    Screenshot.show(path, how);
                    root.refresh();
                } else {
                    Quickshell.execDetached(["notify-send", "-a", "Screenshot", "Screenshot failed", root.hasGrim ? "grim could not capture that area" : "grim is not installed"]);
                }
            }
        }
    }

    // ---- reading text (OCR) ------------------------------------------------------------------
    // the text of a picture goes to the clipboard, and a notification says what was found
    property string ocrBusy: ""

    function readText(path) {
        root.ocr = false;
        if (!root.hasOcr) {
            Quickshell.execDetached(["notify-send", "-a", "Screenshot", "Cannot read the text", "Install tesseract (and a language pack, e.g. tesseract-data-eng)"]);
            return;
        }
        if (root.ocrBusy !== "")
            return;
        root.ocrBusy = path;
        ocrProc.command = ["sh", "-c", "tesseract \"$1\" stdout -l \"$2\" --psm 6 2>/dev/null | sed -e 's/[[:space:]]*$//' | cat -s", "sh", path, root.ocrLangs];
        ocrProc.running = true;
    }

    Process {
        id: ocrProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.ocrBusy = "";
                const t = text.replace(/^\s+|\s+$/g, "");
                if (t === "") {
                    Quickshell.execDetached(["notify-send", "-a", "Screenshot", "No text found", "Nothing readable in that picture"]);
                    return;
                }
                Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", t]);
                Quickshell.execDetached(["notify-send", "-a", "Screenshot", "Text copied", t.length > 200 ? t.slice(0, 200) + "…" : t]);
            }
        }
    }

    // ---- actions on a finished screenshot (the toast) ----------------------------------------
    function inShotDir(path) {
        return path.indexOf(root.shotDir + "/") === 0;
    }
    function folderOf(path) {
        return path.slice(0, path.lastIndexOf("/"));
    }

    // ---- recordings ------------------------------------------------------------------------
    function _record(p) {
        if (root.recorder === "") {
            Quickshell.execDetached(["notify-send", "-a", "Screen recording", "Cannot record", "Install wf-recorder, wl-screenrec or gpu-screen-recorder"]);
            return;
        }
        const file = root.recDir + "/Recording_" + root._stamp() + ".mp4";
        root.recPath = file;
        const gsr = root.recorder === "gpu-screen-recorder" || root.recorder === "gsr-flatpak";
        if (root.recorder === "gsr-flatpak" && Config.captureGsrPortal === 1 && !p.out)
            Quickshell.execDetached(["notify-send", "-a", "Screen recording", "The screen-share portal decides what is recorded", "Turn the portal setting off in :settings (Capture) to record the area you picked."]);
        // audio: gpu-screen-recorder takes "default_output|default_input|app:Name" (one track with
        // all of them); wf-recorder takes one source, the desktop sound or the microphone
        const parts = [];
        if (Config.captureAudioDesktop === 1)
            parts.push("default_output");
        if (Config.captureAudioMic === 1)
            parts.push("default_input");
        if (gsr)
            root.audioApps.forEach(a => parts.push("app:" + a));
        const wfAudio = Config.captureAudioDesktop === 1 ? "desktop" : Config.captureAudioMic === 1 ? "mic" : "";
        const mode = root.recorder === "gsr-flatpak" && Config.captureGsrPortal === 1 ? "portal" : "direct";
        // an area or a window: gpu-screen-recorder's own region mode, WxH+X+Y
        const rm = /^(-?\d+),(-?\d+) (\d+)x(\d+)$/.exec(p.geom || "");
        const region = gsr && !p.out && rm ? rm[3] + "x" + rm[4] + "+" + rm[1] + "+" + rm[2] : "";
        root.recMode = mode;
        // what the recorder says goes to a log, which is shown if it ends without a file
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" \"$HOME/.cache/newbar/\" 2>/dev/null\n" + "exec 2>\"$HOME/.cache/newbar/recorder.log\"\n" + "audio=\"$6\"\n" + "# adds -a <sources> to a gpu-screen-recorder command when there is audio to record\n" + "withaudio() { if [ -n \"$audio\" ]; then \"$@\" -a \"$audio\"; else \"$@\"; fi; }\n" + "case \"$2\" in\n" + "wf-recorder)\n" + "  aud=\"\"; case \"$7\" in desktop) aud=\"--audio=$(pactl get-default-sink 2>/dev/null).monitor\" ;; mic) aud=\"--audio\" ;; esac\n" + "  if [ -n \"$4\" ]; then wf-recorder $aud -o \"$4\" -f \"$1\"; else wf-recorder $aud -g \"$3\" -f \"$1\"; fi ;;\n" + "wl-screenrec) if [ -n \"$4\" ]; then exec wl-screenrec -o \"$4\" -f \"$1\"; else exec wl-screenrec -g \"$3\" -f \"$1\"; fi ;;\n" + "gpu-screen-recorder)\n" + "  if [ -n \"$9\" ]; then withaudio gpu-screen-recorder -w region -region \"$9\" -f 60 -fallback-cpu-encoding yes -o \"$1\"\n" + "  else withaudio gpu-screen-recorder -w \"${5:-screen}\" -f 60 -fallback-cpu-encoding yes -o \"$1\"; fi ;;\n" + "gsr-flatpak)\n" + "  if [ \"$8\" = portal ]; then withaudio flatpak run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder -w portal -restore-portal-session yes -f 60 -fallback-cpu-encoding yes -o \"$1\"\n" + "  elif [ -n \"$9\" ]; then withaudio flatpak run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder -w region -region \"$9\" -f 60 -fallback-cpu-encoding yes -o \"$1\"\n" + "  else withaudio flatpak run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder -w \"${5:-screen}\" -f 60 -fallback-cpu-encoding yes -o \"$1\"; fi ;;\n" + "esac", "sh", file, root.recorder, p.geom || "", p.out || "", p.mon || "", parts.join("|"), wfAudio, mode, region]);
        // the bar's timer should not wait for the next look
        Recording.began(root.recorder === "gsr-flatpak" ? "gpu-screen-recorder" : root.recorder);
    }

    // a clean stop: the recorder finishes its file
    function stop() {
        Recording.stop();
    }

    // Recording says when one started here has ended: is there a file?
    property string _endFile: ""
    property string _endLength: ""

    function recordingEnded(length) {
        root._endFile = root.recPath;
        root._endLength = length;
        root.recPath = "";
        // the recorder is still closing the file for a moment
        endCheckLater.restart();
    }

    Timer {
        id: endCheckLater
        interval: 900
        onTriggered: {
            endCheck.command = ["sh", "-c", "if [ -s \"$1\" ]; then echo ok; else echo fail; tail -n 6 \"$2\" 2>/dev/null; fi", "sh", root._endFile, root.home + "/.cache/newbar/recorder.log"];
            endCheck.running = true;
        }
    }

    Process {
        id: endCheck
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                if (lines[0] === "ok")
                    Quickshell.execDetached(["notify-send", "-a", "Screen recording", "Recording saved", "Length " + root._endLength + "\n" + root._endFile.replace(/^.*\//, "")]);
                else
                    Quickshell.execDetached(["notify-send", "-a", "Screen recording", "Recording failed", "The recorder ended without saving anything.\n" + lines.slice(1).join("\n").trim() + (root.recorder === "gsr-flatpak" && root.recMode === "direct" ? "\nIf the Flatpak cannot capture directly, try the screen-share portal setting in :settings (Capture)." : "")]);
                root.refresh();
            }
        }
    }

    // ---- the files -------------------------------------------------------------------------
    function refresh() {
        if (!find.running)
            find.running = true;
    }

    function openFile(path) {
        Quickshell.execDetached(["xdg-open", path]);
    }

    function reveal(path) {
        Quickshell.execDetached(["xdg-open", path.replace(/\/[^\/]*$/, "")]);
    }

    function copyFile(r) {
        if (r.video)
            Quickshell.execDetached(["sh", "-c", "printf 'file://%s\\n' \"$1\" | wl-copy --type text/uri-list", "sh", r.path]);
        else
            Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < \"$1\"", "sh", r.path]);
    }

    function remove(r) {
        Quickshell.execDetached(["rm", "-f", "--", r.path]);
        root.recents = root.recents.filter(x => x.path !== r.path);
    }

    Process {
        id: find
        command: ["sh", "-c", "for d in \"$@\"; do find \"$d\" -maxdepth 1 -type f \\( -name '*.png' -o -name '*.jpg' -o -name '*.mp4' -o -name '*.mkv' -o -name '*.webm' \\) -printf '%T@\\t%s\\t%p\\n' 2>/dev/null; done | sort -rn | head -30", "sh", root.shotDir, root.recDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const l of text.split("\n")) {
                    const f = l.split("\t");
                    if (f.length < 3)
                        continue;
                    const path = f.slice(2).join("\t");
                    out.push({
                        path: path,
                        name: path.replace(/^.*\//, ""),
                        video: /\.(mp4|mkv|webm)$/i.test(path),
                        time: Math.round(parseFloat(f[0]) * 1000),
                        size: parseInt(f[1]) || 0
                    });
                }
                root.recents = out;
            }
        }
    }

    // ---- what is installed, and the folders ---------------------------------------------------
    Process {
        id: probe
        running: true
        command: ["sh", "-c", "p=$(xdg-user-dir PICTURES 2>/dev/null); [ -n \"$p\" ] || p=\"$HOME/Pictures\"; echo \"P $p/Screenshots\"\n" + "v=$(xdg-user-dir VIDEOS 2>/dev/null); [ -n \"$v\" ] || v=\"$HOME/Videos\"; echo \"V $v/Recordings\"\n" + "mkdir -p \"$p/Screenshots\" \"$v/Recordings\" \"$HOME/.cache/newbar\" 2>/dev/null\n" + "command -v grim >/dev/null 2>&1 && echo G\n" + "if command -v tesseract >/dev/null 2>&1; then echo O; l=$(tesseract --list-langs 2>/dev/null | tail -n +2 | grep -v '^osd$' | paste -sd+); echo \"T ${l:-eng}\"; fi\n" + "for t in wf-recorder wl-screenrec gpu-screen-recorder; do command -v $t >/dev/null 2>&1 && echo \"R $t\"; done\n" + "command -v flatpak >/dev/null 2>&1 && flatpak info com.dec05eba.gpu_screen_recorder >/dev/null 2>&1 && echo \"R gsr-flatpak\"; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                let grim = false;
                const rec = [];
                for (const l of text.split("\n")) {
                    if (l.indexOf("P ") === 0)
                        root.shotDir = l.slice(2);
                    else if (l.indexOf("V ") === 0)
                        root.recDir = l.slice(2);
                    else if (l === "G")
                        grim = true;
                    else if (l === "O")
                        root.hasOcr = true;
                    else if (l.indexOf("T ") === 0)
                        root.ocrLangs = l.slice(2);
                    else if (l.indexOf("R ") === 0)
                        rec.push(l.slice(2));
                }
                root.hasGrim = grim;
                root.available = rec;
                root.refresh();
            }
        }
    }
}
