import QtQuick

import qs.config
import qs.components
import qs.services

AnimatedColorRect {
    id: root

    readonly property bool active: OverlayManager.isActive(OverlayManager.panel.network)
    readonly property var wifi: NetworkService.connectedWifi

    color: active ? Appearance.colors.secondary : Appearance.colors.primary_light
    implicitWidth: content.implicitWidth + Appearance.padding.sm * 2
    implicitHeight: content.implicitHeight + Appearance.padding.sm

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: OverlayManager.toggle(OverlayManager.panel.network)
    }

    Row {
        id: content
        spacing: Appearance.padding.xs
        anchors.centerIn: parent

        MaterialIcon {
            name: root.wifi ? NetworkService.wifiIcon(root.wifi.signalStrength)
                            : NetworkService.connectedWired ? "lan" : "wifi_off"
            size: Appearance.font.size.md
            weight: Font.Bold
            color: root.active ? Appearance.colors.primary : Appearance.colors.secondary
        }

        Text {
            visible: root.wifi !== null
            anchors.verticalCenter: parent.verticalCenter
            text: root.wifi ? root.wifi.name : ""
            color: root.active ? Appearance.colors.primary : Appearance.colors.secondary
            font.pointSize: Appearance.font.size.sm
            font.family: Appearance.font.family.mono
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 170)
        }

        Rectangle {
            visible: root.wifi !== null && NetworkService.connectedWired
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: Appearance.font.size.md
            color: root.active ? Appearance.colors.primary : Appearance.colors.secondary
            opacity: 0.6
        }

        MaterialIcon {
            visible: root.wifi !== null && NetworkService.connectedWired
            name: "lan"
            size: Appearance.font.size.md
            weight: Font.Bold
            color: root.active ? Appearance.colors.primary : Appearance.colors.secondary
        }
    }
}
