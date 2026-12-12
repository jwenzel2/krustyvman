#include "ViewerQml.h"

#include <QApplication>
#include <QFileInfo>
#include <QIcon>
#include <QLibraryInfo>
#include <QQuickStyle>
#include <QtQml/qqml.h>

#include "DisplayItem.h"

// Make the viewer look and behave like a native KDE application regardless
// of the session it runs in: Breeze-styled Qt Quick Controls (the
// qqc2-desktop-style "org.kde.desktop" style, which renders through the
// active QStyle and colour scheme), Breeze icons as a fallback theme, and a
// desktop file name so Wayland compositors (KWin) pick up the right icon and
// group the window with the app.
static void setupKdePlatform() {
    QApplication::setApplicationName(QStringLiteral("krustyvman-viewer"));
    QApplication::setApplicationDisplayName(QStringLiteral("Krustyvman Viewer"));
    QApplication::setOrganizationName(QStringLiteral("Krustyvman"));
    QApplication::setOrganizationDomain(QStringLiteral("io.github.krustyvman"));
    QGuiApplication::setDesktopFileName(QStringLiteral("io.github.krustyvman.KrustyvmanViewer"));

    if (QIcon::themeName().isEmpty() || QIcon::themeName() == QLatin1String("hicolor")) {
        QIcon::setThemeName(QStringLiteral("breeze"));
    }
    QIcon::setFallbackThemeName(QStringLiteral("breeze"));

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        const QString qmlDir = QLibraryInfo::path(QLibraryInfo::QmlImportsPath);
        if (QFileInfo::exists(qmlDir + QStringLiteral("/org/kde/desktop/qmldir"))) {
            QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
        } else {
            QQuickStyle::setStyle(QStringLiteral("Fusion"));
        }
    }
}

extern "C" void krustyvman_register_viewer_qml_types() {
    setupKdePlatform();

    qmlRegisterType<DisplayItem>("io.github.krustyvman.Viewer", 1, 0, "DisplayItem");

    const QIcon icon(":/qt/qml/io/github/krustyvman/Viewer/icon.png");
    if (!icon.isNull()) {
        QApplication::setWindowIcon(icon);
    }
}
