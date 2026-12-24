#import <Foundation/Foundation.h>

#if defined(MtProtoKitDynamicFramework)
#   import <MTProtoKitDynamic/MTKeychain.h>
#elif defined(MtProtoKitMacFramework)
#   import <MTProtoKitMac/MTKeychain.h>
#else
#   import <MTProtoKit/MTKeychain.h>
#endif

@interface MTFileBasedKeychain : NSObject <MTKeychain>

@property (nonatomic, readonly, getter=isAvailable) bool available;

+ (instancetype)keychainWithName:(NSString * )name documentsPath:(NSString * )documentsPath;
+ (void)invalidateAllKeychains;

- (NSDictionary *)contentsForGroup:(NSString *)group;
- (void)preloadGroups:(NSArray *)groups;

@end
