#import <Foundation/Foundation.h>

extern NSString *const OGPackageInstallerErrorDomain;
extern NSString *const OGPackageInstallerErrorReasonKey;
extern NSString *const OGPackageInstallerErrorDescriptionKey;

@interface OGPackageInstaller : NSObject

+ (bool)isAvailable;
+ (bool)installPackageAtPath:(NSString *)packagePath bundleIdentifier:(NSString *)bundleIdentifier progress:(void (^)(float fraction))progress error:(NSError **)error;

@end
