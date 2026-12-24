#include "platform/cpu_sampler.h"

#if MH_HAS_CPU_SAMPLER

#include "platform/trace.h"

#include <dlfcn.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <stdio.h>
#include <string.h>

namespace mh::platform {

namespace {

constexpr usize kMaximumWalkedFrames = 24;
constexpr usize kMaximumReportedFrames = 8;

#if defined(__arm64__)
using ImageHeader = mach_header_64;
using ImageSegment = segment_command_64;
using ThreadState = arm_thread_state64_t;
constexpr u32 kImageSegmentCommand = LC_SEGMENT_64;
constexpr thread_state_flavor_t kThreadStateFlavor = ARM_THREAD_STATE64;
constexpr mach_msg_type_number_t kThreadStateCount = ARM_THREAD_STATE64_COUNT;

uptr framePointer(const ThreadState& state)
{
    return state.__fp;
}
#else
using ImageHeader = mach_header;
using ImageSegment = segment_command;
using ThreadState = arm_thread_state_t;
constexpr u32 kImageSegmentCommand = LC_SEGMENT;
constexpr thread_state_flavor_t kThreadStateFlavor = ARM_THREAD_STATE;
constexpr mach_msg_type_number_t kThreadStateCount = ARM_THREAD_STATE_COUNT;

uptr framePointer(const ThreadState& state)
{
    return state.__r[7];
}
#endif

uptr codeAddress(uptr address)
{
    return address & ~static_cast<uptr>(1);
}

}

void CpuSampler::startForCurrentThread()
{
    if (m_thread.isRunning())
        return;
    Dl_info image {};
    if (!dladdr(reinterpret_cast<const void*>(&CpuSampler::run), &image) || !image.dli_fbase)
        return;
    const auto* header = static_cast<const ImageHeader*>(image.dli_fbase);
    const u8* cursor = reinterpret_cast<const u8*>(header + 1);
    const u8* uuid = nullptr;
    m_textStart = reinterpret_cast<uptr>(header);
    m_textEnd = m_textStart;
    for (u32 index = 0; index < header->ncmds; ++index) {
        const auto* command = reinterpret_cast<const load_command*>(cursor);
        if (command->cmd == LC_UUID)
            uuid = reinterpret_cast<const uuid_command*>(command)->uuid;
        else if (command->cmd == kImageSegmentCommand) {
            const auto* segment = reinterpret_cast<const ImageSegment*>(command);
            if (!strcmp(segment->segname, SEG_TEXT)) {
                m_textEnd = m_textStart + static_cast<uptr>(segment->vmsize);
                m_linkedTextStart = static_cast<uptr>(segment->vmaddr);
            }
        }
        cursor += command->cmdsize;
    }
    pthread_t thread = pthread_self();
    m_target = pthread_mach_thread_np(thread);
    m_stackHigh = reinterpret_cast<uptr>(pthread_get_stackaddr_np(thread));
    m_stackLow = m_stackHigh - pthread_get_stacksize_np(thread);
    m_stopping = false;
    m_lineLength = 0;
    if (!m_thread.start(&CpuSampler::run, this, kThreadStackSize, "matterhorn.sampler"))
        return;
    char identifier[33] {};
    for (usize index = 0; uuid && index < 16; ++index)
        snprintf(identifier + index * 2, 3, "%02x", uuid[index]);
    trace::event("cpu.sampler", trace::navigation(), "interval_ms=%u uuid=%s", kIntervalMilliseconds, identifier);
}

void CpuSampler::stop()
{
    if (!m_thread.isRunning())
        return;
    {
        MutexLocker locker(m_mutex);
        m_stopping = true;
        m_wake.signal();
    }
    m_thread.join();
}

void CpuSampler::run(void* opaque)
{
    CpuSampler& self = *static_cast<CpuSampler*>(opaque);
    self.m_mutex.lock();
    while (!self.m_stopping) {
        self.m_wake.waitFor(self.m_mutex, kIntervalMilliseconds);
        if (self.m_stopping)
            break;
        self.m_mutex.unlock();
        self.sample();
        self.m_mutex.lock();
    }
    self.m_mutex.unlock();
}

void CpuSampler::sample()
{
    thread_basic_info_data_t info;
    mach_msg_type_number_t infoCount = THREAD_BASIC_INFO_COUNT;
    if (thread_info(m_target, THREAD_BASIC_INFO, reinterpret_cast<thread_info_t>(&info), &infoCount) != KERN_SUCCESS
        || info.run_state != TH_STATE_RUNNING || thread_suspend(m_target) != KERN_SUCCESS)
        return;
    uptr frames[kMaximumWalkedFrames];
    usize count = 0;
    ThreadState state;
    mach_msg_type_number_t stateCount = kThreadStateCount;
    if (thread_get_state(m_target, kThreadStateFlavor, reinterpret_cast<thread_state_t>(&state), &stateCount) == KERN_SUCCESS) {
        frames[count++] = codeAddress(state.__pc);
        frames[count++] = codeAddress(state.__lr);
        uptr pointer = framePointer(state);
        while (count < kMaximumWalkedFrames && pointer >= m_stackLow && pointer <= m_stackHigh - 2 * sizeof(uptr)
            && !(pointer & (sizeof(uptr) - 1))) {
            uptr record[2];
            vm_size_t bytes = 0;
            if (vm_read_overwrite(mach_task_self(), pointer, sizeof(record), reinterpret_cast<vm_address_t>(record), &bytes) != KERN_SUCCESS
                || bytes != sizeof(record) || record[0] <= pointer)
                break;
            frames[count++] = codeAddress(record[1]);
            pointer = record[0];
        }
    }
    thread_resume(m_target);
    if (!count)
        return;

    char stack[kMaximumReportedFrames * (2 * sizeof(uptr) + 1) + 2];
    usize length = 0;
    usize reported = 0;
    for (usize index = 0; index < count && reported < kMaximumReportedFrames; ++index) {
        const uptr address = frames[index];
        const bool inText = address >= m_textStart && address < m_textEnd;
        if (!inText && index)
            continue;
        if (length)
            stack[length++] = '<';
        if (inText) {
            length += static_cast<usize>(snprintf(stack + length, sizeof(stack) - length, "%lx",
                static_cast<unsigned long>(address - m_textStart + m_linkedTextStart)));
        } else {
            Dl_info image {};
            stack[length++] = dladdr(reinterpret_cast<const void*>(address), &image) ? 'S' : 'J';
        }
        ++reported;
    }
    stack[length++] = ';';
    if (m_lineLength + length >= sizeof(m_line)) {
        m_line[m_lineLength] = '\0';
        trace::event("cpu.stacks", trace::navigation(), "%s", m_line);
        m_lineLength = 0;
    }
    memcpy(m_line + m_lineLength, stack, length);
    m_lineLength += length;
}

}

#endif
