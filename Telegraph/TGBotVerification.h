#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@interface TGBotVerification : NSObject <PSCoding>

@property (nonatomic, readonly) int64_t iconId;
@property (nonatomic, strong, readonly) NSString *text;

+ (TGBotVerification *)botVerificationWithDesc:(id)desc;

- (instancetype)initWithIconId:(int64_t)iconId text:(NSString *)text;

@end
