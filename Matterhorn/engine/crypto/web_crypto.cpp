#include "crypto/web_crypto.h"

#include "base/compiler.h"
#include "base/memory.h"
#include "base/vector.h"
#include "platform/entropy.h"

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
#include <mbedtls/pk.h>
#include <mbedtls/rsa.h>
#include <mbedtls/sha1.h>
#include <mbedtls/sha256.h>
#include <mbedtls/sha512.h>
#include <quickjs.h>
#include <string.h>

namespace mh::crypto {

namespace {

int csprngCallback(void*, unsigned char* output, size_t len)
{
    return platform::fillRandom(output, len) ? 0 : -1;
}

bool extractBytes(JSContext* ctx, JSValueConst val, const u8*& ptr, usize& len)
{
    if (JS_IsNull(val) || JS_IsUndefined(val)) {
        ptr = nullptr;
        len = 0;
        return true;
    }
    ptr = JS_GetBufferSource(ctx, &len, val, false);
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

JSValue mpiToJsBuffer(JSContext* ctx, const mbedtls_mpi* mpi, usize fixedLen = 0)
{
    usize len = fixedLen ? fixedLen : mbedtls_mpi_size(mpi);
    if (len == 0)
        len = 1;
    Vector<u8, Pool::Script> tmp;
    tmp.resize(len);
    memset(tmp.data(), 0, len);
    if (mbedtls_mpi_write_binary(mpi, tmp.data(), len) != 0)
        return JS_ThrowInternalError(ctx, "Failed serializing big integer");
    return JS_NewArrayBufferCopy(ctx, tmp.data(), len);
}

bool loadRsaFromJsParts(JSContext* ctx, JSValueConst partsObj, bool needPrivate, mbedtls_rsa_context& rsa)
{
    auto readFieldMpi = [&](const char* name, mbedtls_mpi* dst) -> bool {
        JSValue prop = JS_GetPropertyStr(ctx, partsObj, name);
        if (JS_IsUndefined(prop) || JS_IsNull(prop)) {
            JS_FreeValue(ctx, prop);
            return false;
        }
        const u8* p = nullptr;
        usize l = 0;
        bool ok = extractBytes(ctx, prop, p, l) && l > 0 && mbedtls_mpi_read_binary(dst, p, l) == 0;
        JS_FreeValue(ctx, prop);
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
    OpEcValidatePublic,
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

JSValue cryptoNativeCall(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv, int magic)
{
    static const u8 kZeroByte = 0;

    switch (static_cast<CryptoOp>(magic)) {
    case OpRandomBytes: {
        if (argc < 1)
            return JS_ThrowTypeError(ctx, "Missing buffer");
        int type = JS_GetTypedArrayType(argv[0]);
        if (type < JS_TYPED_ARRAY_UINT8C || type > JS_TYPED_ARRAY_BIG_UINT64)
            return JS_ThrowDOMException(ctx, "TypeMismatchError", "Expected an integer TypedArray");
        usize length = 0;
        u8* bytes = JS_GetBufferSource(ctx, &length, argv[0], true);
        if (!bytes)
            return JS_EXCEPTION;
        if (length > 65536)
            return JS_ThrowDOMException(ctx, "QuotaExceededError", "The requested length exceeds 65536 bytes");
        if (length && !platform::fillRandom(bytes, length))
            return JS_ThrowDOMException(ctx, "OperationError", "System entropy is unavailable");
        return JS_DupValue(ctx, argv[0]);
    }

    case OpCopyBytes: {
        if (argc < 1)
            return JS_ThrowTypeError(ctx, "Missing BufferSource");
        usize length = 0;
        const u8* bytes = JS_GetBufferSource(ctx, &length, argv[0], false);
        return bytes ? JS_NewUint8ArrayCopy(ctx, bytes, length) : JS_EXCEPTION;
    }

    case OpDigest: {
        uint32_t hashId = 0;
        const u8* data = nullptr;
        usize len = 0;
        if (argc < 2 || JS_ToUint32(ctx, &hashId, argv[0]) < 0 || !extractBytes(ctx, argv[1], data, len))
            return JS_EXCEPTION;
        u8 digest[64];
        usize digestLen = 0;
        if (!computeDigestRaw(hashId, data, len, digest, digestLen))
            return JS_ThrowDOMException(ctx, "OperationError", "Digest computation failed");
        return JS_NewArrayBufferCopy(ctx, digest, digestLen);
    }

    case OpAesGcm: {
        if (argc < 6)
            return JS_ThrowTypeError(ctx, "Invalid aesGcm args");
        bool encrypt = JS_ToBool(ctx, argv[0]) > 0;
        const u8 *key = nullptr, *iv = nullptr, *aad = nullptr, *data = nullptr;
        usize keyLen = 0, ivLen = 0, aadLen = 0, dataLen = 0;
        uint32_t tagBits = 128;
        if (!extractBytes(ctx, argv[1], key, keyLen)
            || !extractBytes(ctx, argv[2], iv, ivLen)
            || !extractBytes(ctx, argv[3], aad, aadLen)
            || JS_ToUint32(ctx, &tagBits, argv[4]) < 0
            || !extractBytes(ctx, argv[5], data, dataLen))
            return JS_EXCEPTION;

        if ((keyLen != 16 && keyLen != 24 && keyLen != 32) || ivLen == 0)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid AES-GCM key or IV length");
        if (tagBits != 32 && tagBits != 64 && tagBits != 96 && tagBits != 104 && tagBits != 112 && tagBits != 120 && tagBits != 128)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid AES-GCM tagLength");
        usize tagLen = tagBits / 8u;

        mbedtls_gcm_context gcm;
        mbedtls_gcm_init(&gcm);
        if (mbedtls_gcm_setkey(&gcm, MBEDTLS_CIPHER_ID_AES, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
            mbedtls_gcm_free(&gcm);
            return JS_ThrowDOMException(ctx, "OperationError", "AES-GCM key setup failed");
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
                return JS_ThrowDOMException(ctx, "OperationError", "AES-GCM encryption failed");
            memcpy(out.data() + dataLen, fullTag, tagLen);
            return JS_NewArrayBufferCopy(ctx, out.data(), out.size());
        }

        if (dataLen < tagLen) {
            mbedtls_gcm_free(&gcm);
            return JS_ThrowDOMException(ctx, "OperationError", "AES-GCM ciphertext shorter than authentication tag");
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
            return JS_ThrowDOMException(ctx, "OperationError", "AES-GCM authentication failed");
        return JS_NewArrayBufferCopy(ctx, plain.data(), cipherLen);
    }

    case OpAesCbc: {
        if (argc < 4)
            return JS_ThrowTypeError(ctx, "Invalid aesCbc args");
        bool encrypt = JS_ToBool(ctx, argv[0]) > 0;
        const u8 *key = nullptr, *iv = nullptr, *data = nullptr;
        usize keyLen = 0, ivLen = 0, dataLen = 0;
        if (!extractBytes(ctx, argv[1], key, keyLen)
            || !extractBytes(ctx, argv[2], iv, ivLen)
            || !extractBytes(ctx, argv[3], data, dataLen))
            return JS_EXCEPTION;
        if ((keyLen != 16 && keyLen != 24 && keyLen != 32) || ivLen != 16)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid AES-CBC key or IV length");

        mbedtls_aes_context aes;
        mbedtls_aes_init(&aes);
        u8 chain[16];
        memcpy(chain, iv, 16);

        if (encrypt) {
            if (mbedtls_aes_setkey_enc(&aes, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
                mbedtls_aes_free(&aes);
                return JS_ThrowDOMException(ctx, "OperationError", "AES-CBC setkey failed");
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
            return JS_NewArrayBufferCopy(ctx, out.data(), outLen);
        }

        if (dataLen == 0 || (dataLen % 16u) != 0) {
            mbedtls_aes_free(&aes);
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid AES-CBC ciphertext length");
        }
        if (mbedtls_aes_setkey_dec(&aes, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
            mbedtls_aes_free(&aes);
            return JS_ThrowDOMException(ctx, "OperationError", "AES-CBC setkey failed");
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
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid PKCS#7 padding in AES-CBC");
        u8 diff = 0;
        for (usize i = 0; i < padByte; ++i)
            diff |= static_cast<u8>(out[dataLen - 1 - i] ^ padByte);
        if (diff != 0)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid PKCS#7 padding in AES-CBC");
        return JS_NewArrayBufferCopy(ctx, out.data(), dataLen - padByte);
    }

    case OpAesCtr: {
        if (argc < 4)
            return JS_ThrowTypeError(ctx, "Invalid aesCtr args");
        const u8 *key = nullptr, *ctr = nullptr, *data = nullptr;
        usize keyLen = 0, ctrLen = 0, dataLen = 0;
        uint32_t lengthBits = 64;
        if (!extractBytes(ctx, argv[0], key, keyLen)
            || !extractBytes(ctx, argv[1], ctr, ctrLen)
            || JS_ToUint32(ctx, &lengthBits, argv[2]) < 0
            || !extractBytes(ctx, argv[3], data, dataLen))
            return JS_EXCEPTION;
        if ((keyLen != 16 && keyLen != 24 && keyLen != 32) || ctrLen != 16 || lengthBits < 1 || lengthBits > 128)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid AES-CTR parameters");

        if (lengthBits < 64) {
            u64 blocks = (static_cast<u64>(dataLen) + 15ull) / 16ull;
            if (blocks > (1ull << lengthBits))
                return JS_ThrowDOMException(ctx, "DataError", "AES-CTR data exceeds counter period");
        }

        mbedtls_aes_context aes;
        mbedtls_aes_init(&aes);
        if (mbedtls_aes_setkey_enc(&aes, key, static_cast<unsigned int>(keyLen * 8)) != 0) {
            mbedtls_aes_free(&aes);
            return JS_ThrowDOMException(ctx, "OperationError", "AES-CTR setkey failed");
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
        return JS_NewArrayBufferCopy(ctx, out.data(), dataLen);
    }

    case OpHmac: {
        uint32_t hashId = 0;
        const u8 *key = nullptr, *data = nullptr;
        usize keyLen = 0, dataLen = 0;
        if (argc < 3 || JS_ToUint32(ctx, &hashId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], key, keyLen)
            || !extractBytes(ctx, argv[2], data, dataLen))
            return JS_EXCEPTION;

        usize macLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, macLen);
        const mbedtls_md_info_t* info = mbedtls_md_info_from_type(mdType);
        if (!info)
            return JS_ThrowDOMException(ctx, "NotSupportedError", "Unsupported HMAC hash");

        u8 mac[64];
        if (mbedtls_md_hmac(info, key ? key : &kZeroByte, keyLen, data ? data : &kZeroByte, dataLen, mac) != 0)
            return JS_ThrowDOMException(ctx, "OperationError", "HMAC computation failed");
        return JS_NewArrayBufferCopy(ctx, mac, macLen);
    }

    case OpPbkdf2: {
        uint32_t hashId = 0, iterations = 0, lengthBits = 0;
        const u8 *pwd = nullptr, *salt = nullptr;
        usize pwdLen = 0, saltLen = 0;
        if (argc < 5
            || JS_ToUint32(ctx, &hashId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], pwd, pwdLen)
            || !extractBytes(ctx, argv[2], salt, saltLen)
            || JS_ToUint32(ctx, &iterations, argv[3]) < 0
            || JS_ToUint32(ctx, &lengthBits, argv[4]) < 0)
            return JS_EXCEPTION;

        if (iterations == 0 || (lengthBits % 8u) != 0)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid PBKDF2 iterations or bit length");

        usize hLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hLen);
        const mbedtls_md_info_t* info = mbedtls_md_info_from_type(mdType);
        if (!info)
            return JS_ThrowDOMException(ctx, "NotSupportedError", "Unsupported PBKDF2 hash");

        usize dkLen = lengthBits / 8u;
        if (dkLen == 0)
            return JS_NewArrayBufferCopy(ctx, &kZeroByte, 0);

        Vector<u8, Pool::Script> dk;
        dk.resize(dkLen);

        mbedtls_md_context_t mdCtx;
        mbedtls_md_init(&mdCtx);
        if (mbedtls_md_setup(&mdCtx, info, 1) != 0) {
            mbedtls_md_free(&mdCtx);
            return JS_ThrowDOMException(ctx, "OperationError", "PBKDF2 setup failed");
        }

        u32 blockCount = static_cast<u32>((dkLen + hLen - 1) / hLen);
        u8 uBlock[64];
        u8 tBlock[64];
        usize outPos = 0;

        for (u32 blockIdx = 1; blockIdx <= blockCount; ++blockIdx) {
            u8 beCounter[4] = {
                static_cast<u8>((blockIdx >> 24) & 0xFF),
                static_cast<u8>((blockIdx >> 16) & 0xFF),
                static_cast<u8>((blockIdx >> 8) & 0xFF),
                static_cast<u8>(blockIdx & 0xFF),
            };
            mbedtls_md_hmac_starts(&mdCtx, pwd ? pwd : &kZeroByte, pwdLen);
            if (saltLen > 0)
                mbedtls_md_hmac_update(&mdCtx, salt, saltLen);
            mbedtls_md_hmac_update(&mdCtx, beCounter, 4);
            mbedtls_md_hmac_finish(&mdCtx, uBlock);
            memcpy(tBlock, uBlock, hLen);

            for (u32 iter = 1; iter < iterations; ++iter) {
                mbedtls_md_hmac_reset(&mdCtx);
                mbedtls_md_hmac_update(&mdCtx, uBlock, hLen);
                mbedtls_md_hmac_finish(&mdCtx, uBlock);
                for (usize k = 0; k < hLen; ++k)
                    tBlock[k] ^= uBlock[k];
            }

            usize copyLen = (dkLen - outPos < hLen) ? (dkLen - outPos) : hLen;
            memcpy(dk.data() + outPos, tBlock, copyLen);
            outPos += copyLen;
        }
        mbedtls_md_free(&mdCtx);
        return JS_NewArrayBufferCopy(ctx, dk.data(), dkLen);
    }

    case OpHkdf: {
        uint32_t hashId = 0, lengthBits = 0;
        const u8 *ikm = nullptr, *salt = nullptr, *infoBytes = nullptr;
        usize ikmLen = 0, saltLen = 0, infoLen = 0;
        if (argc < 5
            || JS_ToUint32(ctx, &hashId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], ikm, ikmLen)
            || !extractBytes(ctx, argv[2], salt, saltLen)
            || !extractBytes(ctx, argv[3], infoBytes, infoLen)
            || JS_ToUint32(ctx, &lengthBits, argv[4]) < 0)
            return JS_EXCEPTION;

        if ((lengthBits % 8u) != 0)
            return JS_ThrowDOMException(ctx, "OperationError", "HKDF length must be a multiple of 8 bits");
        usize okmLen = lengthBits / 8u;
        if (okmLen == 0)
            return JS_NewArrayBufferCopy(ctx, &kZeroByte, 0);

        usize hLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hLen);
        const mbedtls_md_info_t* mdInfo = mbedtls_md_info_from_type(mdType);
        if (!mdInfo || okmLen > 255u * hLen)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid HKDF parameters");

        Vector<u8, Pool::Script> okm;
        okm.resize(okmLen);
        if (mbedtls_hkdf(mdInfo, saltLen ? salt : nullptr, saltLen, ikm ? ikm : &kZeroByte, ikmLen, infoLen ? infoBytes : nullptr, infoLen, okm.data(), okmLen) != 0)
            return JS_ThrowDOMException(ctx, "OperationError", "HKDF failed");
        return JS_NewArrayBufferCopy(ctx, okm.data(), okmLen);
    }

    case OpEcGenerate: {
        uint32_t curveId = 0;
        if (argc < 1 || JS_ToUint32(ctx, &curveId, argv[0]) < 0)
            return JS_EXCEPTION;
        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes))
            return JS_ThrowDOMException(ctx, "NotSupportedError", "Unsupported elliptic curve");

        mbedtls_ecp_group grp;
        mbedtls_mpi d;
        mbedtls_ecp_point Q;
        mbedtls_ecp_group_init(&grp);
        mbedtls_mpi_init(&d);
        mbedtls_ecp_point_init(&Q);

        bool ok = mbedtls_ecp_group_load(&grp, grpId) == 0
            && mbedtls_ecp_gen_keypair(&grp, &d, &Q, &csprngCallback, nullptr) == 0;

        JSValue res = JS_UNDEFINED;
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
                res = JS_NewObject(ctx);
                JS_SetPropertyStr(ctx, res, "priv", JS_NewArrayBufferCopy(ctx, privBuf, coordBytes));
                JS_SetPropertyStr(ctx, res, "pub", JS_NewArrayBufferCopy(ctx, pubBuf, pubLen));
            }
        }

        mbedtls_ecp_point_free(&Q);
        mbedtls_mpi_free(&d);
        mbedtls_ecp_group_free(&grp);
        return ok ? res : JS_ThrowDOMException(ctx, "OperationError", "EC key generation failed");
    }

    case OpEcPublicFromPrivate: {
        uint32_t curveId = 0;
        const u8* priv = nullptr;
        usize privLen = 0;
        if (argc < 2 || JS_ToUint32(ctx, &curveId, argv[0]) < 0 || !extractBytes(ctx, argv[1], priv, privLen))
            return JS_EXCEPTION;
        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || privLen != coordBytes)
            return JS_ThrowDOMException(ctx, "DataError", "Invalid EC private scalar");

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
        return ok ? JS_NewArrayBufferCopy(ctx, pubBuf, pubLen) : JS_ThrowDOMException(ctx, "DataError", "Invalid EC private key");
    }

    case OpEcValidatePublic: {
        uint32_t curveId = 0;
        const u8* pub = nullptr;
        usize pubLen = 0;
        if (argc < 2 || JS_ToUint32(ctx, &curveId, argv[0]) < 0 || !extractBytes(ctx, argv[1], pub, pubLen))
            return JS_EXCEPTION;
        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes))
            return JS_NewBool(ctx, false);
        if (curveId == 25519)
            return JS_NewBool(ctx, pubLen == 32);

        mbedtls_ecp_group grp;
        mbedtls_ecp_point Q;
        mbedtls_ecp_group_init(&grp);
        mbedtls_ecp_point_init(&Q);
        bool ok = mbedtls_ecp_group_load(&grp, grpId) == 0
            && mbedtls_ecp_point_read_binary(&grp, &Q, pub, pubLen) == 0
            && mbedtls_ecp_check_pubkey(&grp, &Q) == 0;
        mbedtls_ecp_point_free(&Q);
        mbedtls_ecp_group_free(&grp);
        return JS_NewBool(ctx, ok);
    }

    case OpEcdsaSign: {
        uint32_t curveId = 0, hashId = 0;
        const u8 *priv = nullptr, *data = nullptr;
        usize privLen = 0, dataLen = 0;
        if (argc < 4
            || JS_ToUint32(ctx, &curveId, argv[0]) < 0
            || JS_ToUint32(ctx, &hashId, argv[1]) < 0
            || !extractBytes(ctx, argv[2], priv, privLen)
            || !extractBytes(ctx, argv[3], data, dataLen))
            return JS_EXCEPTION;

        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || curveId == 25519 || privLen != coordBytes)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid ECDSA parameters");

        u8 hash[64];
        usize hashLen = 0;
        if (!computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return JS_ThrowDOMException(ctx, "OperationError", "ECDSA digest failed");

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
        return ok ? JS_NewArrayBufferCopy(ctx, sig, coordBytes * 2) : JS_ThrowDOMException(ctx, "OperationError", "ECDSA signing failed");
    }

    case OpEcdsaVerify: {
        uint32_t curveId = 0, hashId = 0;
        const u8 *pub = nullptr, *sig = nullptr, *data = nullptr;
        usize pubLen = 0, sigLen = 0, dataLen = 0;
        if (argc < 5
            || JS_ToUint32(ctx, &curveId, argv[0]) < 0
            || JS_ToUint32(ctx, &hashId, argv[1]) < 0
            || !extractBytes(ctx, argv[2], pub, pubLen)
            || !extractBytes(ctx, argv[3], sig, sigLen)
            || !extractBytes(ctx, argv[4], data, dataLen))
            return JS_EXCEPTION;

        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || curveId == 25519 || sigLen != coordBytes * 2)
            return JS_NewBool(ctx, false);

        u8 hash[64];
        usize hashLen = 0;
        if (!computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return JS_NewBool(ctx, false);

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
        return JS_NewBool(ctx, verified);
    }

    case OpEcdhDerive: {
        uint32_t curveId = 0, lengthBits = 0;
        const u8 *priv = nullptr, *pub = nullptr;
        usize privLen = 0, pubLen = 0;
        if (argc < 4
            || JS_ToUint32(ctx, &curveId, argv[0]) < 0
            || !extractBytes(ctx, argv[1], priv, privLen)
            || !extractBytes(ctx, argv[2], pub, pubLen)
            || JS_ToUint32(ctx, &lengthBits, argv[3]) < 0)
            return JS_EXCEPTION;

        mbedtls_ecp_group_id grpId;
        usize coordBytes = 0;
        if (!resolveEcGroup(curveId, grpId, coordBytes) || privLen != coordBytes)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid ECDH key lengths");
        if (lengthBits == 0)
            lengthBits = static_cast<uint32_t>(coordBytes * 8);
        if ((lengthBits % 8u) != 0 || lengthBits > coordBytes * 8u)
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid ECDH derived bit length");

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
                        && mbedtls_mpi_read_binary_le(&Q.MBEDTLS_PRIVATE(X), pub, 32) == 0
                        && mbedtls_mpi_lset(&Q.MBEDTLS_PRIVATE(Z), 1) == 0;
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

        return ok ? JS_NewArrayBufferCopy(ctx, shared, lengthBits / 8u) : JS_ThrowDOMException(ctx, "OperationError", "ECDH derivation failed");
    }

    case OpEcImportDer: {
        if (argc < 2)
            return JS_ThrowTypeError(ctx, "Invalid ecImportDer args");
        bool isPrivate = JS_ToBool(ctx, argv[0]) > 0;
        const u8* der = nullptr;
        usize derLen = 0;
        if (!extractBytes(ctx, argv[1], der, derLen))
            return JS_EXCEPTION;

        mbedtls_pk_context pk;
        mbedtls_pk_init(&pk);
        int rc = isPrivate
            ? mbedtls_pk_parse_key(&pk, der, derLen, nullptr, 0, &csprngCallback, nullptr)
            : mbedtls_pk_parse_public_key(&pk, der, derLen);
        if (rc != 0 || !mbedtls_pk_can_do(&pk, MBEDTLS_PK_ECKEY)) {
            mbedtls_pk_free(&pk);
            return JS_ThrowDOMException(ctx, "DataError", "Invalid EC DER key");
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
            return JS_ThrowDOMException(ctx, "NotSupportedError", "Unsupported EC curve in DER");
        }

        if (isPrivate && mbedtls_ecp_is_zero(&kp->MBEDTLS_PRIVATE(Q))) {
            mbedtls_ecp_mul(&kp->MBEDTLS_PRIVATE(grp), &kp->MBEDTLS_PRIVATE(Q), &kp->MBEDTLS_PRIVATE(d), &kp->MBEDTLS_PRIVATE(grp).G, &csprngCallback, nullptr);
        }

        u8 pubBuf[140] {};
        size_t pubLen = 0;
        if (mbedtls_ecp_point_write_binary(&kp->MBEDTLS_PRIVATE(grp), &kp->MBEDTLS_PRIVATE(Q), MBEDTLS_ECP_PF_UNCOMPRESSED, &pubLen, pubBuf, sizeof(pubBuf)) != 0) {
            mbedtls_pk_free(&pk);
            return JS_ThrowDOMException(ctx, "DataError", "Failed reading EC public point");
        }

        JSValue out = JS_NewObject(ctx);
        JS_SetPropertyStr(ctx, out, "curveId", JS_NewUint32(ctx, curveId));
        JS_SetPropertyStr(ctx, out, "pub", JS_NewArrayBufferCopy(ctx, pubBuf, pubLen));
        if (isPrivate) {
            u8 privBuf[68] {};
            mbedtls_mpi_write_binary(&kp->MBEDTLS_PRIVATE(d), privBuf, coordBytes);
            JS_SetPropertyStr(ctx, out, "priv", JS_NewArrayBufferCopy(ctx, privBuf, coordBytes));
        }
        mbedtls_pk_free(&pk);
        return out;
    }

    case OpRsaGenerate: {
        uint32_t modBits = 0;
        const u8* expBytes = nullptr;
        usize expLen = 0;
        if (argc < 2 || JS_ToUint32(ctx, &modBits, argv[0]) < 0 || !extractBytes(ctx, argv[1], expBytes, expLen))
            return JS_EXCEPTION;
        if (modBits < 1024 || modBits > 4096 || (modBits % 8u) != 0 || expLen == 0 || expLen > 8)
            return JS_ThrowDOMException(ctx, "OperationError", "Unsupported RSA modulusLength or publicExponent");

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

            JSValue out = JS_NewObject(ctx);
            JS_SetPropertyStr(ctx, out, "n", mpiToJsBuffer(ctx, &N, modBits / 8u));
            JS_SetPropertyStr(ctx, out, "e", mpiToJsBuffer(ctx, &E));
            JS_SetPropertyStr(ctx, out, "d", mpiToJsBuffer(ctx, &D, modBits / 8u));
            JS_SetPropertyStr(ctx, out, "p", mpiToJsBuffer(ctx, &P));
            JS_SetPropertyStr(ctx, out, "q", mpiToJsBuffer(ctx, &Q));
            JS_SetPropertyStr(ctx, out, "dp", mpiToJsBuffer(ctx, &DP));
            JS_SetPropertyStr(ctx, out, "dq", mpiToJsBuffer(ctx, &DQ));
            JS_SetPropertyStr(ctx, out, "qi", mpiToJsBuffer(ctx, &QP));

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
        return JS_ThrowDOMException(ctx, "OperationError", "RSA key generation failed");
    }

    case OpRsaImportDer: {
        if (argc < 2)
            return JS_ThrowTypeError(ctx, "Invalid rsaImportDer args");
        bool isPrivate = JS_ToBool(ctx, argv[0]) > 0;
        const u8* der = nullptr;
        usize derLen = 0;
        if (!extractBytes(ctx, argv[1], der, derLen))
            return JS_EXCEPTION;

        mbedtls_pk_context pk;
        mbedtls_pk_init(&pk);
        int rc = isPrivate
            ? mbedtls_pk_parse_key(&pk, der, derLen, nullptr, 0, &csprngCallback, nullptr)
            : mbedtls_pk_parse_public_key(&pk, der, derLen);
        if (rc != 0 || !mbedtls_pk_can_do(&pk, MBEDTLS_PK_RSA)) {
            mbedtls_pk_free(&pk);
            return JS_ThrowDOMException(ctx, "DataError", "Invalid RSA DER key");
        }

        mbedtls_rsa_context* rsa = mbedtls_pk_rsa(pk);
        mbedtls_mpi N, P, Q, D, E;
        mbedtls_mpi_init(&N); mbedtls_mpi_init(&P); mbedtls_mpi_init(&Q);
        mbedtls_mpi_init(&D); mbedtls_mpi_init(&E);

        JSValue out = JS_NewObject(ctx);
        if (mbedtls_rsa_export(rsa, &N, isPrivate ? &P : nullptr, isPrivate ? &Q : nullptr, isPrivate ? &D : nullptr, &E) == 0) {
            usize modBytes = mbedtls_rsa_get_len(rsa);
            JS_SetPropertyStr(ctx, out, "modulusLength", JS_NewUint32(ctx, static_cast<uint32_t>(modBytes * 8)));
            JS_SetPropertyStr(ctx, out, "n", mpiToJsBuffer(ctx, &N, modBytes));
            JS_SetPropertyStr(ctx, out, "e", mpiToJsBuffer(ctx, &E));
            if (isPrivate) {
                mbedtls_mpi P1, Q1, DP, DQ, QP;
                mbedtls_mpi_init(&P1); mbedtls_mpi_init(&Q1);
                mbedtls_mpi_init(&DP); mbedtls_mpi_init(&DQ); mbedtls_mpi_init(&QP);
                mbedtls_mpi_sub_int(&P1, &P, 1);
                mbedtls_mpi_sub_int(&Q1, &Q, 1);
                mbedtls_mpi_mod_mpi(&DP, &D, &P1);
                mbedtls_mpi_mod_mpi(&DQ, &D, &Q1);
                mbedtls_mpi_inv_mod(&QP, &Q, &P);

                JS_SetPropertyStr(ctx, out, "d", mpiToJsBuffer(ctx, &D, modBytes));
                JS_SetPropertyStr(ctx, out, "p", mpiToJsBuffer(ctx, &P));
                JS_SetPropertyStr(ctx, out, "q", mpiToJsBuffer(ctx, &Q));
                JS_SetPropertyStr(ctx, out, "dp", mpiToJsBuffer(ctx, &DP));
                JS_SetPropertyStr(ctx, out, "dq", mpiToJsBuffer(ctx, &DQ));
                JS_SetPropertyStr(ctx, out, "qi", mpiToJsBuffer(ctx, &QP));

                mbedtls_mpi_free(&P1); mbedtls_mpi_free(&Q1);
                mbedtls_mpi_free(&DP); mbedtls_mpi_free(&DQ); mbedtls_mpi_free(&QP);
            }
        } else {
            JS_FreeValue(ctx, out);
            out = JS_ThrowDOMException(ctx, "DataError", "Failed exporting RSA parameters");
        }

        mbedtls_mpi_free(&N); mbedtls_mpi_free(&P); mbedtls_mpi_free(&Q);
        mbedtls_mpi_free(&D); mbedtls_mpi_free(&E);
        mbedtls_pk_free(&pk);
        return out;
    }

    case OpRsaSign: {
        if (argc < 5)
            return JS_ThrowTypeError(ctx, "Invalid rsaSign args");
        bool isPss = JS_ToBool(ctx, argv[0]) > 0;
        uint32_t hashId = 0;
        int32_t saltLen = 0;
        const u8* data = nullptr;
        usize dataLen = 0;
        if (JS_ToUint32(ctx, &hashId, argv[1]) < 0
            || JS_ToInt32(ctx, &saltLen, argv[2]) < 0
            || !JS_IsObject(argv[3])
            || !extractBytes(ctx, argv[4], data, dataLen))
            return JS_EXCEPTION;

        usize hashLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hashLen);
        u8 hash[64];
        if (mdType == MBEDTLS_MD_NONE || !computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return JS_ThrowDOMException(ctx, "OperationError", "RSA digest failed");

        mbedtls_rsa_context rsa;
        mbedtls_rsa_init(&rsa);
        if (!loadRsaFromJsParts(ctx, argv[3], true, rsa)) {
            mbedtls_rsa_free(&rsa);
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid RSA private key");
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
            return JS_ThrowDOMException(ctx, "OperationError", "RSA signing failed");
        return JS_NewArrayBufferCopy(ctx, sig.data(), modLen);
    }

    case OpRsaVerify: {
        if (argc < 6)
            return JS_ThrowTypeError(ctx, "Invalid rsaVerify args");
        bool isPss = JS_ToBool(ctx, argv[0]) > 0;
        uint32_t hashId = 0;
        int32_t saltLen = 0;
        const u8 *sig = nullptr, *data = nullptr;
        usize sigLen = 0, dataLen = 0;
        if (JS_ToUint32(ctx, &hashId, argv[1]) < 0
            || JS_ToInt32(ctx, &saltLen, argv[2]) < 0
            || !JS_IsObject(argv[3])
            || !extractBytes(ctx, argv[4], sig, sigLen)
            || !extractBytes(ctx, argv[5], data, dataLen))
            return JS_EXCEPTION;

        usize hashLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hashLen);
        u8 hash[64];
        if (mdType == MBEDTLS_MD_NONE || !computeDigestRaw(hashId, data, dataLen, hash, hashLen))
            return JS_NewBool(ctx, false);

        mbedtls_rsa_context rsa;
        mbedtls_rsa_init(&rsa);
        if (!loadRsaFromJsParts(ctx, argv[3], false, rsa) || sigLen != mbedtls_rsa_get_len(&rsa)) {
            mbedtls_rsa_free(&rsa);
            return JS_NewBool(ctx, false);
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
        return JS_NewBool(ctx, rc == 0);
    }

    case OpRsaOaep: {
        if (argc < 5)
            return JS_ThrowTypeError(ctx, "Invalid rsaOaep args");
        bool encrypt = JS_ToBool(ctx, argv[0]) > 0;
        uint32_t hashId = 0;
        const u8 *label = nullptr, *data = nullptr;
        usize labelLen = 0, dataLen = 0;
        if (JS_ToUint32(ctx, &hashId, argv[1]) < 0
            || !extractBytes(ctx, argv[2], label, labelLen)
            || !JS_IsObject(argv[3])
            || !extractBytes(ctx, argv[4], data, dataLen))
            return JS_EXCEPTION;

        usize hashLen = 0;
        mbedtls_md_type_t mdType = resolveHashMd(hashId, hashLen);
        if (mdType == MBEDTLS_MD_NONE)
            return JS_ThrowDOMException(ctx, "NotSupportedError", "Unsupported RSA-OAEP hash");

        mbedtls_rsa_context rsa;
        mbedtls_rsa_init(&rsa);
        if (!loadRsaFromJsParts(ctx, argv[3], !encrypt, rsa)) {
            mbedtls_rsa_free(&rsa);
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid RSA-OAEP key");
        }
        mbedtls_rsa_set_padding(&rsa, MBEDTLS_RSA_PKCS_V21, mdType);
        usize modLen = mbedtls_rsa_get_len(&rsa);

        if (encrypt) {
            Vector<u8, Pool::Script> out;
            out.resize(modLen);
            int rc = mbedtls_rsa_rsaes_oaep_encrypt(&rsa, &csprngCallback, nullptr, labelLen ? label : nullptr, labelLen, dataLen, dataLen ? data : &kZeroByte, out.data());
            mbedtls_rsa_free(&rsa);
            if (rc != 0)
                return JS_ThrowDOMException(ctx, "OperationError", "RSA-OAEP encryption failed");
            return JS_NewArrayBufferCopy(ctx, out.data(), modLen);
        }

        if (dataLen != modLen) {
            mbedtls_rsa_free(&rsa);
            return JS_ThrowDOMException(ctx, "OperationError", "Invalid RSA-OAEP ciphertext length");
        }
        Vector<u8, Pool::Script> out;
        out.resize(modLen);
        size_t plainLen = 0;
        int rc = mbedtls_rsa_rsaes_oaep_decrypt(&rsa, &csprngCallback, nullptr, labelLen ? label : nullptr, labelLen, &plainLen, data, out.data(), modLen);
        mbedtls_rsa_free(&rsa);
        if (rc != 0)
            return JS_ThrowDOMException(ctx, "OperationError", "RSA-OAEP decryption failed");
        return JS_NewArrayBufferCopy(ctx, out.data(), plainLen);
    }
    }

    return JS_UNDEFINED;
}

const char kWebCryptoJs[] = R"JS(
(function(N) {
    const kInternal = {};
    const keyStorage = new WeakMap();
    const getKey = WeakMap.prototype.get.bind(keyStorage);
    const setKey = WeakMap.prototype.set.bind(keyStorage);
    const includesUsage = Function.prototype.call.bind(Array.prototype.includes);
    const copyUsages = Function.prototype.call.bind(Array.prototype.slice);
    const freeze = Object.freeze;
    const Uint8Array = globalThis.Uint8Array;

    function domErr(name, msg) {
        return new DOMException(msg || name, name);
    }

    function toUint8(src) {
        return N.copyBytes(src);
    }

    function copyToArrayBuffer(u8) {
        const out = new Uint8Array(u8.byteLength);
        out.set(u8);
        return out.buffer;
    }

    function b64UrlEncode(bytes) {
        const u8 = toUint8(bytes);
        let bin = '';
        for (let i = 0; i < u8.length; ++i)
            bin += String.fromCharCode(u8[i]);
        return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    }

    function b64UrlDecode(str) {
        if (typeof str !== 'string')
            throw domErr('DataError', 'Expected base64url string in JWK');
        let s = str.replace(/-/g, '+').replace(/_/g, '/');
        while (s.length % 4)
            s += '=';
        let bin;
        try { bin = atob(s); } catch (e) { throw domErr('DataError', 'Invalid base64url in JWK'); }
        const out = new Uint8Array(bin.length);
        for (let i = 0; i < bin.length; ++i)
            out[i] = bin.charCodeAt(i);
        return out;
    }

    function padFixed(u8, len) {
        if (u8.length === len)
            return u8;
        if (u8.length > len) {
            for (let i = 0; i < u8.length - len; ++i) {
                if (u8[i] !== 0)
                    throw domErr('DataError', 'Coordinate exceeds curve size');
            }
            return u8.subarray(u8.length - len);
        }
        const out = new Uint8Array(len);
        out.set(u8, len - u8.length);
        return out;
    }

    function derLen(len) {
        if (len < 128) return [len];
        const bytes = [];
        let v = len;
        while (v > 0) { bytes.unshift(v & 0xff); v >>= 8; }
        bytes.unshift(0x80 | bytes.length);
        return bytes;
    }
    function derTag(tag, content) {
        const l = derLen(content.length);
        const out = new Uint8Array(1 + l.length + content.length);
        out[0] = tag;
        out.set(l, 1);
        out.set(content, 1 + l.length);
        return out;
    }
    function derSeq(items) {
        let total = 0;
        for (const it of items) total += it.length;
        const body = new Uint8Array(total);
        let off = 0;
        for (const it of items) { body.set(it, off); off += it.length; }
        return derTag(0x30, body);
    }
    function derInt(u8) {
        let start = 0;
        while (start < u8.length - 1 && u8[start] === 0) ++start;
        const sub = u8.subarray(start);
        if (sub[0] & 0x80) {
            const padded = new Uint8Array(sub.length + 1);
            padded.set(sub, 1);
            return derTag(0x02, padded);
        }
        return derTag(0x02, sub);
    }
    function derBitString(u8) {
        const body = new Uint8Array(u8.length + 1);
        body[0] = 0x00;
        body.set(u8, 1);
        return derTag(0x03, body);
    }
    function derOctetString(u8) { return derTag(0x04, u8); }

    const OID_EC_PUBLIC_KEY = new Uint8Array([0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01]);
    const OID_CURVE = {
        'P-256': new Uint8Array([0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07]),
        'P-384': new Uint8Array([0x06, 0x05, 0x2b, 0x81, 0x04, 0x00, 0x22]),
        'P-521': new Uint8Array([0x06, 0x05, 0x2b, 0x81, 0x04, 0x00, 0x23]),
    };
    const OID_RSA_ENC = new Uint8Array([0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00]);

    function normalizeAlgName(alg) {
        const raw = typeof alg === 'string' ? alg : (alg && typeof alg === 'object' ? alg.name : '');
        if (typeof raw !== 'string' || !raw)
            throw new TypeError('Invalid AlgorithmIdentifier');
        const up = raw.trim().toUpperCase();
        if (up === 'SHA-1' || up === 'SHA1') return 'SHA-1';
        if (up === 'SHA-256' || up === 'SHA256') return 'SHA-256';
        if (up === 'SHA-384' || up === 'SHA384') return 'SHA-384';
        if (up === 'SHA-512' || up === 'SHA512') return 'SHA-512';
        if (up === 'AES-GCM') return 'AES-GCM';
        if (up === 'AES-CBC') return 'AES-CBC';
        if (up === 'AES-CTR') return 'AES-CTR';
        if (up === 'HMAC') return 'HMAC';
        if (up === 'PBKDF2') return 'PBKDF2';
        if (up === 'HKDF') return 'HKDF';
        if (up === 'ECDSA') return 'ECDSA';
        if (up === 'ECDH') return 'ECDH';
        if (up === 'X25519') return 'X25519';
        if (up === 'RSASSA-PKCS1-V1_5') return 'RSASSA-PKCS1-v1_5';
        if (up === 'RSA-PSS') return 'RSA-PSS';
        if (up === 'RSA-OAEP') return 'RSA-OAEP';
        throw domErr('NotSupportedError', 'Unsupported algorithm: ' + raw);
    }

    function hashNameToId(alg) {
        const name = normalizeAlgName(alg);
        if (name === 'SHA-1') return { name, id: 1, blockBits: 512 };
        if (name === 'SHA-256') return { name, id: 256, blockBits: 512 };
        if (name === 'SHA-384') return { name, id: 384, blockBits: 1024 };
        if (name === 'SHA-512') return { name, id: 512, blockBits: 1024 };
        throw domErr('NotSupportedError', 'Unsupported hash algorithm: ' + name);
    }

    function curveInfo(namedCurve) {
        if (namedCurve === 'P-256') return { name: 'P-256', id: 256, bytes: 32 };
        if (namedCurve === 'P-384') return { name: 'P-384', id: 384, bytes: 48 };
        if (namedCurve === 'P-521') return { name: 'P-521', id: 521, bytes: 66 };
        if (namedCurve === 'X25519') return { name: 'X25519', id: 25519, bytes: 32 };
        throw domErr('NotSupportedError', 'Unsupported namedCurve: ' + namedCurve);
    }

    function keyMetadata(key) {
        const meta = getKey(key);
        if (!meta)
            throw new TypeError('Expected CryptoKey');
        return meta;
    }

    function copyAlgorithm(algorithm) {
        const copy = { ...algorithm };
        if (algorithm.hash !== undefined)
            copy.hash = { ...algorithm.hash };
        if (algorithm.publicExponent !== undefined)
            copy.publicExponent = N.copyBytes(algorithm.publicExponent);
        return copy;
    }

    class CryptoKey {
        constructor(token, meta) {
            if (token !== kInternal)
                throw new TypeError('Illegal constructor');
            setKey(this, meta);
        }
        get type() { return keyMetadata(this).type; }
        get extractable() { return keyMetadata(this).extractable; }
        get algorithm() {
            const meta = keyMetadata(this);
            return meta.algorithmObject ??= copyAlgorithm(meta.algorithm);
        }
        get usages() {
            const meta = keyMetadata(this);
            return meta.usagesObject ??= copyUsages(meta.usages);
        }
    }
    Object.defineProperty(CryptoKey.prototype, Symbol.toStringTag, { value: 'CryptoKey', configurable: true });

    function makeKey(type, extractable, algorithm, usages, data) {
        return new CryptoKey(kInternal, {
            type,
            extractable: !!extractable,
            algorithm: freeze(copyAlgorithm(algorithm)),
            usages: freeze(Array.from(usages)),
            algorithmObject: null,
            usagesObject: null,
            data
        });
    }

    function requireKey(key, expectedAlg, requiredUsage) {
        const meta = keyMetadata(key);
        if (expectedAlg && meta.algorithm.name !== expectedAlg)
            throw domErr('InvalidAccessError', 'Key algorithm mismatch');
        if (requiredUsage && !includesUsage(meta.usages, requiredUsage))
            throw domErr('InvalidAccessError', 'Key does not permit usage: ' + requiredUsage);
        return meta;
    }

    class SubtleCrypto {
        constructor(token) {
            if (token !== kInternal)
                throw new TypeError('Illegal constructor');
        }

        async digest(algorithm, data) {
            const h = hashNameToId(algorithm);
            const bytes = toUint8(data);
            return N.digest(h.id, bytes);
        }

        async generateKey(algorithm, extractable, keyUsages) {
            const name = normalizeAlgName(algorithm);
            const usages = Array.from(keyUsages || []);
            const algObj = typeof algorithm === 'object' ? algorithm : { name };

            if (name === 'AES-GCM' || name === 'AES-CBC' || name === 'AES-CTR') {
                const len = Number(algObj.length);
                if (len !== 128 && len !== 192 && len !== 256)
                    throw domErr('OperationError', 'AES key length must be 128, 192, or 256');
                const raw = new Uint8Array(len / 8);
                N.randomBytes(raw);
                return makeKey('secret', extractable, { name, length: len }, usages, { raw });
            }

            if (name === 'HMAC') {
                const h = hashNameToId(algObj.hash);
                const len = algObj.length !== undefined ? Number(algObj.length) : h.blockBits;
                if (!len || (len % 8) !== 0)
                    throw domErr('OperationError', 'Invalid HMAC key length');
                const raw = new Uint8Array(len / 8);
                N.randomBytes(raw);
                return makeKey('secret', extractable, { name: 'HMAC', hash: { name: h.name }, length: len }, usages, { raw });
            }

            if (name === 'ECDSA' || name === 'ECDH' || name === 'X25519') {
                const crv = name === 'X25519' ? curveInfo('X25519') : curveInfo(algObj.namedCurve);
                const pair = N.ecGenerate(crv.id);
                const keyAlg = name === 'X25519' ? { name: 'X25519' } : { name, namedCurve: crv.name };
                const pubUsages = usages.filter(u => u === 'verify');
                const privUsages = usages.filter(u => u === 'sign' || u === 'deriveKey' || u === 'deriveBits');
                return {
                    publicKey: makeKey('public', true, keyAlg, pubUsages, { curve: crv, pub: new Uint8Array(pair.pub) }),
                    privateKey: makeKey('private', extractable, keyAlg, privUsages, { curve: crv, priv: new Uint8Array(pair.priv), pub: new Uint8Array(pair.pub) })
                };
            }

            if (name === 'RSASSA-PKCS1-v1_5' || name === 'RSA-PSS' || name === 'RSA-OAEP') {
                const modLen = Number(algObj.modulusLength);
                const pubExp = toUint8(algObj.publicExponent);
                const h = hashNameToId(algObj.hash);
                const parts = N.rsaGenerate(modLen, pubExp);
                const keyAlg = { name, modulusLength: modLen, publicExponent: new Uint8Array(pubExp), hash: { name: h.name } };
                const pubUsages = usages.filter(u => u === 'verify' || u === 'encrypt' || u === 'wrapKey');
                const privUsages = usages.filter(u => u === 'sign' || u === 'decrypt' || u === 'unwrapKey');
                const pubParts = { n: parts.n, e: parts.e };
                return {
                    publicKey: makeKey('public', true, keyAlg, pubUsages, { rsa: pubParts }),
                    privateKey: makeKey('private', extractable, keyAlg, privUsages, { rsa: parts })
                };
            }

            throw domErr('NotSupportedError', 'generateKey not supported for ' + name);
        }

        async importKey(format, keyData, algorithm, extractable, keyUsages) {
            const name = normalizeAlgName(algorithm);
            const algObj = typeof algorithm === 'object' ? algorithm : { name };
            const usages = Array.from(keyUsages || []);

            if (format === 'raw') {
                const bytes = toUint8(keyData);
                if (name === 'AES-GCM' || name === 'AES-CBC' || name === 'AES-CTR') {
                    const bits = bytes.length * 8;
                    if (bits !== 128 && bits !== 192 && bits !== 256)
                        throw domErr('DataError', 'Invalid AES key byte length');
                    return makeKey('secret', extractable, { name, length: bits }, usages, { raw: bytes });
                }
                if (name === 'HMAC') {
                    if (bytes.length === 0)
                        throw domErr('DataError', 'HMAC key cannot be empty');
                    const h = hashNameToId(algObj.hash);
                    return makeKey('secret', extractable, { name: 'HMAC', hash: { name: h.name }, length: bytes.length * 8 }, usages, { raw: bytes });
                }
                if (name === 'PBKDF2' || name === 'HKDF') {
                    if (extractable)
                        throw domErr('SyntaxError', name + ' base keys must not be extractable');
                    return makeKey('secret', false, { name }, usages, { raw: bytes });
                }
                if (name === 'ECDSA' || name === 'ECDH' || name === 'X25519') {
                    const crv = name === 'X25519' ? curveInfo('X25519') : curveInfo(algObj.namedCurve);
                    if (!N.ecValidatePublic(crv.id, bytes))
                        throw domErr('DataError', 'Invalid raw EC public key');
                    const keyAlg = name === 'X25519' ? { name: 'X25519' } : { name, namedCurve: crv.name };
                    return makeKey('public', extractable, keyAlg, usages, { curve: crv, pub: bytes });
                }
                throw domErr('NotSupportedError', 'raw import not supported for ' + name);
            }

            if (format === 'spki' || format === 'pkcs8') {
                const isPriv = format === 'pkcs8';
                const der = toUint8(keyData);
                if (name === 'ECDSA' || name === 'ECDH') {
                    const crv = curveInfo(algObj.namedCurve);
                    const parsed = N.ecImportDer(isPriv, der);
                    if (parsed.curveId !== crv.id)
                        throw domErr('DataError', 'EC curve mismatch in DER');
                    return makeKey(
                        isPriv ? 'private' : 'public',
                        extractable,
                        { name, namedCurve: crv.name },
                        usages,
                        { curve: crv, pub: new Uint8Array(parsed.pub), priv: isPriv ? new Uint8Array(parsed.priv) : undefined }
                    );
                }
                if (name === 'RSASSA-PKCS1-v1_5' || name === 'RSA-PSS' || name === 'RSA-OAEP') {
                    const h = hashNameToId(algObj.hash);
                    const parsed = N.rsaImportDer(isPriv, der);
                    return makeKey(
                        isPriv ? 'private' : 'public',
                        extractable,
                        { name, modulusLength: parsed.modulusLength, publicExponent: new Uint8Array(parsed.e), hash: { name: h.name } },
                        usages,
                        { rsa: parsed }
                    );
                }
                throw domErr('NotSupportedError', format + ' import not supported for ' + name);
            }

            if (format === 'jwk') {
                if (!keyData || typeof keyData !== 'object')
                    throw new TypeError('JWK must be an object');
                if (name === 'AES-GCM' || name === 'AES-CBC' || name === 'AES-CTR' || name === 'HMAC') {
                    if (keyData.kty !== 'oct')
                        throw domErr('DataError', 'Expected kty=oct');
                    const raw = b64UrlDecode(keyData.k);
                    if (name === 'HMAC') {
                        const h = hashNameToId(algObj.hash);
                        return makeKey('secret', extractable, { name: 'HMAC', hash: { name: h.name }, length: raw.length * 8 }, usages, { raw });
                    }
                    const bits = raw.length * 8;
                    if (bits !== 128 && bits !== 192 && bits !== 256)
                        throw domErr('DataError', 'Invalid AES JWK key size');
                    return makeKey('secret', extractable, { name, length: bits }, usages, { raw });
                }
                if (name === 'ECDSA' || name === 'ECDH') {
                    if (keyData.kty !== 'EC')
                        throw domErr('DataError', 'Expected kty=EC');
                    const crv = curveInfo(algObj.namedCurve || keyData.crv);
                    const x = padFixed(b64UrlDecode(keyData.x), crv.bytes);
                    const y = padFixed(b64UrlDecode(keyData.y), crv.bytes);
                    const pub = new Uint8Array(1 + crv.bytes * 2);
                    pub[0] = 0x04;
                    pub.set(x, 1);
                    pub.set(y, 1 + crv.bytes);
                    if (!N.ecValidatePublic(crv.id, pub))
                        throw domErr('DataError', 'Invalid EC public coordinates in JWK');
                    if (keyData.d !== undefined) {
                        const priv = padFixed(b64UrlDecode(keyData.d), crv.bytes);
                        return makeKey('private', extractable, { name, namedCurve: crv.name }, usages, { curve: crv, pub, priv });
                    }
                    return makeKey('public', extractable, { name, namedCurve: crv.name }, usages, { curve: crv, pub });
                }
                if (name === 'RSASSA-PKCS1-v1_5' || name === 'RSA-PSS' || name === 'RSA-OAEP') {
                    if (keyData.kty !== 'RSA')
                        throw domErr('DataError', 'Expected kty=RSA');
                    const h = hashNameToId(algObj.hash);
                    const n = b64UrlDecode(keyData.n);
                    const e = b64UrlDecode(keyData.e);
                    const rsa = { n: n.buffer, e: e.buffer };
                    const isPriv = keyData.d !== undefined;
                    if (isPriv) {
                        rsa.d = b64UrlDecode(keyData.d).buffer;
                        rsa.p = b64UrlDecode(keyData.p).buffer;
                        rsa.q = b64UrlDecode(keyData.q).buffer;
                        if (keyData.dp) rsa.dp = b64UrlDecode(keyData.dp).buffer;
                        if (keyData.dq) rsa.dq = b64UrlDecode(keyData.dq).buffer;
                        if (keyData.qi) rsa.qi = b64UrlDecode(keyData.qi).buffer;
                    }
                    return makeKey(
                        isPriv ? 'private' : 'public',
                        extractable,
                        { name, modulusLength: n.length * 8, publicExponent: e, hash: { name: h.name } },
                        usages,
                        { rsa }
                    );
                }
            }

            throw domErr('NotSupportedError', 'Unsupported importKey format: ' + format);
        }

        async exportKey(format, key) {
            const meta = requireKey(key, null, null);
            if (!meta.extractable)
                throw domErr('InvalidAccessError', 'CryptoKey is not extractable');
            const name = meta.algorithm.name;

            if (format === 'raw') {
                if (meta.data.raw)
                    return copyToArrayBuffer(meta.data.raw);
                if (meta.type === 'public' && meta.data.pub)
                    return copyToArrayBuffer(meta.data.pub);
                throw domErr('InvalidAccessError', 'Cannot export private or RSA key as raw');
            }

            if (format === 'spki') {
                if (meta.type !== 'public')
                    throw domErr('InvalidAccessError', 'spki export requires a public key');
                if (meta.data.curve && OID_CURVE[meta.data.curve.name]) {
                    const algId = derSeq([OID_EC_PUBLIC_KEY, OID_CURVE[meta.data.curve.name]]);
                    return copyToArrayBuffer(derSeq([algId, derBitString(meta.data.pub)]));
                }
                if (meta.data.rsa) {
                    const pubSeq = derSeq([derInt(new Uint8Array(meta.data.rsa.n)), derInt(new Uint8Array(meta.data.rsa.e))]);
                    const algId = derSeq([OID_RSA_ENC]);
                    return copyToArrayBuffer(derSeq([algId, derBitString(pubSeq)]));
                }
            }

            if (format === 'pkcs8') {
                if (meta.type !== 'private')
                    throw domErr('InvalidAccessError', 'pkcs8 export requires a private key');
                if (meta.data.curve && OID_CURVE[meta.data.curve.name]) {
                    const algId = derSeq([OID_EC_PUBLIC_KEY, OID_CURVE[meta.data.curve.name]]);
                    const pubTag = derTag(0xa1, derBitString(meta.data.pub));
                    const ecPriv = derSeq([derInt(new Uint8Array([1])), derOctetString(meta.data.priv), pubTag]);
                    return copyToArrayBuffer(derSeq([derInt(new Uint8Array([0])), algId, derOctetString(ecPriv)]));
                }
                if (meta.data.rsa) {
                    const r = meta.data.rsa;
                    const rsaPriv = derSeq([
                        derInt(new Uint8Array([0])),
                        derInt(new Uint8Array(r.n)),
                        derInt(new Uint8Array(r.e)),
                        derInt(new Uint8Array(r.d)),
                        derInt(new Uint8Array(r.p)),
                        derInt(new Uint8Array(r.q)),
                        derInt(new Uint8Array(r.dp)),
                        derInt(new Uint8Array(r.dq)),
                        derInt(new Uint8Array(r.qi))
                    ]);
                    const algId = derSeq([OID_RSA_ENC]);
                    return copyToArrayBuffer(derSeq([derInt(new Uint8Array([0])), algId, derOctetString(rsaPriv)]));
                }
            }

            if (format === 'jwk') {
                const base = { ext: meta.extractable, key_ops: meta.usages.slice() };
                if (meta.data.raw) {
                    return Object.assign(base, { kty: 'oct', k: b64UrlEncode(meta.data.raw) });
                }
                if (meta.data.curve) {
                    const c = meta.data.curve;
                    const pub = meta.data.pub;
                    const jwk = Object.assign(base, {
                        kty: 'EC',
                        crv: c.name,
                        x: b64UrlEncode(pub.subarray(1, 1 + c.bytes)),
                        y: b64UrlEncode(pub.subarray(1 + c.bytes, 1 + c.bytes * 2))
                    });
                    if (meta.type === 'private' && meta.data.priv)
                        jwk.d = b64UrlEncode(meta.data.priv);
                    return jwk;
                }
                if (meta.data.rsa) {
                    const r = meta.data.rsa;
                    const jwk = Object.assign(base, { kty: 'RSA', n: b64UrlEncode(r.n), e: b64UrlEncode(r.e) });
                    if (meta.type === 'private') {
                        jwk.d = b64UrlEncode(r.d);
                        jwk.p = b64UrlEncode(r.p);
                        jwk.q = b64UrlEncode(r.q);
                        if (r.dp) jwk.dp = b64UrlEncode(r.dp);
                        if (r.dq) jwk.dq = b64UrlEncode(r.dq);
                        if (r.qi) jwk.qi = b64UrlEncode(r.qi);
                    }
                    return jwk;
                }
            }

            throw domErr('NotSupportedError', 'Unsupported exportKey format ' + format + ' for ' + name);
        }

        async encrypt(algorithm, key, data) {
            return this.#cipher(true, algorithm, key, data, 'encrypt');
        }

        async decrypt(algorithm, key, data) {
            return this.#cipher(false, algorithm, key, data, 'decrypt');
        }

        #cipher(isEnc, algorithm, key, data, reqUsage) {
            const name = normalizeAlgName(algorithm);
            const algObj = typeof algorithm === 'object' ? algorithm : { name };
            const meta = requireKey(key, name, reqUsage);
            const input = toUint8(data);

            if (name === 'AES-GCM') {
                const iv = toUint8(algObj.iv);
                const aad = algObj.additionalData !== undefined ? toUint8(algObj.additionalData) : null;
                const tagLen = algObj.tagLength !== undefined ? Number(algObj.tagLength) : 128;
                return N.aesGcm(isEnc, meta.data.raw, iv, aad, tagLen, input);
            }
            if (name === 'AES-CBC') {
                const iv = toUint8(algObj.iv);
                return N.aesCbc(isEnc, meta.data.raw, iv, input);
            }
            if (name === 'AES-CTR') {
                const ctr = toUint8(algObj.counter);
                const lenBits = Number(algObj.length);
                return N.aesCtr(meta.data.raw, ctr, lenBits, input);
            }
            if (name === 'RSA-OAEP') {
                const h = hashNameToId(meta.algorithm.hash);
                const label = algObj.label !== undefined ? toUint8(algObj.label) : null;
                return N.rsaOaep(isEnc, h.id, label, meta.data.rsa, input);
            }
            throw domErr('NotSupportedError', 'Unsupported cipher: ' + name);
        }

        async sign(algorithm, key, data) {
            const name = normalizeAlgName(algorithm);
            const algObj = typeof algorithm === 'object' ? algorithm : { name };
            const meta = requireKey(key, name, 'sign');
            const input = toUint8(data);

            if (name === 'HMAC') {
                const h = hashNameToId(meta.algorithm.hash);
                return N.hmac(h.id, meta.data.raw, input);
            }
            if (name === 'ECDSA') {
                const h = hashNameToId(algObj.hash);
                return N.ecdsaSign(meta.data.curve.id, h.id, meta.data.priv, input);
            }
            if (name === 'RSASSA-PKCS1-v1_5' || name === 'RSA-PSS') {
                const h = hashNameToId(meta.algorithm.hash);
                const saltLen = name === 'RSA-PSS' ? Number(algObj.saltLength || 0) : 0;
                return N.rsaSign(name === 'RSA-PSS', h.id, saltLen, meta.data.rsa, input);
            }
            throw domErr('NotSupportedError', 'sign not supported for ' + name);
        }

        async verify(algorithm, key, signature, data) {
            const name = normalizeAlgName(algorithm);
            const algObj = typeof algorithm === 'object' ? algorithm : { name };
            const meta = requireKey(key, name, 'verify');
            const sig = toUint8(signature);
            const input = toUint8(data);

            if (name === 'HMAC') {
                const h = hashNameToId(meta.algorithm.hash);
                const expected = new Uint8Array(N.hmac(h.id, meta.data.raw, input));
                if (expected.length !== sig.length)
                    return false;
                let diff = 0;
                for (let i = 0; i < expected.length; ++i)
                    diff |= expected[i] ^ sig[i];
                return diff === 0;
            }
            if (name === 'ECDSA') {
                const h = hashNameToId(algObj.hash);
                return N.ecdsaVerify(meta.data.curve.id, h.id, meta.data.pub, sig, input);
            }
            if (name === 'RSASSA-PKCS1-v1_5' || name === 'RSA-PSS') {
                const h = hashNameToId(meta.algorithm.hash);
                const saltLen = name === 'RSA-PSS' ? Number(algObj.saltLength || 0) : 0;
                return N.rsaVerify(name === 'RSA-PSS', h.id, saltLen, meta.data.rsa, sig, input);
            }
            throw domErr('NotSupportedError', 'verify not supported for ' + name);
        }

        async deriveBits(algorithm, baseKey, length) {
            return this.#deriveBits(algorithm, baseKey, length, 'deriveBits');
        }

        #deriveBits(algorithm, baseKey, length, reqUsage) {
            const name = normalizeAlgName(algorithm);
            const algObj = typeof algorithm === 'object' ? algorithm : { name };
            const meta = requireKey(baseKey, name, reqUsage);
            const bits = length == null ? 0 : Number(length);

            if (name === 'PBKDF2') {
                const h = hashNameToId(algObj.hash);
                const salt = toUint8(algObj.salt);
                const iterations = Number(algObj.iterations);
                return N.pbkdf2(h.id, meta.data.raw, salt, iterations, bits);
            }
            if (name === 'HKDF') {
                const h = hashNameToId(algObj.hash);
                const salt = toUint8(algObj.salt);
                const info = toUint8(algObj.info);
                return N.hkdf(h.id, meta.data.raw, salt, info, bits);
            }
            if (name === 'ECDH' || name === 'X25519') {
                const pubMeta = keyMetadata(algObj.public);
                if (pubMeta.type !== 'public' || !pubMeta.data.curve || pubMeta.data.curve.id !== meta.data.curve.id)
                    throw domErr('InvalidAccessError', 'Incompatible ECDH public key');
                return N.ecdhDerive(meta.data.curve.id, meta.data.priv, pubMeta.data.pub, bits);
            }
            throw domErr('NotSupportedError', 'deriveBits not supported for ' + name);
        }

        async deriveKey(algorithm, baseKey, derivedKeyType, extractable, keyUsages) {
            const targetName = normalizeAlgName(derivedKeyType);
            const targetObj = typeof derivedKeyType === 'object' ? derivedKeyType : { name: targetName };
            let lengthBits = Number(targetObj.length || 0);
            if (!lengthBits && targetName === 'HMAC')
                lengthBits = hashNameToId(targetObj.hash).blockBits;
            if (!lengthBits)
                throw domErr('OperationError', 'Missing derived key length');
            const rawBits = this.#deriveBits(algorithm, baseKey, lengthBits, 'deriveKey');
            return this.importKey('raw', rawBits, derivedKeyType, extractable, keyUsages);
        }

        async wrapKey(format, key, wrappingKey, wrapAlgo) {
            requireKey(wrappingKey, normalizeAlgName(wrapAlgo), 'wrapKey');
            const exported = await this.exportKey(format, key);
            const bytes = format === 'jwk' ? new TextEncoder().encode(JSON.stringify(exported)) : new Uint8Array(exported);
            return this.#cipher(true, wrapAlgo, wrappingKey, bytes, 'wrapKey');
        }

        async unwrapKey(format, wrappedKey, unwrappingKey, unwrapAlgo, unwrappedKeyAlgo, extractable, keyUsages) {
            requireKey(unwrappingKey, normalizeAlgName(unwrapAlgo), 'unwrapKey');
            const plainBuf = this.#cipher(false, unwrapAlgo, unwrappingKey, wrappedKey, 'unwrapKey');
            const keyData = format === 'jwk' ? JSON.parse(new TextDecoder().decode(plainBuf)) : plainBuf;
            return this.importKey(format, keyData, unwrappedKeyAlgo, extractable, keyUsages);
        }
    }
    Object.defineProperty(SubtleCrypto.prototype, Symbol.toStringTag, { value: 'SubtleCrypto', configurable: true });

    const subtleInstance = new SubtleCrypto(kInternal);

    class Crypto {
        constructor(token) {
            if (token !== kInternal)
                throw new TypeError('Illegal constructor');
        }
        get subtle() { return subtleInstance; }
        getRandomValues(array) { return N.randomBytes(array); }
        randomUUID() {
            const b = new Uint8Array(16);
            N.randomBytes(b);
            b[6] = (b[6] & 0x0f) | 0x40;
            b[8] = (b[8] & 0x3f) | 0x80;
            let h = '';
            for (let i = 0; i < 16; ++i)
                h += b[i].toString(16).padStart(2, '0');
            return h.slice(0, 8) + '-' + h.slice(8, 12) + '-' + h.slice(12, 16) + '-' + h.slice(16, 20) + '-' + h.slice(20);
        }
    }
    Object.defineProperty(Crypto.prototype, Symbol.toStringTag, { value: 'Crypto', configurable: true });

    const cryptoInstance = new Crypto(kInternal);

    Object.defineProperty(globalThis, 'Crypto', { value: Crypto, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'CryptoKey', { value: CryptoKey, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'SubtleCrypto', { value: SubtleCrypto, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'crypto', {
        get() { return cryptoInstance; },
        configurable: true,
        enumerable: true
    });
})
)JS";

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
    "ecValidatePublic",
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
};

}

bool installWebCrypto(JSContext* context)
{
    if (!context)
        return false;

    JSValue nativeObj = JS_NewObject(context);
    for (int i = 0; i < static_cast<int>(sizeof(kOpNames) / sizeof(kOpNames[0])); ++i) {
        JS_SetPropertyStr(
            context,
            nativeObj,
            kOpNames[i],
            JS_NewCFunctionMagic(context, &cryptoNativeCall, kOpNames[i], 0, JS_CFUNC_generic_magic, i));
    }

    JSValue initFn = JS_Eval(context, kWebCryptoJs, sizeof(kWebCryptoJs) - 1, "<web-crypto>", JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_NATIVE_CODE);
    if (JS_IsException(initFn)) {
        JS_FreeValue(context, nativeObj);
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }

    JSValue res = JS_Call(context, initFn, JS_UNDEFINED, 1, &nativeObj);
    JS_FreeValue(context, initFn);
    JS_FreeValue(context, nativeObj);
    if (JS_IsException(res)) {
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }
    JS_FreeValue(context, res);
    return true;
}

}
