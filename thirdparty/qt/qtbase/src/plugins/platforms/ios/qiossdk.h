// Copyright (C) 2026 IllyaGIF
// SPDX-License-Identifier: LicenseRef-Qt-Commercial OR LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#ifndef QIOSSDK_H
#define QIOSSDK_H

#include <QtCore/qsystemdetection.h>

// The UIKit features the iOS platform plugin uses, by the version of the SDK
// it is built with. Onegram builds the plugin for iOS 6 with the iOS 6.1 SDK,
// so a feature is available at run time exactly when the SDK declares it.
// tvOS starts at 9 and visionOS has all of them.

#define QT_IOS_SDK_AT_LEAST(major, minor) \
    QT_APPLE_SDK_EQUAL_OR_ABOVE(IOS(major, minor), TVOS(major < 9 ? 9 : major, minor), VISIONOS(1))

// UIKeyCommand (hardware keyboard shortcuts)
#define QT_IOS_KEY_COMMANDS QT_IOS_SDK_AT_LEAST(7, 0)
// UITraitCollection
#define QT_IOS_TRAIT_COLLECTIONS QT_IOS_SDK_AT_LEAST(8, 0)
// UIPress with its UIKey (keyboard presses) and the presses* responder methods
#define QT_IOS_PRESSES QT_IOS_SDK_AT_LEAST(13, 4)
// UITouch type, force and coalesced touches
#define QT_IOS_TOUCH_DETAILS QT_IOS_SDK_AT_LEAST(9, 0)
// safeAreaInsets and the other safe area layout APIs
#define QT_IOS_SAFE_AREA QT_IOS_SDK_AT_LEAST(11, 0)
// UIInteraction and the interactions of UIView
#define QT_IOS_INTERACTIONS QT_IOS_SDK_AT_LEAST(11, 0)
// UIScene, UIWindowScene and the scene based application life cycle
#define QT_IOS_SCENES QT_IOS_SDK_AT_LEAST(13, 0)
// Light and dark appearance (UIUserInterfaceStyle) and increased contrast
#define QT_IOS_USER_INTERFACE_STYLE QT_IOS_SDK_AT_LEAST(13, 0)
// Editing interactions (UIEditingInteractionConfiguration, UITextInteraction)
#define QT_IOS_EDITING_INTERACTIONS QT_IOS_SDK_AT_LEAST(13, 0)
// Pointer devices: UIHoverGestureRecognizer and scroll gestures from
// trackpads and mice
#define QT_IOS_POINTER_DEVICES QT_IOS_SDK_AT_LEAST(13, 4)
// UITextInput describes writing directions with NSWritingDirection; earlier
// SDKs declare UITextWritingDirection, with the same values
#define QT_IOS_NS_WRITING_DIRECTION QT_IOS_SDK_AT_LEAST(13, 0)

#endif // QIOSSDK_H
