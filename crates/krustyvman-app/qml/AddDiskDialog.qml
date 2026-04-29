// Phase 3: Add disk to VM dialog.
//
// Either attaches an existing disk image by path, or creates a new
// qcow2 file at the given path (via qemu-img) and attaches it. The
// target dev (vdb, sdb, hdb...) must be unique within the domain —
// duplicates are rejected by libvirt on redefine.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Add disk"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 30

    onAccepted: {
        VmDetails.addDisk(
            AppController.currentUri,
            sourceField.text,
            targetField.text,
            busCombo.currentValue,
            deviceCombo.currentValue,
            driverCombo.currentValue,
            createCheck.checked,
            createCheck.checked ? sizeSpin.value : 0
        );
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            RowLayout {
                Kirigami.FormData.label: "Source path:"
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                TextField {
                    id: sourceField
                    placeholderText: "/var/lib/libvirt/images/disk.qcow2"
                    Layout.fillWidth: true
                }
                Button {
                    text: "Browse…"
                    icon.name: "document-open"
                    enabled: !createCheck.checked
                    onClicked: volumePicker.open()
                }
            }

            TextField {
                id: targetField
                Kirigami.FormData.label: "Target dev:"
                placeholderText: "vdb"
                Layout.fillWidth: true
            }

            ComboBox {
                id: busCombo
                Kirigami.FormData.label: "Bus:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "virtio", value: "virtio" },
                    { label: "sata",   value: "sata" },
                    { label: "scsi",   value: "scsi" },
                    { label: "ide",    value: "ide" },
                    { label: "usb",    value: "usb" }
                ]
                currentIndex: 0
            }

            ComboBox {
                id: deviceCombo
                Kirigami.FormData.label: "Device type:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "Disk",   value: "disk" },
                    { label: "CD-ROM", value: "cdrom" }
                ]
                currentIndex: 0
            }

            ComboBox {
                id: driverCombo
                Kirigami.FormData.label: "Driver format:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "qcow2", value: "qcow2" },
                    { label: "raw",   value: "raw" }
                ]
                currentIndex: 0
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "New image"
            }

            CheckBox {
                id: createCheck
                Kirigami.FormData.label: "Create:"
                text: "Create a new qcow2 image at the source path"
                checked: false
            }

            SpinBox {
                id: sizeSpin
                Kirigami.FormData.label: "Size (GiB):"
                from: 1
                to: 16384
                value: 20
                editable: true
                enabled: createCheck.checked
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

    StorageVolumePickerDialog {
        id: volumePicker
        onAccepted: {
            if (selectedPath.length > 0) {
                sourceField.text = selectedPath;
            }
        }
    }
}
