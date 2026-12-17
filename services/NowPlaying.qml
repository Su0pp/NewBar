pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// What is playing, and when the song changes. Only players on the allow-list
// count, so a random browser tab with a video never pops anything up.
Singleton {
    id: root

    // matched case-insensitively against each player's identity, desktop entry
    // and D-Bus name, browsers are left out on purpose: their media comes in through the Plasma Browser
    // Integration addon, which reports it in full
    readonly property var allowedKeys: ["spotify", "kopuz", "kaiku", "splayer", "plasma-browser-integration"]

    function isAllowed(p) {
        const hay = ((p.identity || "") + " " + (p.desktopEntry || "") + " " + (p.dbusName || "")).toLowerCase();
        for (let i = 0; i < root.allowedKeys.length; i++) {
            if (hay.indexOf(root.allowedKeys[i]) !== -1)
                return true;
        }
        return false;
    }

    readonly property var players: Mpris.players.values.filter(p => root.isAllowed(p))

    // the player picked in the media panel ("" = follow whichever is playing)
    property string pinnedName: ""

    // the picked player while it is still there, else the one that is playing,
    // else the first allowed one
    readonly property var active: {
        const list = root.players;
        if (root.pinnedName !== "") {
            for (let i = 0; i < list.length; i++) {
                if (list[i].dbusName === root.pinnedName)
                    return list[i];
            }
        }
        for (let i = 0; i < list.length; i++) {
            if (list[i].isPlaying)
                return list[i];
        }
        return list.length > 0 ? list[0] : null;
    }

    readonly property string title: root.active ? (root.active.trackTitle || "") : ""
    readonly property string artist: root.active ? (root.active.trackArtist || "") : ""
    readonly property string album: root.active ? (root.active.trackAlbum || "") : ""
    readonly property string artUrl: root.active ? (root.active.trackArtUrl || "") : ""
    readonly property bool canPrevious: root.active ? root.active.canGoPrevious : false
    readonly property bool canNext: root.active ? root.active.canGoNext : false
    readonly property bool canToggle: root.active ? root.active.canTogglePlaying : false
    readonly property bool playing: root.active ? root.active.isPlaying : false
    readonly property real position: root.active ? root.active.position : 0
    readonly property real length: root.active ? root.active.length : 0
    readonly property bool canSeek: root.active ? (root.active.canSeek && root.active.positionSupported) : false
    readonly property bool shuffleSupported: root.active ? root.active.shuffleSupported : false
    readonly property bool shuffle: root.active ? root.active.shuffle : false
    readonly property bool loopSupported: root.active ? root.active.loopSupported : false
    // "none", "playlist" (repeat all) or "track" (repeat one)
    readonly property string loopMode: {
        const p = root.active;
        if (!p || !p.loopSupported)
            return "none";
        if (p.loopState === MprisLoopState.Track)
            return "track";
        if (p.loopState === MprisLoopState.Playlist)
            return "playlist";
        return "none";
    }

    // emitted once per new song, after the metadata has settled
    signal songChanged

    property string _lastKey: ""

    // players update title, artist and art one after another, so wait a
    // moment and read them all together
    Timer {
        id: settle
        interval: 400
        onTriggered: root._check()
    }

    function _check() {
        const p = root.active;
        if (!p || !p.isPlaying || !p.trackTitle)
            return;
        const key = p.dbusName + "|" + p.trackTitle + "|" + p.trackArtist;
        if (key === root._lastKey)
            return;
        root._lastKey = key;
        root.songChanged();
    }

    Connections {
        target: root.active
        ignoreUnknownSignals: true

        function onTrackTitleChanged() {
            settle.restart();
        }
        function onTrackArtistChanged() {
            settle.restart();
        }
        function onIsPlayingChanged() {
            settle.restart();
        }
    }

    function togglePlaying() {
        if (root.canToggle)
            root.active.togglePlaying();
    }

    function next() {
        if (root.canNext)
            root.active.next();
    }

    function previous() {
        if (root.canPrevious)
            root.active.previous();
    }

    // MPRIS does not push position updates, so whoever shows a progress bar
    // calls this on a timer
    function refreshPosition() {
        if (root.active)
            root.active.positionChanged();
    }

    function seekTo(sec) {
        if (!root.canSeek)
            return;
        root.active.position = Math.max(0, Math.min(root.length, sec));
    }

    function toggleShuffle() {
        if (root.shuffleSupported)
            root.active.shuffle = !root.active.shuffle;
    }

    // off -> repeat all -> repeat one -> off
    function cycleLoop() {
        if (!root.loopSupported)
            return;
        if (root.loopMode === "none")
            root.active.loopState = MprisLoopState.Playlist;
        else if (root.loopMode === "playlist")
            root.active.loopState = MprisLoopState.Track;
        else
            root.active.loopState = MprisLoopState.None;
    }

    // pick which allowed player the widget shows and controls
    function selectPlayer(name) {
        root.pinnedName = name;
    }
}
