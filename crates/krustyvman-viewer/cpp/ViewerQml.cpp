#include "ViewerQml.h"

#include <QApplication>
#include <QIcon>
#include <QtQml/qqml.h>

#include "DisplayItem.h"

extern "C" void krustyvman_register_viewer_qml_types() {
    qmlRegisterType<DisplayItem>("io.github.krustyvman.Viewer", 1, 0, "DisplayItem");

    const QIcon icon(":/qt/qml/io/github/krustyvman/Viewer/icon.png");
    if (!icon.isNull()) {
        QApplication::setWindowIcon(icon);
    }
}
