#import <Foundation/Foundation.h>

@class TGBotVerification;

@interface TGNonContactInfo : NSObject

@property (nonatomic, strong, readonly) NSString *name;
@property (nonatomic, strong, readonly) NSString *phoneCountry;
@property (nonatomic, strong, readonly) NSString *registrationMonth;
@property (nonatomic, readonly) int32_t groupsInCommonCount;
@property (nonatomic, strong, readonly) NSArray *groupsInCommon;
@property (nonatomic, strong, readonly) TGBotVerification *verification;

- (instancetype)initWithName:(NSString *)name phoneCountry:(NSString *)phoneCountry registrationMonth:(NSString *)registrationMonth groupsInCommonCount:(int32_t)groupsInCommonCount groupsInCommon:(NSArray *)groupsInCommon verification:(TGBotVerification *)verification;

- (NSString *)phoneCountryName;
- (NSString *)phoneCountryFlag;
- (NSString *)registrationDateText;

@end
