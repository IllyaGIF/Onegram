#include "OGCoreQPACK.h"
#include "OGCoreHPACK.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *const OGQPACKStaticEntries[OGQPACKStaticTableSize][2] = {
    {":authority", ""}, {":path", "/"}, {"age", "0"}, {"content-disposition", ""}, {"content-length", "0"}, {"cookie", ""},
    {"date", ""}, {"etag", ""}, {"if-modified-since", ""}, {"if-none-match", ""}, {"last-modified", ""}, {"link", ""},
    {"location", ""}, {"referer", ""}, {"set-cookie", ""}, {":method", "CONNECT"}, {":method", "DELETE"}, {":method", "GET"},
    {":method", "HEAD"}, {":method", "OPTIONS"}, {":method", "POST"}, {":method", "PUT"}, {":scheme", "http"}, {":scheme", "https"},
    {":status", "103"}, {":status", "200"}, {":status", "304"}, {":status", "404"}, {":status", "503"}, {"accept", "*/*"},
    {"accept", "application/dns-message"}, {"accept-encoding", "gzip, deflate, br"}, {"accept-ranges", "bytes"},
    {"access-control-allow-headers", "cache-control"}, {"access-control-allow-headers", "content-type"},
    {"access-control-allow-origin", "*"}, {"cache-control", "max-age=0"}, {"cache-control", "max-age=2592000"},
    {"cache-control", "max-age=604800"}, {"cache-control", "no-cache"}, {"cache-control", "no-store"},
    {"cache-control", "public, max-age=31536000"}, {"content-encoding", "br"}, {"content-encoding", "gzip"},
    {"content-type", "application/dns-message"}, {"content-type", "application/javascript"}, {"content-type", "application/json"},
    {"content-type", "application/x-www-form-urlencoded"}, {"content-type", "image/gif"}, {"content-type", "image/jpeg"},
    {"content-type", "image/png"}, {"content-type", "text/css"}, {"content-type", "text/html; charset=utf-8"},
    {"content-type", "text/plain"}, {"content-type", "text/plain;charset=utf-8"}, {"range", "bytes=0-"},
    {"strict-transport-security", "max-age=31536000"}, {"strict-transport-security", "max-age=31536000; includesubdomains"},
    {"strict-transport-security", "max-age=31536000; includesubdomains; preload"}, {"vary", "accept-encoding"}, {"vary", "origin"},
    {"x-content-type-options", "nosniff"}, {"x-xss-protection", "1; mode=block"}, {":status", "100"}, {":status", "204"},
    {":status", "206"}, {":status", "302"}, {":status", "400"}, {":status", "403"}, {":status", "421"}, {":status", "425"},
    {":status", "500"}, {"accept-language", ""}, {"access-control-allow-credentials", "FALSE"},
    {"access-control-allow-credentials", "TRUE"}, {"access-control-allow-headers", "*"}, {"access-control-allow-methods", "get"},
    {"access-control-allow-methods", "get, post, options"}, {"access-control-allow-methods", "options"},
    {"access-control-expose-headers", "content-length"}, {"access-control-request-headers", "content-type"},
    {"access-control-request-method", "get"}, {"access-control-request-method", "post"}, {"alt-svc", "clear"},
    {"authorization", ""}, {"content-security-policy", "script-src 'none'; object-src 'none'; base-uri 'none'"},
    {"early-data", "1"}, {"expect-ct", ""}, {"forwarded", ""}, {"if-range", ""}, {"origin", ""}, {"purpose", "prefetch"},
    {"server", ""}, {"timing-allow-origin", "*"}, {"upgrade-insecure-requests", "1"}, {"user-agent", ""},
    {"x-forwarded-for", ""}, {"x-frame-options", "deny"}, {"x-frame-options", "sameorigin"}
};

size_t OGQPACKInteger(uint8_t *out, uint8_t prefix, int bits, uint64_t value)
{
    uint64_t limit = ((uint64_t)1 << bits) - 1;
    size_t length = 0;
    if (value < limit) {
        out[length++] = (uint8_t)(prefix | value);
        return length;
    }
    out[length++] = (uint8_t)(prefix | limit);
    value -= limit;
    while (value >= 128) {
        out[length++] = (uint8_t)(0x80 | (value & 0x7f));
        value >>= 7;
    }
    out[length++] = (uint8_t)value;
    return length;
}

int OGQPACKReadInteger(const uint8_t *bytes, size_t length, size_t *offset, int bits, uint64_t *value)
{
    uint64_t limit = ((uint64_t)1 << bits) - 1;
    int shift = 0;
    if (*offset >= length) return 0;
    *value = bytes[(*offset)++] & limit;
    if (*value < limit) return 1;
    while (*offset < length && shift < 56) {
        uint8_t byte = bytes[(*offset)++];
        *value += (uint64_t)(byte & 0x7f) << shift;
        shift += 7;
        if (!(byte & 0x80)) return 1;
    }
    return 0;
}

size_t OGQPACKLiteral(uint8_t *out, const char *name, const char *value)
{
    size_t length = 0, nameLength = strlen(name), valueLength = strlen(value);
    length += OGQPACKInteger(out + length, 0x20, 3, nameLength);
    memcpy(out + length, name, nameLength);
    length += nameLength;
    length += OGQPACKInteger(out + length, 0x00, 7, valueLength);
    memcpy(out + length, value, valueLength);
    return length + valueLength;
}

size_t OGQPACKNameReference(uint8_t *out, unsigned index, const char *value)
{
    size_t length = OGQPACKInteger(out, 0x50, 4, index), valueLength = strlen(value);
    length += OGQPACKInteger(out + length, 0x00, 7, valueLength);
    memcpy(out + length, value, valueLength);
    return length + valueLength;
}

size_t OGQPACKIndexed(uint8_t *out, unsigned index)
{
    return OGQPACKInteger(out, 0xc0, 6, index);
}

int OGQPACKReadString(const uint8_t *bytes, size_t length, size_t *offset, int bits, char *out, size_t capacity)
{
    uint64_t size;
    int huffman;
    size_t written = 0;
    if (*offset >= length) return 0;
    huffman = (bytes[*offset] >> bits) & 1;
    if (!OGQPACKReadInteger(bytes, length, offset, bits, &size) || *offset + size > length) return 0;
    if (huffman) {
        if (!OGCoreHuffmanDecode(bytes + *offset, (size_t)size, out, capacity - 1, &written)) return 0;
    } else {
        if (size >= capacity) return 0;
        memcpy(out, bytes + *offset, (size_t)size);
        written = (size_t)size;
    }
    out[written] = 0;
    *offset += (size_t)size;
    return 1;
}

const char *OGQPACKStaticName(uint64_t index)
{
    return index < OGQPACKStaticTableSize ? OGQPACKStaticEntries[index][0] : NULL;
}

const char *OGQPACKStaticValue(uint64_t index)
{
    return index < OGQPACKStaticTableSize ? OGQPACKStaticEntries[index][1] : NULL;
}

int OGQPACKDecode(const uint8_t *block, size_t length, OGQPACKHeaderCallback callback, void *context)
{
    size_t offset = 0, capacity = length * 2 + 128;
    uint64_t value;
    int ok = 1;
    char *name, *text;
    if (!OGQPACKReadInteger(block, length, &offset, 8, &value) || value != 0 || !OGQPACKReadInteger(block, length, &offset, 7, &value)) return 0;
    name = malloc(capacity);
    text = malloc(capacity);
    if (!name || !text) {
        free(name);
        free(text);
        return 0;
    }
    while (ok && offset < length) {
        uint8_t first = block[offset];
        const char *headerName = NULL;
        if (first & 0x80) {
            ok = (first & 0x40) && OGQPACKReadInteger(block, length, &offset, 6, &value) && value < OGQPACKStaticTableSize;
            if (ok) {
                headerName = OGQPACKStaticName(value);
                snprintf(text, capacity, "%s", OGQPACKStaticValue(value));
            }
        } else if (first & 0x40) {
            ok = (first & 0x10) && OGQPACKReadInteger(block, length, &offset, 4, &value) && value < OGQPACKStaticTableSize &&
                 OGQPACKReadString(block, length, &offset, 7, text, capacity);
            if (ok) headerName = OGQPACKStaticName(value);
        } else if (first & 0x20) {
            ok = OGQPACKReadString(block, length, &offset, 3, name, capacity) && OGQPACKReadString(block, length, &offset, 7, text, capacity);
            headerName = name;
        } else {
            ok = 0;
        }
        if (ok) ok = callback(context, headerName, text);
    }
    free(name);
    free(text);
    return ok;
}
