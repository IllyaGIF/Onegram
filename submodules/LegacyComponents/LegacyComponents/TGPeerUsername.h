#import <Foundation/Foundation.h>

#import "PSCoding.h"

@interface TGPeerUsername : NSObject <PSCoding>

@property (nonatomic, strong, readonly) NSString *username;
@property (nonatomic, readonly) bool editable;
@property (nonatomic, readonly) bool active;

- (instancetype)initWithUsername:(NSString *)username editable:(bool)editable active:(bool)active;

- (TGPeerUsername *)withActive:(bool)active;

@end
