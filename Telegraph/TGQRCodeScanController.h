#import <UIKit/UIKit.h>

@interface TGQRCodeScanController : UIViewController

@property (nonatomic, copy) bool (^payloadFilter)(NSString *payload);
@property (nonatomic, copy) void (^completion)(NSString *payload);
@property (nonatomic) bool scansContinuously;
@property (nonatomic, copy) NSString *(^payloadAssembler)(NSString *payload, NSString **progress);

+ (bool)isAvailable;

- (instancetype)initWithTitle:(NSString *)title hint:(NSString *)hint invalidHint:(NSString *)invalidHint;

@end
