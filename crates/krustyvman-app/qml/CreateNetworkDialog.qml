// Phase 3: Create virtual network dialog.
//
// Forward modes: NAT / Route / Open / Isolated provide their own IP
// subnet (optionally with DHCP). Bridge mode attaches to an existing
// host bridge and does not manage IPs. The form hides the fields
// that don't apply to the current mode.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Create virtual network"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 30

    readonly property string mode: modeCombo.currentValue
    readonly property bool hasSubnet: mode !== "bridge"

    onAccepted: {
        AppController.createNetwork(
            nameField.text,
            mode,
            bridgeField.text,
            hasSubnet ? ipField.text    : "",
            hasSubnet ? netmaskField.text : "",
            hasSubnet && dhcpCheck.checked,
            hasSubnet && dhcpCheck.checked ? dhcpStartField.text : "",
            hasSubnet && dhcpCheck.checked ? dhcpEndField.text   : ""
        );
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            TextField {
                id: nameField
                Kirigami.FormData.label: "Name:"
                placeholderText: "my-network"
                Layout.fillWidth: true
            }

            ComboBox {
                id: modeCombo
                Kirigami.FormData.label: "Forward mode:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "NAT",      value: "nat" },
                    { label: "Routed",   value: "route" },
                    { label: "Open",     value: "open" },
                    { label: "Isolated", value: "isolated" },
                    { label: "Bridge",   value: "bridge" }
                ]
                currentIndex: 0
            }

            TextField {
                id: bridgeField
                Kirigami.FormData.label: "Bridge device:"
                placeholderText: mode === "bridge" ? "br0 (required)" : "virbr1 (optional)"
                Layout.fillWidth: true
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "Subnet"
                visible: hasSubnet
            }

            TextField {
                id: ipField
                Kirigami.FormData.label: "IP address:"
                placeholderText: "192.168.100.1"
                Layout.fillWidth: true
                visible: hasSubnet
            }

            TextField {
                id: netmaskField
                Kirigami.FormData.label: "Netmask:"
                placeholderText: "255.255.255.0"
                Layout.fillWidth: true
                visible: hasSubnet
            }

            CheckBox {
                id: dhcpCheck
                Kirigami.FormData.label: "DHCP:"
                text: "Enable DHCP server"
                checked: true
                visible: hasSubnet
            }

            TextField {
                id: dhcpStartField
                Kirigami.FormData.label: "DHCP start:"
                placeholderText: "192.168.100.2"
                Layout.fillWidth: true
                visible: hasSubnet && dhcpCheck.checked
            }

            TextField {
                id: dhcpEndField
                Kirigami.FormData.label: "DHCP end:"
                placeholderText: "192.168.100.254"
                Layout.fillWidth: true
                visible: hasSubnet && dhcpCheck.checked
            }
        }

        Label {
            visible: AppController.lastError.length > 0
            text: AppController.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
