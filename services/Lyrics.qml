pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Kaiku's lyrics, through `kaiku --ctl`:
//   watch lyrics  prints all the lyrics as one line of JSON whenever other lyrics are
//                 loaded (a new song, a fetch finishing, an edit):
//                 {source, status, synced, wordSynced, lines: [{t, text, words: [{t, text}]}]}
//   watch status  prints the player state at every change, with lyricIndex (the line
//                 being sung) and lyricWord (the word in it), which drive the highlight.
// Both run only while Kaiku has a player on the bus, so nothing is polled and nothing
// is spawned when Kaiku is closed.
Singleton {
    id: root

    function isKaiku(p) {
        return ((p.identity || "") + " " + (p.desktopEntry || "") + " " + (p.dbusName || "")).toLowerCase().indexOf("kaiku") !== -1;
    }

    readonly property bool kaikuRunning: NowPlaying.players.some(p => root.isKaiku(p))
    // the panel follows the player the media widgets are showing
    readonly property bool kaikuActive: NowPlaying.active !== null && root.isKaiku(NowPlaying.active)

    // ---- the lyrics of the current song ---------------------------------------
    property var lines: []
    // timed per line / per word; plain (unsynced) lyrics have neither
    property bool synced: false
    property bool wordSynced: false
    // "lyricsfile" when they come from a .lyricsfile.yaml next to the song
    property string source: ""

    // ---- where the song is in them -----------------------------------------------
    // -1: before the first line, or no timing
    property int index: -1
    property int word: -1

    // the line being sung, "" when there is none to show (no timing, before the first line, no Kaiku)
    readonly property string lineText: root.available && root.synced && root.index >= 0 && root.index < root.lines.length ? root.lines[root.index].text.trim() : ""

    // the same line as rich text with the words sung so far lit, for the small players
    // ("" when the lyrics carry no word timings)
    readonly property bool lineWordLit: root.available && root.synced && root.wordSynced && root.index >= 0 && root.index < root.lines.length && root.lines[root.index].words.length > 0
    readonly property string lineRich: root.richWith(Theme.primary)

    // the same, with the lit words in the given colour
    function richWith(litColor) {
        if (!root.lineWordLit)
            return "";
        const words = root.lines[root.index].words;
        const sep = words.some(w => /\s/.test(w.text)) ? "" : " ";
        const lit = String(litColor);
        const dim = String(Theme.cOnSurfaceVariant);
        let out = "";
        for (let i = 0; i < words.length; i++) {
            const t = words[i].text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
            out += '<font color="' + (i <= root.word ? lit : dim) + '">' + t + '</font>' + (i < words.length - 1 ? sep : "");
        }
        return out;
    }

    // worth showing a panel for: Kaiku is the player and it has lyrics for this song
    readonly property bool available: root.kaikuActive && root.lines.length > 0

    // nothing to do: asking for Lyrics is what starts the watching
    function start() {
    }

    function _lyrics(text) {
        let d;
        try {
            d = JSON.parse(text);
        } catch (e) {
            return;
        }
        const list = d && Array.isArray(d.lines) ? d.lines : [];
        root.lines = list.map(l => ({
                    t: Number(l.t) || 0,
                    text: String(l.text || ""),
                    words: Array.isArray(l.words) ? l.words.map(w => ({
                                t: Number(w.t) || 0,
                                text: String(w.text || "")
                            })) : []
                }));
        root.synced = !!(d && d.synced);
        root.wordSynced = !!(d && d.wordSynced);
        root.source = String((d && d.source) || "");
        // the status that follows says where the song is
        root.index = -1;
        root.word = -1;
    }

    function _status(text) {
        let s;
        try {
            s = JSON.parse(text);
        } catch (e) {
            return;
        }
        if (!s || s.running === false)
            return;
        const i = typeof s.lyricIndex === "number" ? s.lyricIndex : -1;
        const w = typeof s.lyricWord === "number" ? s.lyricWord : -1;
        // status arrives on every tick: only act on a change
        if (i !== root.index)
            root.index = i;
        if (w !== root.word)
            root.word = w;
    }

    // `watch status` does not report every word change, so while a word-synced song plays the
    // position is read from the player and matched against the word timings here
    function _tick() {
        const p = NowPlaying.active;
        if (!p || !root.synced || root.lines.length === 0)
            return;
        p.positionChanged();
        const pos = p.position * 1000;
        let li = -1;
        for (let i = 0; i < root.lines.length; i++) {
            if (root.lines[i].t <= pos)
                li = i;
            else
                break;
        }
        let wi = -1;
        if (li >= 0 && root.wordSynced) {
            const ws = root.lines[li].words;
            for (let j = 0; j < ws.length; j++) {
                if (ws[j].t <= pos)
                    wi = j;
                else
                    break;
            }
        }
        if (li !== root.index)
            root.index = li;
        if (wi !== root.word)
            root.word = wi;
    }

    Timer {
        interval: 80
        repeat: true
        running: root.available && root.wordSynced && NowPlaying.active !== null && NowPlaying.active.isPlaying
        onTriggered: root._tick()
    }

    function _sync() {
        lyricsWatcher.running = root.kaikuRunning;
        statusWatcher.running = root.kaikuRunning;
        if (!root.kaikuRunning) {
            root.lines = [];
            root.index = -1;
            root.word = -1;
        }
    }

    onKaikuRunningChanged: root._sync()
    Component.onCompleted: root._sync()

    Process {
        id: lyricsWatcher
        command: ["kaiku", "--ctl", "watch", "lyrics"]
        stdout: SplitParser {
            onRead: line => root._lyrics(line)
        }
        // they end with the connection if Kaiku restarts or closes: start again
        onExited: restart.start()
    }

    Process {
        id: statusWatcher
        command: ["kaiku", "--ctl", "watch", "status"]
        stdout: SplitParser {
            onRead: line => root._status(line)
        }
        onExited: restart.start()
    }

    Timer {
        id: restart
        interval: 2000
        onTriggered: {
            if (!root.kaikuRunning)
                return;
            if (!lyricsWatcher.running)
                lyricsWatcher.running = true;
            if (!statusWatcher.running)
                statusWatcher.running = true;
        }
    }
}
