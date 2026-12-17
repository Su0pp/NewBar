import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Application launcher: a panel in the middle of the screen with a search bar and
// the installed apps under it. Type to filter, ↑ ↓ to move, Enter to launch, Esc
// to close. Open it from a key binding with
//
//     qs -c NewBar ipc call launcher toggle
PanelWindow {
    id: win

    readonly property bool shown: Popups.active === "launcher"
    property var target: Quickshell.screens[0]

    readonly property int panelWidth: 900
    readonly property int panelHeight: 560
    readonly property int pad: 16

    // what the search bar lets through, best matches first. Every entry is
    // { app, fav, label, calc }: label is a section title shown above the entry,
    // calc is the calculator's result (then app is null).
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var calc: Calc.evaluate(search.text)
    // where "search the web" goes
    readonly property string searchUrl: "https://www.startpage.com/sp/search?query="
    // ":hidden" lists the hidden apps; text after it filters them
    readonly property bool showHidden: /^:hidden(\s|$)/.test(win.query)
    // ":settings" lists the settings from Config; text after it filters them
    readonly property bool showSettings: win.query.startsWith(":settings")
    readonly property var settingsRows: Config.defs.filter(d => (d.label + " " + d.desc).toLowerCase().indexOf(win.query.slice(9).trim()) !== -1)
    property int sIndex: 0
    // ":clip" lists the clipboard history; text after it filters it
    readonly property bool showClip: win.query.startsWith(":clip")
    // ":shortcuts" lists the pages (everything that starts with a colon)
    readonly property bool showShortcuts: /^:(shortcuts?|pages|commands|help)(\s|$)/.test(win.query)
    readonly property var items: win.rank(win.query)
    property int index: 0
    // what the search bar starts with when the launcher opens
    property string startQuery: ""

    // the app the right-click menu is open for (null = no menu) and where it sits
    property var menuItem: null
    property real menuX: 0
    property real menuY: 0

    // 0 = starts with the query, 1 = a word of the name starts with it, 2 = name
    // contains it, 3 = the generic name, a keyword or the comment does; -1 = no match
    function score(app, q) {
        const name = String(app.name).toLowerCase();
        if (name.startsWith(q))
            return 0;
        if (name.indexOf(" " + q) !== -1 || name.indexOf("-" + q) !== -1)
            return 1;
        if (name.indexOf(q) !== -1)
            return 2;
        const rest = [String(app.genericName || ""), String(app.comment || ""), (app.keywords || []).join(" ")].join(" ").toLowerCase();
        return rest.indexOf(q) !== -1 ? 3 : -1;
    }

    // the clipboard entry under the selection, or null
    readonly property var selClip: (win.showClip && win.items[win.index]) ? win.items[win.index].clip : null
    // width of the list; in clipboard mode the info pane takes the right-hand side
    // (with nothing to show there is no info pane, so the empty message is centred in the panel)
    readonly property int listWidth: win.showClip && win.items.length > 0 ? 340 : win.panelWidth - win.pad * 2

    function ago(t) {
        const m = Math.floor((Date.now() - t) / 60000);
        if (m < 1)
            return "just now";
        if (m < 60)
            return m + (m === 1 ? " minute ago" : " minutes ago");
        const h = Math.floor(m / 60);
        if (h < 24)
            return h + (h === 1 ? " hour ago" : " hours ago");
        const d = Math.floor(h / 24);
        return d + (d === 1 ? " day ago" : " days ago");
    }

    function bytes(n) {
        if (n < 1024)
            return n + " bytes";
        if (n < 1048576)
            return Math.round(n / 1024) + " KB";
        return (n / 1048576).toFixed(1) + " MB";
    }

    function byName(a, b) {
        return String(a.name).localeCompare(String(b.name));
    }

    function entry(app, label) {
        return {
            app: app,
            fav: LauncherPrefs.isFavorite(app.id),
            label: label || "",
            calc: null,
            clip: null,
            x: null
        };
    }

    // a row that is not an app: { title, subtitle, glyph, icon, run } (run: what Enter does)
    function xrow(label, title, subtitle, glyph, run, icon, window) {
        return {
            app: null,
            fav: false,
            label: label,
            calc: null,
            clip: null,
            x: {
                title: title,
                subtitle: subtitle,
                glyph: glyph,
                icon: icon || "",
                window: window || null,
                run: run
            }
        };
    }

    // ---- quick actions ---------------------------------------------------------------
    // dangerous ones ask for a second Enter
    property string confirmKey: ""

    readonly property var actions: [
        {
            key: "lock",
            title: "Lock screen",
            words: "lock screen",
            glyph: "🔒",
            ask: false,
            run: () => Lock.lock()
        },
        {
            key: "overview",
            title: "Window overview",
            words: "overview windows switcher workspaces",
            glyph: "▦",
            ask: false,
            later: () => Popups.toggle("overview")
        },
        {
            key: "capture",
            title: Recording.active ? "Stop recording  " + Recording.format(Recording.seconds) : "Screenshot or record the screen",
            words: "screenshot screen capture record recording video stop snip",
            glyph: "◉",
            ask: false,
            later: () => {
                if (Recording.active)
                    Capture.stop();
                else
                    Capture.open();
            }
        },
        {
            key: "wallpaper",
            title: "Change wallpaper",
            words: "wallpaper background switcher",
            glyph: "▣",
            ask: false,
            later: () => Popups.toggle("wallpaper")
        },
        {
            key: "night",
            title: Night.on ? "Turn night mode off" : "Turn night mode on",
            words: "night mode blue light warm",
            glyph: "☾",
            ask: false,
            run: () => Night.toggle()
        },
        {
            key: "dnd",
            title: Notifs.dnd ? "Turn do not disturb off" : "Turn do not disturb on",
            words: "do not disturb dnd notifications silent mute",
            glyph: "⊘",
            ask: false,
            run: () => {
                Notifs.dnd = !Notifs.dnd;
            }
        },
        {
            key: "mute",
            title: Audio.muted ? "Unmute volume" : "Mute volume",
            words: "mute unmute volume sound audio",
            glyph: "♪",
            ask: false,
            run: () => Audio.toggleMute(Audio.sink)
        },
        {
            key: "playpause",
            title: NowPlaying.playing ? "Pause music" : "Play music",
            words: "play pause music media toggle",
            glyph: "▶",
            ask: false,
            run: () => NowPlaying.togglePlaying()
        },
        {
            key: "clipboard",
            title: "Clipboard history",
            words: "clipboard history copied paste",
            glyph: "❐",
            ask: false,
            query: ":clip"
        },
        {
            key: "settings",
            title: "Shell settings",
            words: "settings preferences options config",
            glyph: "⚙",
            ask: false,
            query: ":settings"
        },
        {
            key: "reload",
            title: "Restart the shell",
            words: "restart reload shell quickshell bar",
            glyph: "↻",
            ask: false,
            run: () => Quickshell.reload(true)
        },
        {
            key: "logout",
            title: "Log out",
            words: "log out logout sign exit session",
            glyph: "⎋",
            ask: true,
            run: () => Power.logout()
        },
        {
            key: "reboot",
            title: "Restart the computer",
            words: "reboot restart computer",
            glyph: "⟳",
            ask: true,
            run: () => Power.reboot()
        },
        {
            key: "poweroff",
            title: "Shut down",
            words: "shut down shutdown power off poweroff turn off",
            glyph: "⏻",
            ask: true,
            run: () => Power.poweroff()
        }
    ]

    // ":un letters" (also :anagram, :word, :words): the word list, `?` is a blank tile
    readonly property var wordQuery: /^:(un|anagram|word|words|scramble)\s+(\S.*)$/.exec(win.query)

    // ":fill ra__g_r" (also :blanks, :solve): words that fit, "_" is a missing letter
    readonly property var fillQuery: /^:(fill|blanks|blank|solve|fillin)\s+(\S.*)$/.exec(win.query)

    function ranksFill() {
        const out = [];
        Qt.callLater(Words.load);
        const pattern = win.fillQuery[2].replace(/\s+/g, "");
        if (!Words.loaded) {
            out.push(win.xrow("", "Loading the word list…", "", "…", ""));
            return out;
        }
        if (Words.count === 0) {
            out.push(win.xrow("", "No word list found", "Install the “words” package (/usr/share/dict), or put a list in ~/.local/share/newbar/words", "!", ""));
            return out;
        }
        Qt.callLater(Words.fill, pattern);
        const want = Words._regex(pattern);
        if (want === "") {
            out.push(win.xrow("", "Type some letters and blanks", "For example  :fill ra__g_r", "?", ""));
            return out;
        }
        if (Words.fillResult.pattern !== want) {
            out.push(win.xrow("", "Searching…", "", "…", ""));
            return out;
        }
        Words.fillResult.words.slice(0, 60).forEach((w, i) => out.push(win.xrow(i === 0 ? "Fits the blanks" : "", w, w.length + " letters · Enter to copy", w.charAt(0).toUpperCase(), "copy:" + w)));
        if (out.length === 0)
            out.push(win.xrow("", "No words fit", "Pattern: " + pattern + "  ·  " + want.length + " letters", "∅", ""));
        return out;
    }

    // ":reverse camel" (also :rev, :flip, :backwards): the text the other way round
    readonly property var reverseQuery: /^:(reverse|rev|flip|backwards)\s+(\S.*)$/.exec(win.query)

    function ranksReverse() {
        const text = win.reverseQuery[2];
        const flip = t => Array.from(t).reverse().join("");
        const whole = flip(text);
        const out = [win.xrow("Reversed", whole, "Enter to copy", "⇄", "copy:" + whole)];
        // for several words: each word on its own, in the same order
        const each = text.split(/(\s+)/).map(t => /\s/.test(t) ? t : flip(t)).join("");
        if (each !== whole)
            out.push(win.xrow("Each word reversed", each, "Enter to copy", "⇄", "copy:" + each));
        return out;
    }

    function ranksWords() {
        const out = [];
        // (asked for outside the binding that is running this)
        Qt.callLater(Words.load);
        const letters = win.wordQuery[2].replace(/\s+/g, "");
        if (!Words.loaded) {
            out.push(win.xrow("", "Loading the word list…", "", "…", ""));
            return out;
        }
        if (Words.count === 0) {
            out.push(win.xrow("", "No word list found", "Install the “words” package (/usr/share/dict), or put a list in ~/.local/share/newbar/words", "!", ""));
            return out;
        }
        Qt.callLater(Words.ask, letters);
        if (Words.result.letters !== letters.toLowerCase()) {
            out.push(win.xrow("", "Searching…", "", "…", ""));
            return out;
        }
        const r = Words.result;
        r.exact.slice(0, 12).forEach((w, i) => out.push(win.xrow(i === 0 ? "Uses every letter" : "", w, w.length + " letters · Enter to copy", w.charAt(0).toUpperCase(), "copy:" + w)));
        r.partial.slice(0, 40).forEach((w, i) => out.push(win.xrow(i === 0 ? "Shorter words" : "", w, w.length + " of " + letters.length + " letters · Enter to copy", w.charAt(0).toUpperCase(), "copy:" + w)));
        if (out.length === 0)
            out.push(win.xrow("", "No words found", "Letters: " + letters, "∅", ""));
        return out;
    }

    // the pages of the launcher: what to type, what it does, and what Enter puts in the search
    readonly property var pages: [
        {
            cmd: ":clip",
            words: "clipboard history copied paste",
            desc: "Clipboard history: text after it filters; Enter copies the entry",
            fill: ":clip "
        },
        {
            cmd: ":settings",
            words: "settings preferences options config toggle",
            desc: "Shell settings: text after it filters; ← → change the selected one",
            fill: ":settings "
        },
        {
            cmd: ":hidden",
            words: "hidden apps unhide manage",
            desc: "Hidden apps: text after it filters; right-click an app to unhide it",
            fill: ":hidden "
        },
        {
            cmd: ":calc",
            words: "calculator history answers (also :history)",
            desc: "The calculator's recent answers; Enter copies one (also :history)",
            fill: ":calc"
        },
        {
            cmd: ":un letters",
            words: "unscramble anagram words scramble (also :anagram :word :words)",
            desc: "Word unscrambler: words from the letters, ? is a blank tile (also :anagram, :word)",
            fill: ":un "
        },
        {
            cmd: ":fill pattern",
            words: "fill blanks solve missing letters crossword hangman (also :blanks :solve)",
            desc: "Fill in the blanks: ra__g_r finds ravager, _ is a missing letter (also :blanks, :solve)",
            fill: ":fill "
        },
        {
            cmd: ":reverse text",
            words: "reverse backwards flip mirror (also :rev :flip)",
            desc: "Reverses text: camel becomes lemac (also :rev, :flip)",
            fill: ":reverse "
        },
        {
            cmd: ":shortcuts",
            words: "pages commands help list (also :pages :help)",
            desc: "This list (also :pages, :help)",
            fill: ":shortcuts "
        }
    ]

    function rank(q) {
        const shown = DesktopEntries.applications.values.filter(a => a && !a.noDisplay);
        const out = [];

        if (win.showShortcuts) {
            const f = q.replace(/^:\S+/, "").trim();
            const hits = win.pages.filter(pg => f === "" || (pg.cmd + " " + pg.words + " " + pg.desc).toLowerCase().indexOf(f) !== -1);
            hits.forEach((pg, i) => out.push(win.xrow(i === 0 ? "Pages · Enter fills the search" : "", pg.cmd, pg.desc, ":", "fill:" + pg.fill)));
            if (hits.length === 0)
                out.push(win.xrow("", "No page matches “" + f + "”", "", "∅", ""));
            return out;
        }

        if (win.showSettings)
            return out;

        if (win.wordQuery)
            return win.ranksWords();

        if (win.fillQuery)
            return win.ranksFill();

        if (win.reverseQuery)
            return win.ranksReverse();

        if (/^:(fill|blanks|blank|solve|fillin)$/.test(win.query))
            return [win.xrow("", "Type the pattern after it", "For example  :fill ra__g_r  ·  _ stands for a missing letter", "?", "")];
        if (/^:(reverse|rev|flip|backwards)$/.test(win.query))
            return [win.xrow("", "Type the text after it", "For example  :reverse camel", "⇄", "")];

        if (/^:(un|anagram|word|words|scramble)$/.test(win.query))
            return [win.xrow("", "Type the letters after it", "For example  :un tseta  ·  ? stands for a blank tile", "?", "")];

        // ":calc" (or :history): the calculator's recent answers
        if (/^:(calc|calculator|history)$/.test(win.query)) {
            const h = LauncherPrefs.calcHistory;
            const rows = h.map((e, i) => win.xrow(i === 0 ? "Recent answers" : "", e.text, e.expr + "  ·  " + win.ago(e.t) + "  ·  Enter to copy", "=", "copy:" + e.text));
            if (rows.length === 0)
                rows.push(win.xrow("", "Nothing yet", "Answers you copy from the calculator are kept here", "=", ""));
            else
                rows.push(win.xrow("", "Clear the history", "", "✕", "clearcalc"));
            return rows;
        }

        if (win.showClip) {
            const f = q.slice(5).trim();
            const hits = Clipboard.entries.filter(e => f === "" || (e.kind === "image" ? "image".indexOf(f) !== -1 : e.text.toLowerCase().indexOf(f) !== -1));
            hits.forEach((t, i) => out.push({
                    app: null,
                    fav: false,
                    label: i === 0 ? "Clipboard history" : "",
                    calc: null,
                    clip: t
                }));
            return out;
        }

        if (win.showHidden) {
            const f = q.slice(7).trim();
            const hid = shown.filter(a => LauncherPrefs.isHidden(a.id) && (f === "" || win.score(a, f) >= 0));
            hid.sort(win.byName);
            hid.forEach((a, i) => out.push(win.entry(a, i === 0 ? "Hidden apps" : "")));
            return out;
        }

        const apps = shown.filter(a => !LauncherPrefs.isHidden(a.id));

        if (win.calc)
            out.push({
                app: null,
                fav: false,
                label: "",
                calc: win.calc,
                clip: null
            });

        if (q === "") {
            // favourites in the order they were added, then everything else
            const favs = [];
            for (const id of LauncherPrefs.favorites) {
                const a = apps.find(x => x.id === id);
                if (a)
                    favs.push(a);
            }
            const others = apps.filter(a => favs.indexOf(a) === -1);
            // the most used of the rest come next, then everything else by name
            const frequent = others.filter(a => LauncherPrefs.frecency(a.id) >= 2);
            frequent.sort((x, y) => LauncherPrefs.frecency(y.id) - LauncherPrefs.frecency(x.id));
            frequent.splice(5);
            const rest = others.filter(a => frequent.indexOf(a) === -1);
            rest.sort(win.byName);
            favs.forEach((a, i) => out.push(win.entry(a, i === 0 ? "Favorites" : "")));
            frequent.forEach((a, i) => out.push(win.entry(a, i === 0 ? "Frequent" : "")));
            rest.forEach((a, i) => out.push(win.entry(a, i === 0 && (favs.length > 0 || frequent.length > 0) ? "All apps" : "")));
            return out;
        }

        const scored = [];
        for (const a of apps) {
            const sc = win.score(a, q);
            if (sc >= 0)
                scored.push({
                    app: a,
                    score: sc,
                    fav: LauncherPrefs.isFavorite(a.id) ? 0 : 1,
                    use: LauncherPrefs.frecency(a.id)
                });
        }
        // best match first; among equals favorites, then the most used, then by name
        scored.sort((x, y) => x.score - y.score || x.fav - y.fav || y.use - x.use || win.byName(x.app, y.app));
        scored.forEach(x => out.push(win.entry(x.app, "")));
        if (!q.startsWith(":")) {
            // open windows whose title or app matches
            const wins = Compositor.windowList().filter(w => (w.title + " " + w.appId).toLowerCase().indexOf(q) !== -1).slice(0, 6);
            wins.forEach((w, i) => out.push(win.xrow(i === 0 ? "Windows" : "", w.title !== "" ? w.title : w.appId, "Switch to it · workspace " + w.workspace, w.appId.charAt(0).toUpperCase(), "window", w.appId.toLowerCase(), w)));
            // quick actions
            const acts = win.actions.filter(a => (a.title + " " + a.words).toLowerCase().indexOf(q) !== -1).slice(0, 6);
            acts.forEach((a, i) => out.push(win.xrow(i === 0 ? "Actions" : "", a.title, win.confirmKey === a.key ? "Press Enter again to confirm" : (a.ask ? "Asks to confirm" : ""), a.glyph, "action:" + a.key)));
        }
        // always the last choice, and the only one when no app matches
        if (!q.startsWith(":"))
            out.push({
                app: null,
                fav: false,
                label: "",
                calc: null,
                clip: null,
                web: search.text.trim()
            });
        return out;
    }

    function move(by) {
        if (win.items.length === 0)
            return;
        win.index = Math.max(0, Math.min(win.items.length - 1, win.index + by));
        // find where the row has to be, then glide there instead of jumping
        const from = scrollAnim.running ? scrollAnim.to : list.contentY;
        scrollAnim.stop();
        list.contentY = from;
        list.positionViewAtIndex(win.index, ListView.Contain);
        const to = list.contentY;
        list.contentY = from;
        list.scrollTo(to);
    }

    // Enter or a click: start the app, or copy the calculator's answer
    function launch(item) {
        if (!item)
            return;
        if (item.x) {
            win.runX(item.x);
            return;
        }
        if (item.web)
            Quickshell.execDetached(["xdg-open", win.searchUrl + encodeURIComponent(item.web)]);
        else if (item.clip !== null && item.clip.kind === "image")
            Quickshell.execDetached(["sh", "-c", "t=$(file -b --mime-type \"$1\" 2>/dev/null); wl-copy --type \"${t:-image/png}\" < \"$1\"", "sh", item.clip.path]);
        else if (item.clip !== null)
            Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", item.clip.text]);
        else if (item.calc) {
            Quickshell.execDetached(["wl-copy", item.calc.text]);
            LauncherPrefs.addCalc(item.calc.expr, item.calc.text);
        }
        else {
            item.app.execute();
            LauncherPrefs.recordLaunch(item.app.id);
        }
        Popups.close("launcher");
    }

    // what Enter does on a window, action or word row
    function runX(x) {
        const run = x.run || "";
        if (run === "")
            return;
        if (run === "window") {
            Popups.close("launcher");
            // after the launcher has gone, or the compositor hands the focus back to the old window
            win.pendingWindow = x.window;
            return;
        }
        if (run.startsWith("fill:")) {
            search.text = run.slice(5);
            return;
        }
        if (run === "clearcalc") {
            LauncherPrefs.clearCalc();
            return;
        }
        if (run.startsWith("copy:")) {
            Quickshell.execDetached(["wl-copy", run.slice(5)]);
            Popups.close("launcher");
            return;
        }
        const a = win.actions.find(y => "action:" + y.key === run);
        if (!a)
            return;
        if (a.ask && win.confirmKey !== a.key) {
            win.confirmKey = a.key;
            confirmReset.restart();
            return;
        }
        win.confirmKey = "";
        if (a.query !== undefined) {
            search.text = a.query;
            return;
        }
        Popups.close("launcher");
        if (a.later)
            win.pendingLater = a.later;
        else
            a.run();
    }

    property var pendingWindow: null
    property var pendingLater: null

    onVisibleChanged: {
        if (!win.visible && (win.pendingWindow || win.pendingLater))
            afterClose.restart();
    }

    Timer {
        id: afterClose
        interval: 60
        onTriggered: {
            const w = win.pendingWindow;
            const f = win.pendingLater;
            win.pendingWindow = null;
            win.pendingLater = null;
            if (w)
                Compositor.focusWindow(w);
            if (f)
                f();
        }
    }

    Timer {
        id: confirmReset
        interval: 4000
        onTriggered: win.confirmKey = ""
    }

    function openMenu(item, x, y) {
        if (!item || item.web || (!item.app && item.clip === null))
            return;
        win.menuItem = item;
        win.menuX = x;
        win.menuY = y;
    }

    function menuAct(act) {
        const item = win.menuItem;
        win.closeMenu();
        if (!item || (!item.app && item.clip === null))
            return;
        if (act === "delclip")
            Clipboard.remove(item.clip);
        else if (act === "clearclip")
            Clipboard.clear();
        else if (act === "fav")
            LauncherPrefs.toggleFavorite(item.app.id);
        else if (act === "hide")
            LauncherPrefs.setHidden(item.app.id, true);
        else if (act === "unhide")
            LauncherPrefs.setHidden(item.app.id, false);
        win.index = Math.min(win.index, Math.max(0, win.items.length - 1));
        search.forceActiveFocus();
    }

    function closeMenu() {
        win.menuItem = null;
    }

    // icon file for an entry, or "" when none is found
    function iconFor(app) {
        const name = String(app.icon || "");
        if (name === "")
            return "";
        return name.startsWith("/") ? "file://" + name : Quickshell.iconPath(name, true);
    }

    // a new search starts at the top
    onQueryChanged: {
        win.closeMenu();
        win.index = 0;
        win.sIndex = 0;
        scrollAnim.stop();
        list.positionViewAtBeginning();
    }

    onShownChanged: {
        if (win.shown) {
            const mon = Compositor.focusedMonitor;
            const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
            win.target = s ? s : Quickshell.screens[0];
            win.closeMenu();
            Words.refresh();
            search.text = win.startQuery;
            win.startQuery = "";
            win.index = 0;
            scrollAnim.stop();
            list.positionViewAtBeginning();
            search.forceActiveFocus();
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            Popups.toggle("launcher");
        }

        // opens straight on the clipboard history (closes again if that is already showing)
        function clipboard(): void {
            if (win.shown && win.showClip) {
                Popups.close("launcher");
            } else if (win.shown) {
                search.text = ":clip";
            } else {
                win.startQuery = ":clip";
                Popups.open("launcher");
            }
        }
    }

    screen: win.target
    visible: win.shown || panel.opacity > 0.01
    color: "transparent"

    // no anchors: the compositor centres the window on the screen

    // fixed size: resizing a layer window while it animates stutters
    implicitWidth: win.panelWidth + 48
    implicitHeight: win.panelHeight + 48
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    // typing goes straight to the search bar
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region {
        item: panel
    }

    FocusGrab {
        windows: [win]
        active: win.shown
        onCleared: Popups.closedFromOutside("launcher")
    }

    Rectangle {
        id: panel

        anchors.centerIn: parent
        width: win.panelWidth
        height: win.panelHeight
        radius: Theme.shapeXxl
        color: Theme.surface
        border.width: 1
        border.color: Theme.outlineVariant

        // grows in from the middle with a spring
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.94

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durMedium
                easing.type: Theme.easeEffects
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.durLong
                easing.type: Theme.easeSpatial
                easing.overshoot: Theme.overshoot
            }
        }

        // keeps clicks on the panel's padding from counting as "outside"
        MouseArea {
            anchors.fill: parent
        }

        // ---- search bar -------------------------------------------------------
        Rectangle {
            id: searchBar
            x: win.pad
            y: win.pad
            width: parent.width - win.pad * 2
            height: 52
            radius: height / 2
            color: Theme.surfaceContainerHighest
            border.width: search.activeFocus ? 2 : 0
            border.color: Theme.primary

            Glyph {
                id: searchIcon
                x: 8
                width: 40
                height: parent.height
                icon: String.fromCodePoint(0xF0349)
                color: Theme.primary
                size: 20
            }

            TextInput {
                id: search
                anchors {
                    left: searchIcon.right
                    leftMargin: 2
                    right: clearButton.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                clip: true
                color: Theme.cOnSurface
                selectionColor: Theme.primary
                selectedTextColor: Theme.cOnPrimary
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: 17

                onAccepted: win.launch(win.items[win.index])

                Keys.onPressed: event => {
                    if (win.showSettings && (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)) {
                        // in the settings list the arrows pick a row and left/right change it
                        const down = event.key === Qt.Key_Down || event.key === Qt.Key_Tab;
                        win.sIndex = Math.max(0, Math.min(win.settingsRows.length - 1, win.sIndex + (down ? 1 : -1)));
                        settingsList.positionViewAtIndex(win.sIndex, ListView.Contain);
                        event.accepted = true;
                    } else if (win.showSettings && (event.key === Qt.Key_Left || event.key === Qt.Key_Right) && win.settingsRows[win.sIndex]) {
                        Config.nudge(win.settingsRows[win.sIndex].key, event.key === Qt.Key_Right ? 1 : -1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                        win.move(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                        win.move(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_PageDown) {
                        win.move(6);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_PageUp) {
                        win.move(-6);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Menu && win.items[win.index]) {
                        // the keyboard's menu key opens the same menu on the selected row
                        win.openMenu(win.items[win.index], searchBar.x + 40, list.y + 40);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        if (win.menuItem)
                            win.closeMenu();
                        else
                            Popups.close("launcher");
                        event.accepted = true;
                    }
                }

                Text {
                    visible: search.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search apps and windows, calculate, or type :shortcuts to see all the pages"
                    color: Theme.cOnSurfaceVariant
                    font: search.font
                }
            }

            IconButton {
                id: clearButton
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                size: 36
                iconSize: 16
                icon: String.fromCodePoint(0xF0156)
                iconColor: Theme.cOnSurfaceVariant
                visible: search.text !== ""
                onClicked: {
                    search.text = "";
                    search.forceActiveFocus();
                }
            }
        }

        // ---- app list -----------------------------------------------------------
        ListView {
            id: list
            visible: !win.showSettings
            x: win.pad
            y: searchBar.y + searchBar.height + 12
            width: win.listWidth
            height: parent.height - y - win.pad
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: win.items

            // smooth scrolling: wheel and keyboard set a target and the list glides to it
            function scrollTo(y) {
                const max = Math.max(list.originY, list.originY + list.contentHeight - list.height);
                scrollAnim.stop();
                scrollAnim.from = list.contentY;
                scrollAnim.to = Math.max(list.originY, Math.min(max, y));
                scrollAnim.start();
            }

            NumberAnimation {
                id: scrollAnim
                target: list
                property: "contentY"
                duration: Config.launcherScrollGlide
                easing.type: Easing.OutCubic
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const base = scrollAnim.running ? scrollAnim.to : list.contentY;
                    list.scrollTo(base - event.angleDelta.y * Config.launcherScrollSpeed);
                }
            }

            delegate: Item {
                id: row

                required property var modelData
                required property int index

                readonly property bool selected: row.index === win.index
                readonly property var app: row.modelData.app
                readonly property bool isCalc: row.modelData.calc !== null
                readonly property bool isClip: row.modelData.clip !== null
                readonly property bool isWeb: !!row.modelData.web
                readonly property bool isX: !!row.modelData.x
                readonly property bool isImage: row.isClip && row.modelData.clip.kind === "image"
                readonly property string iconSource: row.isImage ? "file://" + row.modelData.clip.path : row.isX ? (row.modelData.x.icon !== "" ? Quickshell.iconPath(row.modelData.x.icon, true) : "") : (row.isCalc || row.isClip || row.isWeb) ? "" : win.iconFor(row.app)
                readonly property string clipText: row.isClip && !row.isImage ? row.modelData.clip.text : ""
                readonly property var clipLines: row.clipText.split("\n")
                readonly property string title: row.isX ? row.modelData.x.title : row.isWeb ? "Search the web for “" + row.modelData.web + "”" : row.isImage ? "Image" : row.isClip ? row.clipLines[0].trim() || "(blank line)" : row.isCalc ? row.modelData.calc.text : String(row.app.name)
                readonly property string subtitle: row.isX ? row.modelData.x.subtitle : row.isWeb ? "Startpage · Enter to open in your browser" : row.isClip && row.modelData.clip.time ? win.ago(row.modelData.clip.time) : row.isImage ? "Copied image" : row.isClip ? (row.clipLines.length > 1 ? row.clipLines.length + " lines · " : "") + row.clipText.length + " characters · Enter to copy" : row.isCalc ? row.modelData.calc.expr + " =  ·  Enter to copy" : String(row.app.genericName || row.app.comment || "")

                width: ListView.view.width
                height: (sectionLabel.visible ? 30 : 0) + 56

                // section title: Favorites / All apps / Hidden apps
                Text {
                    id: sectionLabel
                    visible: row.modelData.label !== ""
                    x: 14
                    y: 6
                    text: row.modelData.label
                    color: Theme.primary
                    font.family: Theme.fontText
                    font.weight: Theme.weightBold
                    font.pixelSize: Theme.textSm
                }

                Rectangle {
                    id: card
                    y: sectionLabel.visible ? 30 : 0
                    width: parent.width
                    height: 56
                    radius: Theme.shapeXl
                    color: row.selected ? Theme.secondaryContainer : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.durShort
                        }
                    }

                    // hover and press feedback
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: row.selected ? Theme.cOnSecondaryContainer : Theme.cOnSurface
                        opacity: rowMouse.pressed ? 0.12 : rowMouse.containsMouse ? 0.06 : 0
                    }

                    // the app's icon, or a round tile with its first letter (or = for the calculator)
                    Item {
                        id: iconBox
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 36
                        height: 36

                        Image {
                            id: appIcon
                            anchors.fill: parent
                            visible: status === Image.Ready
                            source: row.iconSource
                            sourceSize: Qt.size(72, 72)
                            fillMode: row.isImage ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                            asynchronous: true
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: appIcon.status !== Image.Ready
                            radius: 12
                            color: (row.isCalc || row.isClip || row.isWeb || row.isX) ? Theme.tertiaryContainer : Theme.primaryContainer

                            Text {
                                anchors.centerIn: parent
                                text: row.isX ? row.modelData.x.glyph : row.isCalc ? "=" : row.isClip ? "❐" : row.isWeb ? "↗" : row.title.charAt(0).toUpperCase()
                                color: (row.isCalc || row.isClip || row.isWeb || row.isX) ? Theme.cOnTertiaryContainer : Theme.cOnPrimaryContainer
                                font.family: Theme.fontText
                                font.weight: Theme.weightBold
                                font.pixelSize: 18
                            }
                        }
                    }

                    // a star for favourites
                    Glyph {
                        id: star
                        visible: !row.isCalc && !row.isClip && !row.isWeb && !row.isX && row.modelData.fav && !win.showHidden
                        anchors {
                            right: parent.right
                            rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        width: 24
                        height: 24
                        icon: String.fromCodePoint(0xF04CE)
                        color: Theme.tertiary
                        size: 18
                    }

                    Column {
                        anchors {
                            left: iconBox.right
                            leftMargin: 14
                            right: star.visible ? star.left : parent.right
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 1

                        Text {
                            width: parent.width
                            text: row.title
                            elide: Text.ElideRight
                            color: row.selected ? Theme.cOnSecondaryContainer : Theme.cOnSurface
                            font.family: Theme.fontText
                            font.weight: row.isCalc ? Theme.weightBold : Theme.weightText
                            font.pixelSize: row.isCalc ? 20 : Theme.textLg
                        }
                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: row.subtitle
                            elide: Text.ElideRight
                            color: row.selected ? Theme.cOnSecondaryContainer : Theme.cOnSurfaceVariant
                            opacity: 0.8
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textSm
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        // moving the mouse selects; scrolling under a still mouse does not
                        onPositionChanged: win.index = row.index
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                win.index = row.index;
                                const pt = rowMouse.mapToItem(panel, mouse.x, mouse.y);
                                win.openMenu(row.modelData, pt.x, pt.y);
                            } else {
                                win.launch(row.modelData);
                            }
                        }
                    }
                }
            }

            // a reminder that apps are hidden, and how to get at them
            footer: Item {
                width: list.width
                height: visible ? 40 : 0
                visible: LauncherPrefs.hidden.length > 0 && win.query === ""

                Text {
                    anchors.centerIn: parent
                    text: LauncherPrefs.hidden.length + (LauncherPrefs.hidden.length === 1 ? " hidden app" : " hidden apps") + " · type :hidden to manage"
                    color: Theme.cOnSurfaceVariant
                    opacity: 0.7
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textSm
                }
            }

            // nothing matches
            Column {
                anchors.centerIn: parent
                visible: win.items.length === 0
                spacing: 6

                Glyph {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 44
                    height: 44
                    icon: String.fromCodePoint(0xF0349)
                    color: Theme.outline
                    size: 36
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.showClip ? (Deps.has("wl-paste") ? "Nothing copied yet" : "Clipboard history needs wl-clipboard installed") : win.showHidden ? (win.query.slice(7).trim() === "" ? "No hidden apps" : "No hidden app matches “" + win.query.slice(7).trim() + "”") : "No apps match “" + search.text.trim() + "”"
                    color: Theme.cOnSurfaceVariant
                    font.family: Theme.fontText
                    font.weight: Theme.weightText
                    font.pixelSize: Theme.textMd
                }
            }
        }



        // ---- settings (":settings") --------------------------------------------------
        ListView {
            id: settingsList
            visible: win.showSettings
            x: win.pad
            y: list.y
            width: win.panelWidth - win.pad * 2
            height: list.height
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: win.settingsRows

            header: Text {
                width: settingsList.width
                height: 30
                x: 14
                verticalAlignment: Text.AlignVCenter
                leftPadding: 14
                text: "Settings · click a switch, or ← → change the selected one"
                color: Theme.primary
                font.family: Theme.fontText
                font.weight: Theme.weightBold
                font.pixelSize: Theme.textSm
            }

            delegate: Rectangle {
                id: srow

                required property var modelData
                required property int index

                readonly property bool selected: srow.index === win.sIndex
                // read through Config.overrides so the row follows changes
                readonly property bool changed: Config.overrides[srow.modelData.key] !== undefined
                // settings that are only 0 or 1 get a switch instead of the number box
                readonly property bool toggle: srow.modelData.min === 0 && srow.modelData.max === 1 && srow.modelData.step === 1
                readonly property bool isOn: {
                    const o = Config.overrides;
                    return Number(Config.get(srow.modelData.key)) === 1;
                }
                readonly property string shown: {
                    const o = Config.overrides;
                    return Config.show(srow.modelData.key);
                }

                width: ListView.view.width
                height: 64
                radius: Theme.shapeXl
                color: srow.selected ? Theme.secondaryContainer : "transparent"

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durShort
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: win.sIndex = srow.index
                    onClicked: search.forceActiveFocus()
                }

                Column {
                    anchors {
                        left: parent.left
                        leftMargin: 18
                        right: controls.left
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 2

                    Text {
                        width: parent.width
                        text: srow.modelData.label
                        elide: Text.ElideRight
                        color: srow.selected ? Theme.cOnSecondaryContainer : Theme.cOnSurface
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textLg
                    }
                    Text {
                        width: parent.width
                        text: srow.modelData.desc
                        elide: Text.ElideRight
                        color: srow.selected ? Theme.cOnSecondaryContainer : Theme.cOnSurfaceVariant
                        opacity: 0.8
                        font.family: Theme.fontText
                        font.weight: Theme.weightText
                        font.pixelSize: Theme.textSm
                    }
                }

                Row {
                    id: controls
                    anchors {
                        right: parent.right
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 4

                    // back to the default, only when something was changed
                    IconButton {
                        visible: srow.changed
                        anchors.verticalCenter: parent.verticalCenter
                        size: 32
                        iconSize: 16
                        icon: String.fromCodePoint(0xF0450)
                        iconColor: Theme.cOnSurfaceVariant
                        onClicked: Config.reset(srow.modelData.key)
                    }

                    IconButton {
                        visible: !srow.toggle
                        anchors.verticalCenter: parent.verticalCenter
                        size: 32
                        iconSize: 16
                        icon: String.fromCodePoint(0xF0374)
                        iconColor: Theme.cOnSurface
                        color: Theme.surfaceContainerHighest
                        onClicked: Config.nudge(srow.modelData.key, -1)
                    }

                    // the switch for the 0 / 1 settings
                    Rectangle {
                        id: sw
                        visible: srow.toggle
                        anchors.verticalCenter: parent.verticalCenter
                        width: 52
                        height: 30
                        radius: 15
                        color: srow.isOn ? Theme.primary : Theme.surfaceContainerHighest
                        border.width: srow.isOn ? 0 : 2
                        border.color: Theme.outline

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.durShort
                            }
                        }

                        Rectangle {
                            width: srow.isOn ? 22 : 16
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: srow.isOn ? sw.width - width - 4 : 7
                            color: srow.isOn ? Theme.cOnPrimary : Theme.outline

                            Behavior on x {
                                NumberAnimation {
                                    duration: Theme.durShort
                                    easing.type: Easing.OutCubic
                                }
                            }
                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.durShort
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.set(srow.modelData.key, srow.isOn ? 0 : 1);
                                search.forceActiveFocus();
                            }
                        }
                    }

                    // the value; click to type one
                    Rectangle {
                        visible: !srow.toggle
                        anchors.verticalCenter: parent.verticalCenter
                        width: 96
                        height: 32
                        radius: 16
                        color: Theme.surfaceContainerHighest
                        border.width: valueInput.activeFocus ? 2 : 0
                        border.color: Theme.primary

                        TextInput {
                            id: valueInput
                            anchors {
                                left: parent.left
                                right: unitText.left
                                rightMargin: 3
                                verticalCenter: parent.verticalCenter
                            }
                            horizontalAlignment: Text.AlignRight
                            color: srow.changed ? Theme.primary : Theme.cOnSurface
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.cOnPrimary
                            font.family: Theme.fontText
                            font.weight: Theme.weightBold
                            font.pixelSize: Theme.textMd
                            inputMethodHints: Qt.ImhFormattedNumbersOnly
                            // shows the setting; typing replaces that, and the link comes
                            // back when the box loses focus
                            text: srow.shown
                            onActiveFocusChanged: {
                                if (activeFocus)
                                    valueInput.selectAll();
                                else
                                    valueInput.text = Qt.binding(() => srow.shown);
                            }
                            onAccepted: {
                                Config.set(srow.modelData.key, parseFloat(valueInput.text));
                                search.forceActiveFocus();
                            }
                            Keys.onEscapePressed: search.forceActiveFocus()
                        }

                        Text {
                            id: unitText
                            anchors {
                                right: parent.right
                                rightMargin: 12
                                verticalCenter: parent.verticalCenter
                            }
                            text: srow.modelData.unit
                            color: Theme.cOnSurfaceVariant
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textSm
                        }
                    }

                    IconButton {
                        visible: !srow.toggle
                        anchors.verticalCenter: parent.verticalCenter
                        size: 32
                        iconSize: 16
                        icon: String.fromCodePoint(0xF0415)
                        iconColor: Theme.cOnSurface
                        color: Theme.surfaceContainerHighest
                        onClicked: Config.nudge(srow.modelData.key, 1)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: win.settingsRows.length === 0
                text: "No setting matches “" + win.query.slice(9).trim() + "”"
                color: Theme.cOnSurfaceVariant
                font.family: Theme.fontText
                font.weight: Theme.weightText
                font.pixelSize: Theme.textMd
            }
        }

        // ---- clipboard info pane --------------------------------------------------
        Rectangle {
            id: detail
            visible: win.selClip !== null
            x: list.x + list.width + 12
            y: list.y
            width: panel.width - win.pad - x
            height: list.height
            radius: Theme.shapeXl
            color: Theme.surfaceContainer

            readonly property bool isImage: win.selClip !== null && win.selClip.kind === "image"
            readonly property string text: win.selClip !== null && !detail.isImage ? win.selClip.text : ""
            readonly property string kind: detail.isImage ? "Image" : /^https?:\/\/\S+$/.test(detail.text.trim()) ? "Link" : /^file:\/\/\S+$/.test(detail.text.trim()) ? "File" : "Text"

            // [label, value] rows under the preview
            readonly property var info: {
                if (win.selClip === null)
                    return [];
                const c = win.selClip;
                const r = [["Type", detail.kind]];
                if (c.kind === "image") {
                    if (preview.status === Image.Ready)
                        r.push(["Dimensions", preview.implicitWidth + " × " + preview.implicitHeight]);
                    if (c.size)
                        r.push(["Size", win.bytes(c.size)]);
                } else if (c.kind === "text" && typeof c.text === "string") {
                    const lines = c.text.split("\n").length;
                    r.push(["Size", win.bytes(Clipboard.byteLength(c.text))]);
                    r.push([lines > 1 ? "Lines" : "Characters", String(lines > 1 ? lines : c.text.length)]);
                }
                if (c.time)
                    r.push(["Copied", Qt.formatDateTime(new Date(c.time), "ddd d MMM yyyy, HH:mm")]);
                return r;
            }

            // preview: the picture, or the start of the text
            Item {
                id: previewBox
                x: 14
                y: 14
                width: parent.width - 28
                height: parent.height - infoColumn.height - 40
                clip: true

                Image {
                    id: preview
                    anchors.fill: parent
                    visible: detail.isImage
                    source: detail.isImage ? "file://" + win.selClip.path : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                }

                Text {
                    anchors.fill: parent
                    visible: !detail.isImage
                    text: detail.text.length > 1500 ? detail.text.slice(0, 1500) + "…" : detail.text
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    color: Theme.cOnSurface
                    font.family: "monospace"
                    font.pixelSize: Theme.textMd
                }
            }

            Rectangle {
                x: 0
                y: infoColumn.y - 12
                width: parent.width
                height: 1
                color: Theme.outlineVariant
            }

            Column {
                id: infoColumn
                x: 16
                y: parent.height - height - 14
                width: parent.width - 32
                spacing: 8

                Repeater {
                    model: detail.info

                    delegate: Item {
                        id: infoRow
                        required property var modelData
                        width: infoColumn.width
                        height: 20

                        Text {
                            text: infoRow.modelData[0]
                            color: Theme.cOnSurfaceVariant
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textMd
                        }
                        Text {
                            anchors.right: parent.right
                            text: infoRow.modelData[1]
                            color: Theme.cOnSurface
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textMd
                        }
                    }
                }
            }
        }

        // ---- right-click menu ---------------------------------------------------
        // a click anywhere else closes it
        MouseArea {
            anchors.fill: parent
            visible: win.menuItem !== null
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: win.closeMenu()
        }

        Rectangle {
            id: menuCard
            visible: win.menuItem !== null
            // kept inside the panel; a binding, so it is right once the menu has its size
            x: Math.max(8, Math.min(panel.width - menuCard.width - 8, win.menuX))
            y: Math.max(8, Math.min(panel.height - menuCard.height - 8, win.menuY))
            width: 220
            height: menuColumn.height + 12
            radius: Theme.shapeLg
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.outlineVariant

            Column {
                id: menuColumn
                x: 6
                y: 6
                width: parent.width - 12
                spacing: 2

                Repeater {
                    model: !win.menuItem ? [] : win.menuItem.clip !== null ? [
                        {
                            glyph: 0xF01B4,
                            text: "Delete from history",
                            act: "delclip"
                        },
                        {
                            glyph: 0xF05E9,
                            text: "Clear all history",
                            act: "clearclip"
                        }
                    ] : win.showHidden ? [
                        {
                            glyph: 0xF0208,
                            text: "Unhide",
                            act: "unhide"
                        }
                    ] : [
                        {
                            glyph: win.menuItem.fav ? 0xF04D2 : 0xF04CE,
                            text: win.menuItem.fav ? "Remove from favorites" : "Add to favorites",
                            act: "fav"
                        },
                        {
                            glyph: 0xF0209,
                            text: "Hide from launcher",
                            act: "hide"
                        }
                    ]

                    delegate: Rectangle {
                        id: menuRow
                        required property var modelData
                        width: menuColumn.width
                        height: 40
                        radius: Theme.shapeMd
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: Theme.cOnSurface
                            opacity: menuMouse.pressed ? 0.12 : menuMouse.containsMouse ? 0.08 : 0
                        }

                        Glyph {
                            x: 6
                            width: 32
                            height: parent.height
                            icon: String.fromCodePoint(menuRow.modelData.glyph)
                            color: Theme.cOnSurfaceVariant
                            size: 18
                        }
                        Text {
                            x: 42
                            anchors.verticalCenter: parent.verticalCenter
                            text: menuRow.modelData.text
                            color: Theme.cOnSurface
                            font.family: Theme.fontText
                            font.weight: Theme.weightText
                            font.pixelSize: Theme.textMd
                        }

                        MouseArea {
                            id: menuMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.menuAct(menuRow.modelData.act)
                        }
                    }
                }
            }
        }
    }
}
