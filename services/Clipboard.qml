pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard history, newest first: text, and images (kept as files next to the
// history). wl-paste --watch runs a tiny
// command on every copy that prints the text as one line of hex, so multi-line
// text and odd characters arrive intact. The history is kept in a file only you
// can read, and survives restarts. Needs wl-clipboard.
Singleton {
    id: root

    readonly property string file: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar/clipboard.json"
    readonly property string imageDir: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/newbar/clipboard-images"
    readonly property int maxEntries: Config.clipboardMaxEntries
    // images take room on disk, so fewer of those are kept
    readonly property int maxImages: Config.clipboardMaxImages
    readonly property int maxLength: Config.clipboardMaxLength

    // each entry is { kind: "text", text, time } or { kind: "image", path, size, time };
    // time is when it was copied (ms since 1970), size is the picture file's bytes
    property var entries: []
    property bool _again: false

    // nothing to do: asking for Clipboard is what starts the watchers
    function start() {
    }

    // hex digits of UTF-8 bytes -> text
    function decode(hex) {
        // far longer than anything we keep: don't bother decoding
        if (hex.length > root.maxLength * 8)
            return "";
        const n = Math.floor(hex.length / 2);
        const b = [];
        for (let k = 0; k < n; k++)
            b.push(parseInt(hex.substr(k * 2, 2), 16));
        let out = "";
        let i = 0;
        while (i < n) {
            const c = b[i++];
            if (c < 0x80) {
                out += String.fromCharCode(c);
            } else if (c >= 0xC0 && c < 0xE0) {
                out += String.fromCharCode(((c & 0x1F) << 6) | (b[i++] & 0x3F));
            } else if (c >= 0xE0 && c < 0xF0) {
                out += String.fromCharCode(((c & 0x0F) << 12) | ((b[i++] & 0x3F) << 6) | (b[i++] & 0x3F));
            } else if (c >= 0xF0) {
                const cp = ((c & 0x07) << 18) | ((b[i++] & 0x3F) << 12) | ((b[i++] & 0x3F) << 6) | (b[i++] & 0x3F);
                out += String.fromCodePoint(cp);
            }
        }
        return out;
    }

    // size of a text in bytes, as UTF-8
    function byteLength(t) {
        let n = 0;
        if (typeof t !== "string")
            return 0;
        for (let i = 0; i < t.length; i++) {
            const c = t.charCodeAt(i);
            if (c < 0x80)
                n += 1;
            else if (c < 0x800)
                n += 2;
            else if (c >= 0xD800 && c < 0xDC00) {
                n += 4;
                i++;
            } else
                n += 3;
        }
        return n;
    }

    function key(e) {
        return e.kind === "image" ? "i:" + e.path : "t:" + e.text;
    }

    // swaps in a new list, deleting the files of images that dropped out of it
    function setEntries(list) {
        const keep = {};
        for (const e of list)
            keep[root.key(e)] = true;
        for (const e of root.entries)
            if (e.kind === "image" && !keep[root.key(e)])
                Quickshell.execDetached(["rm", "-f", e.path]);
        root.entries = list;
        root.save();
    }

    // a new copy goes to the top; copying something again moves it back up
    function addEntry(entry) {
        const k = root.key(entry);
        const e = root.entries.filter(x => root.key(x) !== k);
        entry.time = Date.now();
        e.unshift(entry);
        let images = 0;
        root.setEntries(e.filter(x => x.kind !== "image" || ++images <= root.maxImages).slice(0, root.maxEntries));
    }

    function add(text) {
        if (text.trim() === "" || text.length > root.maxLength)
            return;
        root.addEntry({
            kind: "text",
            text: text
        });
    }

    // the watcher prints "<path><tab><bytes>"
    function addImage(line) {
        const parts = line.split("\t");
        if (parts[0] !== "")
            root.addEntry({
                kind: "image",
                path: parts[0],
                size: parseInt(parts[1]) || 0
            });
    }

    function remove(entry) {
        const k = root.key(entry);
        root.setEntries(root.entries.filter(x => root.key(x) !== k));
    }

    function clear() {
        root.setEntries([]);
    }

    function save() {
        if (writer.running) {
            root._again = true;
            return;
        }
        writer.command = ["sh", "-c", "umask 077; mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"", "sh", root.file, JSON.stringify(root.entries)];
        writer.running = true;
    }

    Process {
        id: writer
        onExited: {
            if (root._again) {
                root._again = false;
                root.save();
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "sh", root.file]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    // older versions saved plain strings
                    if (Array.isArray(d) && root.entries.length === 0)
                        root.entries = d.map(x => typeof x === "string" ? {
                                kind: "text",
                                text: x
                            } : x).filter(x => x && (x.kind === "text" || x.kind === "image"));
                } catch (e) {
                    // no history yet
                }
            }
        }
    }

    Process {
        running: true
        command: ["wl-paste", "--type", "text", "--watch", "sh", "-c", "od -An -v -tx1 | tr -d ' \\n'; echo"]
        stdout: SplitParser {
            onRead: line => root.add(root.decode(line.trim()))
        }
    }

    // each copied image is saved under a hash of its bytes (so the same image is
    // stored once) and its path comes back as one line
    Process {
        running: true
        command: ["wl-paste", "--type", "image", "--watch", "sh", "-c", "d=$1; umask 077; mkdir -p \"$d\"; t=$(mktemp \"$d/.tmp.XXXXXX\"); cat > \"$t\"; if [ ! -s \"$t\" ]; then rm -f \"$t\"; exit 0; fi; f=\"$d/$(sha1sum < \"$t\" | cut -c1-20).img\"; mv -f \"$t\" \"$f\"; printf '%s\\t%s\\n' \"$f\" \"$(wc -c < \"$f\")\"", "sh", root.imageDir]
        stdout: SplitParser {
            onRead: line => root.addImage(line.replace(/[\r\n]+$/, ""))
        }
    }
}
