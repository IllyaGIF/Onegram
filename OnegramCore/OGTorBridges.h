#import <Foundation/Foundation.h>

@interface OGTorBridges : NSObject
+ (NSString *)storedText;
+ (BOOL)saveText:(NSString *)text invalidLine:(NSUInteger *)line;
+ (instancetype)loadBridges;
+ (instancetype)bridgesWithLines:(NSArray *)lines;
+ (NSArray *)rankedLines:(NSArray *)lines timeout:(NSTimeInterval)timeout;
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly) NSArray *sourceLines;
@property (nonatomic, readonly) NSArray *transports;
- (NSString *)sourceLineForFingerprint:(NSString *)fingerprint;
- (NSString *)start;
- (void)stop;
@end
