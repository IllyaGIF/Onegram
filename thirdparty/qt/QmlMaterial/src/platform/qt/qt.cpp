// System hooks for platforms where the Qt platform plugin itself knows the
// system appearance and opens URLs, such as UIKit: no portal or system
// library of their own is needed.

#include "qml_material/util/qml_util.hpp"
#include "qml_material/token/color.hpp"

#include <QDesktopServices>
#include <QGuiApplication>
#include <QPalette>
#include <QStyleHints>
#include <QUrl>
#include <qpa/qplatformtheme.h>
#include <QtGui/private/qguiapplication_p.h>

namespace qml_material
{
void sysNotifyInit(MdColorMgr& mgr) {
    QObject::connect(QGuiApplication::styleHints(),
                     &QStyleHints::colorSchemeChanged,
                     &mgr,
                     &MdColorMgr::refrehFromSystem);
}

auto sysColorScheme() -> Enum::ThemeMode {
    return QGuiApplication::styleHints()->colorScheme() == Qt::ColorScheme::Dark
               ? Enum::ThemeMode::Dark
               : Enum::ThemeMode::Light;
}

// The accent of the system palette, if the system has a palette of its own
// (UIKit from iOS 13 on); otherwise none.
auto sysAccentColor() -> QColor {
    const QPlatformTheme* theme = QGuiApplicationPrivate::platformTheme();
    const QPalette* palette = theme ? theme->palette(QPlatformTheme::SystemPalette) : nullptr;
    return palette ? palette->color(QPalette::Active, QPalette::Accent) : QColor();
}

void sysOpenUrl(const QString& url) { QDesktopServices::openUrl(QUrl(url)); }

void sysOpenFolder(const QString& url) {
    QDesktopServices::openUrl(QUrl::fromUserInput(url, QString(), QUrl::AssumeLocalFile));
}

} // namespace qml_material
