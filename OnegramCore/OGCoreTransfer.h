#import "OGCoreSupport.h"

extern NSString * const OGCoreTransferOnegramScheme;
extern NSString * const OGCoreTransferCoreScheme;
extern NSString * const OGCoreTransferCoreIdentifier;
extern NSString * const OGCoreTransferPasteboardName;
extern NSString * const OGCoreTransferPasteboardType;
extern NSString * const OGCoreReportPasteboardName;
extern NSString * const OGCoreReportPasteboardType;

@interface OGCoreTransfer : NSObject

+ (NSURL *)beginRequest:(NSError **)error;
+ (NSData *)keyFromRequest:(NSURL *)url;
+ (NSURL *)reportRequest;
+ (BOOL)isReportRequest:(NSURL *)url;
+ (NSData *)sealedSettingsForKey:(NSData *)key error:(NSError **)error;
+ (NSURL *)responseWithSealedSettings:(NSData *)sealed;
+ (BOOL)isResponse:(NSURL *)url;
+ (NSData *)sealedSettingsFromResponse:(NSURL *)url;
+ (NSDictionary *)openSealedSettings:(NSData *)sealed error:(NSError **)error;
+ (BOOL)applySettings:(NSDictionary *)settings error:(NSError **)error;

@end
