#import <UIKit/UIKit.h>

@interface NSObject (TGMiniAppBrowser)

- (id)initWithMiniAppURL:(NSURL *)url theme:(NSDictionary *)theme storageKey:(NSString *)storageKey keepAlive:(void (^)(void))keepAlive;
- (void)setMiniAppMinimizeHandler:(void (^)(void))handler;
- (void)setMiniAppCloseHandler:(void (^)(void))handler;
- (void)setMiniAppCustomMethodHandler:(void (^)(uint32_t documentId, NSString *requestId, NSString *method, NSString *parameters))handler;
- (void)completeMiniAppCustomMethod:(NSString *)requestId documentId:(uint32_t)documentId result:(NSString *)result error:(NSString *)error;
- (void)setMiniAppInvoiceHandler:(void (^)(uint32_t documentId, NSString *slug))handler;
- (void)completeMiniAppInvoice:(NSString *)slug documentId:(uint32_t)documentId status:(NSString *)status;
- (void)setMiniAppEventHandler:(void (^)(uint32_t documentId, NSString *name, NSDictionary *data))handler;
- (void)sendMiniAppEvent:(NSString *)name data:(NSDictionary *)data documentId:(uint32_t)documentId;
- (void)setMiniAppHeaderHandler:(void (^)(UIColor *backgroundColor, UIColor *titleColor))handler;
- (void)setMiniAppMenuHandler:(void (^)(void))handler;
- (void)setMiniAppCloseConfirmationHandler:(void (^)(void))handler;
- (void)setMiniAppRetentionKey:(NSString *)key;
- (void)applyMiniAppTheme:(NSDictionary *)theme;
- (BOOL)miniAppNeedsCloseConfirmation;
- (BOOL)miniAppHasSettings;
- (BOOL)miniAppTouchedRecently;
- (void)openMiniAppSettings;
- (void)reloadMiniApp;
- (void)minimizeMiniApp;
- (void)closeMiniApp;
- (void)endMiniApp;
+ (UINavigationController *)takeRetainedMiniAppForKey:(NSString *)key;
+ (void)discardRetainedMiniApp;
+ (BOOL)canPrepareMiniAppWithStorageKey:(NSString *)storageKey retentionKey:(NSString *)retentionKey;
+ (void)prepareMiniAppNavigation:(UINavigationController *)navigation;
+ (void)cancelMiniAppPreparation;

@end
