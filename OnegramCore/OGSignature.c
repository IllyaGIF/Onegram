#include "OGSignature.h"

#include <openssl/err.h>
#include <openssl/evp.h>

int OGSignatureVerify(const uint8_t publicKey[OGSignatureKeyLength], const uint8_t *message, size_t length, const uint8_t signature[OGSignatureLength])
{
    EVP_PKEY *key = NULL;
    EVP_MD_CTX *context = NULL;
    int verified = 0;

    if (publicKey == NULL || (message == NULL && length != 0) || signature == NULL)
        return 0;
    key = EVP_PKEY_new_raw_public_key(EVP_PKEY_ED25519, NULL, publicKey, OGSignatureKeyLength);
    context = key != NULL ? EVP_MD_CTX_new() : NULL;
    verified = context != NULL &&
        EVP_DigestVerifyInit(context, NULL, NULL, NULL, key) == 1 &&
        EVP_DigestVerify(context, signature, OGSignatureLength, message, length) == 1;
    EVP_MD_CTX_free(context);
    EVP_PKEY_free(key);
    ERR_clear_error();
    return verified;
}
