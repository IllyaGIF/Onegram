#include "script/private_storage.h"

#include "base/memory.h"
#include "platform/thread.h"
#include "script/idb_store.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/file.h>
#include <unistd.h>

namespace mh::script {

namespace {

constexpr char kScheme[] = "memory:";
constexpr int kFirstDescriptor = 1 << 30;

struct PrivateFile {
    Vector<char> path;
    Vector<u8> contents;
};

struct PrivateLock {
    Vector<char> path;
    int descriptor;
    bool shared;
};

struct PrivateFiles {
    platform::Mutex mutex;
    Vector<PrivateFile> files;
    Vector<PrivateLock> locks;
    int nextDescriptor { kFirstDescriptor };
    u32 nextProfile { 1 };

    PrivateFile* find(const char* path)
    {
        for (PrivateFile& file : files) {
            if (!strcmp(file.path.data(), path))
                return &file;
        }
        return nullptr;
    }
};

PrivateFiles& privateFiles()
{
    static PrivateFiles files;
    return files;
}

usize profileLength(const char* path)
{
    const char* end = strchr(path, '/');
    return end ? static_cast<usize>(end - path) + 1 : strlen(path);
}

bool hasRoom(PrivateFiles& store, const char* path, usize length)
{
    const usize prefix = profileLength(path);
    usize used = 0;
    for (const PrivateFile& file : store.files) {
        if (!strncmp(file.path.data(), path, prefix) && strcmp(file.path.data(), path))
            used += file.contents.size();
    }
    return length <= PrivateStorage::kMaximumBytes && used <= PrivateStorage::kMaximumBytes - length;
}

}

PrivateStorage::PrivateStorage(u32 id)
{
    snprintf(m_profile, sizeof(m_profile), "%s%u", kScheme, id);
}

PrivateStorage::~PrivateStorage()
{
    discardWebStorage(m_profile);
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    const usize length = strlen(m_profile);
    for (usize index = store.files.size(); index; --index) {
        const char* path = store.files[index - 1].path.data();
        if (!strncmp(path, m_profile, length) && path[length] == '/')
            store.files.removeUnordered(index - 1);
    }
}

Ref<PrivateStorage> PrivateStorage::create()
{
    PrivateFiles& store = privateFiles();
    u32 id;
    {
        platform::MutexLocker locker(store.mutex);
        id = store.nextProfile++;
    }
    return Ref<PrivateStorage>::adopt(new (memory::allocate(Pool::Base, sizeof(PrivateStorage)), PlacementTag {}) PrivateStorage(id));
}

void PrivateStorage::destroy(PrivateStorage* storage)
{
    storage->~PrivateStorage();
    memory::deallocate(Pool::Base, storage, sizeof(PrivateStorage));
}

bool isPrivatePath(const char* path)
{
    return path && !strncmp(path, kScheme, sizeof(kScheme) - 1);
}

bool hasPrivateRoom(const char* path, usize length)
{
    if (!isPrivatePath(path))
        return true;
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    return hasRoom(store, path, length);
}

platform::FileResult readStorageFile(const char* path, Vector<u8>& contents, usize maximumSize)
{
    if (!isPrivatePath(path))
        return platform::readFile(path, contents, maximumSize);
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    const PrivateFile* file = store.find(path);
    if (!file)
        return platform::FileResult::NotFound;
    if (file->contents.size() > maximumSize)
        return platform::FileResult::TooLarge;
    contents.clear();
    contents.append(file->contents.data(), file->contents.size());
    return platform::FileResult::Ok;
}

bool writeStorageFile(const char* path, const void* header, usize headerLength, const void* data, usize length)
{
    if (!isPrivatePath(path))
        return platform::writeFileAtomically(path, header, headerLength, data, length);
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    if (!hasRoom(store, path, headerLength + length))
        return false;
    PrivateFile* file = store.find(path);
    if (!file) {
        PrivateFile created;
        created.path.append(path, strlen(path) + 1);
        store.files.push(move(created));
        file = &store.files.last();
    }
    file->contents = Vector<u8>();
    file->contents.reserve(headerLength + length);
    file->contents.append(static_cast<const u8*>(header), headerLength);
    file->contents.append(static_cast<const u8*>(data), length);
    return true;
}

bool removeStorageFile(const char* path)
{
    if (!isPrivatePath(path))
        return platform::removeFile(path);
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    if (PrivateFile* file = store.find(path))
        store.files.removeUnordered(static_cast<usize>(file - store.files.data()));
    return true;
}

bool makeStorageDirectory(const char* path)
{
    return isPrivatePath(path) || platform::makeDirectory(path);
}

bool StorageFile::openForReading(const char* path)
{
    if (!isPrivatePath(path))
        return m_file.openForReading(path);
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    if (!store.find(path)) {
        errno = ENOENT;
        return false;
    }
    m_privatePath.append(path, strlen(path) + 1);
    return true;
}

i64 StorageFile::size() const
{
    if (m_privatePath.isEmpty())
        return m_file.size();
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    const PrivateFile* file = store.find(m_privatePath.data());
    return file ? static_cast<i64>(file->contents.size()) : -1;
}

bool StorageFile::readExactlyAt(u64 offset, void* buffer, usize length) const
{
    if (m_privatePath.isEmpty())
        return m_file.readExactlyAt(offset, buffer, length);
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    const PrivateFile* file = store.find(m_privatePath.data());
    if (!file || offset > file->contents.size() || length > file->contents.size() - offset)
        return false;
    memcpy(buffer, file->contents.data() + offset, length);
    return true;
}

int tryLockStorageFile(const char* path, bool shared)
{
    if (isPrivatePath(path)) {
        PrivateFiles& store = privateFiles();
        platform::MutexLocker locker(store.mutex);
        for (const PrivateLock& lock : store.locks) {
            if ((!shared || !lock.shared) && !strcmp(lock.path.data(), path))
                return -1;
        }
        PrivateLock lock;
        lock.path.append(path, strlen(path) + 1);
        lock.descriptor = store.nextDescriptor;
        lock.shared = shared;
        store.nextDescriptor = store.nextDescriptor == 0x7fffffff ? kFirstDescriptor : store.nextDescriptor + 1;
        store.locks.push(move(lock));
        return store.locks.last().descriptor;
    }
    int descriptor = open(path, O_CREAT | O_RDWR | O_NOFOLLOW, 0600);
    if (descriptor < 0)
        return -2;
    if (flock(descriptor, (shared ? LOCK_SH : LOCK_EX) | LOCK_NB) == 0)
        return descriptor;
    int status = errno == EWOULDBLOCK || errno == EINTR ? -1 : -2;
    close(descriptor);
    return status;
}

void unlockStorageFile(int descriptor)
{
    if (descriptor < 0)
        return;
    if (descriptor < kFirstDescriptor) {
        close(descriptor);
        return;
    }
    PrivateFiles& store = privateFiles();
    platform::MutexLocker locker(store.mutex);
    for (usize index = 0; index < store.locks.size(); ++index) {
        if (store.locks[index].descriptor == descriptor) {
            store.locks.removeUnordered(index);
            return;
        }
    }
}

}
