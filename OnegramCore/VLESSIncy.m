#import "VLESSIncy.h"
#import "VLESSEncoding.h"
#import "OGCoreJSON.h"

#include <openssl/evp.h>

static NSString * const VLIncyScheme = @"incy://";

enum {
    VLIncyNonceLength = 12,
    VLIncyTagLength = 16,
    VLIncyLinkLimit = 8192
};

static const uint8_t VLIncyKey[32] = {
    0xf6, 0xd4, 0x0e, 0xa0, 0xc8, 0xa8, 0x89, 0x9d, 0x7c, 0x68, 0x2d, 0x09, 0xba, 0x0d, 0x41, 0x65,
    0xdf, 0xe2, 0xb3, 0xdd, 0x45, 0xe6, 0xbb, 0x3e, 0x25, 0xcb, 0x23, 0x3c, 0xf0, 0x0c, 0x24, 0x62
};

static NSString *VLIncyTrimmed(NSString *text) {
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL VLIncyHasControl(NSString *text, BOOL rejectSpace) {
    NSMutableCharacterSet *forbidden = [[[NSCharacterSet controlCharacterSet] mutableCopy] autorelease];
    if (rejectSpace) [forbidden formUnionWithCharacterSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [text rangeOfCharacterFromSet:forbidden].location != NSNotFound;
}

static BOOL VLIncyIsAddress(NSString *text) {
    NSString *lowered = [text lowercaseString];
    return ([lowered hasPrefix:@"https://"] || [lowered hasPrefix:@"http://"]) && !VLIncyHasControl(text, YES);
}

static NSString *VLIncyName(id value) {
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSString *name = VLIncyTrimmed(value);
    return name.length && !VLIncyHasControl(name, NO) ? name : nil;
}

static NSData *VLIncyOpen(NSString *payload) {
    while ([payload hasSuffix:@"/"]) payload = [payload substringToIndex:payload.length - 1];
    NSCharacterSet *alphabet = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_="];
    if (!payload.length || [payload rangeOfCharacterFromSet:[alphabet invertedSet]].location != NSNotFound) return nil;
    NSData *text = [payload dataUsingEncoding:NSASCIIStringEncoding];
    NSMutableData *wire = [NSMutableData dataWithLength:text.length];
    size_t length = 0;
    if (!VLDecodeBase64Bytes(text.bytes, text.length, wire.mutableBytes, wire.length, &length) ||
        length < VLIncyNonceLength + VLIncyTagLength + 1) return nil;
    const uint8_t *bytes = wire.bytes;
    size_t sealed = length - VLIncyNonceLength - VLIncyTagLength;
    NSMutableData *plain = [NSMutableData dataWithLength:sealed];
    EVP_CIPHER_CTX *context = EVP_CIPHER_CTX_new();
    int written = 0, finished = 0;
    BOOL opened = context &&
        EVP_DecryptInit_ex(context, EVP_aes_256_gcm(), NULL, NULL, NULL) == 1 &&
        EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_SET_IVLEN, VLIncyNonceLength, NULL) == 1 &&
        EVP_DecryptInit_ex(context, NULL, NULL, VLIncyKey, bytes) == 1 &&
        EVP_DecryptUpdate(context, plain.mutableBytes, &written, bytes + VLIncyNonceLength, (int)sealed) == 1 &&
        (size_t)written == sealed &&
        EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_SET_TAG, VLIncyTagLength, (void *)(bytes + VLIncyNonceLength + sealed)) == 1 &&
        EVP_DecryptFinal_ex(context, (uint8_t *)plain.mutableBytes + written, &finished) == 1;
    EVP_CIPHER_CTX_free(context);
    return opened ? plain : nil;
}

@implementation VLESSIncy

+ (BOOL)isLink:(NSString *)text {
    if (![text isKindOfClass:[NSString class]]) return NO;
    NSString *trimmed = VLIncyTrimmed(text);
    return trimmed.length > VLIncyScheme.length && trimmed.length < VLIncyLinkLimit &&
        [trimmed rangeOfString:VLIncyScheme options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0 &&
        !VLIncyHasControl(trimmed, YES);
}

+ (NSString *)sourceOfLink:(NSString *)link name:(NSString **)name {
    if (name) *name = nil;
    if (![self isLink:link]) return nil;
    NSString *rest = [VLIncyTrimmed(link) substringFromIndex:VLIncyScheme.length];
    NSRange slash = [rest rangeOfString:@"/"];
    if (slash.location == NSNotFound) return nil;
    NSString *action = [[rest substringToIndex:slash.location] lowercaseString];
    NSString *payload = [rest substringFromIndex:slash.location + 1];
    if ([action isEqualToString:@"crypt1"]) {
        NSData *opened = VLIncyOpen(payload);
        NSDictionary *document = opened ? OGCoreJSONObjectWithData(opened, NULL) : nil;
        if (![document isKindOfClass:[NSDictionary class]]) return nil;
        id version = [document objectForKey:@"v"];
        NSString *address = [document objectForKey:@"url"];
        if (version && (![version isKindOfClass:[NSNumber class]] || [version doubleValue] != 1.0)) return nil;
        if (![address isKindOfClass:[NSString class]] || !VLIncyIsAddress(address)) return nil;
        if (name) *name = VLIncyName([document objectForKey:@"n"]);
        return address;
    }
    if (![action isEqualToString:@"add"] && ![action isEqualToString:@"import"]) return nil;
    if (!payload.length) return nil;
    if (VLIncyIsAddress(payload) && name) {
        NSRange hash = [payload rangeOfString:@"#"];
        if (hash.location != NSNotFound)
            *name = VLIncyName([[payload substringFromIndex:hash.location + 1] stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding]);
    }
    return payload;
}

@end
