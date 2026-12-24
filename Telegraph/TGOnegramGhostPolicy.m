#import "TGOnegramGhostPolicy.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGOnegramSettings.h"
#import "TGOnegramPeerRules.h"
#import "TGDatabase.h"
#import "TGQueuedReadChannelMessages.h"

NSString *const TGOnegramGhostPolicyDidChangeNotification = @"TGOnegramGhostPolicyDidChangeNotification";

@implementation TGOnegramGhostPolicy

+ (NSArray *)ghostSettingKeys
{
    return @[TGOnegramSettingGhostNoRead, TGOnegramSettingGhostNoContentRead, TGOnegramSettingGhostNoTyping, TGOnegramSettingGhostOffline, TGOnegramSettingGhostNoStories];
}

+ (bool)isActive
{
    for (NSString *key in [self ghostSettingKeys])
    {
        if ([TGOnegramSettings boolForKey:key])
            return true;
    }
    return false;
}

+ (void)setActive:(bool)active
{
    for (NSString *key in [self ghostSettingKeys])
        [TGOnegramSettings setBool:active forKey:key];
}

+ (TGOnegramGhostPeerRule)readRuleForPeerId:(int64_t)peerId
{
    return (TGOnegramGhostPeerRule)[TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingGhostReadRules];
}

+ (void)setReadRule:(TGOnegramGhostPeerRule)rule forPeerId:(int64_t)peerId
{
    [TGOnegramPeerRules setValue:rule forPeerId:peerId key:TGOnegramSettingGhostReadRules];
}

+ (TGOnegramGhostPeerRule)typingRuleForPeerId:(int64_t)peerId
{
    return (TGOnegramGhostPeerRule)[TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingGhostTypingRules];
}

+ (void)setTypingRule:(TGOnegramGhostPeerRule)rule forPeerId:(int64_t)peerId
{
    [TGOnegramPeerRules setValue:rule forPeerId:peerId key:TGOnegramSettingGhostTypingRules];
}

+ (bool)suppressesReadingInPeerId:(int64_t)peerId
{
    switch ([self readRuleForPeerId:peerId])
    {
        case TGOnegramGhostPeerRuleAllow:
            return false;
        case TGOnegramGhostPeerRuleForbid:
            return true;
        default:
            return [TGOnegramSettings boolForKey:TGOnegramSettingGhostNoRead];
    }
}

+ (bool)suppressesTypingInPeerId:(int64_t)peerId
{
    switch ([self typingRuleForPeerId:peerId])
    {
        case TGOnegramGhostPeerRuleAllow:
            return false;
        case TGOnegramGhostPeerRuleForbid:
            return true;
        default:
            return [TGOnegramSettings boolForKey:TGOnegramSettingGhostNoTyping];
    }
}

+ (bool)readsHistoryAfterSendingInPeerId:(int64_t)peerId
{
    if (![self suppressesReadingInPeerId:peerId])
        return true;
    return [self readRuleForPeerId:peerId] != TGOnegramGhostPeerRuleForbid && [TGOnegramSettings boolForKey:TGOnegramSettingGhostReadOnSend];
}

+ (bool)readsHistoryAfterInteractionInPeerId:(int64_t)peerId
{
    if (![self suppressesReadingInPeerId:peerId])
        return false;
    return [self readRuleForPeerId:peerId] != TGOnegramGhostPeerRuleForbid && [TGOnegramSettings boolForKey:TGOnegramSettingGhostReadOnInteract];
}

+ (bool)sendsSilentlyInPeerId:(int64_t)peerId
{
    if (TGPeerIdIsSecretChat(peerId))
        return false;
    switch ([TGOnegramSettings integerForKey:TGOnegramSettingGhostSilentSend])
    {
        case TGOnegramGhostSilentSendAlways:
            return true;
        case TGOnegramGhostSilentSendInGhostMode:
            return [self isActive];
        default:
            return false;
    }
}

+ (bool)asksBeforeOpeningStories
{
    return ![TGOnegramSettings boolForKey:TGOnegramSettingGhostNoStories] && [TGOnegramSettings boolForKey:TGOnegramSettingGhostStoryPrompt];
}

+ (void)readHistoryOfPeerIdAfterInteraction:(int64_t)peerId
{
    if (peerId == 0 || ![self readsHistoryAfterInteractionInPeerId:peerId])
        return;
    TGReadPeerMessagesRequest *request = [[TGReadPeerMessagesRequest alloc] initWithPeerId:peerId maxMessageIndex:nil date:0 length:0 unread:false];
    request.bypassesGhostMode = true;
    [TGDatabaseInstance() transactionReadHistoryForPeerIds:@[request]];
}

@end
