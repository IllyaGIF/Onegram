#pragma once

#include "base/string_view.h"
#include "base/vector.h"

#include <quickjs.h>

namespace mh::script {

int tryLockIndexedDB(const char* profile, StringView origin, bool shared);
void unlockIndexedDB(int descriptor);
int tryLockIDBConnection(const char* profile, StringView origin, StringView database, bool upgrade, bool shared);
bool setIDBUpgrade(const char* profile, StringView origin, StringView database, StringView intent);
void readIDBUpgrade(const char* profile, StringView origin, StringView database, Vector<u8>& intent);

enum class WebStorageCommand : u32 {
    Length,
    Key,
    Get,
    Set,
    Remove,
    Clear,
    Keys,
    Revision,
    Events,
};

struct WebStorageArea;

void flushWebStorage(const char* profile);
WebStorageArea* acquireWebStorage(JSContext* context, const char* profile, StringView origin, bool load);
void releaseWebStorage(WebStorageArea* area);
WebStorageArea* createSessionStorage();
void destroySessionStorage(WebStorageArea* area);
JSValue callWebStorage(JSContext* context, WebStorageArea& area, WebStorageCommand command, int count, JSValueConst* arguments,
    const void* sender, StringView url);
u64 indexedDBUsage(const char* profile, StringView origin);
u64 indexedDBQuota();
JSValue readIndexedDB(JSContext* context, const char* profile, StringView origin, u32 cachedRevision);
JSValue writeIndexedDB(JSContext* context, const char* profile, StringView origin, u32 revision, JSValueConst snapshot);

}
