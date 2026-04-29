#include "AppIcon.h"

#include <QApplication>
#include <QIcon>
#include <QString>

extern "C" void krustyvman_set_app_icon() {
    const QString resourcePath(":/qt/qml/io/github/krustyvman/Krustyvman/icon.png");
    const QIcon icon(resourcePath);
    if (!icon.isNull()) {
        QApplication::setWindowIcon(icon);
    }
}
