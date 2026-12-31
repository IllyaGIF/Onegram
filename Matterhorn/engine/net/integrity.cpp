#include "net/integrity.h"

#include "net/mime_type.h"

#include <mbedtls/sha256.h>
#include <mbedtls/sha512.h>
#include <string.h>

namespace mh::net {

namespace {

struct Algorithm {
    StringView prefix;
    usize length;
};

const Algorithm kAlgorithms[] = { { "sha512-", 64 }, { "sha384-", 48 }, { "sha256-", 32 } };

bool digest(usize size, const u8* data, usize length, u8 (&output)[64])
{
    return (size == 32 ? mbedtls_sha256(data, length, output, 0) : mbedtls_sha512(data, length, output, size == 48)) == 0;
}

bool decodeDigest(StringView text, Vector<u8>& output)
{
    Vector<char> standard;
    for (char c : text)
        standard.push(c == '-' ? '+' : c == '_' ? '/' : c);
    return forgivingBase64Decode(StringView(standard.data(), standard.size()), output);
}

template <typename Visitor> void forEachDigest(StringView metadata, StringView prefix, const Visitor& visit)
{
    for (usize position = 0; position < metadata.length();) {
        usize end = position;
        while (end < metadata.length() && !isAsciiWhitespace(metadata[end]))
            ++end;
        StringView token = metadata.substring(position, end - position);
        position = end + 1;
        if (!token.substring(0, prefix.length()).equalsIgnoringAsciiCase(prefix))
            continue;
        token = token.substring(prefix.length());
        const usize options = token.find('?');
        visit(options == StringView::kNotFound ? token : token.substring(0, options));
    }
}

}

bool matchesIntegrity(StringView metadata, const u8* data, usize length)
{
    for (const Algorithm& algorithm : kAlgorithms) {
        bool known = false;
        bool matched = false;
        u8 actual[64];
        forEachDigest(metadata, algorithm.prefix, [&](StringView text) {
            Vector<u8> expected;
            if (!decodeDigest(text, expected))
                return;
            if (!known && !digest(algorithm.length, data, length, actual))
                memset(actual, 0, sizeof(actual));
            known = true;
            matched = matched || (expected.size() == algorithm.length && !memcmp(expected.data(), actual, algorithm.length));
        });
        if (known)
            return matched;
    }
    return true;
}

}
