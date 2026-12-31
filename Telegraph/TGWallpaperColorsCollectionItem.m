#import "TGWallpaperColorsCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCollectionItemView.h"
#import "TGCollectionItemDescription.h"
#import "TGOnegramColorPreview.h"
#import "TGPresentation.h"

static const CGFloat TGWallpaperColorButtonSide = 44.0f;
static const CGFloat TGWallpaperColorSwatchSide = 32.0f;
static const CGFloat TGWallpaperColorRowHeight = 60.0f;

@interface TGWallpaperColorsCollectionItemView : TGCollectionItemView
{
    NSArray *_colorButtons;
    UIButton *_addButton;
    UIButton *_removeButton;
    NSArray *_colors;
    NSUInteger _selectedIndex;
    NSUInteger _maximumCount;
}

@property (nonatomic, weak) TGWallpaperColorsCollectionItem *item;

- (void)setColors:(NSArray *)colors selectedIndex:(NSUInteger)selectedIndex maximumCount:(NSUInteger)maximumCount;

@end

@implementation TGWallpaperColorsCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _addButton = [self buttonWithAction:@selector(addButtonPressed)];
        _addButton.accessibilityLabel = TGLocalized(@"OnegramGradient.AddColor");
        _removeButton = [self buttonWithAction:@selector(removeButtonPressed)];
        _removeButton.accessibilityLabel = TGLocalized(@"OnegramGradient.RemoveColor");
    }
    return self;
}

- (UIButton *)buttonWithAction:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self updateImages];
}

- (void)setColors:(NSArray *)colors selectedIndex:(NSUInteger)selectedIndex maximumCount:(NSUInteger)maximumCount
{
    _colors = colors;
    _selectedIndex = selectedIndex;
    _maximumCount = maximumCount;
    if (_colorButtons.count != colors.count)
    {
        [_colorButtons makeObjectsPerformSelector:@selector(removeFromSuperview)];
        NSMutableArray *buttons = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < colors.count; index++)
        {
            UIButton *button = [self buttonWithAction:@selector(colorButtonPressed:)];
            button.tag = (NSInteger)index;
            [buttons addObject:button];
        }
        _colorButtons = buttons;
        [self setNeedsLayout];
    }
    _addButton.hidden = colors.count >= maximumCount;
    _removeButton.hidden = colors.count < 2;
    [self updateImages];
}

- (UIImage *)swatchImageWithColor:(UIColor *)color selected:(bool)selected
{
    TGPresentationPallete *pallete = self.presentation.pallete;
    CGSize size = CGSizeMake(TGWallpaperColorButtonSide, TGWallpaperColorButtonSide);
    CGFloat swatchInset = (TGWallpaperColorButtonSide - TGWallpaperColorSwatchSide) / 2.0f;
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    [TGOnegramColorSwatchImage(color, TGWallpaperColorSwatchSide, pallete.collectionMenuSeparatorColor) drawInRect:CGRectMake(swatchInset, swatchInset, TGWallpaperColorSwatchSide, TGWallpaperColorSwatchSide)];
    if (selected)
    {
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetStrokeColorWithColor(context, pallete.collectionMenuAccentColor.CGColor);
        CGContextSetLineWidth(context, 2.0f);
        CGContextStrokeEllipseInRect(context, CGRectMake(2.0f, 2.0f, size.width - 4.0f, size.height - 4.0f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (UIImage *)signImageWithVerticalLine:(bool)hasVerticalLine
{
    CGFloat center = TGWallpaperColorButtonSide / 2.0f;
    CGFloat radius = 9.0f;
    CGFloat thickness = 2.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(TGWallpaperColorButtonSide, TGWallpaperColorButtonSide), false, 0.0f);
    [self.presentation.pallete.collectionMenuAccentColor setFill];
    UIRectFill(CGRectMake(center - radius, center - thickness / 2.0f, radius * 2.0f, thickness));
    if (hasVerticalLine)
        UIRectFill(CGRectMake(center - thickness / 2.0f, center - radius, thickness, radius * 2.0f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)updateImages
{
    if (self.presentation == nil)
        return;
    for (UIButton *button in _colorButtons)
    {
        NSUInteger index = (NSUInteger)button.tag;
        UIColor *color = UIColorRGB([_colors[index] unsignedIntValue]);
        [button setImage:[self swatchImageWithColor:color selected:index == _selectedIndex] forState:UIControlStateNormal];
        button.accessibilityLabel = TGOnegramColorHexString(color);
    }
    [_addButton setImage:[self signImageWithVerticalLine:true] forState:UIControlStateNormal];
    [_removeButton setImage:[self signImageWithVerticalLine:false] forState:UIControlStateNormal];
}

- (void)colorButtonPressed:(UIButton *)button
{
    TGWallpaperColorsCollectionItem *item = _item;
    if (item.colorPressed != nil)
        item.colorPressed((NSUInteger)button.tag);
}

- (void)addButtonPressed
{
    TGWallpaperColorsCollectionItem *item = _item;
    if (item.addPressed != nil)
        item.addPressed();
}

- (void)removeButtonPressed
{
    TGWallpaperColorsCollectionItem *item = _item;
    if (item.removePressed != nil)
        item.removePressed();
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    UIEdgeInsets contentInset = TGCollectionItemContentInset(self.safeAreaInset);
    CGFloat y = CGFloor((self.bounds.size.height - TGWallpaperColorButtonSide) / 2.0f);
    CGFloat x = 10.0f + contentInset.left;
    for (UIButton *button in _colorButtons)
    {
        button.frame = CGRectMake(x, y, TGWallpaperColorButtonSide, TGWallpaperColorButtonSide);
        x += TGWallpaperColorButtonSide + 4.0f;
    }
    _addButton.frame = CGRectMake(x, y, TGWallpaperColorButtonSide, TGWallpaperColorButtonSide);
    _removeButton.frame = CGRectMake(self.bounds.size.width - contentInset.right - 10.0f - TGWallpaperColorButtonSide, y, TGWallpaperColorButtonSide, TGWallpaperColorButtonSide);
}

@end

@interface TGWallpaperColorsCollectionItem ()
{
    NSArray *_colors;
    NSUInteger _selectedIndex;
    NSUInteger _maximumCount;
}

@end

@implementation TGWallpaperColorsCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWallpaperColorsCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGWallpaperColorRowHeight);
}

- (void)updateView:(TGWallpaperColorsCollectionItemView *)view
{
    [view setColors:_colors selectedIndex:_selectedIndex maximumCount:_maximumCount];
}

- (void)bindView:(TGWallpaperColorsCollectionItemView *)view
{
    [super bindView:view];
    view.item = self;
    [self updateView:view];
}

- (void)unbindView
{
    ((TGWallpaperColorsCollectionItemView *)[self boundView]).item = nil;
    [super unbindView];
}

- (void)setColors:(NSArray *)colors selectedIndex:(NSUInteger)selectedIndex maximumCount:(NSUInteger)maximumCount
{
    _colors = [colors copy];
    _selectedIndex = selectedIndex;
    _maximumCount = maximumCount;
    [self updateView:(TGWallpaperColorsCollectionItemView *)[self boundView]];
}

@end
