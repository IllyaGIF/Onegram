#include "script/script_compiler.h"

#include "base/memory.h"
#include "base/utility.h"
#include "platform/clock.h"
#include "platform/thread.h"
#include "platform/trace.h"
#include "script/script_runtime.h"

#include "js/js.h"
#include <string.h>

#if defined(__APPLE__)
#include <mbedtls/md.h>
#include <mbedtls/sha256.h>
#endif

namespace mh::script {

class ScriptCompileThread {
public:
    ScriptCompileThread() = default;

    ~ScriptCompileThread()
    {
        {
            platform::MutexLocker locker(m_mutex);
            m_stopping = true;
            m_work.signal();
        }
        m_thread.join();
    }

    ScriptCompileThread(const ScriptCompileThread&) = delete;
    ScriptCompileThread& operator=(const ScriptCompileThread&) = delete;

    bool enqueue(PreparedScript* script, bool urgent)
    {
        platform::MutexLocker locker(m_mutex);
        if (m_stopping || m_unavailable)
            return false;
        if (!m_thread.isRunning() && !m_thread.start(&ScriptCompileThread::run, this, ScriptRuntime::kThreadStackSize, "mh-compile")) {
            m_unavailable = true;
            platform::trace::event("js.compile.thread", platform::trace::navigation(), "started=0");
            return false;
        }
        script->m_state = PreparedScript::State::Queued;
        script->m_queued = platform::monotonicMicroseconds();
        m_queue.insert(urgent ? m_urgentCount++ : m_queue.size(), script);
        m_work.signal();
        return true;
    }

    bool withdraw(PreparedScript* script)
    {
        platform::MutexLocker locker(m_mutex);
        if (script->m_state == PreparedScript::State::Running) {
            script->m_abandoned = true;
            return false;
        }
        for (usize index = 0; index < m_queue.size(); ++index) {
            if (m_queue[index] == script) {
                takeFromQueue(index);
                break;
            }
        }
        return true;
    }

private:
    static void run(void* context)
    {
        static_cast<ScriptCompileThread*>(context)->process();
    }

    PreparedScript* takeFromQueue(usize index)
    {
        PreparedScript* script = m_queue[index];
        m_queue.remove(index);
        if (index < m_urgentCount)
            --m_urgentCount;
        return script;
    }

    void process()
    {
        m_mutex.lock();
        for (;;) {
            while (m_queue.isEmpty() && !m_stopping)
                m_work.wait(m_mutex);
            if (m_stopping)
                break;
            PreparedScript* script = takeFromQueue(0);
            script->m_state = PreparedScript::State::Running;
            m_mutex.unlock();
            script->compile();
            m_mutex.lock();
            if (script->m_abandoned) {
                m_mutex.unlock();
                PreparedScript::release(script);
                m_mutex.lock();
                continue;
            }
            script->m_state = PreparedScript::State::Finished;
            script->m_loop->post(script->m_completed, script->m_context);
        }
        m_mutex.unlock();
    }

    platform::Mutex m_mutex;
    platform::ConditionVariable m_work;
    Vector<PreparedScript*, Pool::Script> m_queue;
    usize m_urgentCount { 0 };
    bool m_stopping { false };
    bool m_unavailable { false };
    platform::Thread m_thread;
};

namespace {

ScriptCompileThread scriptCompileThread;

}

PreparedScript::PreparedScript(ScriptSource&& source)
    : m_source(move(source))
{
}

PreparedScript::~PreparedScript()
{
    if (m_bytecode)
        memory::deallocate(Pool::Script, m_bytecode, m_bytecodeSize);
}

Ref<PreparedScript> PreparedScript::create(ScriptSource&& source)
{
    void* storage = memory::allocate(Pool::Script, sizeof(PreparedScript));
    return Ref<PreparedScript>::adopt(new (storage, PlacementTag {}) PreparedScript(move(source)));
}

void PreparedScript::destroy(PreparedScript* script)
{
    if (!scriptCompileThread.withdraw(script))
        return;
    if (script->m_loop)
        script->m_loop->cancelPosted(script->m_completed, script->m_context);
    release(script);
}

void PreparedScript::release(PreparedScript* script)
{
    script->~PreparedScript();
    memory::deallocate(Pool::Script, script, sizeof(PreparedScript));
}

bool PreparedScript::compileInBackground(net::EventLoop& loop, net::Task completed, void* context, bool urgent)
{
    if (!js::kCompilesDetached)
        return false;
    m_loop = &loop;
    m_completed = completed;
    m_context = context;
    return scriptCompileThread.enqueue(this, urgent);
}

void PreparedScript::compile()
{
    m_started = platform::monotonicMicroseconds();
    usize size = 0;
    if (u8* bytes = js::compileDetached(m_source.code.data(), m_source.length(), m_source.name.data(), m_source.kind, &size)) {
        m_bytecode = static_cast<u8*>(memory::tryAllocate(Pool::Script, size));
        if (m_bytecode) {
            memcpy(m_bytecode, bytes, size);
            m_bytecodeSize = size;
        }
        js::release(bytes);
    }
#if defined(__APPLE__)
    if (m_bytecode && m_source.cacheable)
        m_authenticated = authenticateScript(m_source.cacheKey, m_source.digest, m_bytecode, m_bytecodeSize, m_tag);
#endif
    m_finished = platform::monotonicMicroseconds();
}

#if defined(__APPLE__)
bool authenticateScript(const u8 (&key)[32], const u8 (&digest)[32], const u8* bytes, usize size, u8 (&tag)[32])
{
    u8 hashes[64];
    memcpy(hashes, digest, sizeof(digest));
    const auto* algorithm = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
    return algorithm && mbedtls_sha256(bytes, size, hashes + sizeof(digest), 0) == 0
        && mbedtls_md_hmac(algorithm, key, sizeof(key), hashes, sizeof(hashes), tag) == 0;
}
#endif

}
