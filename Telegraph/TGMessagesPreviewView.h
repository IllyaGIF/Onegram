#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGConversation;

@interface TGMessagesPreviewView : UIView

@property (nonatomic, strong) UIImage *wallpaperImage;
@property (nonatomic, copy) void (^prepareItems)(NSArray *items);
@property (nonatomic, copy) void (^selectionChanged)(NSIndexSet *selectedIndexes);

@property (nonatomic, readonly) CGFloat contentHeight;
@property (nonatomic, readonly) bool scrollsContent;

- (instancetype)initWithPresentation:(TGPresentation *)presentation conversation:(TGConversation *)conversation;

- (void)setMessages:(NSArray *)messages selectedIndexes:(NSIndexSet *)selectedIndexes;

@end
