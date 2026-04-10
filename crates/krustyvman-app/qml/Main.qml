// Phase 1 spike: minimal Kirigami window proving that the QML import path
// resolves Kirigami at runtime and that the cxx-qt build pipeline produces
// a usable QML application.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    title: "Krustyvman"
    width: 900
    height: 600

    pageStack.initialPage: Kirigami.Page {
        title: "Krustyvman"

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Heading {
                Layout.alignment: Qt.AlignHCenter
                text: "Krustyvman 3.0"
            }

            Label {
                Layout.alignment: Qt.AlignHCenter
                text: "Qt6 + Kirigami build pipeline OK"
            }
        }
    }
}
