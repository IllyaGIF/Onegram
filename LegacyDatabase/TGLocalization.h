#import <Foundation/Foundation.h>

@interface TGLocalization : NSObject <NSCoding>
    
@property (nonatomic, readonly) int32_t version;
@property (nonatomic, strong, readonly) NSString *code;
@property (nonatomic, readonly) int languageCodeHash;
@property (nonatomic, readonly) bool isActive;
    
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)languageCode dict:(NSDictionary *)strings isActive:(bool)active;
    
- (TGLocalization *)mergedWith:(NSDictionary *)overrides version:(int32_t)version;
    
- (TGLocalization *)withUpdatedIsActive:(bool)isActive;
    
- (NSString *)get:(NSString *)key;
- (NSString *)getPluralized:(NSString *)key count:(int32_t)count;
- (bool)contains:(NSString *)key;

@end
