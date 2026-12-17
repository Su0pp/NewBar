pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Word lists for the launcher's anagram solver. All the work happens in other
// processes, so typing never waits for it:
//   - the first time it is asked, every plain word list in /usr/share/dict (Arch: the
//     `words` package) and in ~/.local/share/newbar/words or a "words" folder in the shell's own folder
//     (a list of your own language, or your own words, one per line) is boiled down to one sorted file of lowercase single words in
//     ~/.cache/newbar/words.txt (rebuilt when a source list is newer);
//   - every search then runs python3 (or awk) over that file.
Singleton {
    id: root

    property bool requested: false
    // the word file is ready
    property bool loaded: false
    property string file: ""
    property int count: 0

    // what the last search found: { letters, exact: [...], partial: [...] }
    property var result: ({
            letters: "",
            exact: [],
            partial: []
        })
    // the letters being searched for, and the ones waiting for it to finish
    property string running: ""
    property string queued: ""

    function load() {
        if (root.requested || prepare.running)
            return;
        root.requested = true;
        prepare.running = true;
    }

    // called when the launcher opens: the lists are checked again on the next search, so a
    // list added meanwhile is picked up without restarting the shell
    function refresh() {
        root.requested = false;
    }

    // "?" stands for any letter. Results arrive in `result`, tagged with the letters.
    function ask(letters) {
        const l = letters.toLowerCase();
        if (l === root.result.letters || l === root.running || !root.loaded)
            return;
        root.queued = l;
        root.next();
    }

    function next() {
        if (solver.running || root.queued === "")
            return;
        root.running = root.queued;
        root.queued = "";
        solver.command = ["sh", "-c", root.script, "sh", root.running, root.file];
        solver.running = true;
    }

    readonly property string script: [
        "if command -v python3 >/dev/null 2>&1; then",
        "exec python3 -c '",
        "import sys",
        "from collections import Counter",
        "t = sys.argv[1]",
        "wild = t.count(\"?\")",
        "have = Counter(c for c in t if c != \"?\" and c.isalpha())",
        "n = wild + sum(have.values())",
        "letters = set(have)",
        "for line in open(sys.argv[2], encoding=\"utf-8\"):",
        "    w = line.strip()",
        "    l = len(w)",
        "    if l > n or (l < 3 and l != n):",
        "        continue",
        "    if wild == 0 and not set(w) <= letters:",
        "        continue",
        "    if sum((Counter(w) - have).values()) <= wild:",
        "        print((\"E \" if l == n else \"P \") + w)",
        "' \"$1\" \"$2\"",
        "fi",
        // no python: awk (counts bytes with some awks, so accented letters may be missed)
        "exec awk -v t=\"$1\" 'BEGIN { n = length(t); for (i = 1; i <= n; i++) { c = substr(t, i, 1); if (c == \"?\") wild++; else have[c]++ } }",
        "{ w = $0; l = length(w); if (l > n || (l < 3 && l != n)) next; delete used; miss = 0; ok = 1;",
        "for (i = 1; i <= l; i++) { c = substr(w, i, 1); if (++used[c] > have[c] + 0 && ++miss > wild) { ok = 0; break } }",
        "if (ok) print (l == n ? \"E \" : \"P \") w }' \"$2\""
    ].join("\n")

    Process {
        id: prepare
        // lists are read from /usr/share/dict, ~/.local/share/newbar/words and a "words"
        // folder inside the shell's own folder
        command: ["sh", "-c", [
                "c=\"${XDG_CACHE_HOME:-$HOME/.cache}/newbar/words.txt\"",
                "d=\"${XDG_DATA_HOME:-$HOME/.local/share}/newbar/words\"",
                "s=\"$1\"",
                "mkdir -p \"$(dirname \"$c\")\"",
                // rebuilt whenever a list is added, removed or changed
                "sig=\"$(stat -L -c '%n %s %Y' /usr/share/dict/* \"$d\"/* \"$s\"/* 2>/dev/null | cksum)\"",
                "if [ ! -s \"$c\" ] || [ \"$(cat \"$c.sig\" 2>/dev/null)\" != \"$sig\" ]; then",
                "  { for f in /usr/share/dict/* \"$d\"/* \"$s\"/*; do [ -f \"$f\" ] && cat \"$f\" && echo; done; } 2>/dev/null | LC_ALL=C.UTF-8 grep -E '^[[:lower:]]{2,}$' | LC_ALL=C.UTF-8 sort -u > \"$c.tmp\" && mv \"$c.tmp\" \"$c\" && printf '%s' \"$sig\" > \"$c.sig\"",
                "fi",
                "printf '%s\\n%s\\n' \"$c\" \"$(wc -l < \"$c\" 2>/dev/null || echo 0)\""
            ].join("\n"), "sh", Quickshell.shellDir + "/words"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.split("\n");
                root.file = p[0].trim();
                root.count = parseInt(p[1]) || 0;
                root.loaded = true;
                // answers found with the old lists are stale
                root.result = {
                    letters: "",
                    exact: [],
                    partial: []
                };
                console.log("NewBar words: " + root.count + " words in " + root.file);
            }
        }
    }

    Process {
        id: solver
        stdout: StdioCollector {
            onStreamFinished: {
                const exact = [];
                const partial = [];
                for (const line of text.split("\n")) {
                    if (line.length < 3)
                        continue;
                    (line.charAt(0) === "E" ? exact : partial).push(line.slice(2));
                }
                exact.sort();
                partial.sort((a, b) => b.length - a.length || (a < b ? -1 : 1));
                root.result = {
                    letters: root.running,
                    exact: exact,
                    partial: partial
                };
                root.running = "";
                root.next();
            }
        }
    }

    // ---- fill in the blanks: "ra__g_r" -> ravager ---------------------------------------------
    // "_" (or "?" or ".") is a letter that is not known. Results arrive in `fillResult`.
    property var fillResult: ({
            pattern: "",
            words: []
        })
    property string fillRunning: ""
    property string fillQueued: ""

    // the pattern as a regular expression for grep: a letter stays, a blank is any character
    function _regex(pattern) {
        let out = "";
        for (const c of Array.from(pattern.toLowerCase())) {
            if (c === "_" || c === "?" || c === "." || c === "-" || c === "*" || c === "•")
                out += ".";
            else if (c.toLowerCase() !== c.toUpperCase())
                out += c;
        }
        return out;
    }

    function fill(pattern) {
        const re = root._regex(pattern);
        if (re === "" || !root.loaded || re === root.fillResult.pattern || re === root.fillRunning)
            return;
        root.fillQueued = re;
        root.fillNext();
    }

    function fillNext() {
        if (fillProc.running || root.fillQueued === "")
            return;
        root.fillRunning = root.fillQueued;
        root.fillQueued = "";
        fillProc.command = ["sh", "-c", "grep -E -- \"^$1$\" \"$2\" | head -80", "sh", root.fillRunning, root.file];
        fillProc.running = true;
    }

    Process {
        id: fillProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.fillResult = {
                    pattern: root.fillRunning,
                    words: text.split("\n").map(w => w.trim()).filter(w => w !== "")
                };
                root.fillRunning = "";
                root.fillNext();
            }
        }
    }
}
