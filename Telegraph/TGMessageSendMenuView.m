#import "TGMessageSendMenuView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const CGFloat TGMessageSendMenuRowHeight = 44.0f;
static const CGFloat TGMessageSendMenuMargin = 8.0f;
static const CGFloat TGMessageSendMenuTopMargin = 28.0f;
static const CGFloat TGMessageSendMenuTextInset = 16.0f;
static const CGFloat TGMessageSendMenuMinWidth = 200.0f;

@implementation TGMessageSendMenuItem

+ (instancetype)itemWithTitle:(NSString *)title action:(void (^)(void))action
{
    TGMessageSendMenuItem *item = [[TGMessageSendMenuItem alloc] init];
    item->_title = title;
    item->_action = [action copy];
    return item;
}

@end

@interface TGMessageSendMenuView ()
{
    CGRect _sourceRect;
    NSArray *_items;
    NSMutableArray *_itemButtons;
    NSMutableArray *_separatorViews;
    
    UIButton *_dismissButton;
    UIView *_panelView;
    UIFont *_font;
}

@end

@implementation TGMessageSendMenuView

+ (void)presentInView:(UIView *)view sourceRect:(CGRect)sourceRect items:(NSArray *)items
{
    if (view == nil || items.count == 0)
        return;
    TGMessageSendMenuView *menuView = [[TGMessageSendMenuView alloc] initWithFrame:view.bounds sourceRect:sourceRect items:items];
    [view addSubview:menuView];
    if (iosMajorVersion() >= 4)
    {
        menuView.alpha = 0.0f;
        [UIView animateWithDuration:0.18 animations:^
        {
            menuView.alpha = 1.0f;
        }];
    }
}

- (UIImage *)highlightImageWithColor:(UIColor *)color
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1.0f, 1.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, CGRectMake(0.0f, 0.0f, 1.0f, 1.0f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (instancetype)initWithFrame:(CGRect)frame sourceRect:(CGRect)sourceRect items:(NSArray *)items
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _sourceRect = sourceRect;
        _items = items;
        _itemButtons = [[NSMutableArray alloc] init];
        _separatorViews = [[NSMutableArray alloc] init];
        _font = TGSystemFontOfSize(17.0f);
        
        TGPresentationPallete *pallete = [TGPresentation current].pallete;
        
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.2f];
        
        _dismissButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _dismissButton.frame = self.bounds;
        _dismissButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dismissButton.accessibilityLabel = TGLocalized(@"Common.Cancel");
        [_dismissButton addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_dismissButton];
        
        _panelView = [[UIView alloc] init];
        _panelView.backgroundColor = pallete.backgroundColor;
        _panelView.layer.cornerRadius = 12.0f;
        _panelView.clipsToBounds = true;
        [self addSubview:_panelView];
        
        UIImage *highlightImage = [self highlightImageWithColor:pallete.selectionColor];
        bool rightToLeft = TGIsRTL();
        NSUInteger index = 0;
        for (TGMessageSendMenuItem *item in items)
        {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.tag = (NSInteger)index;
            button.titleLabel.font = _font;
            button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
            button.contentHorizontalAlignment = rightToLeft ? UIControlContentHorizontalAlignmentRight : UIControlContentHorizontalAlignmentLeft;
            button.contentEdgeInsets = UIEdgeInsetsMake(0.0f, TGMessageSendMenuTextInset, 0.0f, TGMessageSendMenuTextInset);
            [button setTitle:item.title forState:UIControlStateNormal];
            [button setTitleColor:pallete.textColor forState:UIControlStateNormal];
            [button setBackgroundImage:highlightImage forState:UIControlStateHighlighted];
            [button addTarget:self action:@selector(itemPressed:) forControlEvents:UIControlEventTouchUpInside];
            [_panelView addSubview:button];
            [_itemButtons addObject:button];
            
            if (index != 0)
            {
                UIView *separatorView = [[UIView alloc] init];
                separatorView.backgroundColor = pallete.separatorColor;
                [_panelView addSubview:separatorView];
                [_separatorViews addObject:separatorView];
            }
            index++;
        }
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize size = self.bounds.size;
    CGFloat maxWidth = MAX(0.0f, size.width - TGMessageSendMenuMargin * 2.0f);
    CGFloat panelWidth = TGMessageSendMenuMinWidth;
    for (TGMessageSendMenuItem *item in _items)
    {
        CGFloat titleWidth = CGCeil([item.title sizeWithFont:_font].width) + TGMessageSendMenuTextInset * 2.0f;
        panelWidth = MAX(panelWidth, titleWidth);
    }
    panelWidth = MIN(panelWidth, maxWidth);
    CGFloat panelHeight = _items.count * TGMessageSendMenuRowHeight;
    
    CGFloat panelX = MAX(TGMessageSendMenuMargin, MIN(size.width - panelWidth - TGMessageSendMenuMargin, CGRectGetMaxX(_sourceRect) - panelWidth));
    CGFloat panelY = MAX(TGMessageSendMenuTopMargin, CGRectGetMinY(_sourceRect) - panelHeight - 6.0f);
    _panelView.frame = CGRectMake(CGFloor(panelX), CGFloor(panelY), panelWidth, panelHeight);
    
    NSUInteger index = 0;
    for (UIButton *button in _itemButtons)
    {
        button.frame = CGRectMake(0.0f, index * TGMessageSendMenuRowHeight, panelWidth, TGMessageSendMenuRowHeight);
        if (index != 0)
        {
            UIView *separatorView = _separatorViews[index - 1];
            separatorView.frame = CGRectMake(0.0f, index * TGMessageSendMenuRowHeight, panelWidth, TGScreenPixel);
        }
        index++;
    }
}

- (void)itemPressed:(UIButton *)button
{
    NSUInteger index = (NSUInteger)button.tag;
    if (index >= _items.count)
        return;
    TGMessageSendMenuItem *item = _items[index];
    void (^action)(void) = item.action;
    [self dismiss];
    if (action != nil)
        action();
}

- (void)dismiss
{
    self.userInteractionEnabled = false;
    if (iosMajorVersion() >= 4)
    {
        [UIView animateWithDuration:0.18 animations:^
        {
            self.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [self removeFromSuperview];
        }];
    }
    else
        [self removeFromSuperview];
}

@end
