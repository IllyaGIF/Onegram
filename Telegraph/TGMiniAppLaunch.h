#import <Foundation/Foundation.h>

@class TGUser;
@class TGTLDynamicObject;

typedef enum
{
    TGMiniAppSourceMainApp,
    TGMiniAppSourceMenuButton,
    TGMiniAppSourceMessageButton,
    TGMiniAppSourceKeyboardButton,
    TGMiniAppSourceAppLink
} TGMiniAppSource;

@interface TGMiniAppLaunch : NSObject

@property (nonatomic, strong, readonly) TGUser *bot;
@property (nonatomic, readonly) TGMiniAppSource source;
@property (nonatomic, strong, readonly) NSString *url;
@property (nonatomic, strong, readonly) NSString *shortName;
@property (nonatomic, strong, readonly) NSString *startParameter;
@property (nonatomic, strong, readonly) NSString *buttonText;
@property (nonatomic, readonly) bool requiresConfirmation;
@property (nonatomic, readonly) bool reusable;

+ (instancetype)launchWithBot:(TGUser *)bot menuURL:(NSString *)menuURL;
+ (instancetype)launchWithBot:(TGUser *)bot messageButtonURL:(NSString *)url;
+ (instancetype)launchWithBot:(TGUser *)bot keyboardButtonURL:(NSString *)url text:(NSString *)text;
+ (instancetype)launchWithBot:(TGUser *)bot linkedApp:(NSString *)shortName startParameter:(NSString *)startParameter;

- (bool)isEqualToLaunch:(TGMiniAppLaunch *)launch;

- (TGTLDynamicObject *)inputBotUser;
- (TGTLDynamicObject *)inputBotPeer;

@end
