// A titled group of related settings or devices, as a Kirigami card with a
// header row (icon, heading, subtitle) and flat toolbar-style actions —
// the layout KDE apps use for grouped content on desktop.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.AbstractCard {
    id: root

    property alias content: body.data
    property string title: ""
    property string subtitle: ""
    property string iconName: ""
    property var headerActions: []

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                visible: root.iconName.length > 0
                source: root.iconName
                Layout.alignment: Qt.AlignTop
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: implicitWidth
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Kirigami.Heading {
                    visible: root.title.length > 0
                    text: root.title
                    level: 3
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Label {
                    visible: root.subtitle.length > 0
                    text: root.subtitle
                    color: Kirigami.Theme.disabledTextColor
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            Repeater {
                model: root.headerActions

                delegate: ToolButton {
                    required property var modelData
                    Layout.alignment: Qt.AlignTop
                    text: modelData.text || ""
                    icon.name: modelData.iconName || ""
                    display: AbstractButton.TextBesideIcon
                    enabled: modelData.enabled === undefined ? true : modelData.enabled
                    onClicked: {
                        if (modelData.onTriggered) {
                            modelData.onTriggered();
                        }
                    }
                }
            }
        }

        Kirigami.Separator {
            Layout.fillWidth: true
            visible: body.children.length > 0
        }

        ColumnLayout {
            id: body
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
        }
    }
}
