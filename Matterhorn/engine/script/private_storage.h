#pragma once

#include "base/ref.h"
#include "platform/file.h"

namespace mh::script {

class PrivateStorage {
public:
    static Ref<PrivateStorage> create();
    static void destroy(PrivateStorage* storage);

    PrivateStorage(const PrivateStorage&) = delete;
    PrivateStorage& operator=(const PrivateStorage&) = delete;

    const char* profile() const { return m_profile; }

    static constexpr usize kMaximumBytes = 16u << 20;

    AtomicRefCount refCount { 1 };

private:
    explicit PrivateStorage(u32 id);
    ~PrivateStorage();

    char m_profile[24];
};

class StorageFile {
public:
    bool openForReading(const char* path);
    i64 size() const;
    bool readExactlyAt(u64 offset, void* buffer, usize length) const;

private:
    platform::File m_file;
    Vector<char> m_privatePath;
};

bool isPrivatePath(const char* path);
bool hasPrivateRoom(const char* path, usize length);
platform::FileResult readStorageFile(const char* path, Vector<u8>& contents, usize maximumSize);
bool writeStorageFile(const char* path, const void* header, usize headerLength, const void* data, usize length);
bool removeStorageFile(const char* path);
bool makeStorageDirectory(const char* path);
int tryLockStorageFile(const char* path, bool shared);
void unlockStorageFile(int descriptor);

}
