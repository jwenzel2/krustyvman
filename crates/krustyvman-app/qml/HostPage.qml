import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: "Host"

    actions: [
        Kirigami.Action {
            text: "Reload"
            icon.name: "view-refresh"
            onTriggered: HostInfo.reload(AppController.currentUri)
        }
    ]

    header: Kirigami.InlineMessage {
        visible: HostInfo.lastError.length > 0
        type: Kirigami.MessageType.Error
        text: HostInfo.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
    }

    ColumnLayout {
        width: parent.width
        spacing: Kirigami.Units.largeSpacing

        Kirigami.PlaceholderMessage {
            visible: !HostInfo.loaded && HostInfo.lastError.length === 0
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit * 4
            icon.name: "computer"
            text: "No host info loaded"
            explanation: "Connection: " + AppController.currentUri
        }

        Rectangle {
            visible: HostInfo.loaded
            Layout.fillWidth: true
            radius: Kirigami.Units.largeSpacing
            color: Qt.rgba(
                Kirigami.Theme.highlightColor.r,
                Kirigami.Theme.highlightColor.g,
                Kirigami.Theme.highlightColor.b,
                0.08
            )
            border.width: 1
            border.color: Qt.rgba(
                Kirigami.Theme.highlightColor.r,
                Kirigami.Theme.highlightColor.g,
                Kirigami.Theme.highlightColor.b,
                0.22
            )

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Layout.fillWidth: true

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Kirigami.Heading {
                            level: 1
                            text: HostInfo.hostname.length > 0 ? HostInfo.hostname : "Host system"
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Label {
                            text: HostInfo.uri
                            font.family: "monospace"
                            opacity: 0.68
                            Layout.fillWidth: true
                            wrapMode: Text.WrapAnywhere
                        }
                    }

                    StatusBadge {
                        text: "Connected"
                        tone: "positive"
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    MetricTile {
                        title: "Libvirt"
                        value: HostInfo.libvirtVersion
                        detail: "Management stack version"
                        iconName: "applications-system"
                    }

                    MetricTile {
                        title: "Hypervisor"
                        value: HostInfo.hypervisorVersion
                        detail: "Virtualization backend"
                        iconName: "computer"
                    }

                    MetricTile {
                        title: "CPU topology"
                        value: HostInfo.cpuCores + " cores"
                        detail: HostInfo.cpuThreads + " threads / " + HostInfo.cpuSockets + " sockets / " + HostInfo.cpuNodes + " NUMA nodes"
                        iconName: "cpu"
                    }

                    MetricTile {
                        title: "Memory"
                        value: (HostInfo.memoryKib / 1024).toFixed(0) + " MiB"
                        detail: "Installed host memory"
                        iconName: "memory"
                    }
                }
            }
        }

        SectionPanel {
            visible: HostInfo.loaded
            Layout.fillWidth: true
            title: "Processor"
            subtitle: "Physical CPU model and topology exposed by libvirt."
            iconName: "cpu"

            content: [
                GridLayout {
                    columns: width > Kirigami.Units.gridUnit * 40 ? 2 : 1
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true

                    Label { text: "Model"; opacity: 0.62 }
                    Label { text: HostInfo.cpuModel }

                    Label { text: "Cores"; opacity: 0.62 }
                    Label { text: HostInfo.cpuCores }

                    Label { text: "Threads"; opacity: 0.62 }
                    Label { text: HostInfo.cpuThreads }

                    Label { text: "Sockets"; opacity: 0.62 }
                    Label { text: HostInfo.cpuSockets }

                    Label { text: "NUMA nodes"; opacity: 0.62 }
                    Label { text: HostInfo.cpuNodes }

                    Label { text: "Frequency"; opacity: 0.62 }
                    Label { text: HostInfo.cpuMhz + " MHz" }
                }
            ]
        }
    }
}
