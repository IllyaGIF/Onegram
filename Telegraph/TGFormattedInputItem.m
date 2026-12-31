#import "TGFormattedInputItem.h"

#import "TGCollectionMultilineInputItemView.h"
#import "TGFormattedInputItemView.h"

@interface TGFormattedInputItem ()
{
    CGFloat _containerWidth;
    UIEdgeInsets _safeAreaInset;
    CGFloat _displayedHeight;
}

@end

@implementation TGFormattedInputItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        self.selectable = false;
    return self;
}

- (bool)scalesWithInterface
{
    return false;
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    if (ABS(_containerWidth - containerSize.width) > FLT_EPSILON)
        _displayedHeight = 0.0f;
    _containerWidth = containerSize.width;
    _safeAreaInset = safeAreaInset;
    CGRect textFrame = [TGCollectionMultilineInputItemView textViewFrameForBounds:CGRectMake(0.0f, 0.0f, _containerWidth, 0.0f) insets:UIEdgeInsetsZero safeAreaInset:_safeAreaInset showRemainingCount:false];
    CGFloat plainHeight = [TGCollectionMultilineInputItemView heightForText:_text textViewWidth:textFrame.size.width];
    return CGSizeMake(containerSize.width, MAX(plainHeight, _displayedHeight));
}

- (Class)itemViewClass
{
    return [TGFormattedInputItemView class];
}

- (void)bindView:(TGFormattedInputItemView *)view
{
    [super bindView:view];
    
    __weak TGFormattedInputItem *weakSelf = self;
    view.contentEdited = nil;
    view.heightChanged = ^(CGFloat height)
    {
        [weakSelf updateDisplayedHeight:height];
    };
    view.placeholder = _placeholder;
    view.maxLength = _maxLength;
    [view setText:_text entities:_entities];
    view.contentEdited = ^(NSString *text, NSArray *entities)
    {
        [weakSelf updateWithEditedText:text entities:entities];
    };
}

- (void)unbindView
{
    TGFormattedInputItemView *view = (TGFormattedInputItemView *)self.boundView;
    view.contentEdited = nil;
    view.heightChanged = nil;
    
    [super unbindView];
}

- (void)updateDisplayedHeight:(CGFloat)height
{
    if (ABS(height - _displayedHeight) < 0.5f)
        return;
    _displayedHeight = height;
    if (_heightChanged != nil)
        _heightChanged();
}

- (void)updateWithEditedText:(NSString *)text entities:(NSArray *)entities
{
    _edited = true;
    _text = text;
    _entities = entities;
}

- (void)setText:(NSString *)text entities:(NSArray *)entities
{
    _text = text;
    _entities = entities;
    _edited = false;
    
    TGFormattedInputItemView *view = (TGFormattedInputItemView *)self.boundView;
    void (^contentEdited)(NSString *, NSArray *) = view.contentEdited;
    view.contentEdited = nil;
    [view setText:text entities:entities];
    view.contentEdited = contentEdited;
}

- (void)becomeFirstResponder
{
    [self.boundView becomeFirstResponder];
}

@end
