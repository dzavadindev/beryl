pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Networking
import QtQuick

import qs.config
import qs.components
import qs.services

Rectangle {
    id: root

    property Item focusedPasswordInput: null
    readonly property bool passwordFocused: focusedPasswordInput !== null && focusedPasswordInput.activeFocus
    property var expandedNetwork: null

    Connections {
        target: NetworkService

        function onErrorNetworkChanged() {
            if (NetworkService.errorNetwork)
                root.expandedNetwork = NetworkService.errorNetwork;
        }

        function onPendingNetworkChanged() {
            if (!NetworkService.pendingNetwork && !NetworkService.errorNetwork)
                root.expandedNetwork = null;
        }
    }

    implicitWidth: Appearance.elementSize.networkPanelWidth
    implicitHeight: Appearance.elementSize.networkPanelHeight
    width: parent ? parent.width : implicitWidth
    height: parent ? parent.height : implicitHeight
    color: Appearance.colors.primary
    topLeftRadius: Appearance.rounding.normal
    bottomLeftRadius: Appearance.rounding.normal

    Flickable {
        id: list
        anchors.fill: parent
        anchors.margins: Appearance.padding.md
        contentHeight: sections.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: sections
            width: list.width
            spacing: Appearance.padding.sm

            NetworkSection {
                title: "Connected"
                entries: NetworkService.connectedNetworks
            }

            NetworkSection {
                title: "Recognized"
                entries: NetworkService.knownNetworks
                divider: true
                allowForget: true
            }

            NetworkSection {
                title: "Unrecognized"
                entries: NetworkService.unknownNetworks
                divider: true
            }

            Text {
                visible: NetworkService.networks.length === 0
                text: "No networks available"
                color: Appearance.colors.secondary
                font.family: Appearance.font.family.mono
                font.pointSize: Appearance.font.size.sm
            }
        }
    }

    component NetworkSection: Column {
        id: section

        required property string title
        required property var entries
        property bool divider: false
        property bool allowForget: false

        width: parent.width
        spacing: Appearance.padding.xs
        visible: entries.length > 0

        Rectangle {
            visible: section.divider
            width: parent.width
            height: 1
            color: Appearance.colors.secondary
            opacity: 0.25
        }

        Text {
            text: section.title
            color: Appearance.colors.secondary
            opacity: 0.7
            font.family: Appearance.font.family.mono
            font.pointSize: Appearance.font.size.sm
        }

        Repeater {
            model: ScriptModel { values: section.entries }
            delegate: NetworkRow {
                width: section.width
                allowForget: section.allowForget
            }
        }
    }

    component NetworkRow: Item {
        id: row

        required property var modelData
        property bool allowForget: false
        readonly property bool pending: NetworkService.pendingNetwork === modelData
        readonly property bool failed: NetworkService.errorNetwork === modelData
        readonly property bool personal: NetworkService.isPersonal(modelData)
        readonly property bool unsupported: !modelData.connected && !modelData.known
                                            && NetworkService.needsPassword(modelData) && !personal
        readonly property bool showPrompt: !failed && !pending && personal
                                           && (!modelData.known || NetworkService.promptNetwork === modelData)
        readonly property bool expanded: root.expandedNetwork === modelData

        implicitHeight: header.height + reveal.height
        height: implicitHeight

        function focusPrompt() {
            Qt.callLater(() => {
                if (row.expanded && row.showPrompt)
                    passwordInput.forceActiveFocus();
            });
        }

        onShowPromptChanged: {
            if (showPrompt && expanded)
                focusPrompt();
        }
        onExpandedChanged: {
            if (expanded && showPrompt)
                focusPrompt();
        }

        Item {
            id: header
            width: parent.width
            height: Appearance.font.size.lg + Appearance.padding.sm

            MaterialIcon {
                id: networkIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                name: row.modelData.device.type === DeviceType.Wired ? "lan"
                      : NetworkService.wifiIcon(row.modelData.signalStrength)
                size: Appearance.font.size.md
                color: Appearance.colors.secondary
            }

            Text {
                anchors.left: networkIcon.right
                anchors.leftMargin: Appearance.padding.xs
                anchors.right: status.left
                anchors.rightMargin: Appearance.padding.xs
                anchors.verticalCenter: parent.verticalCenter
                text: NetworkService.displayName(row.modelData)
                elide: Text.ElideRight
                color: Appearance.colors.secondary
                font.family: Appearance.font.family.mono
                font.pointSize: Appearance.font.size.sm
            }

            Item {
                id: status
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: row.pending || NetworkService.needsPassword(row.modelData) ? Appearance.font.size.md + 4 : 0
                height: header.height

                MaterialIcon {
                    anchors.centerIn: parent
                    name: "encrypted"
                    size: Appearance.font.size.md
                    visible: !row.pending && NetworkService.needsPassword(row.modelData)
                }

                MaterialIcon {
                    id: spinner
                    anchors.centerIn: parent
                    name: "progress_activity"
                    size: Appearance.font.size.md
                    visible: row.pending

                    NumberAnimation on rotation {
                        running: spinner.visible
                        from: 0
                        to: 360
                        duration: 900
                        loops: Animation.Infinite
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (row.pending)
                        return;
                    if (row.expanded) {
                        root.expandedNetwork = null;
                        if (NetworkService.promptNetwork === row.modelData)
                            NetworkService.promptNetwork = null;
                    } else {
                        if (NetworkService.promptNetwork && NetworkService.promptNetwork !== row.modelData)
                            NetworkService.promptNetwork = null;
                        if (NetworkService.errorNetwork && NetworkService.errorNetwork !== row.modelData)
                            NetworkService.errorNetwork = null;
                        root.expandedNetwork = row.modelData;
                    }
                }
            }
        }

        Item {
            id: reveal
            y: header.height
            width: parent.width
            height: row.expanded ? Appearance.padding.xs + action.height : 0
            clip: true
            visible: height > 0

            Behavior on height {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            Item {
                id: action
                readonly property int buttonHeight: 36

                y: Appearance.padding.xs
                width: parent.width
                height: row.failed || row.unsupported
                        ? Math.max(buttonHeight, errorText.implicitHeight + Appearance.padding.xs * 2)
                        : buttonHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.rightMargin: row.allowForget ? forgetButton.width + Appearance.padding.xs : 0
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.primary_light
                    opacity: !row.failed && !row.showPrompt && !row.unsupported ? 1 : 0
                    visible: opacity > 0

                    Behavior on opacity { NumberAnimation { duration: 180 } }

                    Text {
                        anchors.centerIn: parent
                        text: row.pending ? row.modelData.connected ? "Disconnecting…" : "Connecting…"
                                          : row.modelData.connected ? "Disconnect" : "Connect"
                        color: Appearance.colors.secondary
                        font.family: Appearance.font.family.mono
                        font.pointSize: Appearance.font.size.sm
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !row.pending && !row.failed && !row.showPrompt && !row.unsupported
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (row.modelData.connected)
                                NetworkService.disconnectNetwork(row.modelData);
                            else
                                NetworkService.connectNetwork(row.modelData);
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.rightMargin: row.allowForget ? forgetButton.width + Appearance.padding.xs : 0
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.primary_light
                    opacity: row.showPrompt ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: Appearance.padding.sm
                        anchors.rightMargin: Appearance.padding.sm
                        verticalAlignment: Text.AlignVCenter
                        text: "Password (press Enter)"
                        visible: passwordInput.text.length === 0
                        color: Appearance.colors.secondary
                        opacity: 0.5
                        font.family: Appearance.font.family.mono
                        font.pointSize: Appearance.font.size.sm
                    }

                    TextInput {
                        id: passwordInput
                        anchors.fill: parent
                        anchors.leftMargin: Appearance.padding.sm
                        anchors.rightMargin: Appearance.padding.sm
                        verticalAlignment: TextInput.AlignVCenter
                        color: Appearance.colors.secondary
                        font.family: Appearance.font.family.mono
                        font.pointSize: Appearance.font.size.sm
                        echoMode: TextInput.Password
                        enabled: row.showPrompt && row.expanded
                        clip: true
                        onActiveFocusChanged: {
                            if (activeFocus)
                                root.focusedPasswordInput = passwordInput;
                            else if (root.focusedPasswordInput === passwordInput)
                                root.focusedPasswordInput = null;
                        }
                        onAccepted: {
                            if (text.length === 0)
                                return;
                            const password = text;
                            text = "";
                            root.expandedNetwork = null;
                            focus = false;
                            NetworkService.connectNetwork(row.modelData, password);
                        }
                    }
                }

                Text {
                    id: errorText
                    anchors.fill: parent
                    anchors.rightMargin: row.allowForget ? forgetButton.width + Appearance.padding.xs : 0
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: row.failed ? NetworkService.errorMessage : row.unsupported
                          ? "Set up this network with nmcli" : ""
                    color: Appearance.colors.secondary
                    font.family: Appearance.font.family.mono
                    font.pointSize: Appearance.font.size.sm
                    opacity: row.failed || row.unsupported ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }

                Rectangle {
                    id: forgetButton
                    visible: row.allowForget && opacity > 0
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: action.buttonHeight
                    height: action.buttonHeight
                    radius: width / 2
                    color: Appearance.colors.primary_light
                    opacity: row.failed ? 0 : NetworkService.pendingNetwork ? 0.5 : 1
                    Behavior on opacity { NumberAnimation { duration: 180 } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        name: "delete"
                        size: Appearance.font.size.md
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !row.failed && NetworkService.pendingNetwork === null
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (NetworkService.promptNetwork === row.modelData)
                                NetworkService.promptNetwork = null;
                            if (NetworkService.errorNetwork === row.modelData)
                                NetworkService.errorNetwork = null;
                            root.expandedNetwork = null;
                            row.modelData.forget();
                        }
                    }
                }
            }
        }
    }
}
