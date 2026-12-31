#import <Foundation/Foundation.h>

typedef enum {
    TGSecretChatMapSourceNotChosen = 0,
    TGSecretChatMapSourceNone = 1,
    TGSecretChatMapSourceOpenStreetMap = 2
} TGSecretChatMapSource;

extern NSString *const TGSecretChatMapSourceChangedNotification;

@interface TGSecretChatMaps : NSObject

+ (TGSecretChatMapSource)source;
+ (void)setSource:(TGSecretChatMapSource)source;
+ (NSString *)titleForSource:(TGSecretChatMapSource)source;

+ (bool)allowsMapsInPeerId:(int64_t)peerId;
+ (NSString *)thumbnailUri:(NSString *)uri forPeerId:(int64_t)peerId;
+ (bool)isBlockedThumbnailArguments:(NSDictionary *)arguments;
+ (void)askForSourceIfNeededInPeerId:(int64_t)peerId;

@end
