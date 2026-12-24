#pragma once

#include "base/vector.h"

namespace mh::platform {

enum class FileResult : u8 {
    Ok,
    NotFound,
    TooLarge,
    Failed,
};

class File {
public:
    File() = default;
    ~File() { close(); }

    File(const File&) = delete;
    File& operator=(const File&) = delete;
    File(File&& other)
        : m_descriptor(other.m_descriptor)
    {
        other.m_descriptor = -1;
    }
    File& operator=(File&& other)
    {
        if (this != &other) {
            close();
            m_descriptor = other.m_descriptor;
            other.m_descriptor = -1;
        }
        return *this;
    }

    bool openForReading(const char* path);
    bool openForUpdate(const char* path);
    bool create(const char* path);
    void close();

    bool isOpen() const { return m_descriptor >= 0; }
    i64 size() const;
    isize readAt(u64 offset, void* buffer, usize length) const;
    bool readExactlyAt(u64 offset, void* buffer, usize length) const;
    bool writeAll(const void* data, usize length);
    bool writeAllAt(u64 offset, const void* data, usize length);
    bool truncate(u64 length);
    bool sync();

private:
    int m_descriptor { -1 };
};

class MappedFile {
public:
    MappedFile() = default;
    ~MappedFile() { unmap(); }

    MappedFile(const MappedFile&) = delete;
    MappedFile& operator=(const MappedFile&) = delete;

    bool map(const char* path, usize maximumSize);
    void unmap();

    const u8* data() const { return m_data; }
    usize size() const { return m_size; }

private:
    const u8* m_data { nullptr };
    usize m_size { 0 };
};

using DirectoryVisitor = void (*)(const char* name, void* context);

bool listDirectory(const char* path, DirectoryVisitor visitor, void* context);
bool renameFile(const char* from, const char* to);

FileResult readFile(const char* path, Vector<u8>& contents, usize maximumSize);
bool writeFileAtomically(const char* path, const void* data, usize length);
bool writeFileAtomically(const char* path, const void* header, usize headerLength, const void* data, usize length);
bool removeFile(const char* path);
bool makeDirectory(const char* path);
bool fileExists(const char* path);

}
