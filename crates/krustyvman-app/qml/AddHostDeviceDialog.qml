// Phase 3: Add host device (PCI / USB passthrough) dialog.
//
// Scans the host via HostDevices on open, lets the user pick one PCI or
// USB device, and calls VmDetails.addHostdev(...) with the stable
// address_key. The VM normally needs to be shutoff for PCI passthrough
// to apply on next start; libvirt will accept the XML change either way.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Add host device"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 36
    preferredHeight: Kirigami.Units.gridUnit * 28

    // Selected device (mirrored out of whichever list is currently active).
    property string selectedKey: ""
    property string selectedName: ""

    onVisibleChanged: {
        if (visible) {
            HostDevices.refresh();
            selectedKey = "";
            selectedName = "";
        }
    }

    onAccepted: {
        if (selectedKey.length === 0) {
            return;
        }
        VmDetails.addHostdev(AppController.currentUri, selectedKey, selectedName);
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Pick a PCI or USB device to pass through to the VM. PCI passthrough usually requires the VM to be shut off before the change takes effect."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        TabBar {
            id: tabBar
            Layout.fillWidth: true
            TabButton { text: "PCI (" + HostDevices.pciNames.length + ")" }
            TabButton { text: "USB (" + HostDevices.usbNames.length + ")" }
        }

        StackLayout {
            currentIndex: tabBar.currentIndex
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 18

            // --- PCI ---
            ScrollView {
                ListView {
                    id: pciList
                    clip: true
                    model: HostDevices.pciNames.length
                    spacing: 0
                    delegate: ItemDelegate {
                        width: pciList.width
                        highlighted: ListView.isCurrentItem
                        onClicked: {
                            pciList.currentIndex = index;
                            root.selectedKey = HostDevices.pciAddresses[index];
                            root.selectedName = HostDevices.pciNames[index];
                        }
                        contentItem: ColumnLayout {
                            spacing: 0
                            Label {
                                text: HostDevices.pciNames[index]
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Label {
                                text: HostDevices.pciSubtitles[index]
                                color: Kirigami.Theme.disabledTextColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // --- USB ---
            ScrollView {
                ListView {
                    id: usbList
                    clip: true
                    model: HostDevices.usbNames.length
                    spacing: 0
                    delegate: ItemDelegate {
                        width: usbList.width
                        highlighted: ListView.isCurrentItem
                        onClicked: {
                            usbList.currentIndex = index;
                            root.selectedKey = HostDevices.usbAddresses[index];
                            root.selectedName = HostDevices.usbNames[index];
                        }
                        contentItem: ColumnLayout {
                            spacing: 0
                            Label {
                                text: HostDevices.usbNames[index]
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Label {
                                text: HostDevices.usbSubtitles[index]
                                color: Kirigami.Theme.disabledTextColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        Label {
            text: root.selectedName.length > 0
                ? "Selected: " + root.selectedName
                : "No device selected"
            opacity: root.selectedName.length > 0 ? 1.0 : 0.6
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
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
