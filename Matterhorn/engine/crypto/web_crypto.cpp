#include "crypto/web_crypto.h"

#include "base/compiler.h"
#include "base/memory.h"
#include "base/vector.h"
#include "platform/entropy.h"
#include "script/text_codec.h"

#include <mbedtls/aes.h>
#include <mbedtls/asn1.h>
#include <mbedtls/asn1write.h>
#include <mbedtls/bignum.h>
#include <mbedtls/ecdh.h>
#include <mbedtls/ecdsa.h>
#include <mbedtls/ecp.h>
#include <mbedtls/gcm.h>
#include <mbedtls/hkdf.h>
#include <mbedtls/md.h>
#include <mbedtls/nist_kw.h>
#include <mbedtls/pk.h>
#include <mbedtls/rsa.h>
#include <mbedtls/sha1.h>
#include <mbedtls/sha256.h>
#include <mbedtls/sha512.h>
#include "js/js.h"
#include <string.h>

namespace mh::crypto {

namespace {

int csprngCallback(void*, unsigned char* output, size_t len)
{
    return platform::fillRandom(output, len) ? 0 : -1;
}

bool extractBytes(js::Context* ctx, js::Value val, const u8*& ptr, usize& len)
{
    if (js::isNull(val) || js::isUndefined(val)) {
        ptr = nullptr;
        len = 0;
        return true;
    }
    ptr = js::bufferSource(ctx, &len, val, false);
    return ptr != nullptr;
}

mbedtls_md_type_t resolveHashMd(u32 hashId, usize& outDigestBytes)
{
    switch (hashId) {
    case 1:
        outDigestBytes = 20;
        return MBEDTLS_MD_SHA1;
    case 256:
        outDigestBytes = 32;
        return MBEDTLS_MD_SHA256;
    case 384:
        outDigestBytes = 48;
        return MBEDTLS_MD_SHA384;
    case 512:
        outDigestBytes = 64;
        return MBEDTLS_MD_SHA512;
    default:
        outDigestBytes = 0;
        return MBEDTLS_MD_NONE;
    }
}

bool computeDigestRaw(u32 hashId, const u8* data, usize len, u8* out64, usize& outLen)
{
    static const u8 kEmptyByte = 0;
    const u8* src = data ? data : &kEmptyByte;
    switch (hashId) {
    case 1:
        outLen = 20;
        return mbedtls_sha1(src, len, out64) == 0;
    case 256:
        outLen = 32;
        return mbedtls_sha256(src, len, out64, 0) == 0;
    case 384:
        outLen = 48;
        return mbedtls_sha512(src, len, out64, 1) == 0;
    case 512:
        outLen = 64;
        return mbedtls_sha512(src, len, out64, 0) == 0;
    default:
        return false;
    }
}

struct Sha1 {
    using Context = mbedtls_sha1_context;
    static constexpr usize kBlock = 64;
    static constexpr usize kLength = 20;
    static bool start(Context& context) { return mbedtls_sha1_starts(&context) == 0; }
    static bool update(Context& context, const u8* data, usize length) { return mbedtls_sha1_update(&context, data, length) == 0; }
    static bool finish(Context& context, u8* output) { return mbedtls_sha1_finish(&context, output) == 0; }
};

struct Sha256 {
    using Context = mbedtls_sha256_context;
    static constexpr usize kBlock = 64;
    static constexpr usize kLength = 32;
    static bool start(Context& context) { return mbedtls_sha256_starts(&context, 0) == 0; }
    static bool update(Context& context, const u8* data, usize length) { return mbedtls_sha256_update(&context, data, length) == 0; }
    static bool finish(Context& context, u8* output) { return mbedtls_sha256_finish(&context, output) == 0; }
};

template <usize Length> struct Sha512 {
    using Context = mbedtls_sha512_context;
    static constexpr usize kBlock = 128;
    static constexpr usize kLength = Length;
    static bool start(Context& context) { return mbedtls_sha512_starts(&context, Length == 48) == 0; }
    static bool update(Context& context, const u8* data, usize length) { return mbedtls_sha512_update(&context, data, length) == 0; }
    static bool finish(Context& context, u8* output) { return mbedtls_sha512_finish(&context, output) == 0; }
};

template <typename Hash> bool derivePasswordKey(const u8* password, usize passwordLength, const u8* salt, usize saltLength, u32 iterations, u8* output, usize outputLength)
{
    using Context = typename Hash::Context;
    u8 key[Hash::kBlock] {};
    Context inner {};
    Context outer {};
    Context context {};
    bool ok = true;
    if (passwordLength > Hash::kBlock)
        ok = Hash::start(context) && Hash::update(context, password, passwordLength) && Hash::finish(context, key);
    else
        memcpy(key, password, passwordLength);
    for (u8& byte : key)
        byte ^= 0x36;
    ok = ok && Hash::start(inner) && Hash::update(inner, key, sizeof(key));
    for (u8& byte : key)
        byte ^= 0x36 ^ 0x5c;
    ok = ok && Hash::start(outer) && Hash::update(outer, key, sizeof(key));

    auto complete = [&](u8* digest) {
        if (!Hash::finish(context, digest))
            return false;
        context = outer;
        return Hash::update(context, digest, Hash::kLength) && Hash::finish(context, digest);
    };
    u8 digest[64];
    u8 total[64];
    for (u32 block = 1; ok && outputLength; ++block) {
        const u8 counter[4] = { static_cast<u8>(block >> 24), static_cast<u8>(block >> 16), static_cast<u8>(block >> 8), static_cast<u8>(block) };
        context = inner;
        ok = (!saltLength || Hash::update(context, salt, saltLength)) && Hash::update(context, counter, sizeof(counter)) && complete(digest);
        memcpy(total, digest, Hash::kLength);
        for (u32 iteration = 1; ok && iteration < iterations; ++iteration) {
            context = inner;
            ok = Hash::update(context, digest, Hash::kLength) && complete(digest);
            for (usize index = 0; index < Hash::kLength; ++index)
                total[index] ^= digest[index];
        }
        const usize length = outputLength < Hash::kLength ? outputLength : Hash::kLength;
        memcpy(output, total, length);
        output += length;
        outputLength -= length;
    }
    return ok;
}

bool isStandardKeyEnvelope(const u8* der, usize length, bool isPrivate)
{
    unsigned char* position = const_cast<unsigned char*>(der);
    const unsigned char* end = der + length;
    size_t size = 0;
    if (mbedtls_asn1_get_tag(&position, end, &size, MBEDTLS_ASN1_CONSTRUCTED | MBEDTLS_ASN1_SEQUENCE) != 0 || position + size != end)
        return false;
    int version = 0;
    if (isPrivate && mbedtls_asn1_get_int(&position, end, &version) != 0)
        return false;
    return mbedtls_asn1_get_tag(&position, end, &size, MBEDTLS_ASN1_CONSTRUCTED | MBEDTLS_ASN1_SEQUENCE) == 0;
}

bool resolveEcGroup(u32 curveId, mbedtls_ecp_group_id& grpId, usize& coordBytes)
{
    switch (curveId) {
    case 256:
        grpId = MBEDTLS_ECP_DP_SECP256R1;
        coordBytes = 32;
        return true;
    case 384:
        grpId = MBEDTLS_ECP_DP_SECP384R1;
        coordBytes = 48;
        return true;
    case 521:
        grpId = MBEDTLS_ECP_DP_SECP521R1;
        coordBytes = 66;
        return true;
    case 25519:
        grpId = MBEDTLS_ECP_DP_CURVE25519;
        coordBytes = 32;
        return true;
    default:
        return false;
    }
}

bool generateRandomPrime(mbedtls_mpi* outPrime, usize bitLength)
{
    static const u16 kSmallPrimes[] = {
        3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59,
        61, 67, 71, 73, 79, 83, 89, 97, 101, 103, 107, 109, 113, 127,
        131, 137, 139, 149, 151, 157, 163, 167, 173, 179, 181, 191, 193,
        197, 199, 211, 223, 227, 229, 233, 239, 241, 251
    };

    usize byteLen = (bitLength + 7) / 8;
    Vector<u8, Pool::Script> buf;
    buf.resize(byteLen);

    mbedtls_mpi nMinus1, d, a, x, rr;
    mbedtls_mpi_init(&nMinus1);
    mbedtls_mpi_init(&d);
    mbedtls_mpi_init(&a);
    mbedtls_mpi_init(&x);
    mbedtls_mpi_init(&rr);

    bool found = false;
    for (u32 attempt = 0; attempt < 8192 && !found; ++attempt) {
        if (!platform::fillRandom(buf.data(), byteLen))
            break;
        u8 topBit = static_cast<u8>((bitLength - 1) & 7);
        u8 mask = static_cast<u8>((1u << (topBit + 1)) - 1u);
        buf[0] &= mask;
        buf[0] |= static_cast<u8>(1u << topBit);
        if (topBit > 0)
            buf[0] |= static_cast<u8>(1u << (topBit - 1));
        buf[byteLen - 1] |= 0x01u;

        if (mbedtls_mpi_read_binary(outPrime, buf.data(), byteLen) != 0)
            break;

        for (u32 step = 0; step < 64 && !found; ++step) {
            bool composite = false;
            for (usize i = 0; i < sizeof(kSmallPrimes) / sizeof(kSmallPrimes[0]); ++i) {
                mbedtls_mpi_uint rem = 0;
                if (mbedtls_mpi_mod_int(&rem, outPrime, kSmallPrimes[i]) == 0 && rem == 0) {
                    composite = true;
                    break;
                }
            }
            if (!composite) {
                mbedtls_mpi_sub_int(&nMinus1, outPrime, 1);
                usize s = mbedtls_mpi_lsb(&nMinus1);
                mbedtls_mpi_copy(&d, &nMinus1);
                mbedtls_mpi_shift_r(&d, s);
                mbedtls_mpi_free(&rr);
                mbedtls_mpi_init(&rr);

                bool probablePrime = true;
                const u32 kBases[8] = { 2, 3, 5, 7, 11, 13, 17, 19 };
                for (u32 round = 0; round < 8; ++round) {
                    mbedtls_mpi_lset(&a, kBases[round]);
                    if (mbedtls_mpi_exp_mod(&x, &a, &d, outPrime, &rr) != 0) {
                        probablePrime = false;
                        break;
                    }
                    if (mbedtls_mpi_cmp_int(&x, 1) == 0 || mbedtls_mpi_cmp_mpi(&x, &nMinus1) == 0)
                        continue;
                    bool passedRound = false;
                    for (usize r = 1; r < s; ++r) {
                        if (mbedtls_mpi_mul_mpi(&x, &x, &x) != 0 || mbedtls_mpi_mod_mpi(&x, &x, outPrime) != 0)
                            break;
                        if (mbedtls_mpi_cmp_mpi(&x, &nMinus1) == 0) {
                            passedRound = true;
                            break;
                        }
                    }
                    if (!passedRound) {
                        probablePrime = false;
                        break;
                    }
                }
                if (probablePrime) {
                    found = true;
                    break;
                }
            }
            mbedtls_mpi_add_int(outPrime, outPrime, 2);
            if (mbedtls_mpi_bitlen(outPrime) > bitLength)
                break;
        }
    }

    mbedtls_mpi_free(&nMinus1);
    mbedtls_mpi_free(&d);
    mbedtls_mpi_free(&a);
    mbedtls_mpi_free(&x);
    mbedtls_mpi_free(&rr);
    return found;
}

js::Value mpiToJsBuffer(js::Context* ctx, const mbedtls_mpi* mpi, usize fixedLen = 0)
{
    usize len = fixedLen ? fixedLen : mbedtls_mpi_size(mpi);
    if (len == 0)
        len = 1;
    Vector<u8, Pool::Script> tmp;
    tmp.resize(len);
    memset(tmp.data(), 0, len);
    if (mbedtls_mpi_write_binary(mpi, tmp.data(), len) != 0)
        return js::throwInternalError(ctx, "Failed serializing big integer");
    return js::newArrayBufferCopy(ctx, tmp.data(), len);
}

bool loadRsaFromJsParts(js::Context* ctx, js::Value partsObj, bool needPrivate, mbedtls_rsa_context& rsa)
{
    auto readFieldMpi = [&](const char* name, mbedtls_mpi* dst) -> bool {
        js::Value prop = js::property(ctx, partsObj, name);
        if (js::isUndefined(prop) || js::isNull(prop))
            return false;
        const u8* p = nullptr;
        usize l = 0;
        bool ok = extractBytes(ctx, prop, p, l) && l > 0 && mbedtls_mpi_read_binary(dst, p, l) == 0;
        return ok;
    };

    mbedtls_mpi N, E, D, P, Q;
    mbedtls_mpi_init(&N);
    mbedtls_mpi_init(&E);
    mbedtls_mpi_init(&D);
    mbedtls_mpi_init(&P);
    mbedtls_mpi_init(&Q);

    bool ok = readFieldMpi("n", &N) && readFieldMpi("e", &E);
    if (ok && needPrivate)
        ok = readFieldMpi("d", &D) && readFieldMpi("p", &P) && readFieldMpi("q", &Q);

    if (ok) {
        int rc = mbedtls_rsa_import(&rsa, &N, needPrivate ? &P : nullptr, needPrivate ? &Q : nullptr, needPrivate ? &D : nullptr, &E);
        ok = (rc == 0) && (mbedtls_rsa_complete(&rsa) == 0);
        if (ok)
            ok = needPrivate ? (mbedtls_rsa_check_privkey(&rsa) == 0) : (mbedtls_rsa_check_pubkey(&rsa) == 0);
    }

    mbedtls_mpi_free(&N);
    mbedtls_mpi_free(&E);
    mbedtls_mpi_free(&D);
    mbedtls_mpi_free(&P);
    mbedtls_mpi_free(&Q);
    return ok;
}

enum CryptoOp {
    OpRandomBytes = 0,
    OpDigest,
    OpAesGcm,
    OpAesCbc,
    OpAesCtr,
    OpHmac,
    OpPbkdf2,
    OpHkdf,
    OpEcGenerate,
    OpEcPublicFromPrivate,
    OpEcNormalizePublic,
    OpEcdsaSign,
    OpEcdsaVerify,
    OpEcdhDerive,
    OpEcImportDer,
    OpRsaGenerate,
    OpRsaImportDer,
    OpRsaSign,
    OpRsaVerify,
    OpRsaOaep,
    OpCopyBytes,
    OpAesKw,
    OpRsaCheck,
    OpDecodeText,
};

void incrementAesCounter(u8 counter[16], u32 lengthBits)
{
    if (lengthBits == 0 || lengthBits > 128)
        return;
    u8 original[16];
    memcpy(original, counter, 16);

    u16 carry = 1;
    for (int i = 15; i >= 0 && carry; --i) {
        u16 sum = static_cast<u16>(counter[i]) + carry;
        counter[i] = static_cast<u8>(sum & 0xFFu);
        carry = static_cast<u16>(sum >> 8);
    }

    if (lengthBits < 128) {
        u32 prefixBits = 128u - lengthBits;
        u32 fullPrefixBytes = prefixBits / 8u;
        u32 remBits = prefixBits % 8u;
        if (fullPrefixBytes > 0)
            memcpy(counter, original, fullPrefixBytes);
        if (remBits > 0) {
            u8 topMask = static_cast<u8>(0xFFu << (8u - remBits));
            counter[fullPrefixBytes] = static_cast<u8>((original[fullPrefixBytes] & topMask) | (counter[fullPrefixBytes] & ~topMask));
        }
    }
}

js::Value cryptoNativeCall(js::Context* ctx, js::Value, int argc, js::Value* argv, int magic)
{
    static const u8 kZeroByte = 0;

    switch (static_cast<CryptoOp>(magic)) {
    case OpRandomBytes: {
        if (argc < 1)
            return js::throwTypeError(ctx, "Missing buffer");
        const auto type = js::typedArrayKind(argv[0]);
        if (type < js::TypedArrayKind::Uint8Clamped || type > js::TypedArrayKind::BigUint64)
            return js::throwDOMException(ctx, "TypeMismatchError", "Expected an integer TypedArray");
        usize length = 0;
        u8* bytes = js::bufferSource(ctx, &length, argv[0], true);
        if (!bytes)
            return js::kException;
        if (length > 65536)
            return js::throwDOMException(ctx, "QuotaExceededError", "The requested length exceeds 65536 bytes");
        if (length && !platform::fillRandom(bytes, length))
            return js::throwDOMException(ctx, "OperationError", "System entropy is unavailable");
        return argv[0];
    }

    case OpCopyBytes: {
        if (argc < 1)
            return js::throwTypeError(ctx, "Missing BufferSource");
        usize length = 0;
        const u8* bytes = js::bufferSource(ctx, &length, argv[0], false);
        return bytes ? js::newUint8ArrayCopy(ctx, bytes, length) : js::kException;
    }

    case OpDecodeText: {
        const u8* data = nullptr;
        usize length = 0;
        if (argc < 1 || !extractBytes(ctx, argv[0], data, length))
            return js::kException;
        return script::decodeUtf8String(ctx, data, length, false);
    }

    case OpDigest: {
        uint32_t hashId = 0;
        const u8* data = nullptr;
        usize len = 0;
        if (argc < 2 || js::toUint32(ctx, &hashId, argv[0]) < 0 || !extractBytes(ctx, argv[1], data, len))
            return js::kException;
        u8 digest[64];
        usize digestLen = 0;
        if (!computeDigestRaw(hashId, data, len, digest, digestLen))
            return js::throwDOMException(ctx, "OperationError", "Digest computation failed");
        return js::newArrayBufferCopy(ctx, digest, digestLen);
    }

    case OpAesGcm: {
        if (argc < 6)
            return js::throwTypeError(ctx, "Invalid aesGcm args");
        bool encrypt = js::toBool(ctx, argv[0]) > 0;
        const u8 *key = nullptr, *iv = nullptr, *aad = nullptr, *data = nullptr;
        usize keyLen = 0, ivLen = 0, aadLen = 0, dataLen = 0;
        uint32_t tagBits = 128;
        if (!extractBytes(ctx, argv[1], key, keyLen)
            || !extractBytes(ctx, argv[2], iv, ivLen)
            || !extractBytes(ctx, argv[3], aad, aadLen)
            || js::toUint32(ctx, &tagBits, argv[4]) < 0
            || !extractBytes(ctx, argv[5], data, dataLen))
            return js::kException;

        if ((keyLen != 16 && keyLen != 24 && keyLen != 32) || ivLen == 0)
            return js::throwDOMException(ctx, "OperationError", "Invalid AES-GCM key or IV length");
        if (tagBits != 32 && tagBits != 64 && tagBits != 96 && tagBits != 104 && tagBits != 112 && tagBits != 120 && tagBits != 128)
            return js::throwDOMException(ctx, "OperationError", "Invalid AES-GCM tagLength");
        usize tagLen = tagBits / 8u;

        mbedtls_gcm_context gcm;
        mbedtls_gcm_init(&gcm);
        if (mbedtls_gcm_setkey(&gcm, MBEDTLS_CIPHER_ID_AES, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
            mbedtls_gcm_free(&gcm);
            return js::throwDOMException(ctx, "OperationError", "AES-GCM key setup failed");
        }

        if (encrypt) {
            Vector<u8, Pool::Script> out;
            out.resize(dataLen + tagLen);
            u8 fullTag[16] {};
            int rc = mbedtls_gcm_crypt_and_tag(
                &gcm,
                MBEDTLS_GCM_ENCRYPT,
                dataLen,
                iv ? iv : &kZeroByte,
                ivLen,
                aadLen ? aad : nullptr,
                aadLen,
                dataLen ? data : nullptr,
                dataLen ? out.data() : nullptr,
                16,
                fullTag);
            mbedtls_gcm_free(&gcm);
            if (rc != 0)
                return js::throwDOMException(ctx, "OperationError", "AES-GCM encryption failed");
            memcpy(out.data() + dataLen, fullTag, tagLen);
            return js::newArrayBufferCopy(ctx, out.data(), out.size());
        }

        if (dataLen < tagLen) {
            mbedtls_gcm_free(&gcm);
            return js::throwDOMException(ctx, "OperationError", "AES-GCM ciphertext shorter than authentication tag");
        }
        usize cipherLen = dataLen - tagLen;
        Vector<u8, Pool::Script> plain;
        plain.resize(cipherLen ? cipherLen : 1);
        int rc = mbedtls_gcm_auth_decrypt(
            &gcm,
            cipherLen,
            iv ? iv : &kZeroByte,
            ivLen,
            aadLen ? aad : nullptr,
            aadLen,
            data + cipherLen,
            tagLen,
            cipherLen ? data : nullptr,
            cipherLen ? plain.data() : nullptr);
        mbedtls_gcm_free(&gcm);
        if (rc != 0)
            return js::throwDOMException(ctx, "OperationError", "AES-GCM authentication failed");
        return js::newArrayBufferCopy(ctx, plain.data(), cipherLen);
    }

    case OpAesCbc: {
        if (argc < 4)
            return js::throwTypeError(ctx, "Invalid aesCbc args");
        bool encrypt = js::toBool(ctx, argv[0]) > 0;
        const u8 *key = nullptr, *iv = nullptr, *data = nullptr;
        usize keyLen = 0, ivLen = 0, dataLen = 0;
        if (!extractBytes(ctx, argv[1], key, keyLen)
            || !extractBytes(ctx, argv[2], iv, ivLen)
            || !extractBytes(ctx, argv[3], data, dataLen))
            return js::kException;
        if ((keyLen != 16 && keyLen != 24 && keyLen != 32) || ivLen != 16)
            return js::throwDOMException(ctx, "OperationError", "Invalid AES-CBC key or IV length");

        mbedtls_aes_context aes;
        mbedtls_aes_init(&aes);
        u8 chain[16];
        memcpy(chain, iv, 16);

        if (encrypt) {
            if (mbedtls_aes_setkey_enc(&aes, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
                mbedtls_aes_free(&aes);
                return js::throwDOMException(ctx, "OperationError", "AES-CBC setkey failed");
            }
            usize padLen = 16u - (dataLen % 16u);
            usize outLen = dataLen + padLen;
            Vector<u8, Pool::Script> out;
            out.resize(outLen);
            if (dataLen > 0)
                memcpy(out.data(), data, dataLen);
            memset(out.data() + dataLen, static_cast<int>(padLen), padLen);

            for (usize off = 0; off < outLen; off += 16) {
                for (usize j = 0; j < 16; ++j)
                    out[off + j] ^= chain[j];
                mbedtls_aes_crypt_ecb(&aes, MBEDTLS_AES_ENCRYPT, out.data() + off, out.data() + off);
                memcpy(chain, out.data() + off, 16);
            }
            mbedtls_aes_free(&aes);
            return js::newArrayBufferCopy(ctx, out.data(), outLen);
        }

        if (dataLen == 0 || (dataLen % 16u) != 0) {
            mbedtls_aes_free(&aes);
            return js::throwDOMException(ctx, "OperationError", "Invalid AES-CBC ciphertext length");
        }
        if (mbedtls_aes_setkey_dec(&aes, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
            mbedtls_aes_free(&aes);
            return js::throwDOMException(ctx, "OperationError", "AES-CBC setkey failed");
        }
        Vector<u8, Pool::Script> out;
        out.resize(dataLen);
        for (usize off = 0; off < dataLen; off += 16) {
            u8 nextChain[16];
            memcpy(nextChain, data + off, 16);
            mbedtls_aes_crypt_ecb(&aes, MBEDTLS_AES_DECRYPT, data + off, out.data() + off);
            for (usize j = 0; j < 16; ++j)
                out[off + j] ^= chain[j];
            memcpy(chain, nextChain, 16);
        }
        mbedtls_aes_free(&aes);

        u8 padByte = out[dataLen - 1];
        if (padByte == 0 || padByte > 16)
            return js::throwDOMException(ctx, "OperationError", "Invalid PKCS#7 padding in AES-CBC");
        u8 diff = 0;
        for (usize i = 0; i < padByte; ++i)
            diff |= static_cast<u8>(out[dataLen - 1 - i] ^ padByte);
        if (diff != 0)
            return js::throwDOMException(ctx, "OperationError", "Invalid PKCS#7 padding in AES-CBC");
        return js::newArrayBufferCopy(ctx, out.data(), dataLen - padByte);
    }

    case OpAesCtr: {
        if (argc < 4)
            return js::throwTypeError(ctx, "Invalid aesCtr args");
        const u8 *key = nullptr, *ctr = nullptr, *data = nullptr;
        usize keyLen = 0, ctrLen = 0, dataLen = 0;
        uint32_t lengthBits = 64;
        if (!extractBytes(ctx, argv[0], key, keyLen)
            || !extractBytes(ctx, argv[1], ctr, ctrLen)
            || js::toUint32(ctx, &lengthBits, argv[2]) < 0
            || !extractBytes(ctx, argv[3], data, dataLen))
            return js::kException;
        if ((keyLen != 16 && keyLen != 24 && keyLen != 32) || ctrLen != 16 || lengthBits < 1 || lengthBits > 128)
            return js::throwDOMException(ctx, "OperationError", "Invalid AES-CTR parameters");

        if (lengthBits < 64) {
            u64 blocks = (static_cast<u64>(dataLen) + 15ull) / 16ull;
            if (blocks > (1ull << lengthBits))
                return js::throwDOMException(ctx, "OperationError", "AES-CTR data exceeds counter period");
        }

        mbedtls_aes_context aes;
        mbedtls_aes_init(&aes);
        if (mbedtls_aes_setkey_enc(&aes, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
            mbedtls_aes_free(&aes);
            return js::throwDOMException(ctx, "OperationError", "AES-CTR setkey failed");
        }

        Vector<u8, Pool::Script> out;
        out.resize(dataLen ? dataLen : 1);
        u8 counterBlock[16];
        memcpy(counterBlock, ctr, 16);
        u8 keystream[16];

        for (usize off = 0; off < dataLen; off += 16) {
            mbedtls_aes_crypt_ecb(&aes, MBEDTLS_AES_ENCRYPT, counterBlock, keystream);
            usize chunk = (dataLen - off < 16) ? (dataLen - off) : 16;
            for (usize j = 0; j < chunk; ++j)
                out[off + j] = static_cast<u8>(data[off + j] ^ keystream[j]);
            incrementAesCounter(counterBlock, lengthBits);
        }
        mbedtls_aes_free(&aes);
        return js::newArrayBufferCopy(ctx, out.data(), dataLen);
    }

    case OpAesKw: {
        const u8 *key = nullptr, *data = nullptr;
        usize keyLen = 0, dataLen = 0;
        if (argc < 3 || !extractBytes(ctx, argv[1], key, keyLen) || !extractBytes(ctx, argv[2], data, dataLen))
            return js::kException;
        const bool wraps = js::toBool(ctx, argv[0]) > 0;
        if (dataLen % 8 || dataLen < (wraps ? 16u : 24u))
            return js::throwDOMException(ctx, "OperationError", "Invalid AES-KW data length");
        Vector<u8, Pool::Script> out;
        out.resize(dataLen + 8);
        size_t outLen = 0;
        mbedtls_nist_kw_context wrapping;
        mbedtls_nist_kw_init(&wrapping);
        int rc = mbedtls_nist_kw_setkey(&wrapping, MBEDTLS_CIPHER_ID_AES, key, static_cast<unsigned int>(keyLen * 8), wraps);
        if (rc == 0)
            rc = (wraps ? mbedtls_nist_kw_wrap : mbedtls_nist_kw_unwrap)(&wrapping, MBEDTLS_KW_MODE_KW, data, dataLen, out.data(), &outLen, out.size());
        mbedtls_nist_kw_free(&wrapping);
        if (rc != 0)
            return js::throwDOMException(ctx, "OperationError", "AES-KW failed");
        return js::newArrayBufferCopy(ctx, out.data(), outLen);
    }

    case OpHmac: {
        uint32_t hashId = 0;
        const u8 *key = nullptr, *data = nullptr;
        usize keyLen = 0, dataLen = 0;
        if (argc < 3 || js::toUint32(ctx, &hashId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], key, keyLen)
            || !extractBytes(ctx, argv[2], data, dataLen))
            return js::kException;

        usize macLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, macLen);
        const mbedtls_md_info_t* info = mbedtls_md_info_from_type(mdType);
        if (!info)
            return js::throwDOMException(ctx, "NotSupportedError", "Unsupported HMAC hash");

        u8 mac[64];
        if (mbedtls_md_hmac(info, key ? key : &kZeroByte, keyLen, data ? data : &kZeroByte, dataLen, mac) != 0)
            return js::throwDOMException(ctx, "OperationError", "HMAC computation failed");
        return js::newArrayBufferCopy(ctx, mac, macLen);
    }

    case OpPbkdf2: {
        uint32_t hashId = 0, iterations = 0, lengthBits = 0;
        const u8 *pwd = nullptr, *salt = nullptr;
        usize pwdLen = 0, saltLen = 0;
        if (argc < 5
            || js::toUint32(ctx, &hashId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], pwd, pwdLen)
            || !extractBytes(ctx, argv[2], salt, saltLen)
            || js::toUint32(ctx, &iterations, argv[3]) < 0
            || js::toUint32(ctx, &lengthBits, argv[4]) < 0)
            return js::kException;

        if (iterations == 0 || (lengthBits % 8u) != 0)
            return js::throwDOMException(ctx, "OperationError", "Invalid PBKDF2 iterations or bit length");

        usize dkLen = lengthBits / 8u;
        if (dkLen == 0)
            return js::newArrayBufferCopy(ctx, &kZeroByte, 0);

        u8* dk = static_cast<u8*>(memory::tryAllocate(Pool::Script, dkLen));
        if (!dk)
            return js::throwDOMException(ctx, "OperationError", "PBKDF2 output is too large");
        bool derived = false;
        switch (hashId) {
        case 1:
            derived = derivePasswordKey<Sha1>(pwd ? pwd : &kZeroByte, pwdLen, salt, saltLen, iterations, dk, dkLen);
            break;
        case 256:
            derived = derivePasswordKey<Sha256>(pwd ? pwd : &kZeroByte, pwdLen, salt, saltLen, iterations, dk, dkLen);
            break;
        case 384:
            derived = derivePasswordKey<Sha512<48>>(pwd ? pwd : &kZeroByte, pwdLen, salt, saltLen, iterations, dk, dkLen);
            break;
        case 512:
            derived = derivePasswordKey<Sha512<64>>(pwd ? pwd : &kZeroByte, pwdLen, salt, saltLen, iterations, dk, dkLen);
            break;
        }
        js::Value result = derived ? js::newArrayBufferCopy(ctx, dk, dkLen) : js::throwDOMException(ctx, "OperationError", "PBKDF2 failed");
        memory::deallocate(Pool::Script, dk, dkLen);
        return result;
    }

    case OpHkdf: {
        uint32_t hashId = 0, lengthBits = 0;
        const u8 *ikm = nullptr, *salt = nullptr, *infoBytes = nullptr;
        usize ikmLen = 0, saltLen = 0, infoLen = 0;
        if (argc < 5
            || js::toUint32(ctx, &hashId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], ikm, ikmLen)
            || !extractBytes(ctx, argv[2], salt, saltLen)
            || !extractBytes(ctx, argv[3], infoBytes, infoLen)
            || js::toUint32(ctx, &lengthBits, argv[4]) < 0)
            return js::kException;

        if ((lengthBits % 8u) != 0)
            return js::throwDOMException(ctx, "OperationError", "HKDF length must be a multiple of 8 bits");
        usize okmLen = lengthBits / 8u;
        if (okmLen == 0)
            return js::newArrayBufferCopy(ctx, &kZeroByte, 0);

        usize hLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hLen);
        const mbedtls_md_info_t* mdInfo = mbedtls_md_info_from_type(mdType);
        if (!mdInfo || okmLen > 255u * hLen)
            return js::throwDOMException(ctx, "OperationError", "Invalid HKDF parameters");

        Vector<u8, Pool::Script> okm;
        okm.resize(okmLen);
        if (mbedtls_hkdf(mdInfo, saltLen ? salt : nullptr, saltLen, ikm ? ikm : &kZeroByte, ikmLen, infoLen ? infoBytes : nullptr, infoLen, okm.data(), okmLen) != 0)
            return js::throwDOMException(ctx, "OperationError", "HKDF failed");
        return js::newArrayBufferCopy(ctx, okm.data(), okmLen);
    }

    case OpEcGenerate: {
        uint32_t curveId = 0;
        if (argc < 1 || js::toUint32(ctx, &curveId, argv[0]) < 0)
            return js::kException;
        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes))
            return js::throwDOMException(ctx, "NotSupportedError", "Unsupported elliptic curve");

        mbedtls_ecp_group grp;
        mbedtls_mpi d;
        mbedtls_ecp_point Q;
        mbedtls_ecp_group_init(&grp);
        mbedtls_mpi_init(&d);
        mbedtls_ecp_point_init(&Q);

        bool ok = mbedtls_ecp_group_load(&grp, grpId) == 0
            && mbedtls_ecp_gen_keypair(&grp, &d, &Q, &csprngCallback, nullptr) == 0;

        js::Value res = js::kUndefined;
        if (ok) {
            u8 privBuf[68] {};
            u8 pubBuf[140] {};
            size_t pubLen = 0;
            if (curveId == 25519) {
                mbedtls_mpi_write_binary_le(&d, privBuf, 32);
                mbedtls_mpi_write_binary_le(&Q.MBEDTLS_PRIVATE(X), pubBuf, 32);
                pubLen = 32;
            } else {
                mbedtls_mpi_write_binary(&d, privBuf, coordBytes);
                ok = mbedtls_ecp_point_write_binary(&grp, &Q, MBEDTLS_ECP_PF_UNCOMPRESSED, &pubLen, pubBuf, sizeof(pubBuf)) == 0;
            }
            if (ok) {
                res = js::newObject(ctx);
                js::setProperty(ctx, res, "priv", js::newArrayBufferCopy(ctx, privBuf, coordBytes));
                js::setProperty(ctx, res, "pub", js::newArrayBufferCopy(ctx, pubBuf, pubLen));
            }
        }

        mbedtls_ecp_point_free(&Q);
        mbedtls_mpi_free(&d);
        mbedtls_ecp_group_free(&grp);
        return ok ? res : js::throwDOMException(ctx, "OperationError", "EC key generation failed");
    }

    case OpEcPublicFromPrivate: {
        uint32_t curveId = 0;
        const u8* priv = nullptr;
        usize privLen = 0;
        if (argc < 2 || js::toUint32(ctx, &curveId, argv[0]) < 0 || !extractBytes(ctx, argv[1], priv, privLen))
            return js::kException;
        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || privLen != coordBytes)
            return js::throwDOMException(ctx, "DataError", "Invalid EC private scalar");

        mbedtls_ecp_group grp;
        mbedtls_mpi d;
        mbedtls_ecp_point Q;
        mbedtls_ecp_group_init(&grp);
        mbedtls_mpi_init(&d);
        mbedtls_ecp_point_init(&Q);

        bool ok = mbedtls_ecp_group_load(&grp, grpId) == 0;
        if (ok) {
            if (curveId == 25519) {
                u8 clamped[32];
                memcpy(clamped, priv, 32);
                clamped[0] &= 248;
                clamped[31] &= 127;
                clamped[31] |= 64;
                ok = mbedtls_mpi_read_binary_le(&d, clamped, 32) == 0;
            } else {
                ok = mbedtls_mpi_read_binary(&d, priv, privLen) == 0 && mbedtls_ecp_check_privkey(&grp, &d) == 0;
            }
        }
        if (ok)
            ok = mbedtls_ecp_mul(&grp, &Q, &d, &grp.G, &csprngCallback, nullptr) == 0;

        u8 pubBuf[140] {};
        size_t pubLen = 0;
        if (ok) {
            if (curveId == 25519) {
                mbedtls_mpi_write_binary_le(&Q.MBEDTLS_PRIVATE(X), pubBuf, 32);
                pubLen = 32;
            } else {
                ok = mbedtls_ecp_point_write_binary(&grp, &Q, MBEDTLS_ECP_PF_UNCOMPRESSED, &pubLen, pubBuf, sizeof(pubBuf)) == 0;
            }
        }
        mbedtls_ecp_point_free(&Q);
        mbedtls_mpi_free(&d);
        mbedtls_ecp_group_free(&grp);
        return ok ? js::newArrayBufferCopy(ctx, pubBuf, pubLen) : js::throwDOMException(ctx, "DataError", "Invalid EC private key");
    }

    case OpEcNormalizePublic: {
        uint32_t curveId = 0;
        const u8* pub = nullptr;
        usize pubLen = 0;
        if (argc < 2 || js::toUint32(ctx, &curveId, argv[0]) < 0 || !extractBytes(ctx, argv[1], pub, pubLen))
            return js::kException;
        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes))
            return js::kNull;

        mbedtls_ecp_group grp;
        mbedtls_ecp_point Q;
        mbedtls_ecp_group_init(&grp);
        mbedtls_ecp_point_init(&Q);
        u8 normalized[140];
        size_t length = 0;
        bool ok = mbedtls_ecp_group_load(&grp, grpId) == 0
            && mbedtls_ecp_point_read_binary(&grp, &Q, pub, pubLen) == 0
            && mbedtls_ecp_check_pubkey(&grp, &Q) == 0
            && mbedtls_ecp_point_write_binary(&grp, &Q, MBEDTLS_ECP_PF_UNCOMPRESSED, &length, normalized, sizeof(normalized)) == 0;
        mbedtls_ecp_point_free(&Q);
        mbedtls_ecp_group_free(&grp);
        return ok ? js::newArrayBufferCopy(ctx, normalized, length) : js::kNull;
    }

    case OpEcdsaSign: {
        uint32_t curveId = 0, hashId = 0;
        const u8 *priv = nullptr, *data = nullptr;
        usize privLen = 0, dataLen = 0;
        if (argc < 4
            || js::toUint32(ctx, &curveId, argv[0]) < 0
            || js::toUint32(ctx, &hashId, argv[1]) < 0
            || !extractBytes(ctx, argv[2], priv, privLen)
            || !extractBytes(ctx, argv[3], data, dataLen))
            return js::kException;

        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || curveId == 25519 || privLen != coordBytes)
            return js::throwDOMException(ctx, "OperationError", "Invalid ECDSA parameters");

        u8 hash[64];
        usize hashLen = 0;
        if (!computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return js::throwDOMException(ctx, "OperationError", "ECDSA digest failed");

        mbedtls_ecp_group grp;
        mbedtls_mpi d, r, s;
        mbedtls_ecp_group_init(&grp);
        mbedtls_mpi_init(&d);
        mbedtls_mpi_init(&r);
        mbedtls_mpi_init(&s);

        bool ok = mbedtls_ecp_group_load(&grp, grpId) == 0
            && mbedtls_mpi_read_binary(&d, priv, privLen) == 0
            && mbedtls_ecdsa_sign(&grp, &r, &s, &d, hash, hashLen, &csprngCallback, nullptr) == 0;

        u8 sig[132] {};
        if (ok) {
            mbedtls_mpi_write_binary(&r, sig, coordBytes);
            mbedtls_mpi_write_binary(&s, sig + coordBytes, coordBytes);
        }
        mbedtls_mpi_free(&s);
        mbedtls_mpi_free(&r);
        mbedtls_mpi_free(&d);
        mbedtls_ecp_group_free(&grp);
        return ok ? js::newArrayBufferCopy(ctx, sig, coordBytes * 2) : js::throwDOMException(ctx, "OperationError", "ECDSA signing failed");
    }

    case OpEcdsaVerify: {
        uint32_t curveId = 0, hashId = 0;
        const u8 *pub = nullptr, *sig = nullptr, *data = nullptr;
        usize pubLen = 0, sigLen = 0, dataLen = 0;
        if (argc < 5
            || js::toUint32(ctx, &curveId, argv[0]) < 0
            || js::toUint32(ctx, &hashId, argv[1]) < 0
            || !extractBytes(ctx, argv[2], pub, pubLen)
            || !extractBytes(ctx, argv[3], sig, sigLen)
            || !extractBytes(ctx, argv[4], data, dataLen))
            return js::kException;

        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || curveId == 25519 || sigLen != coordBytes * 2)
            return js::newBool(ctx, false);

        u8 hash[64];
        usize hashLen = 0;
        if (!computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return js::newBool(ctx, false);

        mbedtls_ecp_group grp;
        mbedtls_ecp_point Q;
        mbedtls_mpi r, s;
        mbedtls_ecp_group_init(&grp);
        mbedtls_ecp_point_init(&Q);
        mbedtls_mpi_init(&r);
        mbedtls_mpi_init(&s);

        bool verified = mbedtls_ecp_group_load(&grp, grpId) == 0
            && mbedtls_ecp_point_read_binary(&grp, &Q, pub, pubLen) == 0
            && mbedtls_mpi_read_binary(&r, sig, coordBytes) == 0
            && mbedtls_mpi_read_binary(&s, sig + coordBytes, coordBytes) == 0
            && mbedtls_ecdsa_verify(&grp, hash, hashLen, &Q, &r, &s) == 0;

        mbedtls_mpi_free(&s);
        mbedtls_mpi_free(&r);
        mbedtls_ecp_point_free(&Q);
        mbedtls_ecp_group_free(&grp);
        return js::newBool(ctx, verified);
    }

    case OpEcdhDerive: {
        uint32_t curveId = 0;
        const u8 *priv = nullptr, *pub = nullptr;
        usize privLen = 0, pubLen = 0;
        if (argc < 3
            || js::toUint32(ctx, &curveId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], priv, privLen)
            || !extractBytes(ctx, argv[2], pub, pubLen))
            return js::kException;

        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || privLen != coordBytes)
            return js::throwDOMException(ctx, "OperationError", "Invalid ECDH key lengths");

        mbedtls_ecp_group grp;
        mbedtls_mpi d, z;
        mbedtls_ecp_point Q;
        mbedtls_ecp_group_init(&grp);
        mbedtls_mpi_init(&d);
        mbedtls_mpi_init(&z);
        mbedtls_ecp_point_init(&Q);

        bool ok = mbedtls_ecp_group_load(&grp, grpId) == 0;
        if (ok) {
            if (curveId == 25519) {
                if (pubLen != 32)
                    ok = false;
                else {
                    u8 clamped[32];
                    memcpy(clamped, priv, 32);
                    clamped[0] &= 248;
                    clamped[31] &= 127;
                    clamped[31] |= 64;
                    ok = mbedtls_mpi_read_binary_le(&d, clamped, 32) == 0
                        && mbedtls_ecp_point_read_binary(&grp, &Q, pub, pubLen) == 0;
                }
            } else {
                ok = mbedtls_mpi_read_binary(&d, priv, privLen) == 0
                    && mbedtls_ecp_point_read_binary(&grp, &Q, pub, pubLen) == 0
                    && mbedtls_ecp_check_pubkey(&grp, &Q) == 0;
            }
        }
        if (ok)
            ok = mbedtls_ecdh_compute_shared(&grp, &z, &Q, &d, &csprngCallback, nullptr) == 0;

        u8 shared[68] {};
        if (ok) {
            if (curveId == 25519)
                mbedtls_mpi_write_binary_le(&z, shared, 32);
            else
                mbedtls_mpi_write_binary(&z, shared, coordBytes);
        }
        mbedtls_ecp_point_free(&Q);
        mbedtls_mpi_free(&z);
        mbedtls_mpi_free(&d);
        mbedtls_ecp_group_free(&grp);

        return ok ? js::newArrayBufferCopy(ctx, shared, coordBytes) : js::throwDOMException(ctx, "OperationError", "ECDH derivation failed");
    }

    case OpEcImportDer: {
        if (argc < 2)
            return js::throwTypeError(ctx, "Invalid ecImportDer args");
        bool isPrivate = js::toBool(ctx, argv[0]) > 0;
        const u8* der = nullptr;
        usize derLen = 0;
        if (!extractBytes(ctx, argv[1], der, derLen))
            return js::kException;

        mbedtls_pk_context pk;
        mbedtls_pk_init(&pk);
        int rc = isPrivate
            ? mbedtls_pk_parse_key(&pk, der, derLen, nullptr, 0, &csprngCallback, nullptr)
            : mbedtls_pk_parse_public_key(&pk, der, derLen);
        if (rc != 0 || !mbedtls_pk_can_do(&pk, MBEDTLS_PK_ECKEY) || !isStandardKeyEnvelope(der, derLen, isPrivate)) {
            mbedtls_pk_free(&pk);
            return js::throwDOMException(ctx, "DataError", "Invalid EC DER key");
        }

        mbedtls_ecp_keypair* kp = mbedtls_pk_ec(pk);
        u32 curveId = 0;
        usize coordBytes = 0;
        switch (kp->MBEDTLS_PRIVATE(grp).id) {
        case MBEDTLS_ECP_DP_SECP256R1: curveId = 256; coordBytes = 32; break;
        case MBEDTLS_ECP_DP_SECP384R1: curveId = 384; coordBytes = 48; break;
        case MBEDTLS_ECP_DP_SECP521R1: curveId = 521; coordBytes = 66; break;
        default:
            mbedtls_pk_free(&pk);
            return js::throwDOMException(ctx, "NotSupportedError", "Unsupported EC curve in DER");
        }

        if (isPrivate && mbedtls_ecp_is_zero(&kp->MBEDTLS_PRIVATE(Q))) {
            mbedtls_ecp_mul(&kp->MBEDTLS_PRIVATE(grp), &kp->MBEDTLS_PRIVATE(Q), &kp->MBEDTLS_PRIVATE(d), &kp->MBEDTLS_PRIVATE(grp).G, &csprngCallback, nullptr);
        }

        u8 pubBuf[140] {};
        size_t pubLen = 0;
        if (mbedtls_ecp_point_write_binary(&kp->MBEDTLS_PRIVATE(grp), &kp->MBEDTLS_PRIVATE(Q), MBEDTLS_ECP_PF_UNCOMPRESSED, &pubLen, pubBuf, sizeof(pubBuf)) != 0) {
            mbedtls_pk_free(&pk);
            return js::throwDOMException(ctx, "DataError", "Failed reading EC public point");
        }

        js::Value out = js::newObject(ctx);
        js::setProperty(ctx, out, "curveId", js::newUint32(ctx, curveId));
        js::setProperty(ctx, out, "pub", js::newArrayBufferCopy(ctx, pubBuf, pubLen));
        if (isPrivate) {
            u8 privBuf[68] {};
            mbedtls_mpi_write_binary(&kp->MBEDTLS_PRIVATE(d), privBuf, coordBytes);
            js::setProperty(ctx, out, "priv", js::newArrayBufferCopy(ctx, privBuf, coordBytes));
        }
        mbedtls_pk_free(&pk);
        return out;
    }

    case OpRsaGenerate: {
        uint32_t modBits = 0;
        const u8* expBytes = nullptr;
        usize expLen = 0;
        if (argc < 2 || js::toUint32(ctx, &modBits, argv[0]) < 0 || !extractBytes(ctx, argv[1], expBytes, expLen))
            return js::kException;
        if (modBits < 1024 || modBits > 4096 || (modBits % 8u) != 0 || expLen == 0 || expLen > 8)
            return js::throwDOMException(ctx, "OperationError", "Unsupported RSA modulusLength or publicExponent");

        mbedtls_mpi P, Q, N, E, D, P1, Q1, Phi, Gcd, DP, DQ, QP;
        mbedtls_mpi_init(&P); mbedtls_mpi_init(&Q); mbedtls_mpi_init(&N);
        mbedtls_mpi_init(&E); mbedtls_mpi_init(&D); mbedtls_mpi_init(&P1);
        mbedtls_mpi_init(&Q1); mbedtls_mpi_init(&Phi); mbedtls_mpi_init(&Gcd);
        mbedtls_mpi_init(&DP); mbedtls_mpi_init(&DQ); mbedtls_mpi_init(&QP);

        bool ok = mbedtls_mpi_read_binary(&E, expBytes, expLen) == 0
            && mbedtls_mpi_cmp_int(&E, 3) >= 0
            && mbedtls_mpi_get_bit(&E, 0) == 1;

        usize halfBits = modBits / 2u;
        for (u32 tries = 0; ok && tries < 16; ++tries) {
            if (!generateRandomPrime(&P, halfBits) || !generateRandomPrime(&Q, modBits - halfBits)) {
                ok = false;
                break;
            }
            if (mbedtls_mpi_cmp_mpi(&P, &Q) == 0)
                continue;
            if (mbedtls_mpi_cmp_mpi(&P, &Q) < 0)
                mbedtls_mpi_swap(&P, &Q);

            mbedtls_mpi_mul_mpi(&N, &P, &Q);
            if (mbedtls_mpi_bitlen(&N) != modBits)
                continue;

            mbedtls_mpi_sub_int(&P1, &P, 1);
            mbedtls_mpi_sub_int(&Q1, &Q, 1);
            mbedtls_mpi_mul_mpi(&Phi, &P1, &Q1);
            mbedtls_mpi_gcd(&Gcd, &E, &Phi);
            if (mbedtls_mpi_cmp_int(&Gcd, 1) != 0)
                continue;
            if (mbedtls_mpi_inv_mod(&D, &E, &Phi) != 0)
                continue;

            mbedtls_mpi_mod_mpi(&DP, &D, &P1);
            mbedtls_mpi_mod_mpi(&DQ, &D, &Q1);
            mbedtls_mpi_inv_mod(&QP, &Q, &P);

            js::Value out = js::newObject(ctx);
            js::setProperty(ctx, out, "n", mpiToJsBuffer(ctx, &N, modBits / 8u));
            js::setProperty(ctx, out, "e", mpiToJsBuffer(ctx, &E));
            js::setProperty(ctx, out, "d", mpiToJsBuffer(ctx, &D, modBits / 8u));
            js::setProperty(ctx, out, "p", mpiToJsBuffer(ctx, &P));
            js::setProperty(ctx, out, "q", mpiToJsBuffer(ctx, &Q));
            js::setProperty(ctx, out, "dp", mpiToJsBuffer(ctx, &DP));
            js::setProperty(ctx, out, "dq", mpiToJsBuffer(ctx, &DQ));
            js::setProperty(ctx, out, "qi", mpiToJsBuffer(ctx, &QP));

            mbedtls_mpi_free(&P); mbedtls_mpi_free(&Q); mbedtls_mpi_free(&N);
            mbedtls_mpi_free(&E); mbedtls_mpi_free(&D); mbedtls_mpi_free(&P1);
            mbedtls_mpi_free(&Q1); mbedtls_mpi_free(&Phi); mbedtls_mpi_free(&Gcd);
            mbedtls_mpi_free(&DP); mbedtls_mpi_free(&DQ); mbedtls_mpi_free(&QP);
            return out;
        }

        mbedtls_mpi_free(&P); mbedtls_mpi_free(&Q); mbedtls_mpi_free(&N);
        mbedtls_mpi_free(&E); mbedtls_mpi_free(&D); mbedtls_mpi_free(&P1);
        mbedtls_mpi_free(&Q1); mbedtls_mpi_free(&Phi); mbedtls_mpi_free(&Gcd);
        mbedtls_mpi_free(&DP); mbedtls_mpi_free(&DQ); mbedtls_mpi_free(&QP);
        return js::throwDOMException(ctx, "OperationError", "RSA key generation failed");
    }

    case OpRsaImportDer: {
        if (argc < 2)
            return js::throwTypeError(ctx, "Invalid rsaImportDer args");
        bool isPrivate = js::toBool(ctx, argv[0]) > 0;
        const u8* der = nullptr;
        usize derLen = 0;
        if (!extractBytes(ctx, argv[1], der, derLen))
            return js::kException;

        mbedtls_pk_context pk;
        mbedtls_pk_init(&pk);
        int rc = isPrivate
            ? mbedtls_pk_parse_key(&pk, der, derLen, nullptr, 0, &csprngCallback, nullptr)
            : mbedtls_pk_parse_public_key(&pk, der, derLen);
        if (rc != 0 || !mbedtls_pk_can_do(&pk, MBEDTLS_PK_RSA) || !isStandardKeyEnvelope(der, derLen, isPrivate)) {
            mbedtls_pk_free(&pk);
            return js::throwDOMException(ctx, "DataError", "Invalid RSA DER key");
        }

        mbedtls_rsa_context* rsa = mbedtls_pk_rsa(pk);
        mbedtls_mpi N, P, Q, D, E;
        mbedtls_mpi_init(&N); mbedtls_mpi_init(&P); mbedtls_mpi_init(&Q);
        mbedtls_mpi_init(&D); mbedtls_mpi_init(&E);

        js::Value out = js::newObject(ctx);
        if (mbedtls_rsa_export(rsa, &N, isPrivate ? &P : nullptr, isPrivate ? &Q : nullptr, isPrivate ? &D : nullptr, &E) == 0) {
            usize modBytes = mbedtls_rsa_get_len(rsa);
            js::setProperty(ctx, out, "modulusLength", js::newUint32(ctx, static_cast<uint32_t>(modBytes * 8)));
            js::setProperty(ctx, out, "n", mpiToJsBuffer(ctx, &N, modBytes));
            js::setProperty(ctx, out, "e", mpiToJsBuffer(ctx, &E));
            if (isPrivate) {
                mbedtls_mpi P1, Q1, DP, DQ, QP;
                mbedtls_mpi_init(&P1); mbedtls_mpi_init(&Q1);
                mbedtls_mpi_init(&DP); mbedtls_mpi_init(&DQ); mbedtls_mpi_init(&QP);
                mbedtls_mpi_sub_int(&P1, &P, 1);
                mbedtls_mpi_sub_int(&Q1, &Q, 1);
                mbedtls_mpi_mod_mpi(&DP, &D, &P1);
                mbedtls_mpi_mod_mpi(&DQ, &D, &Q1);
                mbedtls_mpi_inv_mod(&QP, &Q, &P);

                js::setProperty(ctx, out, "d", mpiToJsBuffer(ctx, &D, modBytes));
                js::setProperty(ctx, out, "p", mpiToJsBuffer(ctx, &P));
                js::setProperty(ctx, out, "q", mpiToJsBuffer(ctx, &Q));
                js::setProperty(ctx, out, "dp", mpiToJsBuffer(ctx, &DP));
                js::setProperty(ctx, out, "dq", mpiToJsBuffer(ctx, &DQ));
                js::setProperty(ctx, out, "qi", mpiToJsBuffer(ctx, &QP));

                mbedtls_mpi_free(&P1); mbedtls_mpi_free(&Q1);
                mbedtls_mpi_free(&DP); mbedtls_mpi_free(&DQ); mbedtls_mpi_free(&QP);
            }
        } else {
            out = js::throwDOMException(ctx, "DataError", "Failed exporting RSA parameters");
        }

        mbedtls_mpi_free(&N); mbedtls_mpi_free(&P); mbedtls_mpi_free(&Q);
        mbedtls_mpi_free(&D); mbedtls_mpi_free(&E);
        mbedtls_pk_free(&pk);
        return out;
    }

    case OpRsaCheck: {
        if (argc < 2 || !js::isObject(argv[1]))
            return js::throwTypeError(ctx, "Invalid rsaCheck args");
        mbedtls_rsa_context rsa;
        mbedtls_rsa_init(&rsa);
        const bool valid = loadRsaFromJsParts(ctx, argv[1], js::toBool(ctx, argv[0]) > 0, rsa);
        mbedtls_rsa_free(&rsa);
        return js::newBool(ctx, valid);
    }

    case OpRsaSign: {
        if (argc < 5)
            return js::throwTypeError(ctx, "Invalid rsaSign args");
        bool isPss = js::toBool(ctx, argv[0]) > 0;
        uint32_t hashId = 0;
        int32_t saltLen = 0;
        const u8* data = nullptr;
        usize dataLen = 0;
        if (js::toUint32(ctx, &hashId, argv[1]) < 0
            || js::toInt32(ctx, &saltLen, argv[2]) < 0
            || !js::isObject(argv[3])
            || !extractBytes(ctx, argv[4], data, dataLen))
            return js::kException;

        usize hashLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hashLen);
        u8 hash[64];
        if (mdType == MBEDTLS_MD_NONE || !computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return js::throwDOMException(ctx, "OperationError", "RSA digest failed");

        mbedtls_rsa_context rsa;
        mbedtls_rsa_init(&rsa);
        if (!loadRsaFromJsParts(ctx, argv[3], true, rsa)) {
            mbedtls_rsa_free(&rsa);
            return js::throwDOMException(ctx, "OperationError", "Invalid RSA private key");
        }

        usize modLen = mbedtls_rsa_get_len(&rsa);
        Vector<u8, Pool::Script> sig;
        sig.resize(modLen);

        int rc = 0;
        if (isPss) {
            mbedtls_rsa_set_padding(&rsa, MBEDTLS_RSA_PKCS_V21, mdType);
            rc = mbedtls_rsa_rsassa_pss_sign_ext(&rsa, &csprngCallback, nullptr, mdType, static_cast<unsigned int>(hashLen), hash, saltLen, sig.data());
        } else {
            mbedtls_rsa_set_padding(&rsa, MBEDTLS_RSA_PKCS_V15, mdType);
            rc = mbedtls_rsa_pkcs1_sign(&rsa, &csprngCallback, nullptr, mdType, static_cast<unsigned int>(hashLen), hash, sig.data());
        }
        mbedtls_rsa_free(&rsa);
        if (rc != 0)
            return js::throwDOMException(ctx, "OperationError", "RSA signing failed");
        return js::newArrayBufferCopy(ctx, sig.data(), modLen);
    }

    case OpRsaVerify: {
        if (argc < 6)
            return js::throwTypeError(ctx, "Invalid rsaVerify args");
        bool isPss = js::toBool(ctx, argv[0]) > 0;
        uint32_t hashId = 0;
        int32_t saltLen = 0;
        const u8 *sig = nullptr, *data = nullptr;
        usize sigLen = 0, dataLen = 0;
        if (js::toUint32(ctx, &hashId, argv[1]) < 0
            || js::toInt32(ctx, &saltLen, argv[2]) < 0
            || !js::isObject(argv[3])
            || !extractBytes(ctx, argv[4], sig, sigLen)
            || !extractBytes(ctx, argv[5], data, dataLen))
            return js::kException;

        usize hashLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hashLen);
        u8 hash[64];
        if (mdType == MBEDTLS_MD_NONE || !computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return js::newBool(ctx, false);

        mbedtls_rsa_context rsa;
        mbedtls_rsa_init(&rsa);
        if (!loadRsaFromJsParts(ctx, argv[3], false, rsa) || sigLen != mbedtls_rsa_get_len(&rsa)) {
            mbedtls_rsa_free(&rsa);
            return js::newBool(ctx, false);
        }

        int rc = 0;
        if (isPss) {
            mbedtls_rsa_set_padding(&rsa, MBEDTLS_RSA_PKCS_V21, mdType);
            rc = mbedtls_rsa_rsassa_pss_verify_ext(&rsa, mdType, static_cast<unsigned int>(hashLen), hash, mdType, saltLen, sig);
        } else {
            mbedtls_rsa_set_padding(&rsa, MBEDTLS_RSA_PKCS_V15, mdType);
            rc = mbedtls_rsa_pkcs1_verify(&rsa, mdType, static_cast<unsigned int>(hashLen), hash, sig);
        }
        mbedtls_rsa_free(&rsa);
        return js::newBool(ctx, rc == 0);
    }

    case OpRsaOaep: {
        if (argc < 5)
            return js::throwTypeError(ctx, "Invalid rsaOaep args");
        bool encrypt = js::toBool(ctx, argv[0]) > 0;
        uint32_t hashId = 0;
        const u8 *label = nullptr, *data = nullptr;
        usize labelLen = 0, dataLen = 0;
        if (js::toUint32(ctx, &hashId, argv[1]) < 0
            || !extractBytes(ctx, argv[2], label, labelLen)
            || !js::isObject(argv[3])
            || !extractBytes(ctx, argv[4], data, dataLen))
            return js::kException;

        usize hashLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hashLen);
        if (mdType == MBEDTLS_MD_NONE)
            return js::throwDOMException(ctx, "NotSupportedError", "Unsupported RSA-OAEP hash");

        mbedtls_rsa_context rsa;
        mbedtls_rsa_init(&rsa);
        if (!loadRsaFromJsParts(ctx, argv[3], !encrypt, rsa)) {
            mbedtls_rsa_free(&rsa);
            return js::throwDOMException(ctx, "OperationError", "Invalid RSA-OAEP key");
        }
        mbedtls_rsa_set_padding(&rsa, MBEDTLS_RSA_PKCS_V21, mdType);
        usize modLen = mbedtls_rsa_get_len(&rsa);

        if (encrypt) {
            Vector<u8, Pool::Script> out;
            out.resize(modLen);
            int rc = mbedtls_rsa_rsaes_oaep_encrypt(&rsa, &csprngCallback, nullptr, labelLen ? label : nullptr, labelLen, dataLen, dataLen ? data : &kZeroByte, out.data());
            mbedtls_rsa_free(&rsa);
            if (rc != 0)
                return js::throwDOMException(ctx, "OperationError", "RSA-OAEP encryption failed");
            return js::newArrayBufferCopy(ctx, out.data(), modLen);
        }

        if (dataLen != modLen) {
            mbedtls_rsa_free(&rsa);
            return js::throwDOMException(ctx, "OperationError", "Invalid RSA-OAEP ciphertext length");
        }
        Vector<u8, Pool::Script> out;
        out.resize(modLen);
        size_t plainLen = 0;
        int rc = mbedtls_rsa_rsaes_oaep_decrypt(&rsa, &csprngCallback, nullptr, labelLen ? label : nullptr, labelLen, &plainLen, data, out.data(), modLen);
        mbedtls_rsa_free(&rsa);
        if (rc != 0)
            return js::throwDOMException(ctx, "OperationError", "RSA-OAEP decryption failed");
        return js::newArrayBufferCopy(ctx, out.data(), plainLen);
    }
    }

    return js::kUndefined;
}

const char kWebCryptoJs[] =
#include "crypto/web_crypto_prelude.inc"
    ;

constexpr const char* kOpNames[] = {
    "randomBytes",
    "digest",
    "aesGcm",
    "aesCbc",
    "aesCtr",
    "hmac",
    "pbkdf2",
    "hkdf",
    "ecGenerate",
    "ecPublicFromPrivate",
    "ecNormalizePublic",
    "ecdsaSign",
    "ecdsaVerify",
    "ecdhDerive",
    "ecImportDer",
    "rsaGenerate",
    "rsaImportDer",
    "rsaSign",
    "rsaVerify",
    "rsaOaep",
    "copyBytes",
    "aesKw",
    "rsaCheck",
    "decodeText",
};

}

bool installWebCrypto(js::Context* context, js::Value platform, bool secure)
{
    if (!context)
        return false;

    js::Value nativeObj = js::newObject(context);
    for (int i = 0; i < static_cast<int>(sizeof(kOpNames) / sizeof(kOpNames[0])); ++i) {
        js::setProperty(
            context,
            nativeObj,
            kOpNames[i],
            js::newFunctionMagic(context, &cryptoNativeCall, kOpNames[i], 0, i));
    }

    js::Value initFn = js::evaluate(context, kWebCryptoJs, sizeof(kWebCryptoJs) - 1, "<web-crypto>", true);
    if (js::isException(initFn)) {
        js::takeException(context);
        return false;
    }

    js::Value arguments[] { nativeObj, platform, js::newBool(context, secure) };
    js::Value res = js::call(context, initFn, js::kUndefined, 3, arguments);
    if (js::isException(res)) {
        js::takeException(context);
        return false;
    }
    return true;
}

}
