#import <Foundation/Foundation.h>

@class TGTLDynamicObject;

@interface TGStarsAmount : NSObject <NSCoding, NSCopying>

@property (nonatomic, readonly) bool isTon;
@property (nonatomic, readonly) int64_t value;
@property (nonatomic, readonly) int32_t nanos;

+ (instancetype)starsWithValue:(int64_t)value;
+ (instancetype)tonWithNanotons:(int64_t)nanotons;

- (instancetype)initWithTon:(bool)isTon value:(int64_t)value nanos:(int32_t)nanos;
- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object;

- (TGTLDynamicObject *)telegraphObject;
- (bool)isZero;
- (NSString *)numberText;
- (NSString *)localizedText;

@end
