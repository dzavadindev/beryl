pragma Singleton

import Quickshell
import Quickshell.Services.Pipewire as QSPW

import QtQuick
import QtQml.Models

Singleton {
    id: root

    readonly property VolumeState volumeState: VolumeState {}
    readonly property QSPW.PwNode defaultSink: QSPW.Pipewire.defaultAudioSink
    readonly property QSPW.PwNode defaultSource: QSPW.Pipewire.defaultAudioSource
    readonly property var nodes: QSPW.Pipewire.nodes
    readonly property var appStreamNodes: nodes.values.filter(n => n.audio && QSPW.PwNodeType.toString(n.type) === "AudioOutStream")

    property var groups: []
    // Group levels survive streams coming and going during this shell session.
    property var _groupStates: ({})
    property var _streamStates: ({})
    readonly property real volumeWriteEpsilon: 0.01

    onAppStreamNodesChanged: refreshGroups()

    property QSPW.PwObjectTracker appStreamTracker: QSPW.PwObjectTracker {
        objects: root.appStreamNodes
    }

    Instantiator {
        model: root.appStreamNodes

        delegate: QtObject {
            id: streamObserver
            required property var modelData

            property Connections nodeWatcher: Connections {
                target: streamObserver.modelData
                function onReadyChanged() { root.refreshGroups(); }
                function onPropertiesChanged() { root.refreshGroups(); }
            }

            property Connections audioWatcher: Connections {
                target: streamObserver.modelData.audio
                function onVolumeChanged() { root.onStreamVolumeChanged(streamObserver.modelData); }
            }
        }
    }

    Timer {
        id: streamWriteConfirmation
        interval: 500
        onTriggered: root.reconcileStreamVolumes()
    }

    property string volumeIcon: volumeState.mute
    property int volume: Math.round(defaultSink.audio.volume * 100)
    property bool isMuted: volume == 0 | defaultSink.audio.muted

    // Bind the defaultSink prop to get access to all props
    property var pw: QSPW.PwObjectTracker {
        objects: [root.defaultSink]
    }

    // Triggers every time the sink changes (plug/unplug headphones)
    onDefaultSinkChanged: () => updateAudioVolume()

    Connections {
        target: root.defaultSink.audio
        function onMutedChanged() {
            root.updateAudioVolume();
        }
        function onVolumeChanged() {
            root.updateAudioVolume();
        }
    }

    function getNodeName(node: QSPW.PwNode): string {
        if (node.nickname)
            return node.nickname;
        if (node.description)
            return node.description;
        return node.name;
    }

    function isDefaultNode(node: QSPW.PwNode, category: string): bool {
        if (!node)
            return false;

        if (category === "playbacks")
            return !!defaultSink && defaultSink.id === node.id;

        if (category === "mics")
            return !!defaultSource && defaultSource.id === node.id;

        return false;
    }

    function setPreferredDefault(node: QSPW.PwNode, category: string) {
        if (!node)
            return;

        if (category === "playbacks") {
            if (isDefaultNode(node, category))
                return;
            QSPW.Pipewire.preferredDefaultAudioSink = node;
            return;
        }

        if (category === "mics") {
            if (isDefaultNode(node, category))
                return;
            QSPW.Pipewire.preferredDefaultAudioSource = node;
        }
    }

    function clampLevel(value: real): real {
        return Math.max(0, Math.min(1, value));
    }

    function appKey(node: QSPW.PwNode): string {
        const props = node.properties || {};
        for (const field of ["application.id", "application.process.binary", "application.name"]) {
            const value = String(props[field] || "").trim();
            if (value)
                return field + ":" + value;
        }
        // Unknown streams must not be grouped just because their names coincide.
        return "node:" + node.id;
    }

    function appName(node: QSPW.PwNode): string {
        const props = node.properties || {};
        return String(props["application.name"] || props["application.id"] || getNodeName(node));
    }

    function refreshGroups() {
        const active = {};
        const added = [];

        for (const node of appStreamNodes) {
            if (!node.ready || !node.audio)
                continue;

            const key = appKey(node);
            if (!_groupStates[key])
                _groupStates[key] = { volume: 1, name: appName(node), muted: false };
            else
                _groupStates[key].name = appName(node);

            let stream = _streamStates[node.id];
            if (!stream || stream.node !== node) {
                stream = {
                    node: node,
                    key: key,
                    relativeVolume: clampLevel(node.audio.volume),
                    expectedVolume: -1,
                    awaitingConfirmation: false,
                    recentWrites: []
                };
                _streamStates[node.id] = stream;
                added.push(stream);
            } else if (stream.key !== key) {
                stream.key = key;
                added.push(stream);
            }
            active[node.id] = true;
        }

        for (const id of Object.keys(_streamStates)) {
            if (!active[id])
                delete _streamStates[id];
        }

        publishGroups();
        for (const stream of added)
            applyStreamVolume(stream);
    }

    function publishGroups() {
        const grouped = {};
        for (const node of appStreamNodes) {
            const stream = _streamStates[node.id];
            if (!stream || stream.node !== node)
                continue;

            if (!grouped[stream.key]) {
                const level = _groupStates[stream.key];
                grouped[stream.key] = { key: stream.key, name: level.name, volume: level.volume, muted: level.muted, streams: [] };
            }
            grouped[stream.key].streams.push({ id: node.id, node: node, relativeVolume: stream.relativeVolume });
        }
        groups = Object.values(grouped);
    }

    function setGroupVolume(key: string, value: real) {
        const level = _groupStates[key];
        if (!level)
            return;

        level.volume = clampLevel(value);
        publishGroups();
        for (const stream of Object.values(_streamStates)) {
            if (stream.key === key)
                applyStreamVolume(stream);
        }
    }

    function setGroupMuted(key: string, muted: bool) {
        const group = _groupStates[key];
        if (!group || group.muted === muted)
            return;

        group.muted = muted;
        publishGroups();
        for (const stream of Object.values(_streamStates)) {
            if (stream.key === key)
                applyStreamVolume(stream);
        }
    }

    function setStreamRelativeVolume(id: int, value: real) {
        const stream = _streamStates[id];
        if (!stream)
            return;

        stream.relativeVolume = clampLevel(value);
        publishGroups();
        applyStreamVolume(stream);
    }

    function applyStreamVolume(stream, force = false) {
        const group = _groupStates[stream.key];
        const target = group.muted ? 0 : group.volume * stream.relativeVolume;
        if (!stream.node.audio || (!force && stream.awaitingConfirmation && Math.abs(stream.expectedVolume - target) < volumeWriteEpsilon)
                || Math.abs(stream.node.audio.volume - target) < volumeWriteEpsilon)
            return;

        stream.expectedVolume = target;
        stream.awaitingConfirmation = true;
        const now = Date.now();
        stream.recentWrites = stream.recentWrites.filter(write => now - write.at < 1000);
        stream.recentWrites.push({ volume: target, at: now });
        stream.node.audio.volume = target;
        streamWriteConfirmation.restart();
    }

    function onStreamVolumeChanged(node: QSPW.PwNode) {
        const stream = _streamStates[node.id];
        if (!stream || stream.node !== node || !node.audio)
            return;

        const reported = clampLevel(node.audio.volume);
        const now = Date.now();
        stream.recentWrites = stream.recentWrites.filter(write => now - write.at < 1000);
        if (stream.recentWrites.some(write => Math.abs(write.volume - reported) < volumeWriteEpsilon)) {
            if (Math.abs(stream.expectedVolume - reported) < volumeWriteEpsilon)
                stream.awaitingConfirmation = false;
            else
                applyStreamVolume(stream, true);
            return;
        }
        const group = _groupStates[stream.key];
        if (Math.abs(reported - (group.muted ? 0 : group.volume * stream.relativeVolume)) < volumeWriteEpsilon)
            return;

        // A value we did not write is an application request, even if a previous
        // group write has not been confirmed yet. Re-apply the cap immediately.
        stream.awaitingConfirmation = false;
        stream.relativeVolume = reported;
        publishGroups();
        applyStreamVolume(stream);
    }

    function reconcileStreamVolumes() {
        for (const stream of Object.values(_streamStates)) {
            if (!stream.awaitingConfirmation)
                continue;

            stream.awaitingConfirmation = false;
            const reported = clampLevel(stream.node.audio.volume);
            if (Math.abs(reported - stream.expectedVolume) < volumeWriteEpsilon)
                continue;

            // A late response to an earlier write must not become a new relative level.
            if (stream.recentWrites.some(write => Math.abs(write.volume - reported) < volumeWriteEpsilon))
                applyStreamVolume(stream);
            else
                onStreamVolumeChanged(stream.node);
        }
    }

    function updateAudioVolume() {
        const volume = root.volume;

        if (isMuted) {
            volumeIcon = volumeState.mute;
            return;
        }

        if (volume > 50) {
            volumeIcon = volumeState.high;
            return;
        }

        if (volume > 1) {
            volumeIcon = volumeState.mid;
            return;
        }
    }

    component VolumeState: QtObject {
        readonly property string high: "volume_up"
        readonly property string mid: "volume_down"
        readonly property string mute: "no_sound"
    }
}
