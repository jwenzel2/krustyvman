// Phase 2 vertical slice: a real Kirigami window backed by AppController.
//
// AppController is a QML singleton (registered from Rust) that exposes the
// libvirt VM list as four parallel QStringList properties. We iterate them
// here with a Repeater inside a Kirigami.CardsListView surrogate (a plain
// ListView with Kirigami theming) — good enough until Phase 3 introduces a
// real QAbstractListModel and the rest of the page layout.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ApplicationWindow {
    id: root
    title: "Krustyvman"
    width: 900
    height: 600

    Component.onCompleted: AppController.refresh()

    pageStack.initialPage: Kirigami.ScrollablePage {
        title: i18n("Virtual Machines")

        actions: [
            Kirigami.Action {
                text: i18n("Refresh")
                icon.name: "view-refresh"
                onTriggered: AppController.refresh()
            }
        ]

        header: Kirigami.InlineMessage {
            visible: AppController.lastError.length > 0
            type: Kirigami.MessageType.Error
            text: AppController.lastError
            position: Kirigami.InlineMessage.Position.Header
            Layout.fillWidth: true
        }

        ColumnLayout {
            spacing: 0

            Repeater {
                model: AppController.vmNames.length

                Kirigami.AbstractCard {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing

                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing

                        // Status dot — colored by VM state.
                        Rectangle {
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: Kirigami.Units.iconSizes.small
                            radius: width / 2
                            color: {
                                const s = AppController.vmStates[index];
                                if (s === "Running") return Kirigami.Theme.positiveTextColor;
                                if (s === "Paused") return Kirigami.Theme.neutralTextColor;
                                if (s === "Crashed") return Kirigami.Theme.negativeTextColor;
                                return Kirigami.Theme.disabledTextColor;
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Kirigami.Heading {
                                level: 3
                                text: AppController.vmNames[index]
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Label {
                                text: AppController.vmSubtitles[index]
                                opacity: 0.7
                                font.pixelSize: Kirigami.Units.gridUnit * 0.8
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        Label {
                            text: AppController.vmUuids[index]
                            opacity: 0.5
                            font.family: "monospace"
                            font.pixelSize: Kirigami.Units.gridUnit * 0.7
                        }
                    }
                }
            }

            // Empty-state placeholder.
            Kirigami.PlaceholderMessage {
                visible: AppController.vmNames.length === 0 && AppController.lastError.length === 0
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit * 4
                icon.name: "computer"
                text: i18n("No virtual machines")
                explanation: i18n("Connection: %1", AppController.currentUri)
            }
        }
    }
}
