// Phase 3: Create VM dialog.
//
// Form-based dialog backing AppController.createVm(...). On accept the
// invokable runs synchronously on the Qt thread — backend create_vm
// defines the domain via libvirt (and creates the disk volume in the
// default pool), then refreshes the VM list.
//
// The OS variant combo is populated from OsCatalog. Most fields default
// to values that produce a working VM on any libvirt install.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Create virtual machine"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 32
    closePolicy: Popup.CloseOnEscape
    property string selectedIsoPath: ""
    property string selectedIsoName: ""

    function reloadIsoVolumes() {
        const uuid = AppController.poolUuids[isoPoolCombo.currentIndex] || "";
        Volumes.loadFor(AppController.currentUri, uuid);
        isoVolumeList.currentIndex = -1;
        selectedIsoPath = "";
        selectedIsoName = "";
    }

    function visibleIsoCount() {
        let total = 0;
        for (let index = 0; index < Volumes.names.length; ++index) {
            if (Volumes.names[index].toLowerCase().endsWith(".iso")) {
                total += 1;
            }
        }
        return total;
    }

    // Called by the Ok button. Blocks the dialog open until the bridge
    // call returns; successful creation is indicated by AppController
    // clearing lastError.
    onAccepted: {
        AppController.createVm(
            nameField.text,
            vcpusSpin.value,
            memorySpin.value,
            diskSpin.value,
            diskFormatCombo.currentValue,
            firmwareCombo.currentValue,
            isoField.text,
            netTypeCombo.currentValue,
            netSourceField.text,
            netModelCombo.currentValue,
            tpmCombo.currentValue,
            osCombo.currentIndex >= 0 ? OsCatalog.ids[osCombo.currentIndex] : ""
        );
    }

    Component.onCompleted: OsCatalog.reload()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            TextField {
                id: nameField
                Kirigami.FormData.label: "Name:"
                placeholderText: "my-vm"
                Layout.fillWidth: true
            }

            SpinBox {
                id: vcpusSpin
                Kirigami.FormData.label: "vCPUs:"
                from: 1
                to: 256
                value: 2
            }

            SpinBox {
                id: memorySpin
                Kirigami.FormData.label: "Memory (MiB):"
                from: 128
                to: 1048576
                stepSize: 256
                value: 2048
                editable: true
            }

            SpinBox {
                id: diskSpin
                Kirigami.FormData.label: "Disk (GiB):"
                from: 1
                to: 16384
                value: 20
                editable: true
            }

            ComboBox {
                id: diskFormatCombo
                Kirigami.FormData.label: "Disk format:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "qcow2", value: "qcow2" },
                    { label: "raw", value: "raw" }
                ]
                currentIndex: 0
            }

            ComboBox {
                id: firmwareCombo
                Kirigami.FormData.label: "Firmware:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "UEFI", value: "efi" },
                    { label: "BIOS", value: "bios" }
                ]
                currentIndex: 0
            }

            RowLayout {
                Kirigami.FormData.label: "Install ISO:"
                Layout.fillWidth: true

                TextField {
                    id: isoField
                    Layout.fillWidth: true
                    placeholderText: "/path/to/install.iso (optional)"
                }
                Button {
                    text: "Browse…"
                    icon.name: "document-open"
                    onClicked: {
                        selectedIsoPath = "";
                        selectedIsoName = "";
                        if (isoPoolCombo.count > 0) {
                            isoPoolCombo.currentIndex = 0;
                            root.reloadIsoVolumes();
                        } else {
                            Volumes.clear();
                        }
                        isoPicker.open();
                    }
                }
            }

            ComboBox {
                id: osCombo
                Kirigami.FormData.label: "OS variant:"
                model: OsCatalog.names
                Layout.fillWidth: true
                editable: true
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "Network"
            }

            ComboBox {
                id: netTypeCombo
                Kirigami.FormData.label: "Source type:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "Virtual network", value: "network" },
                    { label: "Bridge",          value: "bridge" },
                    { label: "Macvtap",         value: "macvtap" },
                    { label: "vDPA",            value: "vdpa" }
                ]
                currentIndex: 0
            }

            TextField {
                id: netSourceField
                Kirigami.FormData.label: "Source:"
                text: "default"
                Layout.fillWidth: true
            }

            ComboBox {
                id: netModelCombo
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

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "Security"
            }

            ComboBox {
                id: tpmCombo
                Kirigami.FormData.label: "TPM:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "None", value: "none" },
                    { label: "CRB",        value: "tpm-crb" },
                    { label: "TIS",        value: "tpm-tis" }
                ]
                currentIndex: 0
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

    Popup {
        id: isoPicker
        parent: root
        modal: false
        focus: true
        width: Kirigami.Units.gridUnit * 18
        height: Kirigami.Units.gridUnit * 24
        padding: Kirigami.Units.largeSpacing
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        anchors.centerIn: parent

        background: Rectangle {
            radius: Kirigami.Units.largeSpacing
            color: Kirigami.Theme.backgroundColor
            border.width: 1
            border.color: Qt.rgba(
                Kirigami.Theme.textColor.r,
                Kirigami.Theme.textColor.g,
                Kirigami.Theme.textColor.b,
                0.14
            )
        }

        contentItem: ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            RowLayout {
                Layout.fillWidth: true

                Kirigami.Heading {
                    text: "Pick an install ISO"
                    level: 3
                    Layout.fillWidth: true
                }

                ToolButton {
                    icon.name: "dialog-close"
                    onClicked: isoPicker.close()
                }
            }

            Kirigami.FormLayout {
                Layout.fillWidth: true

                ComboBox {
                    id: isoPoolCombo
                    Kirigami.FormData.label: "Pool:"
                    model: AppController.poolNames
                    Layout.fillWidth: true
                    onActivated: root.reloadIsoVolumes()
                }
            }

            Kirigami.Separator {
                Layout.fillWidth: true
            }

            Label {
                visible: Volumes.lastError.length > 0
                text: Volumes.lastError
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Kirigami.PlaceholderMessage {
                visible: root.visibleIsoCount() === 0 && Volumes.lastError.length === 0
                Layout.fillWidth: true
                text: "No ISO images"
                explanation: "This pool has no libvirt-managed .iso volumes, or it is inactive."
                icon.name: "drive-harddisk"
            }

            ScrollView {
                id: isoScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.visibleIsoCount() > 0
                clip: true
                contentWidth: availableWidth

                ListView {
                    id: isoVolumeList
                    width: isoScroll.availableWidth
                    height: isoScroll.availableHeight
                    clip: true
                    model: Volumes.names.length
                    currentIndex: -1

                    delegate: ItemDelegate {
                        readonly property bool isIso: index < Volumes.names.length
                            && Volumes.names[index].toLowerCase().endsWith(".iso")
                        visible: isIso
                        height: isIso ? implicitHeight : 0
                        width: isoVolumeList.width
                        highlighted: ListView.isCurrentItem
                        leftPadding: Kirigami.Units.smallSpacing
                        rightPadding: Kirigami.Units.smallSpacing
                        onClicked: {
                            isoVolumeList.currentIndex = index;
                            root.selectedIsoName = index < Volumes.names.length ? Volumes.names[index] : "";
                            root.selectedIsoPath = index < Volumes.paths.length ? Volumes.paths[index] : "";
                        }

                        contentItem: Column {
                            width: parent.width
                            spacing: 2

                            Label {
                                text: index < Volumes.names.length ? Volumes.names[index] : ""
                                width: parent.width
                                elide: Text.ElideRight
                            }

                            Label {
                                text: index < Volumes.paths.length ? Volumes.paths[index] : ""
                                width: parent.width
                                opacity: 0.6
                                font.pixelSize: Kirigami.Units.gridUnit * 0.8
                                font.family: "monospace"
                                elide: Text.ElideMiddle
                            }

                            Label {
                                text: index < Volumes.subtitles.length ? Volumes.subtitles[index] : ""
                                width: parent.width
                                opacity: 0.5
                                font.pixelSize: Kirigami.Units.gridUnit * 0.75
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true

                Item {
                    Layout.fillWidth: true
                }

                Button {
                    text: "Cancel"
                    onClicked: isoPicker.close()
                }

                Button {
                    text: "OK"
                    enabled: root.selectedIsoPath.length > 0
                    onClicked: {
                        isoField.text = root.selectedIsoPath;
                        isoPicker.close();
                    }
                }
            }
        }
    }
}
