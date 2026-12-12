// Phase 3: Per-VM snapshot list + create/revert/delete.
//
// Binds to the Snapshots QML singleton. VmDetailsPage's "Snapshots"
// action calls Snapshots.loadFor(uri, uuid) before pushing this page,
// so the list is populated when it first appears. The mutating
// actions (create/revert/remove) reload the list themselves on the
// Rust side, so we only drive UI state here.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: "Snapshots — " + (VmDetails.name.length > 0 ? VmDetails.name : "VM")

    actions: [
        Kirigami.Action {
            text: "New snapshot"
            icon.name: "list-add"
            onTriggered: createDialog.open()
        },
        Kirigami.Action {
            text: "Reload"
            icon.name: "view-refresh"
            onTriggered: Snapshots.reload()
        }
    ]

    header: Kirigami.InlineMessage {
        visible: Snapshots.lastError.length > 0
        type: Kirigami.MessageType.Error
        text: Snapshots.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
        actions: [
            Kirigami.Action {
                text: "Dismiss"
                icon.name: "dialog-close"
                onTriggered: Snapshots.lastError = ""
            }
        ]
    }

    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true

        Kirigami.PlaceholderMessage {
            visible: Snapshots.names.length === 0 && Snapshots.lastError.length === 0
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit * 4
            icon.name: "document-save"
            text: "No snapshots"
            explanation: "Create a snapshot to capture the VM's current state."
        }

        Repeater {
            model: Snapshots.names.length

            Kirigami.AbstractCard {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.smallSpacing

                readonly property string snapName: Snapshots.names[index]
                readonly property string snapDescription: Snapshots.descriptions[index]
                readonly property string snapState: Snapshots.states[index]
                readonly property string snapCreation: Snapshots.creationTimes[index]
                readonly property bool isCurrent: Snapshots.isCurrentFlags[index] === "true"

                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.largeSpacing

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            RowLayout {
                                Layout.fillWidth: true
                                Kirigami.Heading {
                                    level: 3
                                    text: snapName
                                    elide: Text.ElideRight
                                }
                                Kirigami.Icon {
                                    visible: isCurrent
                                    source: "emblem-default"
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: Kirigami.Units.iconSizes.small
                                }
                                Label {
                                    visible: isCurrent
                                    text: "current"
                                    color: Kirigami.Theme.disabledTextColor
                                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                                }
                            }

                            Label {
                                visible: snapDescription.length > 0
                                text: snapDescription
                                color: Kirigami.Theme.disabledTextColor
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                            }
                        }

                        ColumnLayout {
                            spacing: 0
                            Label {
                                text: snapState
                                color: Kirigami.Theme.disabledTextColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                Layout.alignment: Qt.AlignRight
                            }
                            Label {
                                text: "epoch " + snapCreation
                                color: Kirigami.Theme.disabledTextColor
                                font.family: "monospace"
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                Layout.alignment: Qt.AlignRight
                            }
                        }
                    }

                    RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        Layout.fillWidth: true

                        Button {
                            text: "Revert"
                            icon.name: "edit-undo"
                            onClicked: {
                                revertDialog.snapName = snapName;
                                revertDialog.open();
                            }
                        }
                        Button {
                            text: "Delete"
                            icon.name: "edit-delete"
                            onClicked: {
                                deleteDialog.snapName = snapName;
                                deleteDialog.open();
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }
        }
    }

    // --- dialogs ---

    CreateSnapshotDialog { id: createDialog }

    Kirigami.PromptDialog {
        id: revertDialog
        property string snapName: ""
        title: "Revert snapshot"
        subtitle: "Revert the VM to snapshot \"" + snapName + "\"? Unsaved changes since the snapshot will be lost."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: Snapshots.revert(snapName)
    }

    Kirigami.PromptDialog {
        id: deleteDialog
        property string snapName: ""
        title: "Delete snapshot"
        subtitle: "Delete snapshot \"" + snapName + "\"? This cannot be undone."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: Snapshots.remove(snapName)
    }
}
