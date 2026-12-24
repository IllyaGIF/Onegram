#import "TGOnegramAppIconCollectionItem.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGOnegramAppIcons.h"

static const CGFloat TGOnegramAppIconPreviewSide = 57.0f;
static const CGFloat TGOnegramAppIconRingInset = 4.0f;
static const CGFloat TGOnegramAppIconSpacing = 6.0f;
static const CGFloat TGOnegramAppIconHorizontalInset = 11.0f;
static const CGFloat TGOnegramAppIconVerticalInset = 10.0f;
static const CGFloat TGOnegramAppIconSide = 65.0f;

static CGFloat TGOnegramAppIconCornerRadius(void)
{
    return [TGPresentation classicThemeStyle] ? 10.0f : 13.0f;
}

static UIImage *TGOnegramAppIconRoundedImage(UIImage *image)
{
    if (image == nil)
        return nil;
    CGRect bounds = CGRectMake(0.0f, 0.0f, TGOnegramAppIconPreviewSide, TGOnegramAppIconPreviewSide);
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextBeginPath(context);
    OGPlatformAddRoundedRectPath(context, bounds, TGOnegramAppIconCornerRadius());
    CGContextClip(context);
    [image drawInRect:bounds];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

@interface TGOnegramAppIconScrollView : UIScrollView

@end

@implementation TGOnegramAppIconScrollView

- (BOOL)touchesShouldCancelInContentView:(UIView *)__unused view
{
    return true;
}

@end

@interface TGOnegramAppIconButton : UIControl
{
    UIView *_ringView;
    UIImageView *_imageView;
}

@property (nonatomic, strong, readonly) TGOnegramAppIcon *icon;

- (instancetype)initWithIcon:(TGOnegramAppIcon *)icon;
- (void)setRingColor:(UIColor *)color;

@end

@implementation TGOnegramAppIconButton

- (instancetype)initWithIcon:(TGOnegramAppIcon *)icon
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, TGOnegramAppIconSide, TGOnegramAppIconSide)];
    if (self != nil)
    {
        _icon = icon;

        _ringView = [[UIView alloc] initWithFrame:self.bounds];
        _ringView.userInteractionEnabled = false;
        _ringView.backgroundColor = [UIColor clearColor];
        _ringView.layer.cornerRadius = TGOnegramAppIconCornerRadius() + TGOnegramAppIconRingInset;
        _ringView.layer.borderWidth = 2.0f;
        _ringView.hidden = true;
        [self addSubview:_ringView];

        _imageView = [[UIImageView alloc] initWithFrame:CGRectInset(self.bounds, TGOnegramAppIconRingInset, TGOnegramAppIconRingInset)];
        _imageView.image = TGOnegramAppIconRoundedImage([icon previewImage]);
        [self addSubview:_imageView];

        self.isAccessibilityElement = true;
        self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@, %@", icon.year, icon.isDefault ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramSettings.AppIconDefaultFormat"), icon.source] : icon.source];
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)setRingColor:(UIColor *)color
{
    _ringView.layer.borderColor = color.CGColor;
}

- (void)setSelected:(BOOL)selected
{
    [super setSelected:selected];
    _ringView.hidden = !selected;
    self.accessibilityTraits = selected ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _imageView.alpha = highlighted ? 0.7f : 1.0f;
}

@end

@interface TGOnegramAppIconCollectionItemView : TGCollectionItemView
{
    TGOnegramAppIconScrollView *_scrollView;
    NSArray *_icons;
    NSMutableArray *_buttons;
    bool _scrolledToSelectedIcon;
}

@property (nonatomic, copy) void (^pressed)(TGOnegramAppIcon *icon);

- (void)setIcons:(NSArray *)icons;
- (void)setSelectedIdentifier:(NSString *)identifier;

@end

@implementation TGOnegramAppIconCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.separatorInset = 15.0f;
        _buttons = [[NSMutableArray alloc] init];
        _scrollView = [[TGOnegramAppIconScrollView alloc] init];
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.scrollsToTop = false;
        _scrollView.backgroundColor = [UIColor clearColor];
        [self addSubview:_scrollView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    for (TGOnegramAppIconButton *button in _buttons)
        [button setRingColor:presentation.pallete.collectionMenuAccentColor];
}

- (void)setIcons:(NSArray *)icons
{
    if (_icons == icons)
        return;
    _icons = icons;
    for (TGOnegramAppIconButton *button in _buttons)
        [button removeFromSuperview];
    [_buttons removeAllObjects];
    for (TGOnegramAppIcon *icon in icons)
    {
        TGOnegramAppIconButton *button = [[TGOnegramAppIconButton alloc] initWithIcon:icon];
        [button setRingColor:self.presentation.pallete.collectionMenuAccentColor];
        [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:button];
        [_buttons addObject:button];
    }
    _scrollView.contentOffset = CGPointZero;
    _scrolledToSelectedIcon = false;
    [self setNeedsLayout];
}

- (void)setSelectedIdentifier:(NSString *)identifier
{
    for (TGOnegramAppIconButton *button in _buttons)
        button.selected = [button.icon.identifier isEqualToString:identifier];
}

- (void)buttonPressed:(TGOnegramAppIconButton *)button
{
    if (_pressed != nil)
        _pressed(button.icon);
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect content = [self classicIOS6GroupedFrame];
    if (![TGPresentation classicThemeStyle])
    {
        content.origin.x += self.safeAreaInset.left;
        content.size.width = MAX(0.0f, content.size.width - self.safeAreaInset.left - self.safeAreaInset.right);
    }
    _scrollView.frame = content;

    CGFloat x = TGOnegramAppIconHorizontalInset;
    CGRect selectedFrame = CGRectNull;
    for (TGOnegramAppIconButton *button in _buttons)
    {
        button.frame = CGRectMake(x, TGOnegramAppIconVerticalInset, TGOnegramAppIconSide, TGOnegramAppIconSide);
        if (button.selected)
            selectedFrame = button.frame;
        x += TGOnegramAppIconSide + TGOnegramAppIconSpacing;
    }
    _scrollView.contentSize = CGSizeMake(x - TGOnegramAppIconSpacing + TGOnegramAppIconHorizontalInset, content.size.height);

    if (!_scrolledToSelectedIcon && content.size.width > 1.0f)
    {
        _scrolledToSelectedIcon = true;
        if (!CGRectIsNull(selectedFrame))
            [_scrollView scrollRectToVisible:CGRectInset(selectedFrame, -TGOnegramAppIconHorizontalInset, 0.0f) animated:false];
    }
}

@end

@implementation TGOnegramAppIconCollectionItem

- (instancetype)initWithIcons:(NSArray *)icons
{
    self = [super init];
    if (self != nil)
    {
        _icons = icons;
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGOnegramAppIconCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGOnegramAppIconSide + TGOnegramAppIconVerticalInset * 2.0f);
}

- (bool)scalesWithInterface
{
    return false;
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];

    TGOnegramAppIconCollectionItemView *itemView = (TGOnegramAppIconCollectionItemView *)view;
    itemView.pressed = _pressed;
    [itemView setIcons:_icons];
    [itemView setSelectedIdentifier:_selectedIdentifier];
}

- (void)unbindView
{
    ((TGOnegramAppIconCollectionItemView *)[self boundView]).pressed = nil;
    [super unbindView];
}

- (void)setSelectedIdentifier:(NSString *)selectedIdentifier
{
    _selectedIdentifier = selectedIdentifier;
    [(TGOnegramAppIconCollectionItemView *)[self boundView] setSelectedIdentifier:selectedIdentifier];
}

@end
