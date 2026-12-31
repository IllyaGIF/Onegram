#import <UIKit/UIKit.h>

@class TGArticleBlock;
@class TGArticleBlockView;
@class TGArticleTable;
@class TGPresentation;
@protocol TGArticleBlockViewDelegate;

@interface TGArticleTableView : UIView

@property (nonatomic, weak) id<TGArticleBlockViewDelegate> cellDelegate;
@property (nonatomic, copy) void (^columnHandlePressed)(TGArticleBlock *content);
@property (nonatomic, copy) void (^rowHandlePressed)(TGArticleBlock *content);

- (instancetype)initWithPresentation:(TGPresentation *)presentation;
- (void)updateWithTable:(TGArticleTable *)table;
- (void)setFocusedContent:(TGArticleBlock *)content;
- (TGArticleBlockView *)viewForContent:(TGArticleBlock *)content;
- (void)scrollToContent:(TGArticleBlock *)content;
- (CGFloat)layoutForWidth:(CGFloat)width;

@end
