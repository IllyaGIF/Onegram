#include "AWGPremiumGateway.h"

#include <openssl/crypto.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/rand.h>
#include <openssl/rsa.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum {
    AWGPremiumPayloadLimit = 64 * 1024,
    AWGPremiumAnswerLimit = 1024 * 1024
};

const char AWGPremiumGatewayKey[] =
    "-----BEGIN PUBLIC KEY-----\n"
    "MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAj5mxl/4DL3Sk89ntxs5G\n"
    "X3JawGQWIoq6rvNkOzNGuNgedNS2+pi6hZl3Izl1Io9om4KiUlMT6mgLO1hTr9q+\n"
    "s7CYhlvroFA7ErucF+9L+7FCt0Igi0kIK/R2/vxd/2HaUrorn/aSvvutkYwbfxqW\n"
    "SwtzE+RuBeDWGvEt937OW0oqYONPYv9E4T56Dz/EZ6v2t8ejAnKLbGD/GocMmipK\n"
    "7etFSiSMAB2RmaztqTq4NleBepfO80XpYlW9pCSXuHcE8wxHczkzxsbyMAMsG/K3\n"
    "vUQY6qPtohqqzSSBwa/8u2ptNHBeor7l7DdYXeR/Nqcc4z92VUkZ5lOVR4evkS5V\n"
    "/wQqp5tnOJEj3NjUhEhXFoNEapbZd1bh6iQoUk7jC1TdvKJ/nPKGZAsHRpr0rNKz\n"
    "fx/N/Oo6lr2yh/+ps6VxTkbPmB6E85WOO3UvjImZUY0XQdBjWle/4iJLdEC77Nr0\n"
    "jXhdgeypucy6jkB6iBHMeVMlrNMEV7UxoBR/cCNx55zu/8sml5ByiDvCDT7sRomN\n"
    "NgVt5S/FaVjYuzFUifJ12ToChXFgESKFmuso7WluEaWvMIGREdrMrKQKHfYLOzWF\n"
    "2B5ZJDqw4o03fU4J/6rw61M1b+rjVpXMjPnzc2A+RgcjTvXv955gfZkwe4lt5wk/\n"
    "3j8zMVo3+zLrMTAaEeIUM0UCAwEAAQ==\n"
    "-----END PUBLIC KEY-----\n";

static char *AWGPremiumBase64(const uint8_t *bytes, size_t length)
{
    char *text = malloc(4 * ((length + 2) / 3) + 1);
    if (text == NULL)
        return NULL;
    EVP_EncodeBlock((unsigned char *)text, bytes, (int)length);
    return text;
}

static int AWGPremiumWrapKeys(const char *publicKey, const uint8_t *plain, size_t length, uint8_t *wrapped, size_t *wrappedLength)
{
    BIO *source = BIO_new_mem_buf(publicKey, -1);
    EVP_PKEY *key = source != NULL ? PEM_read_bio_PUBKEY(source, NULL, NULL, NULL) : NULL;
    EVP_PKEY_CTX *context = key != NULL ? EVP_PKEY_CTX_new(key, NULL) : NULL;
    int wrappedOK = context != NULL && EVP_PKEY_get_base_id(key) == EVP_PKEY_RSA &&
        EVP_PKEY_encrypt_init(context) == 1 &&
        EVP_PKEY_CTX_set_rsa_padding(context, RSA_PKCS1_PADDING) == 1 &&
        EVP_PKEY_encrypt(context, wrapped, wrappedLength, plain, length) == 1;
    EVP_PKEY_CTX_free(context);
    EVP_PKEY_free(key);
    BIO_free(source);
    return wrappedOK;
}

void AWGPremiumForget(AWGPremiumSession *session)
{
    if (session != NULL)
        OPENSSL_cleanse(session, sizeof(*session));
}

char *AWGPremiumSeal(const char *publicKey, const uint8_t *payload, size_t length, AWGPremiumSession *session)
{
    uint8_t salt[8], wrapped[1024];
    size_t wrappedLength = sizeof(wrapped);
    char keys[256];
    char *keyText = NULL, *ivText = NULL, *saltText = NULL, *wrappedText = NULL, *sealedText = NULL, *body = NULL;
    uint8_t *sealed = NULL;
    int keysLength = 0, sealedLength = 0, finalLength = 0;
    EVP_CIPHER_CTX *cipher = NULL;

    if (publicKey == NULL || payload == NULL || length == 0 || length > AWGPremiumPayloadLimit || session == NULL)
        return NULL;
    if (RAND_bytes(session->key, sizeof(session->key)) != 1 || RAND_bytes(session->iv, sizeof(session->iv)) != 1 ||
        RAND_bytes(salt, sizeof(salt)) != 1)
        goto done;
    keyText = AWGPremiumBase64(session->key, sizeof(session->key));
    ivText = AWGPremiumBase64(session->iv, sizeof(session->iv));
    saltText = AWGPremiumBase64(salt, sizeof(salt));
    if (keyText == NULL || ivText == NULL || saltText == NULL)
        goto done;
    keysLength = snprintf(keys, sizeof(keys), "{\"aes_key\":\"%s\",\"aes_iv\":\"%s\",\"aes_salt\":\"%s\"}", keyText, ivText, saltText);
    if (keysLength <= 0 || (size_t)keysLength >= sizeof(keys) ||
        !AWGPremiumWrapKeys(publicKey, (const uint8_t *)keys, (size_t)keysLength, wrapped, &wrappedLength))
        goto done;

    sealed = malloc(length + 16);
    cipher = EVP_CIPHER_CTX_new();
    if (sealed == NULL || cipher == NULL ||
        EVP_EncryptInit_ex(cipher, EVP_aes_256_cbc(), NULL, session->key, session->iv) != 1 ||
        EVP_EncryptUpdate(cipher, sealed, &sealedLength, payload, (int)length) != 1 ||
        EVP_EncryptFinal_ex(cipher, sealed + sealedLength, &finalLength) != 1)
        goto done;
    sealedLength += finalLength;

    wrappedText = AWGPremiumBase64(wrapped, wrappedLength);
    sealedText = AWGPremiumBase64(sealed, (size_t)sealedLength);
    if (wrappedText == NULL || sealedText == NULL)
        goto done;
    body = malloc(strlen(wrappedText) + strlen(sealedText) + 40);
    if (body != NULL)
        sprintf(body, "{\"key_payload\":\"%s\",\"api_payload\":\"%s\"}", wrappedText, sealedText);

done:
    if (body == NULL)
        AWGPremiumForget(session);
    EVP_CIPHER_CTX_free(cipher);
    OPENSSL_cleanse(keys, sizeof(keys));
    OPENSSL_cleanse(salt, sizeof(salt));
    if (keyText != NULL)
        OPENSSL_cleanse(keyText, strlen(keyText));
    if (ivText != NULL)
        OPENSSL_cleanse(ivText, strlen(ivText));
    if (sealed != NULL)
        OPENSSL_cleanse(sealed, length + 16);
    free(keyText);
    free(ivText);
    free(saltText);
    free(sealed);
    free(wrappedText);
    free(sealedText);
    return body;
}

uint8_t *AWGPremiumOpen(const AWGPremiumSession *session, const uint8_t *sealed, size_t length, size_t *openedLength)
{
    EVP_CIPHER_CTX *cipher = NULL;
    uint8_t *opened = NULL;
    int written = 0, finalLength = 0, openedOK = 0;

    if (openedLength != NULL)
        *openedLength = 0;
    if (session == NULL || sealed == NULL || openedLength == NULL || length == 0 || length % 16 != 0 || length > AWGPremiumAnswerLimit)
        return NULL;
    opened = malloc(length + 1);
    cipher = EVP_CIPHER_CTX_new();
    openedOK = opened != NULL && cipher != NULL &&
        EVP_DecryptInit_ex(cipher, EVP_aes_256_cbc(), NULL, session->key, session->iv) == 1 &&
        EVP_DecryptUpdate(cipher, opened, &written, sealed, (int)length) == 1 &&
        EVP_DecryptFinal_ex(cipher, opened + written, &finalLength) == 1;
    EVP_CIPHER_CTX_free(cipher);
    ERR_clear_error();
    if (!openedOK)
    {
        if (opened != NULL)
            OPENSSL_cleanse(opened, length + 1);
        free(opened);
        return NULL;
    }
    *openedLength = (size_t)(written + finalLength);
    opened[*openedLength] = 0;
    return opened;
}
