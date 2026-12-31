#import "TGGradientWallpaperController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppearanceController.h"
#import "TGAppearancePreviewCollectionItemView.h"
#import "TGCollectionMenuSection.h"
#import "TGHeaderCollectionItem.h"
#import "TGOnegramColorItems.h"
#import "TGOnegramSliderCollectionItem.h"
#import "TGOwnGradientWallpaper.h"
#import "TGPresentation.h"
#import "TGWallpaperColorsCollectionItem.h"

static const CGFloat TGGradientPreviewMaximumFraction = 0.4f;
static const CGFloat TGGradientMaterialSideInset = 16.0f;
static const CGFloat TGGradientMaterialTopInset = 8.0f;
static const CGFloat TGGradientMaterialCornerRadius = 24.0f;
static const NSInteger TGGradientMaximumAngle = 360;
static const NSInteger TGGradientMaximumDimming = 90;
static const NSInteger TGGradientSliderStep = 5;

@interface TGGradientWallpaperController ()
{
    void (^_completion)(TGOwnGradientWallpaperInfo *wallpaper);
    bool _presentedModally;
    
    NSMutableArray *_colors;
    NSUInteger _selectedIndex;
    CGFloat _hue;
    CGFloat _saturation;
    CGFloat _brightness;
    
    TGWallpaperColorsCollectionItem *_colorsItem;
    TGOnegramColorSwatchesItem *_swatchesItem;
    NSArray *_colorSliderItems;
    TGOnegramSliderCollectionItem *_angleItem;
    TGOnegramSliderCollectionItem *_blurItem;
    TGOnegramSliderCollectionItem *_dimmingItem;
    TGCollectionMenuSection *_transitionSection;
    
    UIView *_previewContainerView;
    TGAppearancePreviewCollectionItemView *_previewView;
    bool _previewUpdateScheduled;
}

@end

@implementation TGGradientWallpaperController

+ (void)presentFromController:(UIViewController *)controller completion:(void (^)(TGOwnGradientWallpaperInfo *wallpaper))completion
{
    TGGradientWallpaperController *gradientController = [[TGGradientWallpaperController alloc] initWithWallpaper:nil completion:completion];
    gradientController.presentation = TGPresentation.current;
    [gradientController prepareForModalPresentation];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[gradientController]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [controller presentViewController:navigationController animated:true completion:nil];
}

- (instancetype)initWithWallpaper:(TGOwnGradientWallpaperInfo *)wallpaper completion:(void (^)(TGOwnGradientWallpaperInfo *wallpaper))completion
{
    self = [super init];
    if (self != nil)
    {
        _completion = [completion copy];
        if (wallpaper == nil)
        {
            NSArray *recentWallpapers = [TGOwnGradientWallpaperInfo recentWallpapers];
            wallpaper = recentWallpapers.count != 0 ? recentWallpapers[0] : [TGOwnGradientWallpaperInfo defaultWallpaper];
        }
        _colors = [[NSMutableArray alloc] initWithArray:wallpaper.colors];
        
        [self setTitleText:TGLocalized(@"WallpaperColors.Title")];
        [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Wallpaper.Set") style:UIBarButtonItemStyleDone target:self action:@selector(setPressed)]];
        
        [self addColorSection];
        [self addEffectSectionsWithWallpaper:wallpaper];
        [self selectColorAtIndex:0];
    }
    return self;
}

- (void)prepareForModalPresentation
{
    _presentedModally = true;
    [self setLeftBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
}

- (void)addColorSection
{
    __weak TGGradientWallpaperController *weakSelf = self;
    _colorsItem = [[TGWallpaperColorsCollectionItem alloc] init];
    _colorsItem.colorPressed = ^(NSUInteger index)
    {
        [weakSelf selectColorAtIndex:index];
    };
    _colorsItem.addPressed = ^
    {
        [weakSelf addColor];
    };
    _colorsItem.removePressed = ^
    {
        [weakSelf removeSelectedColor];
    };
    
    _swatchesItem = [[TGOnegramColorSwatchesItem alloc] init];
    _swatchesItem.colorSelected = ^(uint32_t rgb)
    {
        [weakSelf pickColor:rgb];
    };
    
    NSArray *titles = @[TGLocalized(@"OnegramColors.Hue"), TGLocalized(@"OnegramColors.Saturation"), TGLocalized(@"OnegramColors.Brightness")];
    NSMutableArray *sliderItems = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < titles.count; index++)
    {
        TGOnegramColorSliderKind kind = (TGOnegramColorSliderKind)index;
        TGOnegramColorSliderItem *item = [[TGOnegramColorSliderItem alloc] init];
        item.kind = kind;
        item.title = titles[index];
        item.valueChanged = ^(CGFloat value, __unused bool finished)
        {
            [weakSelf setValue:value ofColorSlider:kind];
        };
        [sliderItems addObject:item];
    }
    _colorSliderItems = sliderItems;
    
    NSMutableArray *items = [[NSMutableArray alloc] initWithObjects:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"WallpaperPreview.WallpaperColors")], _colorsItem, _swatchesItem, nil];
    [items addObjectsFromArray:sliderItems];
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    UIEdgeInsets insets = section.insets;
    insets.top = 16.0f;
    section.insets = insets;
    [self.menuSections addSection:section];
}

- (TGOnegramSliderCollectionItem *)effectItemWithTitle:(NSString *)title maximumValue:(NSInteger)maximumValue value:(NSInteger)value format:(NSString *)format
{
    TGOnegramSliderCollectionItem *item = [[TGOnegramSliderCollectionItem alloc] initWithTitle:title minimumValue:0 maximumValue:maximumValue value:value];
    item.step = TGGradientSliderStep;
    item.valueFormatter = ^NSString *(NSInteger currentValue)
    {
        return [[NSString alloc] initWithFormat:format, (int)currentValue];
    };
    __weak TGGradientWallpaperController *weakSelf = self;
    item.valueChanged = ^(__unused NSInteger currentValue)
    {
        [weakSelf schedulePreviewUpdate];
    };
    return item;
}

- (void)addEffectSectionsWithWallpaper:(TGOwnGradientWallpaperInfo *)wallpaper
{
    _angleItem = [self effectItemWithTitle:TGLocalized(@"OnegramGradient.Angle") maximumValue:TGGradientMaximumAngle value:wallpaper.angle format:@"%d°"];
    _blurItem = [self effectItemWithTitle:TGLocalized(@"OnegramGradient.Blur") maximumValue:100 value:wallpaper.blur format:@"%d%%"];
    _dimmingItem = [self effectItemWithTitle:TGLocalized(@"OnegramGradient.Dimming") maximumValue:TGGradientMaximumDimming value:wallpaper.dimming format:@"%d%%"];
    _transitionSection = [[TGCollectionMenuSection alloc] initWithItems:@[_angleItem, _blurItem]];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_dimmingItem]]];
    [self updateTransitionSection];
}

- (void)updateTransitionSection
{
    bool visible = _colors.count > 1;
    NSUInteger index = [self.menuSections.sections indexOfObject:_transitionSection];
    if (visible == (index != NSNotFound))
        return;
    if (visible)
        [self.menuSections addSection:_transitionSection];
    else
        [self.menuSections deleteSection:index];
    [self.collectionView reloadData];
}

#pragma mark -

- (void)loadView
{
    [super loadView];
    
    _previewContainerView = [[UIView alloc] init];
    _previewContainerView.clipsToBounds = true;
    _previewView = [[TGAppearancePreviewCollectionItemView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.bounds.size.width, 1.0f)];
    [_previewView setItemPosition:TGCollectionItemViewPositionFirstInBlock | TGCollectionItemViewPositionLastInBlock];
    __weak TGGradientWallpaperController *weakSelf = self;
    _previewView.contentHeightChanged = ^
    {
        [weakSelf layoutPreview];
    };
    [_previewContainerView addSubview:_previewView];
    [self.view addSubview:_previewContainerView];
    [self updatePreviewPresentation];
    [self layoutPreview];
    [self updatePreview];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    if (_previewView != nil)
        [self updatePreviewPresentation];
}

- (void)updatePreviewPresentation
{
    _previewContainerView.layer.cornerRadius = [TGPresentation materialStyle] ? TGGradientMaterialCornerRadius : 0.0f;
    _previewContainerView.backgroundColor = self.presentation.pallete.collectionMenuBackgroundColor;
    _previewView.presentation = self.presentation;
    _previewView.messages = [TGAppearanceController previewMessages];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutPreview];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutPreview];
}

- (void)layoutPreview
{
    if (_previewView == nil)
        return;
    
    CGSize viewSize = self.view.bounds.size;
    bool materialStyle = [TGPresentation materialStyle];
    UIEdgeInsets safeAreaInset = self.controllerSafeAreaInset;
    CGFloat topInset = materialStyle ? TGGradientMaterialTopInset : 0.0f;
    CGFloat top = self.controllerCleanInset.top + topInset;
    CGFloat left = materialStyle ? TGGradientMaterialSideInset + safeAreaInset.left : 0.0f;
    CGFloat width = materialStyle ? viewSize.width - TGGradientMaterialSideInset * 2.0f - safeAreaInset.left - safeAreaInset.right : viewSize.width;
    _previewView.safeAreaInset = materialStyle ? UIEdgeInsetsZero : safeAreaInset;
    CGFloat contentHeight = _previewView.contentHeight;
    CGFloat visibleHeight = CGFloor(MIN(contentHeight, (viewSize.height - top) * TGGradientPreviewMaximumFraction));
    CGSize previousSize = _previewView.frame.size;
    _previewContainerView.frame = CGRectMake(left, top, width, visibleHeight);
    _previewView.frame = CGRectMake(0.0f, visibleHeight - contentHeight, width, contentHeight);
    if (!CGSizeEqualToSize(previousSize, _previewView.frame.size))
        [self schedulePreviewUpdate];
    
    UIEdgeInsets tableInset = UIEdgeInsetsMake(visibleHeight + topInset, 0.0f, 0.0f, 0.0f);
    if (fabs(self.explicitTableInset.top - tableInset.top) > FLT_EPSILON)
        [self setExplicitTableInset:tableInset scrollIndicatorInset:tableInset];
}

- (TGOwnGradientWallpaperInfo *)currentWallpaper
{
    return [[TGOwnGradientWallpaperInfo alloc] initWithColors:_colors angle:(int32_t)_angleItem.value blur:(int32_t)_blurItem.value dimming:(int32_t)_dimmingItem.value];
}

- (void)schedulePreviewUpdate
{
    if (_previewUpdateScheduled)
        return;
    _previewUpdateScheduled = true;
    __weak TGGradientWallpaperController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGGradientWallpaperController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_previewUpdateScheduled = false;
        [strongSelf updatePreview];
    });
}

- (void)updatePreview
{
    _previewView.wallpaperImage = [[self currentWallpaper] imageWithSize:_previewView.bounds.size];
}

#pragma mark -

- (void)reloadColors
{
    [_colorsItem setColors:_colors selectedIndex:_selectedIndex maximumCount:TGOwnGradientMaximumColorCount];
    _swatchesItem.selectedColor = [_colors[_selectedIndex] unsignedIntValue];
    for (TGOnegramColorSliderItem *item in _colorSliderItems)
        [item setHue:_hue saturation:_saturation brightness:_brightness];
    [self schedulePreviewUpdate];
}

- (void)selectColorAtIndex:(NSUInteger)index
{
    _selectedIndex = index;
    TGOnegramColorGetHSB(UIColorRGB([_colors[index] unsignedIntValue]), &_hue, &_saturation, &_brightness);
    [self reloadColors];
}

- (void)pickColor:(uint32_t)rgb
{
    _colors[_selectedIndex] = @(rgb & 0xffffff);
    [self selectColorAtIndex:_selectedIndex];
}

- (void)setValue:(CGFloat)value ofColorSlider:(TGOnegramColorSliderKind)kind
{
    if (kind == TGOnegramColorSliderHue)
        _hue = value;
    else if (kind == TGOnegramColorSliderSaturation)
        _saturation = value;
    else
        _brightness = value;
    UIColor *color = [UIColor colorWithHue:_hue saturation:_saturation brightness:_brightness alpha:1.0f];
    _colors[_selectedIndex] = @(TGColorHexCode(color) & 0xffffff);
    [self reloadColors];
}

- (void)addColor
{
    if (_colors.count >= TGOwnGradientMaximumColorCount)
        return;
    [_colors addObject:_colors[_selectedIndex]];
    [self updateTransitionSection];
    [self selectColorAtIndex:_colors.count - 1];
}

- (void)removeSelectedColor
{
    if (_colors.count < 2)
        return;
    [_colors removeObjectAtIndex:_selectedIndex];
    [self updateTransitionSection];
    [self selectColorAtIndex:MIN(_selectedIndex, _colors.count - 1)];
}

#pragma mark -

- (void)cancelPressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)setPressed
{
    TGOwnGradientWallpaperInfo *wallpaper = [self currentWallpaper];
    [TGOwnGradientWallpaperInfo addRecentWallpaper:wallpaper];
    if (_presentedModally)
        [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
    if (_completion != nil)
        _completion(wallpaper);
}

@end
