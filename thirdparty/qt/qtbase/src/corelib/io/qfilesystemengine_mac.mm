// Copyright (C) 2019 The Qt Company Ltd.
// SPDX-License-Identifier: LicenseRef-Qt-Commercial OR LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only
// Qt-Security score:significant reason:default

#include "qplatformdefs.h"
#include "qfilesystemengine_p.h"
#include "qfile.h"
#include "qurl.h"

#include <QtCore/private/qcore_mac_p.h>
#include <CoreFoundation/CoreFoundation.h>

#ifdef QT_DARWIN_FILE_TRASH // otherwise see qfilesystemengine_unix.cpp

QT_BEGIN_NAMESPACE

/*
    This implementation does not enable the "put back" option in Finder
    for the trashed object. The only way to get this is to use Finder automation,
    which would query the user for permission to access Finder using a modal,
    blocking dialog - which we definitely can't have in a console application.

    Using Finder would also play the trash sound, which we don't want either in
    such a core API; applications that want that can play the sound themselves.
*/
//static
bool QFileSystemEngine::supportsMoveFileToTrash()
{
    if (__builtin_available(macOS 10.8, iOS 11, tvOS 11, watchOS 4, *))
        return true;
    return false;
}

//static
bool QFileSystemEngine::moveFileToTrash(const QFileSystemEntry &source,
                                        QFileSystemEntry &newLocation, QSystemError &error)
{
    QMacAutoReleasePool pool;

    QFileInfo info(source.filePath());
    NSString *filepath = info.filePath().toNSString();
    NSURL *fileurl = [NSURL fileURLWithPath:filepath isDirectory:info.isDir()];
    NSURL *resultingUrl = nil;
    NSError *nserror = nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (__builtin_available(macOS 10.8, iOS 11, tvOS 11, watchOS 4, *)) {
        if ([fm trashItemAtURL:fileurl resultingItemURL:&resultingUrl error:&nserror] != YES) {
            error = QSystemError(nserror.code, QSystemError::NativeError);
            return false;
        }
        newLocation = QFileSystemEntry(QUrl::fromNSURL(resultingUrl).path());
        return true;
    }
    error = QSystemError(ENOSYS, QSystemError::StandardLibraryError);
    return false;
}

QT_END_NAMESPACE

#endif // QT_DARWIN_FILE_TRASH
