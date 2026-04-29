// Phase 3: Per-network details page.
//
// Pushed from NetworksPage when the user taps a network card. Shows
// network properties (forward mode, bridge, IP/DHCP config, autostart)
// and provides start/stop/delete actions.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: NetworkDetails.name.length > 0 ? NetworkDetails.name : "Virtual Network"

    readonly property bool isActive: NetworkDetails.active
    readonly property bool isInactive: !NetworkDetails.active

    actions: [
        Kirigami.Action {
            text: "Start"
            icon.name: "media-playback-start"
            enabled: isInactive
            onTriggered: {
                AppController.startNetwork(NetworkDetails.uuid);
                reloadAfterDelay.start();
            }
        },
        Kirigami.Action {
            text: "Stop"
            icon.name: "media-playback-stop"
            enabled: isActive
            onTriggered: {
                AppController.stopNetwork(NetworkDetails.uuid);
                reloadAfterDelay.start();
            }
        },
        Kirigami.Action {
            text: "Reload"
            icon.name: "view-refresh"
            onTriggered: NetworkDetails.loadFromUuid(AppController.currentUri, NetworkDetails.uuid)
        },
        Kirigami.Action {
            text: "Delete"
            icon.name: "edit-delete"
            onTriggered: deleteDialog.open()
        }
    ]

    Timer {
        id: reloadAfterDelay
        interval: 500
        repeat: false
        onTriggered: NetworkDetails.loadFromUuid(AppController.currentUri, NetworkDetails.uuid)
    }

    header: Kirigami.InlineMessage {
        visible: NetworkDetails.lastError.length > 0
        type: Kirigami.MessageType.Error
        text: NetworkDetails.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
        actions: [
            Kirigami.Action {
                text: "Dismiss"
                icon.name: "dialog-close"
                onTriggered: NetworkDetails.lastError = ""
            }
        ]
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true

        Kirigami.FormLayout {
            Layout.fillWidth: true

            Label {
                Kirigami.FormData.label: "Name:"
                text: NetworkDetails.name
            }
            Label {
                Kirigami.FormData.label: "UUID:"
                text: NetworkDetails.uuid
                font.family: "monospace"
            }
            Label {
                Kirigami.FormData.label: "State:"
                text: NetworkDetails.state
            }
            Label {
                Kirigami.FormData.label: "Forward mode:"
                text: NetworkDetails.forwardMode
            }
            Label {
                Kirigami.FormData.label: "Bridge:"
                text: NetworkDetails.bridgeName.length > 0 ? NetworkDetails.bridgeName : "(none)"
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "IPv4"
            }

            Label {
                Kirigami.FormData.label: "Address:"
                text: NetworkDetails.ipAddress.length > 0 ? NetworkDetails.ipAddress : "(none)"
                font.family: "monospace"
            }
            Label {
                Kirigami.FormData.label: "Netmask:"
                text: NetworkDetails.ipNetmask.length > 0 ? NetworkDetails.ipNetmask : "(none)"
                font.family: "monospace"
            }
            Label {
                Kirigami.FormData.label: "DHCP start:"
                text: NetworkDetails.dhcpStart.length > 0 ? NetworkDetails.dhcpStart : "(none)"
                font.family: "monospace"
            }
            Label {
                Kirigami.FormData.label: "DHCP end:"
                text: NetworkDetails.dhcpEnd.length > 0 ? NetworkDetails.dhcpEnd : "(none)"
                font.family: "monospace"
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "Flags"
            }

            CheckBox {
                Kirigami.FormData.label: "Autostart:"
                checked: NetworkDetails.autostart
                onToggled: NetworkDetails.toggleAutostart(AppController.currentUri)
            }
            Label {
                Kirigami.FormData.label: "Persistent:"
                text: NetworkDetails.persistent ? "Yes" : "No"
            }
        }
    }

    Kirigami.PromptDialog {
        id: deleteDialog
        title: "Delete network"
        subtitle: "Delete virtual network \"" + NetworkDetails.name + "\"? VMs currently using it will lose connectivity."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: {
            AppController.deleteNetwork(NetworkDetails.uuid);
            applicationWindow().pageStack.pop();
        }
    }
}
