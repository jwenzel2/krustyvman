#include "AppIcon.h"

#include <QApplication>
#include <QFileInfo>
#include <QIcon>
#include <QLibraryInfo>
#include <QQuickStyle>
#include <QString>

extern "C" void krustyvman_set_app_icon() {
    const QString resourcePath(":/qt/qml/io/github/krustyvman/Krustyvman/icon.png");
    const QIcon icon = QIcon::fromTheme(QStringLiteral("io.github.krustyvman.Krustyvman"),
                                        QIcon(resourcePath));
    if (!icon.isNull()) {
        QApplication::setWindowIcon(icon);
    }
}

// Native KDE look and behaviour in any session: the qqc2-desktop-style
// ("org.kde.desktop") Qt Quick Controls style, which draws through the
// active QStyle and colour scheme; Breeze as the fallback icon theme; and a
// desktop file name so KWin on Wayland maps the window to its .desktop
// entry (icon, task grouping, window rules).
extern "C" void krustyvman_setup_kde_platform() {
    QApplication::setApplicationDisplayName(QStringLiteral("Krustyvman"));
    QGuiApplication::setDesktopFileName(QStringLiteral("io.github.krustyvman.Krustyvman"));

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
