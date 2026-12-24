#import "TGOnegramNotificationRules.h"

#import "TGOnegramSettings.h"
#import "TGOnegramPeerRules.h"
#import "TGTelegraph.h"

@implementation TGOnegramNotificationRules

+ (bool)mentionBypassesMuteInPeerId:(int64_t)peerId
{
    return [self mentionBypassesMuteInPeerId:peerId userId:TGTelegraphInstance.clientUserId];
}

+ (bool)suppressesPinnedInPeerId:(int64_t)peerId
{
    return [self suppressesPinnedInPeerId:peerId userId:TGTelegraphInstance.clientUserId];
}

+ (bool)mentionBypassesMuteInPeerId:(int64_t)peerId userId:(int64_t)userId
{
    if ([TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingNotificationsMentionsNever userId:userId] != 0)
        return false;
    if ([TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingNotificationsMentionsAlways userId:userId] != 0)
        return true;
    return ![TGOnegramSettings boolForKey:TGOnegramSettingNotificationsNoMentions userId:userId];
}

+ (bool)suppressesPinnedInPeerId:(int64_t)peerId userId:(int64_t)userId
{
    if ([TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingNotificationsPinnedNever userId:userId] != 0)
        return true;
    if ([TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingNotificationsPinnedAlways userId:userId] != 0)
        return false;
    return [TGOnegramSettings boolForKey:TGOnegramSettingNotificationsNoPinned userId:userId];
}

@end
