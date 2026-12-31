#import <UIKit/UIKit.h>

typedef enum {
    TGOnegramAppIconSwitchingUnavailable = 0,
    TGOnegramAppIconSwitchingNative = 1,
    TGOnegramAppIconSwitchingRewrite = 2,
    TGOnegramAppIconSwitchingLive = 3
} TGOnegramAppIconSwitching;

@interface TGOnegramAppIcon : NSObject

@property (nonatomic, strong, readonly) NSString *identifier;
@property (nonatomic, strong, readonly) NSString *year;
@property (nonatomic, strong, readonly) NSString *source;
@property (nonatomic, strong, readonly) NSString *group;
@property (nonatomic, readonly) bool isDefault;

- (UIImage *)previewImage;

@end

@interface TGOnegramAppIcons : NSObject

+ (NSArray *)icons;
+ (NSArray *)iconGroups;
+ (TGOnegramAppIcon *)currentIcon;
+ (TGOnegramAppIconSwitching)switching;
+ (void)selectIcon:(TGOnegramAppIcon *)icon completion:(void (^)(bool succeeded, bool homeScreenUpdated))completion;
+ (void)restoreSelectedIconIfNeeded;
+ (bool)canRestartHomeScreen;
+ (void)restartHomeScreen;

@end
