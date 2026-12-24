#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, OGPluginHookKind)
{
    OGPluginHookKindRequest = 0,
    OGPluginHookKindUpdate = 1,
    OGPluginHookKindUpdates = 2,
    OGPluginHookKindSendMessage = 3,
    OGPluginHookKindCount = 4
};

typedef NS_ENUM(NSInteger, OGPluginHookAction)
{
    OGPluginHookActionContinue = 0,
    OGPluginHookActionCancel = 1,
    OGPluginHookActionReplace = 2
};

typedef NS_ENUM(NSInteger, OGPluginLinkPhase)
{
    OGPluginLinkPhaseBefore = 0,
    OGPluginLinkPhaseAfter = 1
};

@interface OGPluginHookOutcome : NSObject

+ (OGPluginHookOutcome *)continueOutcome;

@property (nonatomic, readonly) OGPluginHookAction action;
@property (nonatomic, strong, readonly) NSData *data;
@property (nonatomic, strong, readonly) NSDictionary *parameters;
@property (nonatomic, readonly) int32_t errorCode;
@property (nonatomic, strong, readonly) NSString *errorDescription;

@end

FOUNDATION_EXPORT bool OGPluginHooksSetFilter(OGPluginHookKind kind, const int32_t *constructors, NSUInteger count);
FOUNDATION_EXPORT bool OGPluginHooksWantsKind(OGPluginHookKind kind);
FOUNDATION_EXPORT bool OGPluginHooksWantsConstructor(OGPluginHookKind kind, int32_t constructor);
FOUNDATION_EXPORT bool OGPluginHooksWantsPayload(OGPluginHookKind kind, NSData *payload);

FOUNDATION_EXPORT void OGPluginHooksSetSelectedAccount(NSInteger account);
FOUNDATION_EXPORT void OGPluginHooksNotifyAccountChanged(NSInteger account);
FOUNDATION_EXPORT NSInteger OGPluginHooksSelectedAccount(void);

FOUNDATION_EXPORT OGPluginHookOutcome *OGPluginHooksProcessRequest(NSInteger account, NSData *payload);
FOUNDATION_EXPORT OGPluginHookOutcome *OGPluginHooksProcessResponse(NSInteger account, NSData *request, NSData *response, int32_t errorCode, NSString *errorDescription);
FOUNDATION_EXPORT bool OGPluginPayloadIsProtected(NSData *data);
FOUNDATION_EXPORT OGPluginHookOutcome *OGPluginHooksProcessUpdates(NSInteger account, NSData *updates);
FOUNDATION_EXPORT OGPluginHookOutcome *OGPluginHooksProcessSendMessage(NSInteger account, NSDictionary *parameters);
FOUNDATION_EXPORT void OGPluginHooksProcessSendMessageAsync(NSInteger account, NSDictionary *parameters, void (^completion)(OGPluginHookOutcome *outcome));

FOUNDATION_EXPORT void OGPluginHooksSetLinkInterception(bool enabled);
FOUNDATION_EXPORT bool OGPluginHooksWantsLinks(void);
FOUNDATION_EXPORT bool OGPluginHooksProcessOpenLink(NSString *url, OGPluginLinkPhase phase);
FOUNDATION_EXPORT void OGPluginHooksProcessOpenLinkAsync(NSString *url, OGPluginLinkPhase phase, void (^completion)(bool handled));

FOUNDATION_EXPORT void OGPluginHooksSetDocumentExtensions(NSArray *extensions);
FOUNDATION_EXPORT bool OGPluginHooksWantsDocument(NSString *fileName);
FOUNDATION_EXPORT bool OGPluginHooksProcessOpenDocument(NSInteger account, NSString *place, NSString *path, NSString *fileName, int64_t peerId, int32_t messageId);

FOUNDATION_EXPORT NSString *const OGPluginMenuTypeMessageContext;
FOUNDATION_EXPORT NSString *const OGPluginMenuTypeDrawer;
FOUNDATION_EXPORT NSString *const OGPluginMenuTypeMain;
FOUNDATION_EXPORT NSString *const OGPluginMenuTypeChatAction;
FOUNDATION_EXPORT NSString *const OGPluginMenuTypeProfileAction;

FOUNDATION_EXPORT void OGPluginHooksSetMenuTypes(NSArray *types);
FOUNDATION_EXPORT bool OGPluginHooksWantsMenu(NSString *menuType);
FOUNDATION_EXPORT void OGPluginHooksInvalidateMenus(void);
FOUNDATION_EXPORT NSArray *OGPluginHooksMenuItems(NSString *menuType, NSDictionary *context);
FOUNDATION_EXPORT bool OGPluginHooksPerformMenuItem(NSString *menuType, NSString *pluginId, NSString *itemId, NSDictionary *context, bool longPress);

#endif
