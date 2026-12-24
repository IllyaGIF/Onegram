#include "script/script_memory.h"

#include "base/check.h"
#include "base/memory.h"
#include "base/utility.h"
#include "platform/trace.h"

#include <errno.h>
#include <stdio.h>
#include <string.h>

namespace mh::script {

namespace {

#if defined(__ANDROID__)
constexpr usize kMappingThreshold = 64u << 20;
constexpr usize kReclaimInterval = 128u << 20;
#else
constexpr usize kMappingThreshold = 256u << 10;
constexpr usize kReclaimInterval = 16u << 20;
#endif

void reclaimPages(void* address, usize size, platform::ReclaimMode mode)
{
    if (!platform::reclaimDiskMemory(address, size, mode)) {
        const int error = errno;
        platform::trace::event("js.disk_reclaim_error", platform::trace::navigation(),
            "bytes=%zu synchronous=%d errno=%d", size, mode == platform::ReclaimMode::Synchronous, error);
    }
}

}

ScriptMemory::~ScriptMemory()
{
    MH_CHECK(!m_mappings);
}

bool ScriptMemory::configure(const char* directory)
{
    if (!directory || !directory[0])
        return true;
    usize length = strlen(directory);
    if (length >= sizeof(m_directory))
        return false;
    memcpy(m_directory, directory, length + 1);
    return true;
}

void* ScriptMemory::allocate(usize size, bool zeroed)
{
    constexpr usize maximum = ~static_cast<usize>(0);
    if (size > maximum - sizeof(Header))
        return nullptr;
    usize total = size + sizeof(Header);
    Header* header = nullptr;
    if (size >= kMappingThreshold && m_directory[0]) {
        if (m_growthSinceReclaim >= kReclaimInterval)
            reclaim(platform::ReclaimMode::Background);
        usize page = platform::memoryPageSize();
        if (total > maximum - (page - 1))
            return nullptr;
        usize mapped = (total + page - 1) / page * page;
        if (!memory::reserveExternal(Pool::Script, mapped))
            return nullptr;
        void* mapping = platform::allocateDiskMemory(m_directory, mapped);
        if (!mapping) {
            memory::releaseExternal(Pool::Script, mapped);
            if (!m_reportedMappingFailure) {
                fprintf(stderr, "[script] disk-backed allocation unavailable; using heap memory\n");
                m_reportedMappingFailure = true;
            }
        } else {
            header = constructAt<Header>(mapping, Header { size, mapped, nullptr, m_mappings });
            if (m_mappings)
                m_mappings->previous = header;
            m_mappings = header;
            m_mappedBytes += mapped;
            m_growthSinceReclaim += mapped;
        }
    }
    if (!header) {
        void* allocation = memory::tryAllocateSized(Pool::Script, total);
        if (!allocation)
            return nullptr;
        header = constructAt<Header>(allocation, Header { size, 0, nullptr, nullptr });
        if (zeroed)
            memset(header + 1, 0, size);
    }
    return header + 1;
}

void ScriptMemory::free(void* pointer)
{
    if (!pointer)
        return;
    Header* header = static_cast<Header*>(pointer) - 1;
    if (!header->mappingSize) {
        memory::deallocateSized(Pool::Script, header);
        return;
    }
    if (header->previous)
        header->previous->next = header->next;
    else
        m_mappings = header->next;
    if (header->next)
        header->next->previous = header->previous;
    usize size = header->mappingSize;
    m_mappedBytes -= size;
    m_growthSinceReclaim -= min(size, m_growthSinceReclaim);
    platform::freeDiskMemory(header, size);
    memory::releaseExternal(Pool::Script, size);
}

void* ScriptMemory::reallocate(void* pointer, usize size)
{
    if (!pointer)
        return size ? allocate(size) : nullptr;
    if (!size) {
        free(pointer);
        return nullptr;
    }
    Header* header = static_cast<Header*>(pointer) - 1;
    if (header->mappingSize && size >= kMappingThreshold && size <= header->mappingSize - sizeof(Header)) {
        header->size = size;
        return pointer;
    }
    if (!header->mappingSize && (size < kMappingThreshold || !m_directory[0])) {
        if (size > ~static_cast<usize>(0) - sizeof(Header))
            return nullptr;
        void* allocation = memory::tryReallocateSized(Pool::Script, header, size + sizeof(Header));
        if (!allocation)
            return nullptr;
        Header* resized = static_cast<Header*>(allocation);
        resized->size = size;
        return resized + 1;
    }
    void* resized = allocate(size);
    if (!resized)
        return nullptr;
    const usize length = min(header->size, size);
    Header* target = static_cast<Header*>(resized) - 1;
    if (!target->mappingSize || length <= kReclaimInterval) {
        memcpy(resized, pointer, length);
    } else {
        const usize page = platform::memoryPageSize();
        usize copied = 0;
        usize released = page;
        while (copied < length) {
            const usize chunk = min(length - copied, kReclaimInterval);
            memcpy(static_cast<u8*>(resized) + copied, static_cast<const u8*>(pointer) + copied, chunk);
            copied += chunk;
            const usize end = (sizeof(Header) + copied) / page * page;
            if (copied < length && end > released) {
                reclaimPages(reinterpret_cast<u8*>(target) + released, end - released, platform::ReclaimMode::Background);
                released = end;
            }
        }
    }
    free(pointer);
    return resized;
}

usize ScriptMemory::usableSize(const void* pointer)
{
    return pointer ? (static_cast<const Header*>(pointer) - 1)->size : 0;
}

void ScriptMemory::reclaim(platform::ReclaimMode mode)
{
    platform::trace::Scope timing("js.disk_reclaim");
    usize page = platform::memoryPageSize();
    for (Header* header = m_mappings; header; header = header->next) {
        if (header->mappingSize > page)
            reclaimPages(reinterpret_cast<u8*>(header) + page, header->mappingSize - page, mode);
    }
    m_growthSinceReclaim = 0;
}

}
