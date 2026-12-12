// Lifecycle/state indicator in the KDE idiom: a small coloured dot plus
// text in the matching semantic colour (like Plasma System Monitor or
// Discover), rather than a web-style pill. With tone "muted" it renders as
// plain secondary text, which is how the compact tag usages (bus/type,
// driver) read.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root

    property string text: ""
    property string tone: "muted"
    property bool compact: false

    readonly property color accentColor: {
        switch (tone) {
        case "positive":
            return Kirigami.Theme.positiveTextColor;
        case "warning":
            return Kirigami.Theme.neutralTextColor;
        case "negative":
            return Kirigami.Theme.negativeTextColor;
        case "active":
            return Kirigami.Theme.highlightColor;
        default:
            return Kirigami.Theme.disabledTextColor;
        }
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Rectangle {
            visible: root.tone !== "muted"
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: Math.round(Kirigami.Units.gridUnit * 0.5)
            implicitHeight: implicitWidth
            radius: width / 2
            color: root.accentColor
        }

        Label {
            text: root.text
            color: root.tone === "muted" ? Kirigami.Theme.disabledTextColor : root.accentColor
            font: root.compact ? Kirigami.Theme.smallFont : Kirigami.Theme.defaultFont
        }
    }
}
