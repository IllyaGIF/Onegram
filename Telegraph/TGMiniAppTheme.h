#import <UIKit/UIKit.h>

@class TGMiniAppLaunch;
@class TGPresentation;

@interface TGMiniAppTheme : NSObject

@property (nonatomic, strong, readonly) NSString *serverJSON;
@property (nonatomic, strong, readonly) NSDictionary *pageTheme;

- (instancetype)initWithPresentation:(TGPresentation *)presentation;

- (NSString *)retentionKeyForLaunch:(TGMiniAppLaunch *)launch accountId:(int64_t)accountId;

+ (NSString *)storageKeyForLaunch:(TGMiniAppLaunch *)launch accountId:(int64_t)accountId;

@end
