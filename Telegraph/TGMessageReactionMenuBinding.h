#import <Foundation/Foundation.h>

@class TGMessage;
@class TGMessageContextMenu;

extern NSString *const TGMessageReactionMenuReactedAction;
extern NSString *const TGMessageReactionMenuSeenAction;

@interface TGMessageReactionMenuBinding : NSObject

+ (NSDictionary *)menuActionForMessage:(TGMessage *)message peerId:(int64_t)peerId messageRead:(bool)messageRead;
+ (void)bindMenu:(TGMessageContextMenu *)menu message:(TGMessage *)message peerId:(int64_t)peerId messageRead:(bool)messageRead;

@end
