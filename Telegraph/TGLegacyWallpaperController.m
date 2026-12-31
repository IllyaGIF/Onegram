#import "TGLegacyWallpaperController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGHighlightableButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGWallpaperInfo.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGCustomImageWallpaperInfo.h"

#import "TGLegacyComponentsContext.h"

#import "TGPresentation.h"
#import "TGDefaultPresentationPallete.h"
#import "TGCloudThemeWallpaper.h"
#import "TGWallpaperEffects.h"
#import "TGFlatControls.h"
#import "TGMaterialDesign.h"

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

static const CGFloat TGWallpaperEffectsPanelHeight = 49.0f;
static const CGFloat TGWallpaperPanelHeight = 49.0f;
static const CGFloat TGWallpaperMaterialPanelHeight = 80.0f;
static const CGFloat TGWallpaperMaterialButtonHeight = 48.0f;
static const CGFloat TGWallpaperMaterialSideInset = 16.0f;
static const CGFloat TGWallpaperMaterialButtonSpacing = 8.0f;
static const CGFloat TGWallpaperMaximumDimming = 0.9f;

@interface TGLegacyWallpaperController () <UIScrollViewDelegate>
{
    TGWallpaperInfo *_wallpaperInfo;
    UIImage *_thumbnailImage;
    TGRemoteImageView *_imageView;
    
    CGSize _adjustingImageSize;
    CGFloat _adjustingImageScale;
    UIScrollView *_scrollView;
    
    TGHighlightableButton *_setButton;
    
    UIView *_panelView;
    
    TGHighlightableButton *_cancelButton;
    
    UIView *_separatorView;
    UIView *_bottomView;
    
    SMetaDisposable *_patternDisposable;
    
    UIImage *_originalImage;
    UIImage *_blurredImage;
    bool _blurred;
    UIView *_dimmingView;
    UIView *_effectsPanelView;
    TGHighlightableButton *_blurButton;
    UILabel *_dimmingLabel;
    UISlider *_dimmingSlider;
}

@end

@implementation TGLegacyWallpaperController

- (instancetype)initWithWallpaperInfo:(TGWallpaperInfo *)wallpaperInfo thumbnailImage:(UIImage *)thumbnailImage
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        
        _wallpaperInfo = wallpaperInfo;
        _thumbnailImage = thumbnailImage;
        
        [self setTitleText:TGLocalized(@"Wallpaper.Wallpaper")];
        
        self.automaticallyManageScrollViewInsets = false;
    }
    return self;
}

- (void)dealloc
{
    [_patternDisposable dispose];
}

#pragma mark -

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    
    if (self.navigationController == nil && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPhone)
    {
        [[TGLegacyComponentsContext shared] animateApplicationStatusBarAppearance:TGStatusBarAppearanceAnimationSlideUp delay:0.0 duration:0.5 completion:^
        {
            [[TGLegacyComponentsContext shared] setApplicationStatusBarAlpha:0.0f];
        }];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
 
    if (self.navigationController == nil && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPhone)
    {
        [[TGLegacyComponentsContext shared] setApplicationStatusBarAlpha:1.0f];
        [[TGLegacyComponentsContext shared] animateApplicationStatusBarAppearance:TGStatusBarAppearanceAnimationSlideDown duration:iosMajorVersion() >= 7 ? 0.23 : 0.3 completion:nil];
    }
}

- (void)loadView
{
    [super loadView];
    
    self.view.clipsToBounds = true;
    self.view.backgroundColor = [UIColor blackColor];
    
    CGSize screenSize = self.view.bounds.size;
    
    _imageView = [[TGRemoteImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, screenSize.width, screenSize.height)];
    
    bool imageLoading = false;
    
    UIImage *immediateImage = [_wallpaperInfo image];
    if (immediateImage != nil)
        [_imageView loadImage:immediateImage];
    else if ([_wallpaperInfo isKindOfClass:[TGPatternWallpaperInfo class]])
    {
        imageLoading = true;
        [_imageView loadImage:_thumbnailImage];
    }
    else
    {
        _imageView.useCache = false;
        _imageView.contentHints = TGRemoteImageContentHintLoadFromDiskSynchronously;
        _imageView.fadeTransition = true;
        _imageView.fadeTransitionDuration = 0.3;
        
        imageLoading = true;
        
        ASHandle *actionHandle = _actionHandle;
        [_imageView setProgressHandler:^(TGRemoteImageView *imageView, float progress)
        {
            if (ABS(progress - 1.0f) < FLT_EPSILON && [imageView currentImage] != nil)
            {
                [actionHandle requestAction:@"imageLoaded" options:nil];
            }
        }];
        [_imageView loadImage:[_wallpaperInfo fullscreenUrl] filter:nil placeholder:_thumbnailImage];
    }
    
    if (_enableWallpaperAdjustment && immediateImage != nil)
    {
        _scrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, screenSize.width, screenSize.height)];
        if (iosMajorVersion() >= 11)
            _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        [self.view addSubview:_scrollView];
        
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.delegate = self;
        
        _adjustingImageScale = immediateImage.scale;
        _adjustingImageSize = CGSizeMake(immediateImage.size.width / _adjustingImageScale, immediateImage.size.height / _adjustingImageScale);
        
        _imageView.frame = CGRectMake(0, 0, _adjustingImageSize.width, _adjustingImageSize.height);
        _imageView.contentMode = UIViewContentModeScaleToFill;
        [_scrollView addSubview:_imageView];
        
        [self _adjustScrollView];
        _scrollView.zoomScale = _scrollView.minimumZoomScale;
        
        CGSize contentSize = _scrollView.contentSize;
        CGSize viewSize = _scrollView.frame.size;
        _scrollView.contentOffset = CGPointMake(MAX(0, CGFloor((contentSize.width - viewSize.width) / 2)), MAX(0, CGFloor((contentSize.height - viewSize.height) / 2)));
    }
    else
    {
        _imageView.contentMode = UIViewContentModeScaleAspectFill;
        [self.view addSubview:_imageView];
    }
    
    _panelView = [[UIView alloc] initWithFrame:CGRectMake(0, screenSize.height - [self panelHeight], screenSize.width, [self panelHeight])];
    
    if (iosMajorVersion() >= 7 && [TGViewController isWidescreen] && [self.presentation.pallete isKindOfClass:[TGDefaultPresentationPallete class]])
    {
        UIToolbar *toolbar = [[UIToolbar alloc] initWithFrame:_panelView.bounds];
        toolbar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_panelView addSubview:toolbar];
    }
    else
    {
        _panelView.backgroundColor = self.presentation.pallete.barBackgroundColor;
    }
    
    [self.view addSubview:_panelView];
    
    CGFloat separatorWidth = TGScreenPixel;
    
    _cancelButton = [[TGHighlightableButton alloc] initWithFrame:CGRectMake(0, 0, CGFloor(_panelView.frame.size.width / 2) - separatorWidth, _panelView.frame.size.height)];
    _cancelButton.normalBackgroundColor = [UIColor clearColor];
    _cancelButton.highlightedBackgroundColor = self.presentation.pallete.selectionColor;
    [_cancelButton addTarget:self action:@selector(cancelButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [_cancelButton setTitle:TGLocalized(@"Common.Cancel") forState:UIControlStateNormal];
    _cancelButton.titleLabel.font = TGSystemFontOfSize(17);
    [_cancelButton setTitleColor:self.presentation.pallete.textColor forState:UIControlStateNormal];
    [_cancelButton setTitleShadowColor:[UIColor clearColor] forState:UIControlStateNormal];
    [_panelView addSubview:_cancelButton];
    
    _setButton = [[TGHighlightableButton alloc] initWithFrame:CGRectMake(_cancelButton.frame.origin.x + _cancelButton.frame.size.width + separatorWidth, 0, CGFloor(_panelView.frame.size.width / 2), _panelView.frame.size.height)];
    _setButton.normalBackgroundColor = [UIColor clearColor];
    _setButton.highlightedBackgroundColor = self.presentation.pallete.selectionColor;
    _setButton.enabled = !imageLoading;
    [_setButton addTarget:self action:@selector(doneButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [_setButton setTitle:TGLocalized(@"Wallpaper.Set") forState:UIControlStateNormal];
    _setButton.titleLabel.font = TGSystemFontOfSize(17);
    [_setButton setTitleColor:self.presentation.pallete.textColor forState:UIControlStateNormal];
    [_setButton setTitleColor:[self.presentation.pallete.textColor colorWithAlphaComponent:0.4f] forState:UIControlStateDisabled];
    [_setButton setTitleShadowColor:[UIColor clearColor] forState:UIControlStateNormal];
    [_panelView addSubview:_setButton];
    
    _separatorView = [[UIView alloc] initWithFrame:CGRectMake(CGFloor(_panelView.frame.size.width / 2) - separatorWidth, 0, separatorWidth, 49.0f)];
    _separatorView.backgroundColor = self.presentation.pallete.barSeparatorColor;
    [_panelView addSubview:_separatorView];
    
    _bottomView =  [[UIView alloc] initWithFrame:CGRectMake(0.0f, 49.0f, _panelView.frame.size.width, separatorWidth)];
    _bottomView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _bottomView.backgroundColor = self.presentation.pallete.barSeparatorColor;
    [_panelView addSubview:_bottomView];
    
    if ([TGPresentation materialStyle])
        [self applyMaterialPanelStyle];
    [self layoutPanelButtons];
    
    if (_scrollView != nil)
    {
        _originalImage = immediateImage;
        [self addEffectsPanel];
    }
    
    if (immediateImage == nil && [_wallpaperInfo isKindOfClass:[TGPatternWallpaperInfo class]])
        [self loadPatternImage];
}

- (CGFloat)panelHeight
{
    return [TGPresentation materialStyle] ? TGWallpaperMaterialPanelHeight : TGWallpaperPanelHeight;
}

- (void)applyMaterialPanelStyle
{
    TGPresentationPallete *pallete = self.presentation.pallete;
    _separatorView.hidden = true;
    _bottomView.hidden = true;
    for (UIView *subview in _panelView.subviews)
    {
        if ([subview isKindOfClass:[UIToolbar class]])
            subview.hidden = true;
    }
    _panelView.backgroundColor = pallete.backgroundColor;
    for (TGHighlightableButton *button in @[_cancelButton, _setButton])
    {
        button.layer.cornerRadius = TGWallpaperMaterialButtonHeight / 2.0f;
        button.clipsToBounds = true;
        button.titleLabel.font = TGMediumSystemFontOfSize(15.0f);
    }
    [_cancelButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
    _setButton.backgroundColor = pallete.accentColor;
    _setButton.normalBackgroundColor = pallete.accentColor;
    _setButton.highlightedBackgroundColor = [pallete.accentColor colorWithAlphaComponent:0.8f];
    UIColor *setTitleColor = pallete.accentContrastColor ?: [UIColor whiteColor];
    [_setButton setTitleColor:setTitleColor forState:UIControlStateNormal];
    [_setButton setTitleColor:[setTitleColor colorWithAlphaComponent:0.4f] forState:UIControlStateDisabled];
}

- (void)layoutPanelButtons
{
    CGFloat width = _panelView.frame.size.width;
    if ([TGPresentation materialStyle])
    {
        CGFloat buttonWidth = CGFloor((width - TGWallpaperMaterialSideInset * 2.0f - TGWallpaperMaterialButtonSpacing) / 2.0f);
        CGFloat y = CGFloor((TGWallpaperMaterialPanelHeight - TGWallpaperMaterialButtonHeight) / 2.0f);
        _cancelButton.frame = CGRectMake(TGWallpaperMaterialSideInset, y, buttonWidth, TGWallpaperMaterialButtonHeight);
        _setButton.frame = CGRectMake(width - TGWallpaperMaterialSideInset - buttonWidth, y, buttonWidth, TGWallpaperMaterialButtonHeight);
        return;
    }
    CGFloat separatorWidth = TGScreenPixel;
    _cancelButton.frame = CGRectMake(0.0f, 0.0f, CGFloor(width / 2.0f) - separatorWidth, TGWallpaperPanelHeight);
    _setButton.frame = CGRectMake(CGRectGetMaxX(_cancelButton.frame) + separatorWidth, 0.0f, CGFloor(width / 2.0f), TGWallpaperPanelHeight);
    _separatorView.frame = CGRectMake(CGFloor(width / 2.0f) - separatorWidth, 0.0f, separatorWidth, TGWallpaperPanelHeight);
}

- (void)layoutPanel
{
    CGSize size = self.view.bounds.size;
    CGFloat height = [self panelHeight] + self.controllerSafeAreaInset.bottom;
    _panelView.frame = CGRectMake(0.0f, size.height - height, size.width, height);
    [self layoutPanelButtons];
    [self layoutEffectsPanel];
}

- (void)addEffectsPanel
{
    _dimmingView = [[UIView alloc] initWithFrame:self.view.bounds];
    _dimmingView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dimmingView.userInteractionEnabled = false;
    _dimmingView.backgroundColor = [UIColor clearColor];
    [self.view insertSubview:_dimmingView aboveSubview:_scrollView];
    
    TGPresentationPallete *pallete = self.presentation.pallete;
    _effectsPanelView = [[UIView alloc] init];
    _effectsPanelView.backgroundColor = [TGPresentation materialStyle] ? pallete.backgroundColor : pallete.barBackgroundColor;
    [self.view insertSubview:_effectsPanelView belowSubview:_panelView];
    
    _blurButton = [[TGHighlightableButton alloc] init];
    _blurButton.normalBackgroundColor = [UIColor clearColor];
    _blurButton.highlightedBackgroundColor = pallete.selectionColor;
    [_blurButton addTarget:self action:@selector(blurButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [_blurButton setTitle:TGLocalized(@"OnegramGradient.Blur") forState:UIControlStateNormal];
    _blurButton.titleLabel.font = TGSystemFontOfSize(15.0f);
    [_effectsPanelView addSubview:_blurButton];
    [self updateBlurButton];
    
    _dimmingLabel = [[UILabel alloc] init];
    _dimmingLabel.backgroundColor = [UIColor clearColor];
    _dimmingLabel.font = TGSystemFontOfSize(15.0f);
    _dimmingLabel.textColor = pallete.textColor;
    _dimmingLabel.text = TGLocalized(@"OnegramGradient.Dimming");
    [_effectsPanelView addSubview:_dimmingLabel];
    
    _dimmingSlider = TGSliderControlCreate();
    _dimmingSlider.minimumValue = 0.0f;
    _dimmingSlider.maximumValue = (float)TGWallpaperMaximumDimming;
    _dimmingSlider.accessibilityLabel = _dimmingLabel.text;
    [_dimmingSlider addTarget:self action:@selector(dimmingChanged) forControlEvents:UIControlEventValueChanged];
    if (TGFlatControlsEnabled() || [TGMaterialDesign slidersEnabled])
        TGFlatControlsApplySliderStyle(_dimmingSlider, pallete.accentColor, pallete.barSeparatorColor);
    [_effectsPanelView addSubview:_dimmingSlider];
    [self layoutEffectsPanel];
}

- (void)layoutEffectsPanel
{
    if (_effectsPanelView == nil)
        return;
    
    const CGFloat sideInset = 12.0f;
    CGFloat width = _panelView.frame.size.width;
    _effectsPanelView.frame = CGRectMake(0.0f, CGRectGetMinY(_panelView.frame) - TGWallpaperEffectsPanelHeight, width, TGWallpaperEffectsPanelHeight);
    [_blurButton sizeToFit];
    CGFloat blurWidth = MIN(width * 0.4f, _blurButton.frame.size.width + sideInset * 2.0f);
    _blurButton.frame = CGRectMake(0.0f, 0.0f, blurWidth, TGWallpaperEffectsPanelHeight);
    [_dimmingLabel sizeToFit];
    CGFloat labelWidth = MIN(width * 0.3f, _dimmingLabel.frame.size.width);
    _dimmingLabel.frame = CGRectMake(blurWidth, 0.0f, labelWidth, TGWallpaperEffectsPanelHeight);
    CGFloat sliderX = CGRectGetMaxX(_dimmingLabel.frame) + sideInset;
    _dimmingSlider.frame = CGRectMake(sliderX, CGFloor((TGWallpaperEffectsPanelHeight - 30.0f) / 2.0f), MAX(0.0f, width - sliderX - sideInset), 30.0f);
}

- (void)updateBlurButton
{
    TGPresentationPallete *pallete = self.presentation.pallete;
    [_blurButton setTitleColor:_blurred ? pallete.accentColor : pallete.textColor forState:UIControlStateNormal];
    _blurButton.accessibilityTraits = UIAccessibilityTraitButton | (_blurred ? UIAccessibilityTraitSelected : 0);
}

- (void)blurButtonPressed
{
    _blurred = !_blurred;
    if (_blurred && _blurredImage == nil)
        _blurredImage = TGWallpaperBlurredImage(_originalImage);
    [_imageView loadImage:_blurred ? _blurredImage : _originalImage];
    [self updateBlurButton];
}

- (void)dimmingChanged
{
    _dimmingView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:_dimmingSlider.value];
}

- (void)loadPatternImage
{
    __weak TGLegacyWallpaperController *weakSelf = self;
    _patternDisposable = [[SMetaDisposable alloc] init];
    [_patternDisposable setDisposable:[[(TGPatternWallpaperInfo *)_wallpaperInfo renderedImageSignal] startWithNext:^(UIImage *image)
    {
        __strong TGLegacyWallpaperController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf->_imageView loadImage:image];
        strongSelf->_setButton.enabled = true;
    }]];
}

- (void)layoutControllerForSize:(CGSize)size duration:(NSTimeInterval)duration {
    [super layoutControllerForSize:size duration:duration];
    
    [self layoutPanel];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];

    [self layoutPanel];
}

- (BOOL)shouldAutorotate
{
    return [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskPortrait;
}

#pragma mark -

- (void)scrollViewDidZoom:(UIScrollView *)__unused scrollView
{
    [self _adjustScrollView];
}

- (void)scrollViewDidEndZooming:(UIScrollView *)__unused scrollView withView:(UIView *)__unused view atScale:(CGFloat)__unused scale
{
    [self _adjustScrollView];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)__unused scrollView
{
    return _imageView;
}

- (void)_adjustScrollView
{
    CGSize imageSize = _adjustingImageSize;
    CGFloat imageScale = _adjustingImageScale;
    imageSize.width /= imageScale;
    imageSize.height /= imageScale;

    CGFloat scaleWidth = _scrollView.frame.size.width / imageSize.width;
    CGFloat scaleHeight = _scrollView.frame.size.height / imageSize.height;
    CGFloat minScale = MAX(scaleWidth, scaleHeight);

    if (_scrollView.minimumZoomScale != minScale)
        _scrollView.minimumZoomScale = minScale;
    if (_scrollView.maximumZoomScale != minScale * 3.0f)
        _scrollView.maximumZoomScale = minScale * 3.0f;

    CGSize boundsSize = _scrollView.bounds.size;
    CGRect contentsFrame = _imageView.frame;

    if (boundsSize.width > contentsFrame.size.width)
        contentsFrame.origin.x = (boundsSize.width - contentsFrame.size.width) / 2.0f;
    else
        contentsFrame.origin.x = 0;

    if (boundsSize.height > contentsFrame.size.height)
        contentsFrame.origin.y = (boundsSize.height - contentsFrame.size.height) / 2.0f;
    else
        contentsFrame.origin.y = 0;

    _imageView.frame = contentsFrame;
}

#pragma mark

- (void)cancelButtonPressed
{
    if (self.navigationController != nil)
        [self.navigationController popViewControllerAnimated:true];
    else
        [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)doneButtonPressed
{
    UIImage *currentImage = [_imageView currentImage];
    if (currentImage != nil)
    {
        TGWallpaperInfo *selectedWallpaperInfo = _wallpaperInfo;
        
        if (_enableWallpaperAdjustment)
        {
            CGSize screenSize = self.view.bounds.size;
            CGFloat screenScale = [UIScreen mainScreen].scale;
            screenSize.width *= screenScale;
            screenSize.height *= screenScale;
            
            CGFloat screenSide = MAX(screenSize.width, screenSize.height);
            
            CGFloat scale = 1.0f / _scrollView.zoomScale;
            
            CGRect visibleRect;
            visibleRect.origin.x = _scrollView.contentOffset.x * scale;
            visibleRect.origin.y = _scrollView.contentOffset.y * scale;
            visibleRect.size.width = _scrollView.bounds.size.width * scale;
            visibleRect.size.height = _scrollView.bounds.size.height * scale;
            
            CGSize croppedSize = TGFitSize(visibleRect.size, CGSizeMake(screenSide, screenSide));
            if (_blurred && _originalImage.size.width > FLT_EPSILON)
            {
                CGFloat blurredScale = currentImage.size.width / _originalImage.size.width;
                visibleRect = CGRectMake(visibleRect.origin.x * blurredScale, visibleRect.origin.y * blurredScale, visibleRect.size.width * blurredScale, visibleRect.size.height * blurredScale);
            }
            UIImage *croppedImage = TGWallpaperDimmedImage(TGFixOrientationAndCrop(currentImage, visibleRect, croppedSize), _dimmingSlider.value);
            if (croppedImage != nil)
                selectedWallpaperInfo = [[TGCustomImageWallpaperInfo alloc] initWithImage:croppedImage];
        }
        
        id<TGWallpaperControllerDelegate> delegate = _delegate;
        if ([delegate respondsToSelector:@selector(wallpaperController:didSelectWallpaperWithInfo:)])
            [delegate wallpaperController:self didSelectWallpaperWithInfo:selectedWallpaperInfo];
    }
}

- (void)actionStageActionRequested:(NSString *)action options:(id)__unused options
{
    if ([action isEqualToString:@"imageLoaded"])
    {
        _setButton.enabled = true;
    }
}

@end
