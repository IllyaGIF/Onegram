#include "platform/file.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

namespace mh::platform {

namespace {

int openRetrying(const char* path, int flags, mode_t mode)
{
    int descriptor;
    do {
        descriptor = open(path, flags, mode);
    } while (descriptor < 0 && errno == EINTR);
    return descriptor;
}

bool writeAll(int descriptor, const u8* data, usize length)
{
    while (length) {
        ssize_t written = write(descriptor, data, length);
        if (written < 0 && errno == EINTR)
            continue;
        if (written <= 0)
            return false;
        data += written;
        length -= static_cast<usize>(written);
    }
    return true;
}

}

bool MappedFile::map(const char* path, usize maximumSize)
{
    unmap();
    int descriptor = openRetrying(path, O_RDONLY, 0);
    if (descriptor < 0)
        return false;
    struct stat info;
    bool ok = fstat(descriptor, &info) == 0 && info.st_size > 0 && static_cast<u64>(info.st_size) <= maximumSize;
    if (ok) {
        void* address = mmap(nullptr, static_cast<usize>(info.st_size), PROT_READ, MAP_PRIVATE, descriptor, 0);
        ok = address != MAP_FAILED;
        if (ok) {
            m_data = static_cast<const u8*>(address);
            m_size = static_cast<usize>(info.st_size);
        }
    }
    close(descriptor);
    return ok;
}

void MappedFile::unmap()
{
    if (m_data)
        munmap(const_cast<u8*>(m_data), m_size);
    m_data = nullptr;
    m_size = 0;
}

FileResult readFile(const char* path, Vector<u8>& contents, usize maximumSize)
{
    contents.clear();
    int descriptor = openRetrying(path, O_RDONLY, 0);
    if (descriptor < 0)
        return errno == ENOENT ? FileResult::NotFound : FileResult::Failed;
    struct stat info;
    if (fstat(descriptor, &info) != 0) {
        close(descriptor);
        return FileResult::Failed;
    }
    if (info.st_size < 0 || static_cast<u64>(info.st_size) > maximumSize) {
        close(descriptor);
        return FileResult::TooLarge;
    }
    usize size = static_cast<usize>(info.st_size);
    u8* destination = contents.appendUninitialized(size);
    usize offset = 0;
    while (offset < size) {
        ssize_t got = read(descriptor, destination + offset, size - offset);
        if (got < 0 && errno == EINTR)
            continue;
        if (got <= 0)
            break;
        offset += static_cast<usize>(got);
    }
    close(descriptor);
    if (offset != size) {
        contents.clear();
        return FileResult::Failed;
    }
    return FileResult::Ok;
}

bool writeFileAtomically(const char* path, const void* data, usize length)
{
    return writeFileAtomically(path, nullptr, 0, data, length);
}

bool writeFileAtomically(const char* path, const void* header, usize headerLength, const void* data, usize length)
{
    char partial[1024];
    int written = snprintf(partial, sizeof(partial), "%s.partial", path);
    if (written <= 0 || static_cast<usize>(written) >= sizeof(partial))
        return false;
    int descriptor = openRetrying(partial, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (descriptor < 0)
        return false;
    bool ok = writeAll(descriptor, static_cast<const u8*>(header), headerLength)
        && writeAll(descriptor, static_cast<const u8*>(data), length) && fsync(descriptor) == 0;
    if (close(descriptor) != 0)
        ok = false;
    if (!ok || rename(partial, path) != 0) {
        unlink(partial);
        return false;
    }
    return true;
}

bool File::openForReading(const char* path)
{
    close();
    m_descriptor = openRetrying(path, O_RDONLY, 0);
    return m_descriptor >= 0;
}

bool File::openForUpdate(const char* path)
{
    close();
    m_descriptor = openRetrying(path, O_RDWR, 0);
    return m_descriptor >= 0;
}

bool File::create(const char* path)
{
    close();
    m_descriptor = openRetrying(path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    return m_descriptor >= 0;
}

void File::close()
{
    if (m_descriptor < 0)
        return;
    ::close(m_descriptor);
    m_descriptor = -1;
}

i64 File::size() const
{
    struct stat info;
    if (m_descriptor < 0 || fstat(m_descriptor, &info) != 0)
        return -1;
    return static_cast<i64>(info.st_size);
}

isize File::readAt(u64 offset, void* buffer, usize length) const
{
    while (true) {
        ssize_t got = pread(m_descriptor, buffer, length, static_cast<off_t>(offset));
        if (got < 0 && errno == EINTR)
            continue;
        return static_cast<isize>(got);
    }
}

bool File::readExactlyAt(u64 offset, void* buffer, usize length) const
{
    u8* destination = static_cast<u8*>(buffer);
    while (length) {
        isize got = readAt(offset, destination, length);
        if (got <= 0)
            return false;
        destination += got;
        offset += static_cast<u64>(got);
        length -= static_cast<usize>(got);
    }
    return true;
}

bool File::writeAll(const void* data, usize length)
{
    return m_descriptor >= 0 && platform::writeAll(m_descriptor, static_cast<const u8*>(data), length);
}

bool File::writeAllAt(u64 offset, const void* data, usize length)
{
    const u8* source = static_cast<const u8*>(data);
    while (length) {
        ssize_t written = pwrite(m_descriptor, source, length, static_cast<off_t>(offset));
        if (written < 0 && errno == EINTR)
            continue;
        if (written <= 0)
            return false;
        source += written;
        offset += static_cast<u64>(written);
        length -= static_cast<usize>(written);
    }
    return true;
}

bool File::sync()
{
    return m_descriptor >= 0 && fsync(m_descriptor) == 0;
}

bool File::truncate(u64 length)
{
    while (true) {
        if (ftruncate(m_descriptor, static_cast<off_t>(length)) == 0)
            return true;
        if (errno != EINTR)
            return false;
    }
}

bool listDirectory(const char* path, DirectoryVisitor visitor, void* context)
{
    DIR* directory = opendir(path);
    if (!directory)
        return false;
    while (dirent* entry = readdir(directory)) {
        if (entry->d_name[0] == '.' && (entry->d_name[1] == '\0' || (entry->d_name[1] == '.' && entry->d_name[2] == '\0')))
            continue;
        visitor(entry->d_name, context);
    }
    closedir(directory);
    return true;
}

bool renameFile(const char* from, const char* to)
{
    return rename(from, to) == 0;
}

bool removeFile(const char* path)
{
    return unlink(path) == 0 || errno == ENOENT;
}

bool makeDirectory(const char* path)
{
    return mkdir(path, 0700) == 0 || errno == EEXIST;
}

bool fileExists(const char* path)
{
    struct stat info;
    return stat(path, &info) == 0;
}

}
