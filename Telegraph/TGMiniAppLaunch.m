#import "TGMiniAppLaunch.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"

@implementation TGMiniAppLaunch

- (instancetype)initWithBot:(TGUser *)bot source:(TGMiniAppSource)source url:(NSString *)url shortName:(NSString *)shortName startParameter:(NSString *)startParameter buttonText:(NSString *)buttonText requiresConfirmation:(bool)requiresConfirmation
{
    self = [super init];
    if (self != nil)
    {
        _bot = bot;
        _source = source;
        _url = url;
        _shortName = shortName;
        _startParameter = startParameter;
        _buttonText = buttonText;
        _requiresConfirmation = requiresConfirmation;
    }
    return self;
}

+ (instancetype)launchWithBot:(TGUser *)bot menuURL:(NSString *)menuURL
{
    TGMiniAppSource source = menuURL.length != 0 ? TGMiniAppSourceMenuButton : TGMiniAppSourceMainApp;
    return [[self alloc] initWithBot:bot source:source url:menuURL shortName:nil startParameter:nil buttonText:nil requiresConfirmation:false];
}

+ (instancetype)launchWithBot:(TGUser *)bot messageButtonURL:(NSString *)url
{
    return [[self alloc] initWithBot:bot source:TGMiniAppSourceMessageButton url:url shortName:nil startParameter:nil buttonText:nil requiresConfirmation:true];
}

+ (instancetype)launchWithBot:(TGUser *)bot keyboardButtonURL:(NSString *)url text:(NSString *)text
{
    return [[self alloc] initWithBot:bot source:TGMiniAppSourceKeyboardButton url:url shortName:nil startParameter:nil buttonText:text requiresConfirmation:true];
}

+ (instancetype)launchWithBot:(TGUser *)bot linkedApp:(NSString *)shortName startParameter:(NSString *)startParameter
{
    TGMiniAppSource source = shortName.length != 0 ? TGMiniAppSourceAppLink : TGMiniAppSourceMainApp;
    return [[self alloc] initWithBot:bot source:source url:nil shortName:shortName startParameter:startParameter buttonText:nil requiresConfirmation:true];
}

- (bool)reusable
{
    return (_source == TGMiniAppSourceMainApp || _source == TGMiniAppSourceMenuButton) && _startParameter.length == 0;
}

- (bool)isEqualToLaunch:(TGMiniAppLaunch *)launch
{
    return launch != nil && _bot.uid == launch.bot.uid && _source == launch.source && [_url ?: @"" isEqualToString:launch.url ?: @""] && [_shortName ?: @"" isEqualToString:launch.shortName ?: @""] && [_startParameter ?: @"" isEqualToString:launch.startParameter ?: @""];
}

- (NSDictionary *)botIdentityFields
{
    return @{@"user_id": @(TGUserIdFromPeerId(_bot.uid)), @"access_hash": @(_bot.phoneNumberHash)};
}

- (TGTLDynamicObject *)inputBotUser
{
    return [TGTLDynamicObject objectWithConstructor:@"inputUser" fields:[self botIdentityFields]];
}

- (TGTLDynamicObject *)inputBotPeer
{
    return [TGTLDynamicObject objectWithConstructor:@"inputPeerUser" fields:[self botIdentityFields]];
}

@end
