#import "MTAes.h"

#import <CommonCrypto/CommonCrypto.h>

# define AES_MAXNR 14
# define AES_BLOCK_SIZE 16

enum { MTAesCtrBatchBlocks = 64 };

#define N_WORDS (AES_BLOCK_SIZE / sizeof(unsigned long))
typedef struct {
    unsigned long data[N_WORDS];
} aes_block_t;

# define load_block(d, s)        memcpy((d).data, (s), AES_BLOCK_SIZE)
# define store_block(d, s)       memcpy((d), (s).data, AES_BLOCK_SIZE)

void MyAesIgeEncrypt(const void *inBytes, int length, void *outBytes, const void *key, int keyLength, void *iv) {
    assert(length >= 0 && length % AES_BLOCK_SIZE == 0);
    if (length == 0)
        return;

    const uint8_t *input = inBytes;
    uint8_t *output = outBytes;
    uint8_t *ivBytes = iv;
    aes_block_t previousCiphertext;
    aes_block_t previousPlaintext;
    load_block(previousCiphertext, ivBytes);
    load_block(previousPlaintext, ivBytes + AES_BLOCK_SIZE);
    aes_block_t secondPreviousPlaintext = previousPlaintext;

    uint8_t *tmpInBytes = malloc(length);
    assert(tmpInBytes != NULL);
    for (int offset = 0; offset < length; offset += AES_BLOCK_SIZE) {
        aes_block_t plaintext;
        load_block(plaintext, input + offset);
        aes_block_t block = plaintext;
        if (offset != 0) {
            for (size_t n = 0; n < N_WORDS; ++n)
                block.data[n] ^= secondPreviousPlaintext.data[n];
        }
        store_block(tmpInBytes + offset, block);
        secondPreviousPlaintext = previousPlaintext;
        previousPlaintext = plaintext;
    }
    
    size_t realOutLength = 0;
    CCCryptorStatus result = CCCrypt(kCCEncrypt, kCCAlgorithmAES128, 0, key, keyLength, previousCiphertext.data, tmpInBytes, length, tmpInBytes, length, &realOutLength);
    
    assert(result == kCCSuccess);
    
    assert(realOutLength == (size_t)length);
    load_block(previousPlaintext, ivBytes + AES_BLOCK_SIZE);
    for (int offset = 0; offset < length; offset += AES_BLOCK_SIZE) {
        aes_block_t plaintext;
        aes_block_t ciphertext;
        load_block(plaintext, input + offset);
        load_block(ciphertext, tmpInBytes + offset);
        for (size_t n = 0; n < N_WORDS; ++n)
            ciphertext.data[n] ^= previousPlaintext.data[n];
        store_block(output + offset, ciphertext);
        previousCiphertext = ciphertext;
        previousPlaintext = plaintext;
    }
    free(tmpInBytes);

    store_block(ivBytes, previousCiphertext);
    store_block(ivBytes + AES_BLOCK_SIZE, previousPlaintext);
}

void MyAesIgeDecrypt(const void *inBytes, int length, void *outBytes, const void *key, int keyLength, void *iv) {
    assert(length >= 0 && length % AES_BLOCK_SIZE == 0);
    if (length == 0)
        return;

    const uint8_t *input = inBytes;
    uint8_t *output = outBytes;
    uint8_t *ivBytes = iv;
    aes_block_t previousCiphertext;
    aes_block_t previousPlaintext;
    load_block(previousCiphertext, ivBytes);
    load_block(previousPlaintext, ivBytes + AES_BLOCK_SIZE);
    
    CCCryptorRef decryptor = NULL;
    CCCryptorCreate(kCCDecrypt, kCCAlgorithmAES128, kCCOptionECBMode, key, keyLength, nil, &decryptor);
    if (decryptor != NULL) {
        for (int offset = 0; offset < length; offset += AES_BLOCK_SIZE) {
            aes_block_t ciphertext;
            aes_block_t block;
            aes_block_t plaintext;
            load_block(ciphertext, input + offset);
            for (size_t n = 0; n < N_WORDS; ++n)
                block.data[n] = ciphertext.data[n] ^ previousPlaintext.data[n];
            
            size_t dataOutMoved = 0;
            CCCryptorStatus result = CCCryptorUpdate(decryptor, block.data, AES_BLOCK_SIZE, plaintext.data, AES_BLOCK_SIZE, &dataOutMoved);
            assert(result == kCCSuccess);
            assert(dataOutMoved == AES_BLOCK_SIZE);
            
            for (size_t n = 0; n < N_WORDS; ++n)
                plaintext.data[n] ^= previousCiphertext.data[n];
            store_block(output + offset, plaintext);
            previousCiphertext = ciphertext;
            previousPlaintext = plaintext;
        }
        
        store_block(ivBytes, previousCiphertext);
        store_block(ivBytes + AES_BLOCK_SIZE, previousPlaintext);
        
        CCCryptorRelease(decryptor);
    }
}

static void ctr128_inc(unsigned char *counter)
{
    uint32_t n = 16, c = 1;
    
    do {
        --n;
        c += counter[n];
        counter[n] = (uint8_t)c;
        c >>= 8;
    } while (n);
}

@interface MTAesCtr () {
    CCCryptorRef _cryptor;
    
    unsigned char _ivec[16] __attribute__((aligned(16)));
    unsigned int _num;
    unsigned char _ecount[16] __attribute__((aligned(16)));
}

@end

@implementation MTAesCtr

- (instancetype)initWithKey:(const void *)key keyLength:(int)keyLength iv:(const void *)iv decrypt:(bool)decrypt {
    self = [super init];
    if (self != nil) {
        _num = 0;
        memset(_ecount, 0, 16);
        memcpy(_ivec, iv, 16);
        
        CCCryptorCreate(kCCEncrypt, kCCAlgorithmAES128, kCCOptionECBMode, key, keyLength, nil, &_cryptor);
    }
    return self;
}

- (instancetype)initWithKey:(const void *)key keyLength:(int)keyLength iv:(const void *)iv ecount:(void *)ecount num:(uint32_t)num {
    self = [super init];
    if (self != nil) {
        _num = num;
        memcpy(_ecount, ecount, 16);
        memcpy(_ivec, iv, 16);
        
        CCCryptorCreate(kCCEncrypt, kCCAlgorithmAES128, kCCOptionECBMode, key, keyLength, nil, &_cryptor);
    }
    return self;
}

- (void)dealloc {
    if (_cryptor) {
        CCCryptorRelease(_cryptor);
    }
}

- (uint32_t)num {
    return _num;
}

- (void *)ecount {
    return _ecount;
}

- (void)getIv:(void *)iv {
    memcpy(iv, _ivec, 16);
}

- (void)encryptIn:(const unsigned char *)in out:(unsigned char *)out len:(size_t)len {
    assert(in && out);
    assert(_num < AES_BLOCK_SIZE);
    
    unsigned int n = _num;
    
    while (n != 0 && len != 0) {
        *(out++) = *(in++) ^ _ecount[n];
        --len;
        n = (n + 1) % AES_BLOCK_SIZE;
    }
    
    if (len >= AES_BLOCK_SIZE) {
        aes_block_t counters[MTAesCtrBatchBlocks];
        aes_block_t keystream[MTAesCtrBatchBlocks];
        
        while (len >= AES_BLOCK_SIZE) {
            size_t blockCount = MIN(len / AES_BLOCK_SIZE, (size_t)MTAesCtrBatchBlocks);
            for (size_t block = 0; block < blockCount; ++block) {
                load_block(counters[block], _ivec);
                ctr128_inc(_ivec);
            }
            
            size_t dataOutMoved = 0;
            CCCryptorUpdate(_cryptor, counters, blockCount * AES_BLOCK_SIZE, keystream, blockCount * AES_BLOCK_SIZE, &dataOutMoved);
            
            for (size_t block = 0; block < blockCount; ++block) {
                aes_block_t value;
                load_block(value, in);
                for (size_t word = 0; word < N_WORDS; ++word)
                    value.data[word] ^= keystream[block].data[word];
                store_block(out, value);
                in += AES_BLOCK_SIZE;
                out += AES_BLOCK_SIZE;
            }
            store_block(_ecount, keystream[blockCount - 1]);
            len -= blockCount * AES_BLOCK_SIZE;
        }
    }
    
    if (len != 0) {
        size_t dataOutMoved = 0;
        CCCryptorUpdate(_cryptor, _ivec, AES_BLOCK_SIZE, _ecount, AES_BLOCK_SIZE, &dataOutMoved);
        ctr128_inc(_ivec);
        for (; n < len; ++n)
            out[n] = in[n] ^ _ecount[n];
    }
    
    _num = n;
}

@end
