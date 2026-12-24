// Copyright (C) 2016 The Qt Company Ltd.
// SPDX-License-Identifier: LicenseRef-Qt-Commercial OR LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only
// Qt-Security score:significant reason:default

#include "qiostheme.h"
#include "qiossdk.h"

#include <QtCore/QStringList>
#include <QtCore/QVariant>
#include <QtCore/private/qcore_mac_p.h>

#include <QtGui/QFont>
#include <QtGui/private/qcoregraphics_p.h>

#include <QtGui/private/qcoretextfontdatabase_p.h>
#include <QtGui/private/qapplefileiconengine_p.h>
#include <QtGui/private/qappleiconengine_p.h>
#include <QtGui/private/qguiapplication_p.h>
#include <qpa/qplatformintegration.h>

#include <UIKit/UIFont.h>
#include <UIKit/UIInterface.h>

#if !defined(Q_OS_TVOS) && !defined(Q_OS_VISIONOS)
#include "qiosmenu.h"
#endif

#if !defined(Q_OS_TVOS)
#ifdef QT_IOS_FILE_DIALOG
#include "qiosfiledialog.h"
#endif
#if QT_IOS_SDK_AT_LEAST(14, 0)
#include "qioscolordialog.h"
#endif
#if QT_IOS_SDK_AT_LEAST(13, 0)
#include "qiosfontdialog.h"
#endif
#if QT_IOS_SDK_AT_LEAST(8, 0)
#include "qiosmessagedialog.h"
#endif
#include "qiosscreen.h"
#include "quiwindow.h"
#endif

QT_BEGIN_NAMESPACE

const char *QIOSTheme::name = "ios";

QIOSTheme::QIOSTheme()
{
    initializeSystemPalette();

#if QT_IOS_SDK_AT_LEAST(7, 0) // Dynamic Type
    m_contentSizeCategoryObserver = QMacNotificationObserver(nil,
        UIContentSizeCategoryDidChangeNotification, [] {
        qCDebug(lcQpaFonts) << "Contents size category changed to" << UIApplication.sharedApplication.preferredContentSizeCategory;
        QPlatformFontDatabase::repopulateFontDatabase();
    });
#endif
#if QT_IOS_SDK_AT_LEAST(8, 0) // Reduce Motion
    if (__builtin_available(iOS 8, *)) {
        m_motionPreferenceObserver = QMacNotificationObserver(nil,
            UIAccessibilityReduceMotionStatusDidChangeNotification, [] {
            QWindowSystemInterface::handleThemeChange<QWindowSystemInterface::SynchronousDelivery>();
        });
    }
#endif
}

QIOSTheme::~QIOSTheme()
{
}

QPalette QIOSTheme::s_systemPalette;

void QIOSTheme::initializeSystemPalette()
{
#if QT_IOS_USER_INTERFACE_STYLE
    if (__builtin_available(iOS 13, *)) {
        // The semantic system colors arrived with iOS 13; before, there is no
        // system palette, see palette().
        Q_DECL_IMPORT QPalette qt_fusionPalette(void);
        s_systemPalette = qt_fusionPalette();

        const auto disabledText = qt_mac_toQBrush(UIColor.tertiaryLabelColor.CGColor);

        s_systemPalette.setBrush(QPalette::Window, qt_mac_toQBrush(UIColor.systemGroupedBackgroundColor.CGColor));
        s_systemPalette.setBrush(QPalette::Active, QPalette::WindowText, qt_mac_toQBrush(UIColor.labelColor.CGColor));
        s_systemPalette.setBrush(QPalette::Disabled, QPalette::WindowText, disabledText);

        s_systemPalette.setBrush(QPalette::Base, qt_mac_toQBrush(UIColor.secondarySystemGroupedBackgroundColor.CGColor));
        s_systemPalette.setBrush(QPalette::Active, QPalette::Text, qt_mac_toQBrush(UIColor.labelColor.CGColor));
        s_systemPalette.setBrush(QPalette::Disabled, QPalette::Text, disabledText);

        s_systemPalette.setBrush(QPalette::Button, qt_mac_toQBrush(UIColor.secondarySystemBackgroundColor.CGColor));
        s_systemPalette.setBrush(QPalette::Active, QPalette::ButtonText, qt_mac_toQBrush(UIColor.labelColor.CGColor));
        s_systemPalette.setBrush(QPalette::Disabled, QPalette::ButtonText, disabledText);

        s_systemPalette.setBrush(QPalette::Active, QPalette::BrightText, qt_mac_toQBrush(UIColor.lightTextColor.CGColor));
        s_systemPalette.setBrush(QPalette::Active, QPalette::PlaceholderText, qt_mac_toQBrush(UIColor.placeholderTextColor.CGColor));

        s_systemPalette.setBrush(QPalette::Active, QPalette::Link, qt_mac_toQBrush(UIColor.linkColor.CGColor));
        s_systemPalette.setBrush(QPalette::Active, QPalette::LinkVisited, qt_mac_toQBrush(UIColor.linkColor.CGColor));

        s_systemPalette.setBrush(QPalette::Highlight, QColor(11, 70, 150, 60));
        s_systemPalette.setBrush(QPalette::HighlightedText, qt_mac_toQBrush(UIColor.labelColor.CGColor));

        s_systemPalette.setBrush(QPalette::ToolTipText, qt_mac_toQBrush(UIColor.labelColor.CGColor));
        s_systemPalette.setBrush(QPalette::Disabled, QPalette::ToolTipText, disabledText);

        UIColor *accentColor = nil;
#if QT_IOS_SDK_AT_LEAST(15, 0)
        if (__builtin_available(iOS 15, tvOS 15, *))
            accentColor = UIColor.tintColor;
#endif
        if (!accentColor) {
            accentColor = UIColor.systemBlueColor;
            for (UIWindow *window in qt_apple_sharedApplication().windows) {
                if ([window isKindOfClass:[QUIWindow class]]) {
                    accentColor = window.tintColor;
                    break;
                }
            }
        }
        s_systemPalette.setBrush(QPalette::Accent, qt_mac_toQBrush(accentColor.CGColor));
    }
#endif
}

const QPalette *QIOSTheme::palette(QPlatformTheme::Palette type) const
{
#if QT_IOS_USER_INTERFACE_STYLE
    if (__builtin_available(iOS 13, *)) {
        if (type == QPlatformTheme::SystemPalette)
            return &s_systemPalette;
    }
#else
    Q_UNUSED(type); // UIKit has no system colors to build a palette from before iOS 13
#endif
    return 0;
}

#if !defined(Q_OS_TVOS) && !defined(Q_OS_VISIONOS)
QPlatformMenuItem* QIOSTheme::createPlatformMenuItem() const
{
    return new QIOSMenuItem;
}

QPlatformMenu* QIOSTheme::createPlatformMenu() const
{
    return new QIOSMenu;
}
#endif

bool QIOSTheme::usePlatformNativeDialog(QPlatformTheme::DialogType type) const
{
    switch (type) {
#if !defined(Q_OS_TVOS) && defined(QT_IOS_FILE_DIALOG)
    case FileDialog:
        return !qt_apple_isApplicationExtension();
#endif
#if !defined(Q_OS_TVOS) && QT_IOS_SDK_AT_LEAST(8, 0)
    case MessageDialog:
        if (__builtin_available(iOS 8, *))
            return !qt_apple_isApplicationExtension();
        return false;
#endif
#if !defined(Q_OS_TVOS) && QT_IOS_SDK_AT_LEAST(14, 0)
    case ColorDialog:
        if (__builtin_available(iOS 14, *))
            return !qt_apple_isApplicationExtension();
        return false;
#endif
#if !defined(Q_OS_TVOS) && QT_IOS_SDK_AT_LEAST(13, 0)
    case FontDialog:
        if (__builtin_available(iOS 13, *))
            return !qt_apple_isApplicationExtension();
        return false;
#endif
    default:
        return false;
    }
}

QPlatformDialogHelper *QIOSTheme::createPlatformDialogHelper(QPlatformTheme::DialogType type) const
{
    switch (type) {
#ifndef Q_OS_TVOS
#ifdef QT_IOS_FILE_DIALOG
    case FileDialog:
        return new QIOSFileDialog();
        break;
#endif
#if QT_IOS_SDK_AT_LEAST(8, 0)
    case MessageDialog:
        if (__builtin_available(iOS 8, *))
            return new QIOSMessageDialog();
        return nullptr;
#endif
#if QT_IOS_SDK_AT_LEAST(14, 0)
    case ColorDialog:
        if (__builtin_available(iOS 14, *))
            return new QIOSColorDialog();
        return nullptr;
#endif
#if QT_IOS_SDK_AT_LEAST(13, 0)
    case FontDialog:
        if (__builtin_available(iOS 13, *))
            return new QIOSFontDialog();
        return nullptr;
#endif
#endif
    default:
        return 0;
    }
}

QVariant QIOSTheme::themeHint(ThemeHint hint) const
{
    switch (hint) {
    case QPlatformTheme::StyleNames:
        return QStringList(QStringLiteral("Fusion"));
    case KeyboardScheme:
        return QVariant(int(MacKeyboardScheme));
    case PreferFileIconFromTheme:
        return true;
    default:
        return QPlatformTheme::themeHint(hint);
    }
}

Qt::ColorScheme QIOSTheme::colorScheme() const
{
#if defined(Q_OS_VISIONOS)
    // On visionOS the concept of light or dark mode does not
    // apply, as the UI is constantly changing based on what
    // the lighting conditions are outside the headset, but
    // the OS reports itself as always being in dark mode.
    return Qt::ColorScheme::Dark;
#else
    if (s_colorSchemeOverride != Qt::ColorScheme::Unknown)
        return s_colorSchemeOverride;

#if !QT_IOS_USER_INTERFACE_STYLE
    return Qt::ColorScheme::Light; // dark mode arrived with iOS 13
#else
    if (__builtin_available(iOS 13, *)) {
        // Set the appearance based on the QUIWindow
        // Fallback to the UIScreen if no window is created yet
        UIUserInterfaceStyle appearance = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
        NSArray *windows = qt_apple_sharedApplication().windows;
        for (UIWindow *window in windows) {
            if ([window isKindOfClass:[QUIWindow class]]) {
                appearance = static_cast<QUIWindow*>(window).traitCollection.userInterfaceStyle;
                break;
            }
        }

        return appearance == UIUserInterfaceStyleDark
                           ? Qt::ColorScheme::Dark
                           : Qt::ColorScheme::Light;
    }
    return Qt::ColorScheme::Light;
#endif
#endif
}

void QIOSTheme::requestColorScheme(Qt::ColorScheme scheme)
{
#if defined(Q_OS_VISIONOS)
    Q_UNUSED(scheme);
#else
    s_colorSchemeOverride = scheme;

    const NSArray *windows = qt_apple_sharedApplication().windows;
    for (UIWindow *window in windows) {
        // don't apply a theme to windows we don't own
        if (qt_objc_cast<QUIWindow*>(window))
            applyTheme(window);
    }
#endif
}

Qt::ContrastPreference QIOSTheme::contrastPreference() const
{
#if QT_IOS_SDK_AT_LEAST(8, 0) // Darken Colors
    if (__builtin_available(iOS 8, *))
        return UIAccessibilityDarkerSystemColorsEnabled() ? Qt::ContrastPreference::HighContrast : Qt::ContrastPreference::NoPreference;
#endif
    return Qt::ContrastPreference::NoPreference;
}

Qt::MotionPreference QIOSTheme::motionPreference() const
{
#if QT_IOS_SDK_AT_LEAST(8, 0) // Reduce Motion
    if (__builtin_available(iOS 8, *))
        return UIAccessibilityIsReduceMotionEnabled() ? Qt::MotionPreference::ReducedMotion : Qt::MotionPreference::NoPreference;
#endif
    return Qt::MotionPreference::NoPreference;
}

void QIOSTheme::applyTheme(UIWindow *window)
{
#if !QT_IOS_USER_INTERFACE_STYLE
    Q_UNUSED(window); // windows have no appearance of their own before iOS 13
#else
    if (__builtin_available(iOS 13, *)) {
        const UIUserInterfaceStyle style = []{
            switch (s_colorSchemeOverride) {
            case Qt::ColorScheme::Dark:
                return UIUserInterfaceStyleDark;
            case Qt::ColorScheme::Light:
                return UIUserInterfaceStyleLight;
            case Qt::ColorScheme::Unknown:
                return UIUserInterfaceStyleUnspecified;
            }
        }();

        window.overrideUserInterfaceStyle = style;
    }
#endif
}

const QFont *QIOSTheme::font(Font type) const
{
    const auto *platformIntegration = QGuiApplicationPrivate::platformIntegration();
    const auto *coreTextFontDatabase = static_cast<QCoreTextFontDatabase *>(platformIntegration->fontDatabase());
    return coreTextFontDatabase->themeFont(type);
}

QIconEngine *QIOSTheme::createIconEngine(const QString &iconName) const
{
    return new QAppleIconEngine(iconName);
}

QIcon QIOSTheme::fileIcon(const QFileInfo &fileInfo, QPlatformTheme::IconOptions iconOptions) const
{
    return QIcon(new QAppleFileIconEngine(fileInfo, iconOptions));
}


QT_END_NAMESPACE
