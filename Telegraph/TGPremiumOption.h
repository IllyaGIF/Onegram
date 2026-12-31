#import <Foundation/Foundation.h>

@class TGTLDynamicObject;

@interface TGPremiumOption : NSObject

@property (nonatomic, readonly) int32_t months;
@property (nonatomic, readonly) int64_t amount;
@property (nonatomic, strong, readonly) NSString *currency;
@property (nonatomic, strong, readonly) NSString *purchaseUrl;
@property (nonatomic, readonly) bool isCurrent;

- (instancetype)initWithServerOption:(TGTLDynamicObject *)option;

- (NSString *)title;
- (NSString *)price;
- (NSString *)monthlyPrice;
- (int32_t)discountPercentComparedToOption:(TGPremiumOption *)option;
- (NSString *)purchaseTitleForUpgrade:(bool)upgrade;

@end
