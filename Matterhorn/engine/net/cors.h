#pragma once

#include "net/http_transaction.h"

namespace mh::net {

enum class CredentialsMode : u8 {
    Omit,
    SameOrigin,
    Include,
};

enum class RedirectMode : u8 {
    Follow,
    Error,
    Manual,
};

enum class ResponseType : u8 {
    Basic,
    Cors,
    Opaque,
    OpaqueRedirect,
};

void serializeOrigin(const Url& url, Vector<char, Pool::Network>& output);
struct ByteRange {
    u64 first { 0 };
    u64 last { 0 };
    bool hasFirst { false };
    bool hasLast { false };
};
bool parseSingleByteRange(StringView value, bool allowWhitespace, ByteRange& range);
bool isCorsSafelistedMethod(HttpMethod method);
bool isCorsSafelistedHeader(StringView name, StringView value);
bool isForbiddenRequestHeader(StringView name);
bool isTokenList(StringView value);
bool headerTokenContains(StringView value, StringView token, bool ignoreCase = true);
bool corsResponseAllowed(const HeaderList& headers, StringView origin, bool credentials);
bool corsHeaderExposed(StringView name, const HeaderList& headers, bool credentials);

}
