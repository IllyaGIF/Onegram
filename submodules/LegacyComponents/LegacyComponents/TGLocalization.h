#import <Foundation/Foundation.h>

@interface TGLocalization : NSObject <NSCoding>
    
@property (nonatomic, readonly) int32_t version;
@property (nonatomic, strong, readonly) NSString *code;
@property (nonatomic, strong, readonly) NSString *languageCode;
@property (nonatomic, readonly) int languageCodeHash;
@property (nonatomic, readonly) bool isActive;
    
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code dict:(NSDictionary *)sourceStrings isActive:(bool)isActive;
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code preparedDict:(NSDictionary *)dict isActive:(bool)isActive;
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code languageCode:(NSString *)languageCode dict:(NSDictionary *)sourceStrings isActive:(bool)isActive;
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code languageCode:(NSString *)languageCode preparedDict:(NSDictionary *)dict isActive:(bool)isActive;
- (NSDictionary *)dictionaryRepresentation;
    
- (TGLocalization *)mergedWith:(NSDictionary *)overrides version:(int32_t)version;
    
- (TGLocalization *)withUpdatedIsActive:(bool)isActive;
- (TGLocalization *)withUpdatedVersion:(int32_t)version;

- (NSLocale *)locale;

- (NSString *)get:(NSString *)key;
- (NSString *)getPluralized:(NSString *)key count:(int32_t)count;
- (bool)contains:(NSString *)key;
- (void)preloadFallback;

@end
