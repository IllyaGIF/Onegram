#import <Foundation/Foundation.h>

@class OGExtensionAccount;

@interface OGShareSender : NSObject

@property (nonatomic, copy) void (^progress)(float progress);
@property (nonatomic, copy) void (^completion)(NSError *error);

- (instancetype)initWithAccount:(OGExtensionAccount *)account items:(NSArray *)items comment:(NSString *)comment peers:(NSArray *)peers;

- (void)start;
- (void)cancel;

@end
