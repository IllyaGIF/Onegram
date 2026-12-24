#import "OGPeerSnapshot.h"
#import "OGApplicationGroup.h"

#import <CommonCrypto/CommonCryptor.h>
#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>
#import <Security/Security.h>

static const NSUInteger OGPeerSnapshotTagLength = CC_SHA256_DIGEST_LENGTH;

static NSString *OGPeerSnapshotDirectory(void)
{
    return [[OGApplicationGroupURL() path] stringByAppendingPathComponent:@"OnegramExtensions"];
}

static NSString *OGPeerSnapshotPath(void)
{
    return [OGPeerSnapshotDirectory() stringByAppendingPathComponent:@"peers"];
}

static NSData *OGPeerSnapshotAuthenticationCode(NSData *key, NSData *data)
{
    NSMutableData *code = [NSMutableData dataWithLength:CC_SHA256_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length, data.bytes, data.length, code.mutableBytes);
    return code;
}

static NSData *OGPeerSnapshotDerivedKey(NSData *authorizationKey, NSString *purpose)
{
    return OGPeerSnapshotAuthenticationCode(authorizationKey, [purpose dataUsingEncoding:NSUTF8StringEncoding]);
}

static NSData *OGPeerSnapshotEncryptionKey(NSData *authorizationKey)
{
    return OGPeerSnapshotDerivedKey(authorizationKey, @"Onegram.PeerSnapshot.encryption");
}

static NSData *OGPeerSnapshotAuthenticationKey(NSData *authorizationKey)
{
    return OGPeerSnapshotDerivedKey(authorizationKey, @"Onegram.PeerSnapshot.authentication");
}

static NSData *OGPeerSnapshotCrypt(CCOperation operation, NSData *data, NSData *key, NSData *initializationVector)
{
    NSMutableData *result = [NSMutableData dataWithLength:data.length + kCCBlockSizeAES128];
    size_t length = 0;
    CCCryptorStatus status = CCCrypt(operation, kCCAlgorithmAES128, kCCOptionPKCS7Padding, key.bytes, key.length, initializationVector.bytes, data.bytes, data.length, result.mutableBytes, result.length, &length);
    if (status != kCCSuccess)
        return nil;
    result.length = length;
    return result;
}

static bool OGPeerSnapshotCodesMatch(NSData *left, NSData *right)
{
    if (left.length != right.length)
        return false;
    const uint8_t *leftBytes = (const uint8_t *)left.bytes;
    const uint8_t *rightBytes = (const uint8_t *)right.bytes;
    uint8_t difference = 0;
    for (NSUInteger index = 0; index < left.length; index++)
        difference |= leftBytes[index] ^ rightBytes[index];
    return difference == 0;
}

bool OGPeerSnapshotStore(NSDictionary *snapshot, NSData *authorizationKey)
{
    if (OGPeerSnapshotDirectory() == nil || authorizationKey.length == 0)
        return false;
    NSString *error = nil;
    NSData *content = [NSPropertyListSerialization dataFromPropertyList:snapshot format:NSPropertyListBinaryFormat_v1_0 errorDescription:&error];
    NSMutableData *initializationVector = [NSMutableData dataWithLength:kCCBlockSizeAES128];
    if (content == nil || SecRandomCopyBytes(kSecRandomDefault, initializationVector.length, (uint8_t *)initializationVector.mutableBytes) != 0)
        return false;
    NSData *encrypted = OGPeerSnapshotCrypt(kCCEncrypt, content, OGPeerSnapshotEncryptionKey(authorizationKey), initializationVector);
    if (encrypted == nil)
        return false;
    NSMutableData *body = [initializationVector mutableCopy];
    [body appendData:encrypted];
    NSMutableData *sealed = [OGPeerSnapshotAuthenticationCode(OGPeerSnapshotAuthenticationKey(authorizationKey), body) mutableCopy];
    [sealed appendData:body];
    [[NSFileManager defaultManager] createDirectoryAtPath:OGPeerSnapshotDirectory() withIntermediateDirectories:YES attributes:nil error:NULL];
    return [sealed writeToFile:OGPeerSnapshotPath() options:NSAtomicWrite error:NULL];
}

NSDictionary *OGPeerSnapshotLoad(NSData *authorizationKey)
{
    NSString *path = OGPeerSnapshotPath();
    NSData *sealed = path == nil || authorizationKey.length == 0 ? nil : [NSData dataWithContentsOfFile:path];
    if (sealed.length <= OGPeerSnapshotTagLength + kCCBlockSizeAES128)
        return nil;
    NSData *code = [sealed subdataWithRange:NSMakeRange(0, OGPeerSnapshotTagLength)];
    NSData *body = [sealed subdataWithRange:NSMakeRange(OGPeerSnapshotTagLength, sealed.length - OGPeerSnapshotTagLength)];
    if (!OGPeerSnapshotCodesMatch(code, OGPeerSnapshotAuthenticationCode(OGPeerSnapshotAuthenticationKey(authorizationKey), body)))
        return nil;
    NSData *initializationVector = [body subdataWithRange:NSMakeRange(0, kCCBlockSizeAES128)];
    NSData *encrypted = [body subdataWithRange:NSMakeRange(kCCBlockSizeAES128, body.length - kCCBlockSizeAES128)];
    NSData *content = OGPeerSnapshotCrypt(kCCDecrypt, encrypted, OGPeerSnapshotEncryptionKey(authorizationKey), initializationVector);
    NSString *error = nil;
    id snapshot = content == nil ? nil : [NSPropertyListSerialization propertyListFromData:content mutabilityOption:NSPropertyListImmutable format:NULL errorDescription:&error];
    return [snapshot isKindOfClass:[NSDictionary class]] ? snapshot : nil;
}

void OGPeerSnapshotRemove(void)
{
    NSString *path = OGPeerSnapshotPath();
    if (path != nil)
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}
