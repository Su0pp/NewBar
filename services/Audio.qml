pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs

// Sound over PipeWire: the default output and input, their volume and mute,
// and the lists of devices to pick from. Volume is 0..1.
Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    // real devices only: no application streams, nothing without audio
    readonly property var sinks: root.devices(true)
    readonly property var sources: root.devices(false)

    readonly property real volume: root.sink && root.sink.audio ? root.sink.audio.volume : 0
    readonly property bool muted: root.sink && root.sink.audio ? root.sink.audio.muted : false
    readonly property real micVolume: root.source && root.source.audio ? root.source.audio.volume : 0
    readonly property bool micMuted: root.source && root.source.audio ? root.source.audio.muted : false

    // applications currently playing sound (one stream each), for per-app volume
    readonly property var streams: root.playbackStreams()

    // how much one wheel notch changes the output volume
    readonly property real step: 0.02

    function devices(wantSink) {
        const out = [];
        for (const n of Pipewire.nodes.values) {
            if (n && n.audio && !n.isStream && n.isSink === wantSink)
                out.push(n);
        }
        return out;
    }

    // application playback streams. Recordings ("Stream/Input/Audio") are left out;
    // everything else that is a stream and carries audio is an app making sound.
    function playbackStreams() {
        const out = [];
        for (const n of Pipewire.nodes.values) {
            if (!n || !n.audio || !n.isStream)
                continue;
            const mc = n.properties ? String(n.properties["media.class"] || "") : "";
            if (mc.indexOf("Input") === -1)
                out.push(n);
        }
        return out;
    }

    // the app's own name ("Spotify"), else the stream's title, else the node's name
    function streamLabel(node) {
        const p = node && node.properties ? node.properties : {};
        return String(p["application.name"] || node.description || p["media.name"] || node.name || "Application");
    }

    // what the app is doing right now ("Throne.GOD"), when it says
    function streamDetail(node) {
        const p = node && node.properties ? node.properties : {};
        const m = String(p["media.name"] || "");
        return m === root.streamLabel(node) ? "" : m;
    }

    // icon file for an app stream, or "" when none can be found
    function streamIcon(node) {
        const p = node && node.properties ? node.properties : {};
        const name = String(p["application.icon-name"] || "");
        if (name !== "") {
            const found = Quickshell.iconPath(name, true);
            if (found !== "")
                return found;
        }
        const entry = DesktopEntries.heuristicLookup(String(p["application.name"] || p["application.process.binary"] || ""));
        if (entry && entry.icon) {
            const f = Quickshell.iconPath(entry.icon, true);
            if (f !== "")
                return f;
        }
        return "";
    }

    // "Family 17h/19h HD Audio Controller Analog Stereo" beats "alsa_output.pci-0000_00_1f.3..."
    function label(node) {
        if (!node)
            return "No device";
        return String(node.description || node.nickname || node.name || "Unknown device");
    }

    function clamp(v) {
        return Math.max(0, Math.min(1, v));
    }

    function setVolume(node, v) {
        if (node && node.audio)
            node.audio.volume = root.clamp(v);
    }

    function changeVolume(node, delta) {
        if (node && node.audio)
            node.audio.volume = root.clamp(node.audio.volume + delta);
    }

    function toggleMute(node) {
        if (node && node.audio)
            node.audio.muted = !node.audio.muted;
    }

    function setDefault(node, isSink) {
        if (!node)
            return;
        if (isSink)
            Pipewire.preferredDefaultAudioSink = node;
        else
            Pipewire.preferredDefaultAudioSource = node;
    }

    // glyph for an output at this volume
    function volumeGlyph(vol, mute) {
        if (mute || vol <= 0.001)
            return Theme.glyphVolumeMute;
        if (vol < 0.34)
            return Theme.glyphVolumeLow;
        if (vol < 0.67)
            return Theme.glyphVolumeMedium;
        return Theme.glyphVolumeHigh;
    }

    // A node only reports its volume, mute and properties once something tracks
    // it, so every node is tracked; the lists above then pick out the ones that
    // turn out to carry audio. (Tracking only the picked ones would never find any.)
    PwObjectTracker {
        objects: Pipewire.nodes.values
    }
}
