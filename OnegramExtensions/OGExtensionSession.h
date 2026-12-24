#import <Foundation/Foundation.h>

@class OGExtensionAccount;
@class OGExtensionPeer;

extern NSString *const OGExtensionErrorDomain;

typedef enum {
    OGExtensionErrorFileUnreadable = 1,
    OGExtensionErrorFileTooLarge,
    OGExtensionErrorRequestFailed
} OGExtensionErrorCode;

@interface OGExtensionSession : NSObject

- (instancetype)initWithAccount:(OGExtensionAccount *)account;

- (void)sendText:(NSString *)text toPeer:(OGExtensionPeer *)peer completion:(void (^)(NSError *error))completion;
- (void)sendMedia:(NSData *)inputMedia toPeer:(OGExtensionPeer *)peer completion:(void (^)(NSError *error))completion;
- (void)uploadFileAtPath:(NSString *)path fileName:(NSString *)fileName progress:(void (^)(float progress))progress completion:(void (^)(NSData *inputFile, NSError *error))completion;
- (void)stop;

@end
