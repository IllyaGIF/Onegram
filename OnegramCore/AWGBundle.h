#import "OGCoreSupport.h"

typedef NS_ENUM(NSInteger, AWGBundleFrame) {
    AWGBundleFrameForeign = 0,
    AWGBundleFramePart,
    AWGBundleFrameComplete
};

@interface AWGBundle : NSObject

+ (BOOL)isBundleText:(NSString *)text;
+ (NSDictionary *)documentFromText:(NSString *)text;
+ (NSDictionary *)documentFromData:(NSData *)data;

@end

@interface AWGBundleFrames : NSObject

@property (nonatomic, readonly) NSUInteger received;
@property (nonatomic, readonly) NSUInteger expected;

- (AWGBundleFrame)addText:(NSString *)text;
- (NSString *)joinedText;
- (void)reset;

@end
