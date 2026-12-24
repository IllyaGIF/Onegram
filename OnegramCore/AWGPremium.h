#import "OGCoreSupport.h"

@interface AWGPremium : NSObject

+ (AWGPremium *)shared;
+ (BOOL)isKeyText:(NSString *)text;

- (BOOL)activateKey:(NSString *)text error:(NSString **)error;
- (BOOL)selectCountry:(NSString *)code error:(NSString **)error;
- (BOOL)refresh:(NSString **)error;
- (BOOL)forget:(NSString **)warning error:(NSString **)error;

@end
