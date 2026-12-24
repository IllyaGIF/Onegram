#import <Foundation/Foundation.h>

typedef enum {
    TGOnegramGhostPeerRuleDefault = 0,
    TGOnegramGhostPeerRuleAllow = 1,
    TGOnegramGhostPeerRuleForbid = 2
} TGOnegramGhostPeerRule;

typedef enum {
    TGOnegramGhostSilentSendNever = 0,
    TGOnegramGhostSilentSendInGhostMode = 1,
    TGOnegramGhostSilentSendAlways = 2
} TGOnegramGhostSilentSend;

extern NSString *const TGOnegramGhostPolicyDidChangeNotification;

@interface TGOnegramGhostPolicy : NSObject

+ (NSArray *)ghostSettingKeys;
+ (bool)isActive;
+ (void)setActive:(bool)active;

+ (bool)suppressesReadingInPeerId:(int64_t)peerId;
+ (bool)suppressesTypingInPeerId:(int64_t)peerId;
+ (bool)readsHistoryAfterSendingInPeerId:(int64_t)peerId;
+ (bool)readsHistoryAfterInteractionInPeerId:(int64_t)peerId;
+ (bool)sendsSilentlyInPeerId:(int64_t)peerId;
+ (bool)asksBeforeOpeningStories;

+ (TGOnegramGhostPeerRule)readRuleForPeerId:(int64_t)peerId;
+ (void)setReadRule:(TGOnegramGhostPeerRule)rule forPeerId:(int64_t)peerId;
+ (TGOnegramGhostPeerRule)typingRuleForPeerId:(int64_t)peerId;
+ (void)setTypingRule:(TGOnegramGhostPeerRule)rule forPeerId:(int64_t)peerId;

+ (void)readHistoryOfPeerIdAfterInteraction:(int64_t)peerId;

@end
