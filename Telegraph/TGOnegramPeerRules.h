#import <Foundation/Foundation.h>

@interface TGOnegramPeerRules : NSObject

+ (NSInteger)valueForPeerId:(int64_t)peerId key:(NSString *)key;
+ (NSInteger)valueForPeerId:(int64_t)peerId key:(NSString *)key userId:(int64_t)userId;
+ (void)setValue:(NSInteger)value forPeerId:(int64_t)peerId key:(NSString *)key;
+ (NSArray *)peerIdsForKey:(NSString *)key;
+ (void)removeAllForKey:(NSString *)key;

@end
