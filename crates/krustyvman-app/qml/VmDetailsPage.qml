// Phase 2 slice 3: per-VM details page.
//
// Reads from VmDetails (a cxx-qt QML singleton). Main.qml's row click
// calls VmDetails.loadFromUuid(uri, uuid) and pushes this page onto the
// Kirigami.PageRow. Backing data is fetched from libvirt synchronously
// inside load_from_uuid — details parsing is fast enough that a
// threaded load isn't worth it yet.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: VmDetails.name.length > 0 ? VmDetails.name : i18n("Virtual Machine")

    actions: [
        Kirigami.Action {
            text: i18n("Reload")
            icon.name: "view-refresh"
            onTriggered: VmDetails.loadFromUuid(AppController.currentUri, VmDetails.uuid)
        }
    ]

    header: Kirigami.InlineMessage {
        visible: VmDetails.lastError.length > 0
        type: Kirigami.MessageType.Error
        text: VmDetails.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true

        // Summary card.
        Kirigami.FormLayout {
            Layout.fillWidth: true

            Label {
                Kirigami.FormData.label: i18n("Name:")
                text: VmDetails.name
            }
            Label {
                Kirigami.FormData.label: i18n("UUID:")
                text: VmDetails.uuid
                font.family: "monospace"
            }
            Label {
                Kirigami.FormData.label: i18n("OS:")
                text: VmDetails.osType + " / " + VmDetails.arch
            }
            Label {
                Kirigami.FormData.label: i18n("Firmware:")
                text: VmDetails.firmware
            }
            Label {
                Kirigami.FormData.label: i18n("vCPUs:")
                text: VmDetails.vcpus
            }
            Label {
                Kirigami.FormData.label: i18n("Memory:")
                text: (VmDetails.memoryKib / 1024).toFixed(0) + " MiB"
            }
            Label {
                Kirigami.FormData.label: i18n("CPU mode:")
                text: VmDetails.cpuMode + (VmDetails.cpuModel.length > 0 ? " (" + VmDetails.cpuModel + ")" : "")
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        // Disks section.
        Kirigami.Heading {
            level: 3
            text: i18n("Disks (%1)", VmDetails.diskTargets.length)
        }

        Repeater {
            model: VmDetails.diskTargets.length
            Kirigami.AbstractCard {
                Layout.fillWidth: true
                contentItem: ColumnLayout {
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Kirigami.Heading {
                            level: 4
                            text: VmDetails.diskTargets[index]
                        }
                        Item { Layout.fillWidth: true }
                        Label {
                            text: VmDetails.diskBuses[index] + " / " + VmDetails.diskTypes[index]
                            opacity: 0.6
                        }
                    }
                    Label {
                        text: VmDetails.diskSources[index].length > 0 ? VmDetails.diskSources[index] : i18n("(no source)")
                        opacity: 0.7
                        font.family: "monospace"
                        font.pixelSize: Kirigami.Units.gridUnit * 0.8
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                    }
                }
            }
        }

        Label {
            visible: VmDetails.diskTargets.length === 0
            text: i18n("No disks")
            opacity: 0.6
        }

        Kirigami.Separator { Layout.fillWidth: true }

        // NICs section.
        Kirigami.Heading {
            level: 3
            text: i18n("Network interfaces (%1)", VmDetails.netMacs.length)
        }

        Repeater {
            model: VmDetails.netMacs.length
            Kirigami.AbstractCard {
                Layout.fillWidth: true
                contentItem: ColumnLayout {
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Kirigami.Heading {
                            level: 4
                            text: VmDetails.netMacs[index].length > 0 ? VmDetails.netMacs[index] : i18n("(no MAC)")
                            font.family: "monospace"
                        }
                        Item { Layout.fillWidth: true }
                        Label {
                            text: VmDetails.netTypes[index] + (VmDetails.netModels[index].length > 0 ? " / " + VmDetails.netModels[index] : "")
                            opacity: 0.6
                        }
                    }
                    Label {
                        text: VmDetails.netSources[index]
                        opacity: 0.7
                        font.pixelSize: Kirigami.Units.gridUnit * 0.8
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Label {
            visible: VmDetails.netMacs.length === 0
            text: i18n("No network interfaces")
            opacity: 0.6
        }
    }
}
