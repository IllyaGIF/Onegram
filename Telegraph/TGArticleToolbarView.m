#import "TGArticleToolbarView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const CGFloat TGArticleToolbarHeight = 44.0f;
static const CGFloat TGArticleToolbarButtonWidth = 42.0f;
static const CGFloat TGArticleToolbarIconSide = 24.0f;

@interface TGArticleToolbarView ()
{
    TGPresentation *_presentation;
    UIScrollView *_scrollView;
    UIView *_separatorView;
    NSArray *_buttons;
}

@end

@implementation TGArticleToolbarView

+ (CGFloat)preferredHeight
{
    return TGArticleToolbarHeight;
}

+ (NSArray *)availableItems
{
    NSMutableArray *items = [[NSMutableArray alloc] initWithArray:@[@(TGArticleToolbarItemUndo), @(TGArticleToolbarItemRedo), @(TGArticleToolbarItemHeading), @(TGArticleToolbarItemList), @(TGArticleToolbarItemTable), @(TGArticleToolbarItemMedia), @(TGArticleToolbarItemFormula)]];
    if (iosMajorVersion() >= 6)
        [items addObjectsFromArray:@[@(TGArticleToolbarItemBold), @(TGArticleToolbarItemItalic), @(TGArticleToolbarItemUnderline), @(TGArticleToolbarItemStrike), @(TGArticleToolbarItemSpoiler)]];
    [items addObjectsFromArray:@[@(TGArticleToolbarItemLink), @(TGArticleToolbarItemDivider), @(TGArticleToolbarItemDelete)]];
    return items;
}

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _presentation = presentation;
        TGPresentationPallete *pallete = presentation.pallete;
        self.backgroundColor = pallete.barBackgroundColor;

        _scrollView = [[UIScrollView alloc] init];
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.scrollsToTop = false;
        [self addSubview:_scrollView];

        _separatorView = [[UIView alloc] init];
        _separatorView.backgroundColor = pallete.barSeparatorColor;
        [self addSubview:_separatorView];

        NSMutableArray *buttons = [[NSMutableArray alloc] init];
        for (NSNumber *item in [TGArticleToolbarView availableItems])
        {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.tag = [item integerValue];
            [button setImage:[self imageForItem:(TGArticleToolbarItem)button.tag color:pallete.navigationButtonColor] forState:UIControlStateNormal];
            [button setImage:[self imageForItem:(TGArticleToolbarItem)button.tag color:pallete.navigationDisabledButtonColor] forState:UIControlStateDisabled];
            button.accessibilityLabel = [self titleForItem:(TGArticleToolbarItem)button.tag];
            [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
            [_scrollView addSubview:button];
            [buttons addObject:button];
        }
        _buttons = buttons;
    }
    return self;
}

- (void)buttonPressed:(UIButton *)button
{
    if (self.itemPressed != nil)
        self.itemPressed((TGArticleToolbarItem)button.tag);
}

- (void)setItem:(TGArticleToolbarItem)item enabled:(bool)enabled selected:(bool)selected
{
    for (UIButton *button in _buttons)
    {
        if (button.tag != (NSInteger)item)
            continue;
        button.enabled = enabled;
        button.backgroundColor = selected ? [_presentation.pallete.navigationButtonColor colorWithAlphaComponent:0.15f] : [UIColor clearColor];
        button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0) | (enabled ? 0 : UIAccessibilityTraitNotEnabled);
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _scrollView.frame = CGRectMake(0.0f, 0.0f, size.width, TGArticleToolbarHeight);
    _separatorView.frame = CGRectMake(0.0f, 0.0f, size.width, TGScreenPixel);
    CGFloat buttonWidth = MAX(TGArticleToolbarButtonWidth, CGFloor(size.width / _buttons.count));
    CGFloat offset = 0.0f;
    for (UIButton *button in _buttons)
    {
        button.frame = CGRectMake(offset, 4.0f, buttonWidth, TGArticleToolbarHeight - 8.0f);
        button.layer.cornerRadius = 6.0f;
        offset += buttonWidth;
    }
    _scrollView.contentSize = CGSizeMake(offset, TGArticleToolbarHeight);
}

- (NSString *)titleForItem:(TGArticleToolbarItem)item
{
    switch (item)
    {
        case TGArticleToolbarItemUndo:
            return TGLocalized(@"ArticleEditor.Undo");
        case TGArticleToolbarItemRedo:
            return TGLocalized(@"ArticleEditor.Redo");
        case TGArticleToolbarItemHeading:
            return TGLocalized(@"RichText.MenuHeading");
        case TGArticleToolbarItemList:
            return TGLocalized(@"RichText.Menu.List.Bullet");
        case TGArticleToolbarItemTable:
            return TGLocalized(@"ArticleEditor.Table");
        case TGArticleToolbarItemMedia:
            return TGLocalized(@"RichText.AddMediaTitle");
        case TGArticleToolbarItemFormula:
            return TGLocalized(@"RichText.MenuFormula");
        case TGArticleToolbarItemBold:
            return TGLocalized(@"ArticleEditor.Bold");
        case TGArticleToolbarItemItalic:
            return TGLocalized(@"ArticleEditor.Italic");
        case TGArticleToolbarItemUnderline:
            return TGLocalized(@"OnegramFormat.Underline");
        case TGArticleToolbarItemStrike:
            return TGLocalized(@"OnegramFormat.Strikethrough");
        case TGArticleToolbarItemSpoiler:
            return TGLocalized(@"OnegramFormat.Spoiler");
        case TGArticleToolbarItemLink:
            return TGLocalized(@"RichText.LinkTitle");
        case TGArticleToolbarItemDivider:
            return TGLocalized(@"ArticleEditor.Divider");
        case TGArticleToolbarItemDelete:
            return TGLocalized(@"Common.Delete");
    }
    return nil;
}

- (void)drawLetter:(NSString *)letter font:(UIFont *)font
{
    CGSize size = [letter sizeWithFont:font];
    [letter drawAtPoint:CGPointMake(CGFloor((TGArticleToolbarIconSide - size.width) / 2.0f), CGFloor((TGArticleToolbarIconSide - size.height) / 2.0f)) withFont:font];
}

- (void)strokeLineInContext:(CGContextRef)context fromX:(CGFloat)fromX y:(CGFloat)fromY toX:(CGFloat)toX y:(CGFloat)toY
{
    CGContextMoveToPoint(context, fromX, fromY);
    CGContextAddLineToPoint(context, toX, toY);
    CGContextStrokePath(context);
}

- (UIImage *)imageForItem:(TGArticleToolbarItem)item color:(UIColor *)color
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(TGArticleToolbarIconSide, TGArticleToolbarIconSide), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.7f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);

    switch (item)
    {
        case TGArticleToolbarItemUndo:
        case TGArticleToolbarItemRedo:
        {
            if (item == TGArticleToolbarItemRedo)
            {
                CGContextTranslateCTM(context, TGArticleToolbarIconSide, 0.0f);
                CGContextScaleCTM(context, -1.0f, 1.0f);
            }
            CGContextMoveToPoint(context, 9.0f, 4.5f);
            CGContextAddLineToPoint(context, 4.5f, 9.0f);
            CGContextAddLineToPoint(context, 9.0f, 13.5f);
            CGContextStrokePath(context);
            CGContextMoveToPoint(context, 5.0f, 9.0f);
            CGContextAddLineToPoint(context, 14.0f, 9.0f);
            CGContextAddArc(context, 14.0f, 14.0f, 5.0f, (CGFloat)-M_PI_2, (CGFloat)M_PI_2, 0);
            CGContextAddLineToPoint(context, 9.0f, 19.0f);
            CGContextStrokePath(context);
            break;
        }
        case TGArticleToolbarItemHeading:
            [self drawLetter:@"H" font:TGBoldSystemFontOfSize(19.0f)];
            break;
        case TGArticleToolbarItemList:
            for (NSInteger row = 0; row < 3; row++)
            {
                CGFloat y = 6.0f + 6.0f * row;
                CGContextFillEllipseInRect(context, CGRectMake(3.0f, y - 1.5f, 3.0f, 3.0f));
                [self strokeLineInContext:context fromX:9.5f y:y toX:20.5f y:y];
            }
            break;
        case TGArticleToolbarItemTable:
            CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.0f, 4.0f, 18.0f, 16.0f) cornerRadius:3.0f].CGPath);
            CGContextStrokePath(context);
            [self strokeLineInContext:context fromX:3.0f y:9.5f toX:21.0f y:9.5f];
            [self strokeLineInContext:context fromX:3.0f y:14.8f toX:21.0f y:14.8f];
            [self strokeLineInContext:context fromX:12.0f y:9.5f toX:12.0f y:20.0f];
            break;
        case TGArticleToolbarItemMedia:
            CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.0f, 4.0f, 18.0f, 16.0f) cornerRadius:3.0f].CGPath);
            CGContextStrokePath(context);
            CGContextFillEllipseInRect(context, CGRectMake(6.5f, 7.0f, 3.5f, 3.5f));
            CGContextMoveToPoint(context, 4.0f, 18.0f);
            CGContextAddLineToPoint(context, 9.0f, 13.0f);
            CGContextAddLineToPoint(context, 12.0f, 16.0f);
            CGContextAddLineToPoint(context, 16.0f, 11.0f);
            CGContextAddLineToPoint(context, 20.5f, 16.0f);
            CGContextStrokePath(context);
            break;
        case TGArticleToolbarItemFormula:
            CGContextMoveToPoint(context, 3.0f, 13.0f);
            CGContextAddLineToPoint(context, 5.5f, 12.0f);
            CGContextAddLineToPoint(context, 8.5f, 19.5f);
            CGContextAddLineToPoint(context, 12.0f, 4.5f);
            CGContextAddLineToPoint(context, 21.0f, 4.5f);
            CGContextStrokePath(context);
            [self strokeLineInContext:context fromX:13.5f y:10.0f toX:19.5f y:18.0f];
            [self strokeLineInContext:context fromX:19.5f y:10.0f toX:13.5f y:18.0f];
            break;
        case TGArticleToolbarItemBold:
            [self drawLetter:@"B" font:TGBoldSystemFontOfSize(19.0f)];
            break;
        case TGArticleToolbarItemItalic:
            [self drawLetter:@"I" font:[UIFont fontWithName:@"Georgia-Italic" size:20.0f] ?: TGItalicSystemFontOfSize(19.0f)];
            break;
        case TGArticleToolbarItemUnderline:
            [self drawLetter:@"U" font:TGSystemFontOfSize(18.0f)];
            [self strokeLineInContext:context fromX:5.0f y:21.5f toX:19.0f y:21.5f];
            break;
        case TGArticleToolbarItemStrike:
            [self drawLetter:@"S" font:TGSystemFontOfSize(19.0f)];
            [self strokeLineInContext:context fromX:4.0f y:12.0f toX:20.0f y:12.0f];
            break;
        case TGArticleToolbarItemSpoiler:
            for (NSInteger row = 0; row < 4; row++)
            {
                for (NSInteger column = 0; column < 5; column++)
                    CGContextFillEllipseInRect(context, CGRectMake(3.0f + 4.0f * column + (row % 2) * 1.5f, 5.0f + 4.0f * row, 2.0f, 2.0f));
            }
            break;
        case TGArticleToolbarItemLink:
            CGContextTranslateCTM(context, 12.0f, 12.0f);
            CGContextRotateCTM(context, (CGFloat)-M_PI_4);
            CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-10.0f, -3.5f, 10.0f, 7.0f) cornerRadius:3.5f].CGPath);
            CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, -3.5f, 10.0f, 7.0f) cornerRadius:3.5f].CGPath);
            CGContextStrokePath(context);
            [self strokeLineInContext:context fromX:-4.0f y:0.0f toX:4.0f y:0.0f];
            break;
        case TGArticleToolbarItemDivider:
            [self strokeLineInContext:context fromX:3.0f y:12.0f toX:21.0f y:12.0f];
            [self strokeLineInContext:context fromX:7.0f y:6.0f toX:17.0f y:6.0f];
            [self strokeLineInContext:context fromX:7.0f y:18.0f toX:17.0f y:18.0f];
            break;
        case TGArticleToolbarItemDelete:
            [self strokeLineInContext:context fromX:4.0f y:6.5f toX:20.0f y:6.5f];
            [self strokeLineInContext:context fromX:9.5f y:3.5f toX:14.5f y:3.5f];
            CGContextMoveToPoint(context, 6.0f, 6.5f);
            CGContextAddLineToPoint(context, 7.0f, 20.5f);
            CGContextAddLineToPoint(context, 17.0f, 20.5f);
            CGContextAddLineToPoint(context, 18.0f, 6.5f);
            CGContextStrokePath(context);
            break;
    }

    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@end
