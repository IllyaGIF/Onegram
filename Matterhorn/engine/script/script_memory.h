#pragma once

#include "base/compiler.h"
#include "platform/disk_memory.h"

namespace mh::script {

class ScriptMemory {
public:
    ScriptMemory() = default;
    ~ScriptMemory();

    ScriptMemory(const ScriptMemory&) = delete;
    ScriptMemory& operator=(const ScriptMemory&) = delete;

    bool configure(const char* directory);
    void* allocate(usize size, bool zeroed = false);
    void* reallocate(void* pointer, usize size);
    void free(void* pointer);
    static usize usableSize(const void* pointer);
    void reclaim(platform::ReclaimMode mode = platform::ReclaimMode::Synchronous);
    usize mappedBytes() const { return m_mappedBytes; }

private:
    struct alignas(16) Header {
        usize size;
        usize mappingSize;
        Header* previous;
        Header* next;
    };

    Header* m_mappings { nullptr };
    usize m_mappedBytes { 0 };
    usize m_growthSinceReclaim { 0 };
    char m_directory[512] {};
    bool m_reportedMappingFailure { false };
};

}
