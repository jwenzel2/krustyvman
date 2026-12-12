// Summary statistic as a standard Kirigami card: icon, value, caption and
// optional detail line. Uses the theme's own card styling (no custom
// tints) so it matches Breeze and any colour scheme.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.AbstractCard {
    id: root

    property string title: ""
    property string value: ""
    property string detail: ""
    property string iconName: "computer"
    property bool emphasized: false

    implicitWidth: Kirigami.Units.gridUnit * 12
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            source: root.iconName
            Layout.alignment: Qt.AlignTop
            implicitWidth: Kirigami.Units.iconSizes.medium
            implicitHeight: implicitWidth
            color: root.emphasized ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Kirigami.Heading {
                text: root.value
                level: 2
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Label {
                text: root.title
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Label {
                text: root.detail
                visible: text.length > 0
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
    }
}
