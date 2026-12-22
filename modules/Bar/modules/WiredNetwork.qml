import QtQuick

import qs.config
import qs.components
import qs.services

AnimatedColorRect {
    id: root

    readonly property bool active: OverlayManager.isActive(OverlayManager.panel.network)

    visible: NetworkService.connectedWired
    color: active ? Appearance.colors.secondary : Appearance.colors.primary_light
    implicitWidth: icon.implicitWidth + Appearance.padding.sm * 2
    implicitHeight: icon.implicitHeight + Appearance.padding.sm

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: OverlayManager.toggle(OverlayManager.panel.network)
    }

    MaterialIcon {
        id: icon
        anchors.centerIn: parent
        name: "lan"
        size: Appearance.font.size.md
        weight: Font.Bold
        color: root.active ? Appearance.colors.primary : Appearance.colors.secondary
    }
}
