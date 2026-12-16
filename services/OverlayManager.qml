pragma Singleton

import Quickshell
import Quickshell.Io

import QtQuick

Singleton {
    id: root

    readonly property Panel panel: Panel {}
    property string activePanelId: ""
    readonly property bool isOpen: activePanelId !== ""

    signal activeChanged(string oldId, string newId)

    IpcHandler {
        target: "overlay"

        function togglePanel(id: string) {
            root.open(id);
        }
    }

    function isActive(id: string): bool {
        return activePanelId === id;
    }

    function open(id: string) {
        if (!isKnownPanel(id)) {
            console.log(`ERROR: Unknown OverlayManager panel id: ${id}`);
            return;
        }

        if (activePanelId === id) {
            closeAll();
            return;
        }

        const oldId = activePanelId;
        activePanelId = id;
        activeChanged(oldId, id);
    }

    function toggle(id: string) {
        open(id);
    }

    function closeAll() {
        if (!isOpen)
            return;

        const oldId = activePanelId;
        activePanelId = "";
        activeChanged(oldId, "");
    }

    function isKnownPanel(id: string): bool {
        return id === panel.audioMixer || id === panel.notificationCenter || id === panel.wallpaperCarousel || id === panel.powerMenu || id === panel.network;
    }

    component Panel: QtObject {
        readonly property string audioMixer: "audio_mixer"
        readonly property string notificationCenter: "notification_center"
        readonly property string wallpaperCarousel: "wallpaper_carousel"
        readonly property string powerMenu: "power_menu"
        readonly property string network: "network"
    }
}
