#import "TGMaterialColorsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

#import "TGAppearanceAutoNightController.h"
#import "TGAppearanceController.h"
#import "TGAppearancePreviewCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGCollectionMenuSection.h"
#import "TGCommentCollectionItem.h"
#import "TGDatabase.h"
#import "TGDefaultPresentationPallete.h"
#import "TGHeaderCollectionItem.h"
#import "TGMaterialColorChoicesItem.h"
#import "TGMaterialColors.h"
#import "TGMaterialImageSource.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGNightPresentationPallete.h"
#import "TGOnegramChatWallpapers.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGTelegraph.h"
#import "TGVariantCollectionItem.h"
#import "TGWallpaperManager.h"

typedef enum {
    TGMaterialColorsSourceWallpaper,
    TGMaterialColorsSourceAvatar,
    TGMaterialColorsSourceTrack,
    TGMaterialColorsSourcePhoto
} TGMaterialColorsSource;

static const CGFloat TGMaterialColorsSourceRadius = 16.0f;
static const CGFloat TGMaterialColorsSampleSide = 160.0f;
static const NSInteger TGMaterialColorsNothingSelected = -1;

static UIImage *TGMaterialColorsRoundedImage(UIImage *image, UIColor *backgroundColor)
{
    CGFloat side = [TGMaterialColorChoicesItem imageSide];
    return OGPlatformRenderImage(CGSizeMake(side, side), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        CGContextBeginPath(context);
        OGPlatformAddRoundedRectPath(context, CGRectMake(0.0f, 0.0f, side, side), TGMaterialColorsSourceRadius);
        CGContextClip(context);
        CGContextSetFillColorWithColor(context, backgroundColor.CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, side, side));
        CGSize imageSize = image.size;
        if (imageSize.width < 1.0f || imageSize.height < 1.0f)
            return;
        CGFloat scale = MAX(side / imageSize.width, side / imageSize.height);
        CGSize fittedSize = CGSizeMake(imageSize.width * scale, imageSize.height * scale);
        OGPlatformDrawImageInRect(context, image, CGRectMake((side - fittedSize.width) * 0.5f, (side - fittedSize.height) * 0.5f, fittedSize.width, fittedSize.height));
    });
}

static UIImage *TGMaterialColorsPlusImage(UIColor *backgroundColor, UIColor *color)
{
    CGFloat side = [TGMaterialColorChoicesItem imageSide];
    return OGPlatformRenderImage(CGSizeMake(side, side), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        CGContextSetFillColorWithColor(context, backgroundColor.CGColor);
        CGContextBeginPath(context);
        OGPlatformAddRoundedRectPath(context, CGRectMake(0.0f, 0.0f, side, side), TGMaterialColorsSourceRadius);
        CGContextFillPath(context);
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillRect(context, CGRectMake(side * 0.5f - 8.0f, side * 0.5f - 1.0f, 16.0f, 2.0f));
        CGContextFillRect(context, CGRectMake(side * 0.5f - 1.0f, side * 0.5f - 8.0f, 2.0f, 16.0f));
    });
}

static UIImage *TGMaterialColorsSwatchImage(NSArray *colors)
{
    CGFloat side = [TGMaterialColorChoicesItem imageSide];
    return OGPlatformRenderImage(CGSizeMake(side, side), OGPlatformScreenScale(), NO, ^(CGContextRef context)
    {
        if (colors.count < 3)
            return;
        CGContextAddEllipseInRect(context, CGRectMake(0.0f, 0.0f, side, side));
        CGContextClip(context);
        CGContextSetFillColorWithColor(context, ((UIColor *)colors[0]).CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, side, side * 0.5f));
        CGContextSetFillColorWithColor(context, ((UIColor *)colors[1]).CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, side * 0.5f, side * 0.5f, side * 0.5f));
        CGContextSetFillColorWithColor(context, ((UIColor *)colors[2]).CGColor);
        CGContextFillRect(context, CGRectMake(side * 0.5f, side * 0.5f, side * 0.5f, side * 0.5f));
    });
}

@interface TGMaterialColorsController ()
{
    TGAppearancePreviewCollectionItem *_previewItem;
    TGMaterialColorChoicesItem *_sourcesItem;
    TGMaterialColorChoicesItem *_palettesItem;
    TGButtonCollectionItem *_applyItem;
    TGButtonCollectionItem *_disableItem;
    TGCheckCollectionItem *_dayItem;
    TGCheckCollectionItem *_nightItem;
    TGVariantCollectionItem *_autoNightItem;
    TGCollectionMenuSection *_paletteSection;

    NSMutableDictionary *_sourceImages;
    NSArray *_visibleSources;
    NSInteger _selectedSource;
    NSArray *_seeds;
    UIColor *_selectedSeed;
    NSUInteger _seedGeneration;

    id _avatarRequest;
    SMetaDisposable *_trackDisposable;
    SMetaDisposable *_autoNightDisposable;
}

@end

@implementation TGMaterialColorsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"OnegramMaterialColors.Title")];

        __weak TGMaterialColorsController *weakSelf = self;
        _sourceImages = [[NSMutableDictionary alloc] init];
        _trackDisposable = [[SMetaDisposable alloc] init];
        _autoNightDisposable = [[SMetaDisposable alloc] init];
        _selectedSource = TGMaterialColorsNothingSelected;
        _selectedSeed = [TGMaterialColors enabled] ? [TGMaterialColors seedColor] : nil;

        _previewItem = [[TGAppearancePreviewCollectionItem alloc] init];
        _previewItem.messages = [TGAppearanceController previewMessages];
        _previewItem.heightChanged = ^
        {
            __strong TGMaterialColorsController *strongSelf = weakSelf;
            [strongSelf.collectionLayout invalidateLayout];
        };
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_previewItem]]];

        _sourcesItem = [[TGMaterialColorChoicesItem alloc] init];
        _sourcesItem.choicePressed = ^(NSUInteger index)
        {
            __strong TGMaterialColorsController *strongSelf = weakSelf;
            [strongSelf sourcePressedAtIndex:index];
        };
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Picture")],
            _sourcesItem
        ]]];

        _palettesItem = [[TGMaterialColorChoicesItem alloc] init];
        _palettesItem.choicePressed = ^(NSUInteger index)
        {
            __strong TGMaterialColorsController *strongSelf = weakSelf;
            [strongSelf palettePressedAtIndex:index];
        };
        _applyItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Apply") action:@selector(applyPressed)];
        _applyItem.deselectAutomatically = true;
        _disableItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Disable") action:@selector(disablePressed)];
        _disableItem.deselectAutomatically = true;
        _paletteSection = [[TGCollectionMenuSection alloc] initWithItems:[self paletteSectionItems]];
        [self.menuSections addSection:_paletteSection];

        _dayItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Day") action:@selector(dayPressed)];
        _nightItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Night") action:@selector(nightPressed)];
        _autoNightItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"Appearance.AutoNightTheme") variant:nil action:@selector(autoNightPressed)];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Appearance")],
            _dayItem,
            _nightItem,
            _autoNightItem
        ]]];

        [_autoNightDisposable setDisposable:[[[TGPresentation autoNightPreferences] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPresentationAutoNightPreferences *preferences)
        {
            __strong TGMaterialColorsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_autoNightItem.variant = TGLocalized(preferences.mode == TGPresentationAutoNightModeDisabled ? @"OnegramMaterialColors.AutoOff" : @"OnegramMaterialColors.AutoOn");
        }]];
        [self updateAppearanceSelection];
        [self loadSourceImages];
    }
    return self;
}

- (void)dealloc
{
    [[TGMaterialImageSource sharedSource] materialCancelImageRequest:_avatarRequest];
    [_trackDisposable dispose];
    [_autoNightDisposable dispose];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self updateSources];
    [self updatePalettes];
    [self updatePreview];
    [self updateAppearanceSelection];
}

#pragma mark - Sources

- (void)loadSourceImages
{
    UIImage *wallpaper = [TGPresentationPallete hasWallpaper] ? [[TGWallpaperManager instance] currentWallpaperImage] : nil;
    if (wallpaper != nil)
        [self setImage:wallpaper forSource:TGMaterialColorsSourceWallpaper];

    __weak TGMaterialColorsController *weakSelf = self;
    TGUser *user = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
    NSString *avatarUri = user.photoFullUrlBig.length != 0 ? user.photoFullUrlBig : user.photoFullUrlSmall;
    if (avatarUri.length != 0)
    {
        _avatarRequest = [[TGMaterialImageSource sharedSource] materialImageForUri:avatarUri size:CGSizeMake(TGMaterialColorsSampleSide, TGMaterialColorsSampleSide) completion:^(UIImage *image)
        {
            __strong TGMaterialColorsController *strongSelf = weakSelf;
            [strongSelf setImage:image forSource:TGMaterialColorsSourceAvatar];
        }];
    }

    SSignal *artwork = [[[TGTelegraphInstance.musicPlayer playingStatus] take:1] mapToSignal:^SSignal *(TGMusicPlayerStatus *status)
    {
        if (status.item == nil)
            return [SSignal single:nil];
        return [[TGMusicPlayerItemSignals albumArtForItem:status.item thumbnail:true] catch:^SSignal *(__unused id error)
        {
            return [SSignal single:nil];
        }];
    }];
    [_trackDisposable setDisposable:[[artwork deliverOn:[SQueue mainQueue]] startWithNext:^(id image)
    {
        __strong TGMaterialColorsController *strongSelf = weakSelf;
        if ([image isKindOfClass:[UIImage class]])
            [strongSelf setImage:image forSource:TGMaterialColorsSourceTrack];
    }]];

    [self updateSources];
    if (_selectedSource == TGMaterialColorsNothingSelected && _sourceImages.count != 0)
        [self selectSource:(TGMaterialColorsSource)[[[_sourceImages allKeys] sortedArrayUsingSelector:@selector(compare:)][0] integerValue]];
}

- (void)setImage:(UIImage *)image forSource:(TGMaterialColorsSource)source
{
    if (image == nil)
        return;
    _sourceImages[@(source)] = image;
    [self updateSources];
    if (_selectedSource == TGMaterialColorsNothingSelected)
        [self selectSource:source];
}

- (NSString *)titleForSource:(TGMaterialColorsSource)source
{
    switch (source)
    {
        case TGMaterialColorsSourceWallpaper:
            return TGLocalized(@"OnegramMaterialColors.Wallpaper");
        case TGMaterialColorsSourceAvatar:
            return TGLocalized(@"OnegramMaterialColors.Avatar");
        case TGMaterialColorsSourceTrack:
            return TGLocalized(@"OnegramMaterialColors.Track");
        case TGMaterialColorsSourcePhoto:
            return TGLocalized(@"OnegramMaterialColors.Gallery");
    }
    return nil;
}

- (void)updateSources
{
    TGPresentationPallete *pallete = self.presentation.pallete;
    NSMutableArray *sources = [[NSMutableArray alloc] init];
    NSMutableArray *choices = [[NSMutableArray alloc] init];
    NSInteger selectedIndex = TGMaterialColorsNothingSelected;
    for (NSInteger source = TGMaterialColorsSourceWallpaper; source <= TGMaterialColorsSourcePhoto; source++)
    {
        UIImage *image = _sourceImages[@(source)];
        if (image == nil && source != TGMaterialColorsSourcePhoto)
            continue;
        if (source == _selectedSource)
            selectedIndex = (NSInteger)sources.count;
        UIImage *preview = image != nil ? TGMaterialColorsRoundedImage(image, pallete.raisedSurfaceColor) : TGMaterialColorsPlusImage(pallete.raisedSurfaceColor, pallete.collectionMenuTextColor);
        [sources addObject:@(source)];
        [choices addObject:[[TGMaterialColorChoice alloc] initWithImage:preview title:[self titleForSource:(TGMaterialColorsSource)source]]];
    }
    _visibleSources = sources;
    [_sourcesItem setChoices:choices selectedIndex:selectedIndex];
}

- (void)sourcePressedAtIndex:(NSUInteger)index
{
    if (index >= _visibleSources.count)
        return;
    TGMaterialColorsSource source = (TGMaterialColorsSource)[_visibleSources[index] integerValue];
    if (source == TGMaterialColorsSourcePhoto)
        [self presentPhotoLibrary];
    else
        [self selectSource:source];
}

- (void)presentPhotoLibrary
{
    __weak TGMaterialColorsController *weakSelf = self;
    [TGOnegramChatWallpapers presentPhotoLibraryFromController:self completion:^(UINavigationController *libraryController, UIImage *image)
    {
        [libraryController.presentingViewController dismissViewControllerAnimated:true completion:nil];
        __strong TGMaterialColorsController *strongSelf = weakSelf;
        if (strongSelf == nil || image == nil)
            return;
        strongSelf->_sourceImages[@(TGMaterialColorsSourcePhoto)] = image;
        [strongSelf selectSource:TGMaterialColorsSourcePhoto];
    }];
}

- (void)selectSource:(TGMaterialColorsSource)source
{
    _selectedSource = source;
    [self updateSources];

    NSUInteger generation = ++_seedGeneration;
    __weak TGMaterialColorsController *weakSelf = self;
    [TGMaterialColors loadSeedsForImage:_sourceImages[@(source)] completion:^(NSArray *seeds)
    {
        __strong TGMaterialColorsController *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_seedGeneration != generation || seeds.count == 0)
            return;
        strongSelf->_seeds = seeds;
        [strongSelf updatePaletteSection];
        [strongSelf updatePalettes];
    }];
}

#pragma mark - Palettes

- (NSArray *)paletteSectionItems
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if (_seeds.count != 0)
        [items addObjectsFromArray:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramMaterialColors.Palettes")], _palettesItem]];
    if (_selectedSeed != nil && ![self isAppliedSeed:_selectedSeed])
        [items addObject:_applyItem];
    if ([TGMaterialColors enabled])
        [items addObject:_disableItem];
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramMaterialColors.Info")]];
    return items;
}

- (void)updatePaletteSection
{
    [_paletteSection replaceItems:[self paletteSectionItems]];
    if (self.isViewLoaded)
        [self.collectionView reloadData];
}

- (bool)isAppliedSeed:(UIColor *)seed
{
    return [TGMaterialColors enabled] && TGColorHexCode(seed) == TGColorHexCode([TGMaterialColors seedColor]);
}

- (void)updatePalettes
{
    bool dark = self.presentation.pallete.isDark;
    NSMutableArray *choices = [[NSMutableArray alloc] init];
    NSInteger selectedIndex = TGMaterialColorsNothingSelected;
    for (UIColor *seed in _seeds)
    {
        if (_selectedSeed != nil && TGColorHexCode(seed) == TGColorHexCode(_selectedSeed))
            selectedIndex = (NSInteger)choices.count;
        NSString *title = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramMaterialColors.PaletteTitle"), (int)choices.count + 1];
        [choices addObject:[[TGMaterialColorChoice alloc] initWithImage:TGMaterialColorsSwatchImage([TGMaterialColors swatchColorsForSeed:seed dark:dark]) title:title]];
    }
    [_palettesItem setChoices:choices selectedIndex:selectedIndex];
}

- (void)palettePressedAtIndex:(NSUInteger)index
{
    if (index >= _seeds.count)
        return;
    _selectedSeed = _seeds[index];
    [self updatePaletteSection];
    [self updatePalettes];
    [self updatePreview];
}

- (void)updatePreview
{
    TGPresentation *presentation = self.presentation;
    if (presentation == nil)
        return;
    if (_selectedSeed != nil && ![self isAppliedSeed:_selectedSeed])
    {
        TGPresentationPallete *pallete = [TGMaterialColors palleteWithSeedColor:_selectedSeed basePallete:presentation.pallete];
        presentation = [TGPresentation presentationWithPallete:pallete bubbleRadius:[TGOnegramSettings integerForKey:TGOnegramSettingMessagesBubbleRadius]];
    }
    _previewItem.messagePresentation = presentation;
}

- (void)applyPressed
{
    if (_selectedSeed == nil)
        return;
    [TGMaterialColors enableWithSeedColor:_selectedSeed];
    [self updatePaletteSection];
    [self updatePreview];
    [_previewItem updateWallpaper];
}

- (void)disablePressed
{
    [TGMaterialColors disable];
    _selectedSeed = nil;
    [self updatePaletteSection];
    [self updatePalettes];
    [self updatePreview];
    [_previewItem updateWallpaper];
}

#pragma mark - Appearance

- (void)updateAppearanceSelection
{
    bool dark = [TGPresentation currentSavedPallete].isDark;
    _dayItem.isChecked = !dark;
    _nightItem.isChecked = dark;
}

- (void)selectDarkAppearance:(bool)dark
{
    if ([TGPresentation currentSavedPallete].isDark == dark && [TGPresentation current].pallete.isDark == dark)
        return;
    TGPresentationPallete *pallete = [TGPresentation currentSavedPallete];
    if (pallete.isDark != dark)
        pallete = dark ? [[TGNightPresentationPallete alloc] init] : [[TGDefaultPresentationPallete alloc] init];
    [TGPresentation switchToPallete:pallete];
    [TGMaterialColors updateSolidWallpaper];
    [_previewItem updateWallpaper];
    [self updateAppearanceSelection];
}

- (void)dayPressed
{
    [self selectDarkAppearance:false];
}

- (void)nightPressed
{
    [self selectDarkAppearance:true];
}

- (void)autoNightPressed
{
    TGAppearanceAutoNightController *controller = [[TGAppearanceAutoNightController alloc] init];
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

@end
