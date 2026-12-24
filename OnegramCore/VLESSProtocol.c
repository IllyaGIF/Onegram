#include "VLESSProtocol.h"
#include <arpa/inet.h>
#include <string.h>

const char VLXUDPHost[] = "v1.mux.cool";
const uint16_t VLXUDPPort = 666;

static int hexDigit(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

VLESSStatus VLParseUUID(const char *text, uint8_t out[VL_UUID_LEN]) {
    if (!text || !out) return VLESSBadArgument;
    size_t got = 0;
    int high = -1;
    for (const char *p = text; *p; p++) {
        if (*p == '-') continue;          
        int d = hexDigit(*p);
        if (d < 0) return VLESSBadUUID;
        if (high < 0) { high = d; continue; }
        if (got >= VL_UUID_LEN) return VLESSBadUUID;   
        out[got++] = (uint8_t)((high << 4) | d);
        high = -1;
    }
    if (high >= 0) return VLESSBadUUID;                 
    return got == VL_UUID_LEN ? VLESSOk : VLESSBadUUID;
}

static long addressWireLength(const VLDestination *d) {
    switch (d->type) {
        case VLAddrIPv4: return 4;
        case VLAddrIPv6: return 16;
        case VLAddrDomain: {
            const char *end = memchr(d->domain, 0, sizeof(d->domain));
            if (!end) return -1;
            size_t n = (size_t)(end - d->domain);
            if (n == 0 || n > 255) return -1;             
            return (long)(1 + n);
        }
    }
    return -1;
}

static size_t writeAddress(const VLDestination *d, size_t wireLength, uint8_t *p) {
    *p++ = (uint8_t)d->type;
    switch (d->type) {
        case VLAddrIPv4:
            memcpy(p, d->ip, 4);
            break;
        case VLAddrIPv6:
            memcpy(p, d->ip, 16);
            break;
        case VLAddrDomain:
            *p++ = (uint8_t)(wireLength - 1);
            memcpy(p, d->domain, wireLength - 1);
            break;
    }
    return 1 + wireLength;
}

VLESSStatus VLDestinationFromHost(const char *host, uint16_t port, VLDestination *destination) {
    if (!host || !destination || !port) return VLESSBadArgument;
    memset(destination, 0, sizeof(*destination));
    destination->port = port;
    if (inet_pton(AF_INET, host, destination->ip) == 1) {
        destination->type = VLAddrIPv4;
        return VLESSOk;
    }
    if (inet_pton(AF_INET6, host, destination->ip) == 1) {
        destination->type = VLAddrIPv6;
        return VLESSOk;
    }
    size_t length = strlen(host);
    if (!length || length > 255) return VLESSBadAddress;
    destination->type = VLAddrDomain;
    memcpy(destination->domain, host, length + 1);
    return VLESSOk;
}

size_t VLDestinationText(const VLDestination *destination, char *text, size_t capacity) {
    if (!destination || !text || !capacity) return 0;
    if (destination->type == VLAddrIPv4 || destination->type == VLAddrIPv6) {
        if (!inet_ntop(destination->type == VLAddrIPv4 ? AF_INET : AF_INET6, destination->ip, text, (socklen_t)capacity)) return 0;
        return strlen(text);
    }
    if (destination->type != VLAddrDomain) return 0;
    const char *end = memchr(destination->domain, 0, sizeof(destination->domain));
    size_t length = end ? (size_t)(end - destination->domain) : 0;
    if (!length || length >= capacity) return 0;
    memcpy(text, destination->domain, length + 1);
    return length;
}

VLESSStatus VLBuildRequest(const VLESSRequest *request,
                             uint8_t *buffer, size_t capacity, size_t *written) {
    if (!request || !buffer || !written) return VLESSBadArgument;

    *written = 0;
    if ((request->command != VLCmdTCP && request->command != VLCmdUDP && request->command != VLCmdMux) || !request->destination.port)
        return VLESSBadArgument;
    long addressLength = addressWireLength(&request->destination);
    if (addressLength < 0) return VLESSBadAddress;

    size_t flowLength = (request->flow && request->flow[0]) ? strlen(request->flow) : 0;
    if (flowLength > 252) return VLESSBadArgument;
    size_t addonsLength = flowLength ? (1 + (flowLength >= 128 ? 2 : 1) + flowLength) : 0;

    size_t need = 1 + VL_UUID_LEN + 1 + addonsLength + 1 + 2 + 1 + (size_t)addressLength;
    if (capacity < need) return VLESSBufferTooSmall;

    uint8_t *p = buffer;
    *p++ = VLESS_VERSION;
    memcpy(p, request->uuid, VL_UUID_LEN);
    p += VL_UUID_LEN;

    *p++ = (uint8_t)addonsLength;
    if (addonsLength) {
        
        *p++ = 0x0a;
        if (flowLength >= 128) {
            *p++ = (uint8_t)((flowLength & 127) | 128);
            *p++ = (uint8_t)(flowLength >> 7);
        } else *p++ = (uint8_t)flowLength;
        memcpy(p, request->flow, flowLength);
        p += flowLength;
    }

    *p++ = (uint8_t)request->command;
    *p++ = (uint8_t)(request->destination.port >> 8);
    *p++ = (uint8_t)(request->destination.port & 0xff);
    p += writeAddress(&request->destination, (size_t)addressLength, p);

    *written = (size_t)(p - buffer);
    return VLESSOk;
}

VLESSStatus VLParseResponse(const uint8_t *buffer, size_t length,
                              size_t *headerLength) {
    if (!buffer || !headerLength) return VLESSBadArgument;
    if (length < 2) return VLESSNeedMoreData;
    if (buffer[0] != VLESS_VERSION) return VLESSBadVersion;

    size_t header = (size_t)2 + buffer[1];   
    if (length < header) return VLESSNeedMoreData;

    *headerLength = header;
    return VLESSOk;
}

size_t VLXUDPWriteFrame(const VLDestination *destination, const uint8_t identity[VLXUDPIdentityLength],
                        const uint8_t *payload, size_t length, uint8_t *frame, size_t capacity) {
    if (!destination || !frame || !destination->port || !length || length > VLXUDPPayloadLimit || (!payload && length)) return 0;
    long addressLength = addressWireLength(destination);
    if (addressLength < 0) return 0;
    size_t meta = 4 + 1 + 2 + 1 + (size_t)addressLength + (identity ? VLXUDPIdentityLength : 0);
    if (capacity < 2 + meta + 2 + length) return 0;
    uint8_t *p = frame;
    *p++ = (uint8_t)(meta >> 8);
    *p++ = (uint8_t)meta;
    *p++ = 0;
    *p++ = 0;
    *p++ = identity ? 1 : 2;
    *p++ = 1;
    *p++ = 2;
    *p++ = (uint8_t)(destination->port >> 8);
    *p++ = (uint8_t)destination->port;
    p += writeAddress(destination, (size_t)addressLength, p);
    if (identity) {
        memcpy(p, identity, VLXUDPIdentityLength);
        p += VLXUDPIdentityLength;
    }
    *p++ = (uint8_t)(length >> 8);
    *p++ = (uint8_t)length;
    memcpy(p, payload, length);
    p += length;
    return (size_t)(p - frame);
}

static int readAddress(const uint8_t *bytes, size_t length, VLDestination *destination) {
    if (length < 3) return 0;
    memset(destination, 0, sizeof(*destination));
    destination->port = (uint16_t)((bytes[0] << 8) | bytes[1]);
    destination->type = (VLAddrType)bytes[2];
    bytes += 3;
    length -= 3;
    switch (destination->type) {
        case VLAddrIPv4:
            if (length < 4) return 0;
            memcpy(destination->ip, bytes, 4);
            return 1;
        case VLAddrIPv6:
            if (length < 16) return 0;
            memcpy(destination->ip, bytes, 16);
            return 1;
        case VLAddrDomain:
            if (length < 1 || !bytes[0] || length < 1 + (size_t)bytes[0] || memchr(bytes + 1, 0, bytes[0])) return 0;
            memcpy(destination->domain, bytes + 1, bytes[0]);
            return 1;
    }
    return 0;
}

VLESSStatus VLXUDPReadFrame(const uint8_t *buffer, size_t length, size_t *consumed,
                            VLDestination *source, int *sourced, const uint8_t **payload, size_t *payloadLength) {
    if (!buffer || !consumed || !source || !sourced || !payload || !payloadLength) return VLESSBadArgument;
    *consumed = 0;
    *sourced = 0;
    *payload = NULL;
    *payloadLength = 0;
    if (length < 2) return VLESSNeedMoreData;
    size_t meta = ((size_t)buffer[0] << 8) | buffer[1];
    if (meta < 4) return VLESSEnded;
    if (length < 2 + meta) return VLESSNeedMoreData;
    const uint8_t *m = buffer + 2;
    uint8_t status = m[2], option = m[3];
    if (status != 2 && status != 4) return VLESSEnded;
    if (status == 2 && meta > 4 && m[4] == 2) {
        if (!readAddress(m + 5, meta - 5, source)) return VLESSBadAddress;
        *sourced = 1;
    }
    size_t at = 2 + meta;
    if (option & 1) {
        if (length < at + 2) return VLESSNeedMoreData;
        size_t data = ((size_t)buffer[at] << 8) | buffer[at + 1];
        if (length < at + 2 + data) return VLESSNeedMoreData;
        if (status == 2 && data) {
            *payload = buffer + at + 2;
            *payloadLength = data;
        }
        at += 2 + data;
    }
    *consumed = at;
    return VLESSOk;
}
