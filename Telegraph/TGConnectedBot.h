#import <Foundation/Foundation.h>

@class SSignal;
@class TGTLDynamicObject;

@interface TGConnectedBot : NSObject

@property (nonatomic, readonly) int64_t botId;
@property (nonatomic, strong, readonly) NSString *device;
@property (nonatomic, strong, readonly) NSString *location;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, readonly) bool accessesAllChatsByDefault;
@property (nonatomic, readonly) int32_t categories;
@property (nonatomic, strong, readonly) NSArray *peerIds;
@property (nonatomic, strong, readonly) NSArray *excludedPeerIds;

- (NSString *)mention;

- (TGConnectedBot *)botAccessingAllChatsByDefault:(bool)accessesAllChatsByDefault;
- (TGConnectedBot *)botWithCategories:(int32_t)categories peerIds:(NSArray *)peerIds;
- (TGConnectedBot *)botWithExcludedPeerIds:(NSArray *)excludedPeerIds;

+ (SSignal *)connectedBot;
+ (SSignal *)saveConnectedBot:(TGConnectedBot *)bot;
+ (SSignal *)removeConnectedBot;

@end
