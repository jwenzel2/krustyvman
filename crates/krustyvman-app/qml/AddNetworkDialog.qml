// Phase 3: Add NIC to VM dialog.
//
// Attaches a libvirt-managed virtual network as a new interface. The
// source combo is populated from AppController.netNames (refreshed by
// the polling tick). The MAC field is optional — leaving it blank
// lets libvirt auto-generate one.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Add network interface"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 28

    onAccepted: {
        VmDetails.addNetwork(
            AppController.currentUri,
            sourceCombo.editText.length > 0 ? sourceCombo.editText : sourceCombo.currentText,
            modelCombo.currentValue,
            macField.text
        );
    }

    Component.onCompleted: AppController.refresh()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            ComboBox {
                id: sourceCombo
                Kirigami.FormData.label: "Source network:"
                model: AppController.netNames
                editable: true
                Layout.fillWidth: true
            }

            ComboBox {
                id: modelCombo
                Kirigami.FormData.label: "NIC model:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "virtio",  value: "virtio" },
                    { label: "e1000",   value: "e1000" },
                    { label: "e1000e",  value: "e1000e" },
                    { label: "rtl8139", value: "rtl8139" },
                    { label: "vmxnet3", value: "vmxnet3" }
                ]
                currentIndex: 0
            }

            TextField {
                id: macField
                Kirigami.FormData.label: "MAC address:"
                placeholderText: "auto (leave blank)"
                Layout.fillWidth: true
            }
        }

        Label {
            visible: VmDetails.lastError.length > 0
            text: VmDetails.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
