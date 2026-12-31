#import "OGCoreSupport.h"

@class VLESSConfig;

@interface VLESSCertificateTrust : NSObject

+ (VLESSCertificateTrust *)shared;
+ (BOOL)appliesToConfig:(VLESSConfig *)config;

- (NSString *)rememberedCertificateForConfig:(VLESSConfig *)config;
- (BOOL)acceptCertificate:(NSString *)certificate forConfig:(VLESSConfig *)config verified:(BOOL)verified;
- (void)recordChangedCertificate:(NSString *)certificate forConfig:(VLESSConfig *)config;
- (BOOL)hasChangedCertificateForConfig:(VLESSConfig *)config;
- (void)trustChangedCertificateForConfig:(VLESSConfig *)config;
- (void)forgetConfig:(VLESSConfig *)config;

- (NSDictionary *)trustedCertificates;
- (void)addTrustedCertificates:(NSDictionary *)certificates;

@end
