#import <Foundation/Foundation.h>

@class TGConversation;
@class TGViewController;

@interface TGPeerAdminSettings : NSObject

@property (nonatomic, copy) void (^layoutChanged)(void);

- (instancetype)initWithPeerId:(int64_t)peerId conversation:(TGConversation *)conversation parentController:(TGViewController *)parentController;

- (void)updateConversation:(TGConversation *)conversation;

- (NSArray *)settingsItems;
- (NSArray *)managementItems;

@end
