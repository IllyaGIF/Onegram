// Copyright (C) 2026 IllyaGIF
// SPDX-License-Identifier: LicenseRef-Qt-Commercial OR LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#ifndef QTHREADLOCAL_P_H
#define QTHREADLOCAL_P_H

//
//  W A R N I N G
//  -------------
//
// This file is not part of the Qt API.  It exists purely as an
// implementation detail.  This header file may change from version to
// version without notice, or even be removed.
//
// We mean it.
//

#include <QtCore/private/qglobal_p.h>

#if QT_CONFIG(thread)
#  include <mutex>
#  include <pthread.h>
#endif

QT_BEGIN_NAMESPACE

namespace QtPrivate {

// A variable with one value-initialized instance per thread, for the places
// where Qt would otherwise declare it thread_local. Onegram builds Qt for
// 32-bit iOS 6, where the system has no thread-local storage (it arrived with
// iOS 9), so clang rejects thread_local. The values live in a POSIX
// thread-specific key instead, are created on first access in each thread and
// destroyed when that thread exits. As with pthread keys in general, the value
// belonging to the thread that calls exit() is not destroyed.
template <typename T>
class QThreadLocal
{
public:
    constexpr QThreadLocal() noexcept = default;
    Q_DISABLE_COPY_MOVE(QThreadLocal)

    T &operator*() { return local(); }
    T *operator->() { return &local(); }

private:
#if QT_CONFIG(thread)
    T &local()
    {
        std::call_once(m_keyCreated, [this] {
            const int error = pthread_key_create(&m_key, [](void *value) {
                delete static_cast<T *>(value);
            });
            Q_ASSERT(error == 0);
            Q_UNUSED(error);
        });
        if (void *value = pthread_getspecific(m_key))
            return *static_cast<T *>(value);
        T *value = new T();
        pthread_setspecific(m_key, value);
        return *value;
    }

    std::once_flag m_keyCreated;
    pthread_key_t m_key = {};
#else
    T &local() { return m_value; }

    T m_value = {};
#endif
};

} // namespace QtPrivate

QT_END_NAMESPACE

#endif // QTHREADLOCAL_P_H
