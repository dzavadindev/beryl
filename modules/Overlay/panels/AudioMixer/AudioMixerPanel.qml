pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Services.Pipewire as PW

import QtQuick

import qs.services
import qs.config
import qs.components

Rectangle {
    id: root

    color: Appearance.colors.primary

    property string category: "playbacks"

    implicitHeight: layout.implicitHeight + Appearance.padding.md
    implicitWidth: layout.implicitWidth + Appearance.padding.md
    width: parent ? parent.width : implicitWidth
    height: parent ? parent.height : implicitHeight

    topLeftRadius: Appearance.rounding.normal
    bottomLeftRadius: Appearance.rounding.normal

    Column {
        id: layout

        spacing: Appearance.padding.sm

        anchors.centerIn: parent

        Row {
            id: tabs

            spacing: Appearance.padding.md

            anchors.horizontalCenter: parent.horizontalCenter

            AudioTab {
                id: playbacks
                name: "headphones"
                group: "playbacks"
            }

            AudioTab {
                id: apps
                name: "ad"
                group: "apps"
            }

            AudioTab {
                id: mics
                name: "mic"
                group: "mics"
            }
        }

        ListView {
            id: list

            clip: true

            model: root.category === "apps" ? groupsModel : root.category === "playbacks" ? sinksModel : micsModel
            delegate: root.category === "apps" ? groupDelegate : nodeDelegate
            spacing: Appearance.padding.xs / 2

            implicitHeight: Appearance.elementSize.audioMixer_listHeight
            implicitWidth: Appearance.elementSize.audioMixer_sliderWidth + Appearance.padding.sm * 2 + Appearance.font.size.lg * 2
            width: implicitWidth
        }
    }

    // --------------------------- MODELS AND COMPONENTS -----------------------------------

    ScriptModel {
        id: groupsModel
        // Primitive keys keep delegates alive when the service publishes new volume snapshots.
        values: AudioService.groups.map(group => group.key)
    }

    Component {
        id: nodeDelegate
        AudioElement {}
    }

    Component {
        id: groupDelegate
        GroupElement {}
    }

    ScriptModel {
        id: sinksModel
        values: AudioService.nodes.values.filter(n => n.audio && PW.PwNodeType.toString(n.type) === "AudioSink")
    }

    ScriptModel {
        id: micsModel
        values: AudioService.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)
    }

    component AudioElement: Rectangle {
        id: audio_element

        required property var modelData

        color: "transparent"
        implicitHeight: column.implicitHeight + Appearance.padding.xs / 2
        implicitWidth: volumeControl.implicitWidth
        width: list.width
        height: implicitHeight

        PW.PwObjectTracker {
            id: binder
            objects: [audio_element.modelData]
        }

        Column {
            id: column
            x: (parent.width - width) / 2

            MarqueeText {
                id: name

                maxWidth: volumeControl.implicitWidth

                text: AudioService.getNodeName(audio_element.modelData)
            }

            VolumeSlider {
                id: volumeControl

                node: audio_element.modelData
                category: root.category
                audio: audio_element.modelData.audio
            }
        }
    }

    component GroupElement: Item {
        id: groupElement

        required property string modelData
        property bool expanded: false
        readonly property var groupData: AudioService.groups.find(group => group.key === modelData) ?? null

        width: list.width
        implicitHeight: content.implicitHeight + Appearance.padding.xs / 2
        height: implicitHeight

        ScriptModel {
            id: streamModel
            values: groupElement.groupData ? groupElement.groupData.streams.map(stream => stream.id) : []
        }

        Column {
            id: content
            width: parent.width - Appearance.padding.md
            x: (parent.width - width) / 2
            spacing: Appearance.padding.xs / 2

            Item {
                id: header
                width: parent.width
                height: Appearance.font.size.lg + Appearance.padding.xs

                Item {
                    id: muteButton
                    anchors.left: parent.left
                    width: header.height
                    height: header.height

                    MaterialIcon {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        name: groupElement.groupData && (groupElement.groupData.muted || groupElement.groupData.volume === 0) ? "volume_off" : "volume_up"
                        size: Appearance.font.size.lg
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (groupElement.groupData)
                                AudioService.setGroupMuted(groupElement.modelData, !groupElement.groupData.muted);
                        }
                    }
                }

                Item {
                    anchors.left: muteButton.right
                    anchors.leftMargin: Appearance.padding.xs
                    anchors.right: expandButton.left
                    anchors.rightMargin: Appearance.padding.xs
                    height: header.height

                    Text {
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        text: groupElement.groupData ? groupElement.groupData.name + " (" + groupElement.groupData.streams.length + ")" : ""
                        color: Appearance.colors.secondary
                        font.pointSize: Appearance.font.size.sm
                        font.family: Appearance.font.family.mono
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: groupElement.expanded = !groupElement.expanded
                    }
                }

                Item {
                    id: expandButton
                    anchors.right: parent.right
                    width: header.height
                    height: header.height

                    MaterialIcon {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        name: groupElement.expanded ? "expand_less" : "expand_more"
                        size: Appearance.font.size.lg
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: groupElement.expanded = !groupElement.expanded
                    }
                }
            }

            VolumeSlider {
                id: groupControl
                width: parent.width
                trackWidth: parent.width
                externallyControlled: true
                value: groupElement.groupData ? groupElement.groupData.volume : 1
                onVolumeRequested: volume => AudioService.setGroupVolume(groupElement.modelData, volume)
            }

            Item {
                id: streamReveal
                width: parent.width
                height: groupElement.expanded ? streamContent.implicitHeight : 0
                clip: true
                visible: height > 0

                Behavior on height {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                Column {
                    id: streamContent
                    width: parent.width
                    spacing: Appearance.padding.xs / 2

                    Repeater {
                        model: streamModel

                        delegate: Item {
                            id: streamRow
                            required property int modelData
                            readonly property var streamData: groupElement.groupData
                                ? groupElement.groupData.streams.find(stream => stream.id === modelData) : null

                            width: parent.width
                            implicitHeight: streamDetails.height + Appearance.padding.xs / 2
                            height: implicitHeight

                            Item {
                                id: streamDetails
                                width: parent.width
                                anchors.horizontalCenter: parent.horizontalCenter
                                height: Math.max(streamTitle.implicitHeight, streamControl.implicitHeight)

                                MarqueeText {
                                    id: streamTitle
                                    maxWidth: streamDetails.width - streamControl.width - Appearance.padding.xs
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: streamRow.streamData ? AudioService.getNodeName(streamRow.streamData.node) : ""
                                    textColor: Appearance.colors.secondary
                                }

                                VolumeSlider {
                                    id: streamControl
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    trackWidth: 275
                                    trackThickness: 16
                                    externallyControlled: true
                                    value: streamRow.streamData ? streamRow.streamData.relativeVolume : 1
                                    onVolumeRequested: volume => AudioService.setStreamRelativeVolume(streamRow.modelData, volume)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component AudioTab: IconButton {
        id: tab

        required property string name
        required property string group

        property bool selected: root.category === group

        iconName: name

        mainColor: selected ? Appearance.colors.secondary : Appearance.colors.primary
        iconColor: selected ? Appearance.colors.primary : Appearance.colors.secondary

        onClicked: root.category = group
    }
}
