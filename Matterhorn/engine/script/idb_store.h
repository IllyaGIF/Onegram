#pragma once

#include "base/string_view.h"
#include "base/vector.h"

#include "js/js.h"

namespace mh::script {

enum class IndexedDBCommand : u8 {
    Connection,
    Lock,
    Unlock,
    Read,
    Write,
};

class IndexedDBAccess {
public:
    IndexedDBAccess() = default;
    IndexedDBAccess(const IndexedDBAccess&) = delete;
    IndexedDBAccess& operator=(const IndexedDBAccess&) = delete;
    ~IndexedDBAccess() { release(); }

    js::Value call(js::Context* context, const char* profile, StringView origin, IndexedDBCommand command, int count, js::Value* arguments);
    void release();

private:
    js::Value connect(js::Context* context, const char* profile, StringView origin, int count, js::Value* arguments);

    int m_lock { -1 };
    Vector<int, Pool::Script> m_connections;
};

enum class WebStorageCommand : u32 {
    Length,
    Key,
    Get,
    Set,
    Remove,
    Clear,
    Keys,
};

struct WebStorageArea;

void discardWebStorage(const char* profile);
void flushWebStorage(const char* profile);
bool clearStoredData(const char* profile);
WebStorageArea* acquireWebStorage(js::Context* context, const char* profile, StringView origin);
void releaseWebStorage(WebStorageArea* area);
WebStorageArea* createSessionStorage();
WebStorageArea* copySessionStorage(const WebStorageArea& source);
void destroySessionStorage(WebStorageArea* area);
js::Value callWebStorage(js::Context* context, WebStorageArea& area, WebStorageCommand command, int count, js::Value* arguments);
u64 indexedDBUsage(const char* profile, StringView origin);
u64 indexedDBQuota();

}
