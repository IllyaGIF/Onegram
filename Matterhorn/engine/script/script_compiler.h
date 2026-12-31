#pragma once

#include "base/ref.h"
#include "base/vector.h"
#include "js/js.h"
#include "net/event_loop.h"

namespace mh::script {

struct ScriptSource {
    Vector<char> code;
    Vector<char> name;
    js::CompileKind kind { js::CompileKind::Classic };
    bool cacheable { false };
    u8 digest[32] {};
    u8 cacheKey[32] {};

    usize length() const { return code.size() - 1; }
};

class PreparedScript {
public:
    static constexpr usize kMinimumLength = 16384;

    static Ref<PreparedScript> create(ScriptSource&& source);
    static void destroy(PreparedScript* script);

    PreparedScript(const PreparedScript&) = delete;
    PreparedScript& operator=(const PreparedScript&) = delete;

    bool compileInBackground(net::EventLoop& loop, net::Task completed, void* context, bool urgent);

    const ScriptSource& source() const { return m_source; }
    const u8* bytecode() const { return m_bytecode; }
    usize bytecodeSize() const { return m_bytecodeSize; }
    const u8 (&tag() const)[32] { return m_tag; }
    bool authenticated() const { return m_authenticated; }
    double queueMilliseconds() const { return (m_started - m_queued) / 1000.0; }
    double compileMilliseconds() const { return (m_finished - m_started) / 1000.0; }

    u32 refCount { 1 };

private:
    friend class ScriptCompileThread;

    enum class State : u8 {
        Idle,
        Queued,
        Running,
        Finished,
    };

    explicit PreparedScript(ScriptSource&& source);
    ~PreparedScript();

    static void release(PreparedScript* script);
    void compile();

    ScriptSource m_source;
    u8* m_bytecode { nullptr };
    usize m_bytecodeSize { 0 };
    u8 m_tag[32] {};
    bool m_authenticated { false };
    bool m_abandoned { false };
    State m_state { State::Idle };
    net::EventLoop* m_loop { nullptr };
    net::Task m_completed { nullptr };
    void* m_context { nullptr };
    u64 m_queued { 0 };
    u64 m_started { 0 };
    u64 m_finished { 0 };
};

#if defined(__APPLE__)
bool authenticateScript(const u8 (&key)[32], const u8 (&digest)[32], const u8* bytes, usize size, u8 (&tag)[32]);
#endif

}
