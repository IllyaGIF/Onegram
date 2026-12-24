#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGLetteredAvatarView;

@interface TGTabBarChat : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) NSString *title;

- (TGLetteredAvatarView *)avatarViewWithSide:(CGFloat)side presentation:(TGPresentation *)presentation;

@end

@interface TGTabBarChats : NSObject

+ (NSUInteger)maximumCount;
+ (NSArray *)chats;
+ (void)addPeerId:(int64_t)peerId;
+ (void)removePeerId:(int64_t)peerId;

@end
