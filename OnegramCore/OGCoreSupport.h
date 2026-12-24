#include <stdint.h>
#include <stdlib.h>

static inline uint32_t OGCoreRandomUniform(uint32_t upper)
{
    if (upper < 2U) return 0U;
    uint32_t minimum = (uint32_t)(-upper % upper);
    uint32_t value;
    do { value = arc4random(); } while (value < minimum);
    return value % upper;
}

#ifdef __OBJC__
#import <Foundation/Foundation.h>
#ifndef NS_ENUM
#define NS_ENUM(type, name) enum name : type name; enum name : type
#endif
#ifdef __cplusplus
extern "C" {
#endif
typedef void (*OGCoreLogSink)(NSString *message);
void OGCoreSetLogSink(OGCoreLogSink sink);
void OGCoreLog(NSString *format, ...) __attribute__((format(__NSString__, 1, 2)));
OSStatus OGCoreMoveKeychainItem(NSString *legacyService, NSString *service, NSString *account);
void OGCoreMoveUserDefaultsValue(NSString *legacyKey, NSString *key);
NSString *OGCoreNetworkKey(BOOL mobile);
#ifdef __cplusplus
}
#endif
#define DLog OGCoreLog
#define DLogVerbose OGCoreLog
#endif
