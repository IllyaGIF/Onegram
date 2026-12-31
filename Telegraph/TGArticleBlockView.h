#import <UIKit/UIKit.h>

#import "TGArticleDocument.h"

@class TGArticleBlockView;
@class TGPresentation;

@protocol TGArticleBlockViewDelegate <NSObject>

- (void)articleBlockViewWillChangeText:(TGArticleBlockView *)blockView;
- (void)articleBlockViewDidChangeText:(TGArticleBlockView *)blockView;
- (void)articleBlockViewDidChangeSelection:(TGArticleBlockView *)blockView;
- (bool)articleBlockViewShouldInsertNewline:(TGArticleBlockView *)blockView range:(NSRange)range;
- (void)articleBlockViewDeletedBackwardAtStart:(TGArticleBlockView *)blockView;
- (void)articleBlockViewToggledCheck:(TGArticleBlockView *)blockView;
- (void)articleBlockViewPressedFormula:(TGArticleBlockView *)blockView;
- (void)articleBlockView:(TGArticleBlockView *)blockView pressedMediaAtIndex:(NSUInteger)index;
- (void)articleBlockView:(TGArticleBlockView *)blockView pressedColumnHandleOfCell:(TGArticleBlock *)content;
- (void)articleBlockView:(TGArticleBlockView *)blockView pressedRowHandleOfCell:(TGArticleBlock *)content;

@end

@interface TGArticleBlockView : UIView

@property (nonatomic, weak) id<TGArticleBlockViewDelegate> delegate;
@property (nonatomic, strong, readonly) TGArticleBlock *block;
@property (nonatomic) NSRange selectedRange;
@property (nonatomic, strong) TGArticleTextFormat *typingFormat;

- (instancetype)initWithBlock:(TGArticleBlock *)block presentation:(TGPresentation *)presentation;

- (void)updateContentWithNumber:(int32_t)number placeholder:(NSString *)placeholder;
- (void)reloadText;
- (void)reloadTextIfNeeded;
- (CGFloat)layoutForWidth:(CGFloat)width;
- (CGRect)caretRect;
- (TGArticleBlockView *)viewForBlock:(TGArticleBlock *)block;
- (void)setFocusedBlock:(TGArticleBlock *)block;
- (void)scrollToBlock:(TGArticleBlock *)block;
- (void)updateMedia;
- (bool)isEditing;
- (void)beginEditing;
- (void)endEditingText;

@end
