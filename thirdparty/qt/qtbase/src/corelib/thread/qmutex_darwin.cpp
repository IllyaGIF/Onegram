// Copyright (C) 2026 IllyaGIF
// SPDX-License-Identifier: LicenseRef-Qt-Commercial OR LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

// QMutexPrivate for Apple systems without os_sync_wait_on_address (before
// macOS 14.4 and iOS 17.4), where QMutex cannot use a futex. Darwin has no
// unnamed POSIX semaphores, so the waiters sleep on a dispatch semaphore.

#include "qplatformdefs.h"
#include "qmutex.h"
#include "qmutex_p.h"

#include <chrono>

QT_BEGIN_NAMESPACE

QMutexPrivate::QMutexPrivate()
    : semaphore(dispatch_semaphore_create(0))
{
    Q_CHECK_PTR(semaphore);
}

QMutexPrivate::~QMutexPrivate()
{
    dispatch_release(semaphore);
}

bool QMutexPrivate::wait(QDeadlineTimer timeout)
{
    if (timeout.isForever()) {
        dispatch_semaphore_wait(semaphore, DISPATCH_TIME_FOREVER);
        return true;
    }

    const std::chrono::nanoseconds remaining = timeout.remainingTimeAsDuration();
    const dispatch_time_t deadline = dispatch_time(DISPATCH_TIME_NOW, int64_t(remaining.count()));
    return dispatch_semaphore_wait(semaphore, deadline) == 0;
}

void QMutexPrivate::wakeUp() noexcept
{
    dispatch_semaphore_signal(semaphore);
}

QT_END_NAMESPACE
