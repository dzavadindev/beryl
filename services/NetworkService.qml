pragma Singleton

import Quickshell
import Quickshell.Networking
import QtQuick

import qs.config

Singleton {
    id: root

    readonly property var devices: [...Networking.devices.values]
    readonly property var wifiDevices: devices.filter(device => device.type === DeviceType.Wifi)
    readonly property var networks: {
        const available = [];
        for (const device of devices) {
            if (device.type === DeviceType.Wired && device.network)
                available.push(device.network);
            else if (device.type === DeviceType.Wifi)
                available.push(...device.networks.values);
        }
        return available;
    }
    readonly property var connectedNetworks: networks.filter(network => network.connected)
    readonly property var knownNetworks: networks.filter(network => !network.connected && network.known && network !== pendingUnknownNetwork)
    readonly property var unknownNetworks: networks.filter(network => !network.connected && (!network.known || network === pendingUnknownNetwork))
    readonly property var connectedWifi: connectedNetworks.find(network => network.device.type === DeviceType.Wifi) ?? null
    readonly property bool connectedWired: connectedNetworks.some(network => network.device.type === DeviceType.Wired)
    readonly property bool scanActive: OverlayManager.isActive(OverlayManager.panel.network)

    property var pendingNetwork: null
    // NetworkManager may save a new profile before its connection attempt finishes.
    property var pendingUnknownNetwork: null
    property bool pendingTargetConnected: false
    property bool pendingShouldPrompt: false
    property var errorNetwork: null
    property string errorMessage: ""
    property var promptNetwork: null

    function wifiIcon(strength) {
        if (strength < 0.25)
            return "wifi_1_bar";
        if (strength < 0.65)
            return "wifi_2_bar";
        return "wifi";
    }

    function isPersonal(network) {
        if (!network || network.device.type !== DeviceType.Wifi)
            return false;
        return network.security === WifiSecurityType.WpaPsk
            || network.security === WifiSecurityType.Wpa2Psk
            || network.security === WifiSecurityType.Sae;
    }

    function needsPassword(network) {
        return network.device.type === DeviceType.Wifi
            && network.security !== WifiSecurityType.Open
            && network.security !== WifiSecurityType.Owe;
    }

    function displayName(network) {
        if (network.device.type === DeviceType.Wired && network.nmSettings.length > 0)
            return network.nmSettings[0].id;
        return network.name || network.device.name;
    }

    function syncScanning() {
        for (const device of wifiDevices)
            device.scannerEnabled = scanActive;
    }

    onWifiDevicesChanged: syncScanning()
    onScanActiveChanged: syncScanning()
    Component.onCompleted: syncScanning()

    function connectNetwork(network, password) {
        if (!network || pendingNetwork)
            return;

        errorNetwork = null;
        promptNetwork = null;
        pendingTargetConnected = true;
        pendingShouldPrompt = password !== undefined;
        pendingUnknownNetwork = !network.known && !network.connected ? network : null;
        pendingNetwork = network;

        if (password !== undefined)
            network.connectWithPsk(password);
        else
            network.connect();
    }

    function disconnectNetwork(network) {
        if (!network || pendingNetwork)
            return;

        errorNetwork = null;
        promptNetwork = null;
        pendingTargetConnected = false;
        pendingShouldPrompt = false;
        pendingNetwork = network;
        network.disconnect();
    }

    function failureMessage(reason) {
        switch (reason) {
        case ConnectionFailReason.NoSecrets:
            return pendingShouldPrompt ? "Incorrect password.\nTry again." : "Saved credentials unavailable.";
        case ConnectionFailReason.WifiAuthTimeout:
            return "Wi-Fi authentication timed out.";
        case ConnectionFailReason.WifiNetworkLost:
            return "Network is no longer in range.";
        case ConnectionFailReason.WifiClientDisconnected:
            return "Wi-Fi disconnected unexpectedly.";
        default:
            return "Connection failed: " + ConnectionFailReason.toString(reason);
        }
    }

    function fail(reason, offerPassword) {
        if (!pendingNetwork)
            return;

        errorMessage = reason;
        promptNetwork = offerPassword ? pendingNetwork : null;
        errorNetwork = pendingNetwork;
        pendingUnknownNetwork = null;
        pendingNetwork = null;
    }

    Connections {
        target: root.pendingNetwork
        ignoreUnknownSignals: true

        function onConnectedChanged() {
            if (root.pendingNetwork && root.pendingNetwork.connected === root.pendingTargetConnected) {
                root.pendingNetwork = null;
                root.pendingUnknownNetwork = null;
            }
        }

        function onConnectionFailed(reason) {
            root.fail(root.failureMessage(reason),
                      root.pendingShouldPrompt || (reason === ConnectionFailReason.NoSecrets && root.isPersonal(root.pendingNetwork)));
        }
    }

    Timer {
        running: root.pendingNetwork !== null
        interval: 20000
        onTriggered: root.fail("Connection timed out.", root.pendingShouldPrompt)
    }

    Timer {
        running: root.errorNetwork !== null
        interval: Config.networkErrorDuration
        onTriggered: root.errorNetwork = null
    }
}
