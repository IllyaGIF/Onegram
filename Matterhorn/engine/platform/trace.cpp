#include "platform/trace.h"

#include "platform/clock.h"

#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <syslog.h>
#include <sys/time.h>
#include <sys/resource.h>
#if defined(__ANDROID__)
#include <android/log.h>
#endif

namespace mh::platform::trace {

namespace {

struct ActiveScope {
    u32 id;
    u32 nav;
    u64 start;
    const char* stage;
    char label[144];
    pthread_t thread;
};

struct Request {
    u32 id;
    u32 nav;
    u64 start;
    u64 phaseStart;
    u64 progress;
    u64 bytes;
    const char* stage;
    char host[104];
    char path[144];
};

pthread_mutex_t g_mutex = PTHREAD_MUTEX_INITIALIZER;
pthread_mutex_t g_monitorMutex = PTHREAD_MUTEX_INITIALIZER;
pthread_cond_t g_condition = PTHREAD_COND_INITIALIZER;
pthread_t g_thread;
u32 g_monitorUsers = 0;
bool g_enabled = true;
bool g_stop = false;
bool g_waitingForWork = false;
u32 g_nextId = 0;
u32 g_navigation = 0;
u32 g_errorNavigation = 0;
u32 g_errors = 0;
ActiveScope g_scopes[32] {};
Request g_requests[256] {};

u32 nextId()
{
    u32 id = __atomic_add_fetch(&g_nextId, 1, __ATOMIC_RELAXED);
    return id ? id : __atomic_add_fetch(&g_nextId, 1, __ATOMIC_RELAXED);
}

void label(char* output, usize capacity, StringView input)
{
    usize size = 0;
    while (size + 1 < capacity && size < input.length()) {
        unsigned char c = static_cast<unsigned char>(input[size]);
        if (c == '?' || c == '#')
            break;
        output[size] = c < 32 || c == 127 ? '_' : static_cast<char>(c);
        ++size;
    }
    output[size] = 0;
}

Request* findRequest(u32 id)
{
    if (!id)
        return nullptr;
    for (Request& request : g_requests) {
        if (request.id == id)
            return &request;
    }
    return nullptr;
}

double milliseconds(u64 start, u64 end)
{
    return static_cast<double>(end - start) / 1000;
}

#if defined(__APPLE__)
constexpr usize kLineBufferSize = 64 * 1024;
pthread_mutex_t g_lineMutex = PTHREAD_MUTEX_INITIALIZER;
pthread_cond_t g_lineReady = PTHREAD_COND_INITIALIZER;
char g_lines[2][kLineBufferSize];
usize g_lineBytes = 0;
u32 g_lineBuffer = 0;
bool g_lineWriterStarted = false;

void* writeLines(void*)
{
    pthread_mutex_lock(&g_lineMutex);
    for (;;) {
        while (!g_lineBytes)
            pthread_cond_wait(&g_lineReady, &g_lineMutex);
        const char* lines = g_lines[g_lineBuffer];
        const usize bytes = g_lineBytes;
        g_lineBuffer ^= 1;
        g_lineBytes = 0;
        pthread_mutex_unlock(&g_lineMutex);
        for (usize offset = 0; offset < bytes; offset += strlen(lines + offset) + 1)
            syslog(LOG_NOTICE, "%s", lines + offset);
        pthread_mutex_lock(&g_lineMutex);
    }
    return nullptr;
}

void writeLine(const char* line)
{
    const usize size = strlen(line) + 1;
    pthread_mutex_lock(&g_lineMutex);
    if (!g_lineWriterStarted) {
        pthread_t writer;
        g_lineWriterStarted = pthread_create(&writer, nullptr, &writeLines, nullptr) == 0;
        if (g_lineWriterStarted)
            pthread_detach(writer);
    }
    const bool queued = g_lineWriterStarted && g_lineBytes + size <= kLineBufferSize;
    if (queued) {
        memcpy(g_lines[g_lineBuffer] + g_lineBytes, line, size);
        g_lineBytes += size;
        pthread_cond_signal(&g_lineReady);
    }
    pthread_mutex_unlock(&g_lineMutex);
    if (!queued)
        syslog(LOG_NOTICE, "%s", line);
}
#endif

void* monitor(void*)
{
    pthread_mutex_lock(&g_mutex);
    while (!g_stop) {
        bool work = false;
        for (const ActiveScope& scope : g_scopes)
            work = work || scope.id != 0;
        for (const Request& request : g_requests)
            work = work || request.id != 0;
        if (!work) {
            g_waitingForWork = true;
            pthread_cond_wait(&g_condition, &g_mutex);
            g_waitingForWork = false;
            continue;
        }
        timeval now;
        gettimeofday(&now, nullptr);
        timespec deadline { now.tv_sec + 2, static_cast<long>(now.tv_usec) * 1000 };
        pthread_cond_timedwait(&g_condition, &g_mutex, &deadline);
        if (g_stop)
            break;
        u64 tick = monotonicMicroseconds();
        ActiveScope active {};
        Request slow[12] {};
        u32 pending = 0;
        u32 count = 0;
        for (const ActiveScope& scope : g_scopes) {
            if (scope.id && (!active.id || scope.start >= active.start))
                active = scope;
        }
        for (const Request& request : g_requests) {
            if (!request.id)
                continue;
            ++pending;
            if (count < 12 && tick - request.progress >= 2000000)
                slow[count++] = request;
        }
        pthread_mutex_unlock(&g_mutex);
        rusage usage {};
        getrusage(RUSAGE_SELF, &usage);
        double cpu = usage.ru_utime.tv_sec * 1000.0 + usage.ru_utime.tv_usec / 1000.0 + usage.ru_stime.tv_sec * 1000.0 + usage.ru_stime.tv_usec / 1000.0;
#if defined(__APPLE__)
        long rss = usage.ru_maxrss / 1024;
#else
        long rss = usage.ru_maxrss;
#endif
        event("watch", navigation(), "pending=%u cpu_total_ms=%.1f peak_rss_kib=%ld active=%s active_nav=%u span=%u active_ms=%.1f label=%s", pending, cpu, rss, active.id ? active.stage : "idle", active.nav, active.id, active.id ? milliseconds(active.start, tick) : 0, active.id ? active.label : "");
        for (u32 index = 0; index < count; ++index) {
            const Request& request = slow[index];
            event("request.wait", request.nav, "req=%u phase=%s phase_ms=%.1f total_ms=%.1f idle_ms=%.1f bytes=%llu host=%s path=%s", request.id, request.stage, milliseconds(request.phaseStart, tick), milliseconds(request.start, tick), milliseconds(request.progress, tick), static_cast<unsigned long long>(request.bytes), request.host, request.path);
        }
        pthread_mutex_lock(&g_mutex);
    }
    pthread_mutex_unlock(&g_mutex);
    return nullptr;
}

}

void notice(const char* format, ...)
{
    char line[256];
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(line, sizeof(line), format, arguments);
    va_end(arguments);
#if defined(__APPLE__)
    syslog(LOG_NOTICE, "%s", line);
#else
    fprintf(stderr, "%s\n", line);
#endif
}

void setEnabled(bool enabled)
{
    __atomic_store_n(&g_enabled, enabled, __ATOMIC_RELAXED);
}

bool enabled()
{
    return __atomic_load_n(&g_enabled, __ATOMIC_RELAXED);
}

u32 navigation()
{
    return __atomic_load_n(&g_navigation, __ATOMIC_RELAXED);
}

void event(const char* name, u32 nav)
{
    event(name, nav, "%s", "");
}

void event(const char* name, u32 nav, const char* format, ...)
{
    if (!enabled())
        return;
    char detail[640];
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(detail, sizeof(detail), format, arguments);
    va_end(arguments);
    for (char* cursor = detail; *cursor; ++cursor) {
        if (static_cast<unsigned char>(*cursor) < 32)
            *cursor = ' ';
    }
    char line[832];
    snprintf(line, sizeof(line), "[MATTERHORN-PERF] t_ms=%.3f nav=%u event=%s %s", monotonicMicroseconds() / 1000.0, nav, name, detail);
#if defined(__APPLE__)
    writeLine(line);
#elif defined(__ANDROID__)
    __android_log_print(ANDROID_LOG_INFO, "Matterhorn", "%s", line);
#else
    fprintf(stderr, "%s\n", line);
#endif
}

u32 beginNavigation(StringView host, StringView path)
{
    u32 id = nextId();
    __atomic_store_n(&g_navigation, id, __ATOMIC_RELAXED);
    char cleanHost[104], cleanPath[144];
    label(cleanHost, sizeof(cleanHost), host);
    label(cleanPath, sizeof(cleanPath), path);
    event("nav.begin", id, "host=%s path=%s", cleanHost, cleanPath);
    return id;
}

void measure(u32 nav, StringView name, double start, double duration)
{
    char text[160];
    label(text, sizeof(text), name);
    event("js.measure", nav, "name=%s start_ms=%.1f duration_ms=%.1f", text, start, duration);
}

void error(u32 nav, StringView message)
{
    pthread_mutex_lock(&g_mutex);
    if (g_errorNavigation != nav) {
        g_errorNavigation = nav;
        g_errors = 0;
    }
    u32 count = g_errors < 65 ? ++g_errors : g_errors;
    pthread_mutex_unlock(&g_mutex);
    if (count <= 64) {
        char text[512];
        label(text, sizeof(text), message);
        event("js.error", nav, "message=%s", text);
    } else if (count == 65) {
        pthread_mutex_lock(&g_mutex);
        if (g_errors == 65)
            g_errors = 66;
        pthread_mutex_unlock(&g_mutex);
        event("js.error_limit", nav, "further_errors_suppressed=1");
    }
}

u32 beginRequest(u32 nav, StringView host, StringView path, const char* destination)
{
    Request entry {};
    entry.id = nextId();
    entry.nav = nav ? nav : navigation();
    entry.start = entry.phaseStart = entry.progress = monotonicMicroseconds();
    entry.stage = "start";
    label(entry.host, sizeof(entry.host), host);
    label(entry.path, sizeof(entry.path), path);
    pthread_mutex_lock(&g_mutex);
    bool tracked = false;
    for (Request& request : g_requests) {
        if (!request.id) {
            request = entry;
            tracked = true;
            break;
        }
    }
    if (g_waitingForWork)
        pthread_cond_signal(&g_condition);
    pthread_mutex_unlock(&g_mutex);
    event("request.begin", entry.nav, "req=%u dest=%s tracked=%u host=%s path=%s", entry.id, destination, tracked, entry.host, entry.path);
    return entry.id;
}

void requestStage(u32 id, const char* stage)
{
    Request previous {};
    u64 now = monotonicMicroseconds();
    pthread_mutex_lock(&g_mutex);
    if (Request* request = findRequest(id)) {
        if (strcmp(request->stage, stage) != 0) {
            previous = *request;
            request->phaseStart = now;
            request->progress = now;
            request->stage = stage;
        }
    }
    pthread_mutex_unlock(&g_mutex);
    if (previous.id)
        event("request.phase", previous.nav, "req=%u from=%s to=%s phase_ms=%.3f total_ms=%.3f", id, previous.stage, stage, milliseconds(previous.phaseStart, now), milliseconds(previous.start, now));
}

u32 requestNavigation(u32 id)
{
    pthread_mutex_lock(&g_mutex);
    Request* request = findRequest(id);
    u32 result = request ? request->nav : navigation();
    pthread_mutex_unlock(&g_mutex);
    return result;
}

void requestTarget(u32 id, StringView host, StringView path)
{
    Request entry {};
    pthread_mutex_lock(&g_mutex);
    if (Request* request = findRequest(id)) {
        label(request->host, sizeof(request->host), host);
        label(request->path, sizeof(request->path), path);
        entry = *request;
    }
    pthread_mutex_unlock(&g_mutex);
    if (entry.id)
        event("request.target", entry.nav, "req=%u host=%s path=%s", id, entry.host, entry.path);
}

void requestProgress(u32 id, usize bytes)
{
    pthread_mutex_lock(&g_mutex);
    if (Request* request = findRequest(id)) {
        request->bytes += bytes;
        request->progress = monotonicMicroseconds();
    }
    pthread_mutex_unlock(&g_mutex);
}

void endRequest(u32 id, const char* result)
{
    Request previous {};
    pthread_mutex_lock(&g_mutex);
    if (Request* request = findRequest(id)) {
        previous = *request;
        request->id = 0;
    }
    pthread_mutex_unlock(&g_mutex);
    if (previous.id) {
        u64 now = monotonicMicroseconds();
        event("request.end", previous.nav, "req=%u result=%s phase=%s phase_ms=%.3f total_ms=%.3f bytes=%llu host=%s path=%s", id, result, previous.stage, milliseconds(previous.phaseStart, now), milliseconds(previous.start, now), static_cast<unsigned long long>(previous.bytes), previous.host, previous.path);
    }
}

Scope::Scope(const char* stage, u32 nav, StringView text, bool announce)
    : m_stage(stage), m_start(monotonicMicroseconds()), m_nav(nav ? nav : navigation()), m_id(enabled() ? nextId() : 0), m_announce(announce)
{
    if (!m_id)
        return;
    ActiveScope entry { m_id, m_nav, m_start, stage, {}, pthread_self() };
    label(entry.label, sizeof(entry.label), text);
    pthread_mutex_lock(&g_mutex);
    if (!nav) {
        u64 newest = 0;
        for (const ActiveScope& scope : g_scopes) {
            if (scope.id && pthread_equal(scope.thread, entry.thread) && scope.start >= newest) {
                newest = scope.start;
                entry.nav = m_nav = scope.nav;
            }
        }
    }
    for (ActiveScope& scope : g_scopes) {
        if (!scope.id) {
            scope = entry;
            break;
        }
    }
    if (g_waitingForWork)
        pthread_cond_signal(&g_condition);
    pthread_mutex_unlock(&g_mutex);
    if (announce)
        event("cpu.begin", m_nav, "span=%u stage=%s label=%s", m_id, stage, entry.label);
}

Scope::~Scope()
{
    if (!m_id)
        return;
    double duration = milliseconds(m_start, monotonicMicroseconds());
    char text[144] {};
    pthread_mutex_lock(&g_mutex);
    for (ActiveScope& scope : g_scopes) {
        if (scope.id == m_id) {
            memcpy(text, scope.label, sizeof(text));
            scope.id = 0;
            break;
        }
    }
    pthread_mutex_unlock(&g_mutex);
    if (m_announce || duration >= 16)
        event("cpu.end", m_nav, "span=%u stage=%s duration_ms=%.3f slow=%u label=%s", m_id, m_stage, duration, duration >= 16, text);
}

bool startMonitor()
{
    if (!enabled())
        return false;
    pthread_mutex_lock(&g_monitorMutex);
    pthread_mutex_lock(&g_mutex);
    bool started = g_monitorUsers > 0;
    if (!started) {
        g_stop = false;
        started = pthread_create(&g_thread, nullptr, &monitor, nullptr) == 0;
    }
    if (started)
        ++g_monitorUsers;
    pthread_mutex_unlock(&g_mutex);
    pthread_mutex_unlock(&g_monitorMutex);
    event("monitor.start", navigation(), "started=%u interval_ms=2000", started);
    return started;
}

void stopMonitor()
{
    pthread_mutex_lock(&g_monitorMutex);
    pthread_mutex_lock(&g_mutex);
    const bool last = --g_monitorUsers == 0;
    const pthread_t thread = g_thread;
    if (last) {
        g_stop = true;
        pthread_cond_signal(&g_condition);
    }
    pthread_mutex_unlock(&g_mutex);
    if (last)
        pthread_join(thread, nullptr);
    pthread_mutex_unlock(&g_monitorMutex);
}

}
