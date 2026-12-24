#ifndef OG_LEGACY_OPENSSL_SHIM_H
#define OG_LEGACY_OPENSSL_SHIM_H

#include <CommonCrypto/CommonCryptor.h>
#include <stdint.h>
#include <string.h>
#include <stddef.h>
#include <Security/SecRandom.h>
#include <CommonCrypto/CommonDigest.h>

#define AES_BLOCK_SIZE 16

struct aes_key_st {
	unsigned char key[32];
	size_t keyBytes;
};

typedef struct aes_key_st AES_KEY;

static inline int AES_set_encrypt_key(const unsigned char *userKey, const int bits, AES_KEY *schedule) {
	if (schedule == NULL || userKey == NULL || bits <= 0 || bits > 256) {
		return -1;
	}
	schedule->keyBytes = (size_t)(bits / 8);
	memcpy(schedule->key, userKey, schedule->keyBytes);
	return 0;
}

static inline void AES_encrypt(const unsigned char *in, unsigned char *out, const AES_KEY *schedule) {
	size_t written = 0;
	CCCrypt(kCCEncrypt, kCCAlgorithmAES128, kCCOptionECBMode, schedule->key, schedule->keyBytes, NULL, in, AES_BLOCK_SIZE, out, AES_BLOCK_SIZE, &written);
}

typedef void (*block128_f)(const unsigned char input[16], unsigned char output[16], const void *schedule);

static inline void og_compat_bump_counter(unsigned char counter[16]) {
	int position = 16;
	while (position-- > 0) {
		if (++counter[position] != 0) {
			return;
		}
	}
}

static inline void CRYPTO_ctr128_encrypt(const unsigned char *input, unsigned char *output, size_t length, const void *key, unsigned char ivec[16], unsigned char ecount_buf[16], unsigned int *num, block128_f cipher) {
	unsigned int streamOffset = num != NULL ? *num : 0;
	for (size_t index = 0; index < length; index++) {
		if (streamOffset == 0) {
			cipher(ivec, ecount_buf, key);
			og_compat_bump_counter(ivec);
		}
		output[index] = input[index] ^ ecount_buf[streamOffset];
		streamOffset = (streamOffset + 1) & 15;
	}
	if (num != NULL) {
		*num = streamOffset;
	}
}

static inline int RAND_bytes(unsigned char *buffer, int count) {
	return SecRandomCopyBytes(kSecRandomDefault, (size_t)count, buffer) == 0 ? 1 : 0;
}

#define SHA256_DIGEST_LENGTH 32

typedef struct CC_SHA256state_st SHA256_CTX;

static inline int SHA256_Init(SHA256_CTX *ctx) {
	return CC_SHA256_Init(ctx);
}

static inline int SHA256_Update(SHA256_CTX *ctx, const void *bytes, size_t count) {
	return CC_SHA256_Update(ctx, bytes, (CC_LONG)count);
}

static inline int SHA256_Final(unsigned char *out, SHA256_CTX *ctx) {
	return CC_SHA256_Final(out, ctx);
}

#endif
