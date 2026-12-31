#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TLInputPeerNotifySettings$inputPeerNotifySettings;

typedef enum {
    TGReactionNotificationsNobody,
    TGReactionNotificationsContacts,
    TGReactionNotificationsEveryone
} TGReactionNotificationsSource;

@interface TGStoryNotificationSettings : NSObject <NSCopying>

@property (nonatomic, strong) NSNumber *muted;
@property (nonatomic, strong) NSNumber *hideSender;
@property (nonatomic, strong) NSNumber *soundId;

@end

@interface TGStoryNotificationException : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) TGStoryNotificationSettings *settings;

- (instancetype)initWithPeerId:(int64_t)peerId settings:(TGStoryNotificationSettings *)settings;

@end

@interface TGReactionNotificationSettings : NSObject <NSCopying>

@property (nonatomic) TGReactionNotificationsSource messagesSource;
@property (nonatomic) TGReactionNotificationsSource storiesSource;
@property (nonatomic) bool showSender;
@property (nonatomic, strong) NSNumber *soundId;

@end

@interface TGExtendedNotificationSignals : NSObject

+ (void)applyCachedStorySettingsForPeerId:(int64_t)peerId toSettings:(TLInputPeerNotifySettings$inputPeerNotifySettings *)settings;
+ (void)resetCachedStorySettings;
+ (void)refreshCachedStorySettings;

+ (SSignal *)globalStorySettings;
+ (SSignal *)updateGlobalStorySettings:(TGStoryNotificationSettings *)settings;
+ (SSignal *)storyExceptions;
+ (SSignal *)updateStorySettings:(TGStoryNotificationSettings *)settings forPeerId:(int64_t)peerId;

+ (SSignal *)reactionSettings;
+ (SSignal *)updateReactionSettings:(TGReactionNotificationSettings *)settings;

@end
