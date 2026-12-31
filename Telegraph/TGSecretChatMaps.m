#import "TGSecretChatMaps.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGCustomAlertView.h"
#import "TGOnegramSettings.h"

NSString *const TGSecretChatMapSourceChangedNotification = @"TGSecretChatMapSourceChangedNotification";
static NSString *const TGSecretChatMapBlockedArgument = @"blocked";

@implementation TGSecretChatMaps

+ (TGSecretChatMapSource)source
{
    NSInteger value = [TGOnegramSettings integerForKey:TGOnegramSettingSecretChatMapSource];
    if (value == TGSecretChatMapSourceNone || value == TGSecretChatMapSourceOpenStreetMap)
        return (TGSecretChatMapSource)value;
    return TGSecretChatMapSourceNotChosen;
}

+ (void)setSource:(TGSecretChatMapSource)source
{
    [TGOnegramSettings setInteger:source forKey:TGOnegramSettingSecretChatMapSource];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGSecretChatMapSourceChangedNotification object:nil];
}

+ (NSString *)titleForSource:(TGSecretChatMapSource)source
{
    switch (source)
    {
        case TGSecretChatMapSourceNone:
            return TGLocalized(@"SecretChatMaps.NoPreviews");
        case TGSecretChatMapSourceOpenStreetMap:
            return @"OpenStreetMap";
        case TGSecretChatMapSourceNotChosen:
            return TGLocalized(@"SecretChatMaps.NotChosen");
    }
    return nil;
}

+ (bool)allowsMapsInPeerId:(int64_t)peerId
{
    return !TGPeerIdIsSecretChat(peerId) || [self source] == TGSecretChatMapSourceOpenStreetMap;
}

+ (NSString *)thumbnailUri:(NSString *)uri forPeerId:(int64_t)peerId
{
    if ([self allowsMapsInPeerId:peerId])
        return uri;
    return [uri stringByAppendingFormat:@"&%@=1", TGSecretChatMapBlockedArgument];
}

+ (bool)isBlockedThumbnailArguments:(NSDictionary *)arguments
{
    return [arguments[TGSecretChatMapBlockedArgument] boolValue];
}

+ (void)askForSourceIfNeededInPeerId:(int64_t)peerId
{
    static bool isAsking = false;
    if (isAsking || !TGPeerIdIsSecretChat(peerId) || [self source] != TGSecretChatMapSourceNotChosen)
        return;
    isAsking = true;
    TGDispatchOnMainThread(^
    {
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"SecretChatMaps.Title") message:TGLocalized(@"SecretChatMaps.Question") cancelButtonTitle:TGLocalized(@"SecretChatMaps.NoPreviews") okButtonTitle:@"OpenStreetMap" completionBlock:^(bool okButtonPressed)
        {
            isAsking = false;
            [self setSource:okButtonPressed ? TGSecretChatMapSourceOpenStreetMap : TGSecretChatMapSourceNone];
        }];
    });
}

@end
