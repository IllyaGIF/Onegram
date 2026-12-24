#import "TGConversationExtendedSettings.h"

@class TLChatFull$channelFull;
@class TLChatFull$chatFull;

@interface TGConversationExtendedSettings (Telegraph)

+ (TGConversationExtendedSettings *)settingsWithChannelFull:(TLChatFull$channelFull *)channelFull;
+ (TGConversationExtendedSettings *)settingsWithChatFull:(TLChatFull$chatFull *)chatFull;

@end
