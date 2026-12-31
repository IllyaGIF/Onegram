#import "TGTabletMainView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const CGFloat TGTabletMainViewBarHeight = 44.0f;
static const CGFloat TGTabletMainViewModernBarHeight = 50.0f;
static const CGFloat TGTabletMainViewMinimumStatusBarHeight = 20.0f;
static const CGFloat TGTabletMainViewMaximumStatusBarHeight = 40.0f;

@interface TGTabletMainView ()
{
    UIView *_stripeView;
    UIView *_masterViewContainer;
    UIView *_detailViewContainer;
    
    UIImageView *_fakeNavigationBarView;
    UIView *_fakeNavigationBarSeparatorView;
    
    UIImageView *_blankLogoView;
    CGFloat _bottomInset;
}

@end

@implementation TGTabletMainView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.clipsToBounds = true;
        
        CGRect detailViewContainerFrame = [self rectForDetailViewForFrame:frame];
        
        _fakeNavigationBarView = [[UIImageView alloc] init];
        _fakeNavigationBarView.backgroundColor = UIColorRGBA(0xf7f7f7, 1.0f);
        [self addSubview:_fakeNavigationBarView];
        
        _fakeNavigationBarSeparatorView = [[UIView alloc] init];
        _fakeNavigationBarSeparatorView.backgroundColor = UIColorRGB(0xb2b2b2);
        [self addSubview:_fakeNavigationBarSeparatorView];
        [self layoutFakeNavigationBarInFrame:detailViewContainerFrame];
        
        if (TGIsPad())
        {
            _blankLogoView = [[UIImageView alloc] initWithImage:TGTintedImage(TGImageNamed(@"DetailLogoBlank.png"), UIColorRGB(0xc8c7cc))];
            _blankLogoView.frame = CGRectMake(CGFloor(CGRectGetMidX(detailViewContainerFrame) - _blankLogoView.frame.size.width / 2.0f), CGFloor(CGRectGetMidY(detailViewContainerFrame) - _blankLogoView.frame.size.height / 2.0f) + 9.0f, _blankLogoView.frame.size.width, _blankLogoView.frame.size.height);
            [self addSubview:_blankLogoView];
        }
        
        _detailViewContainer = [[UIView alloc] initWithFrame:detailViewContainerFrame];
        _detailViewContainer.clipsToBounds = true;
        [self addSubview:_detailViewContainer];
        
        CGRect masterViewContainerFrame = [self rectForMasterViewForFrame:frame];
        _masterViewContainer = [[UIView alloc] initWithFrame:masterViewContainerFrame];
        _masterViewContainer.clipsToBounds = true;
        [self addSubview:_masterViewContainer];
        
        _stripeView = [[UIView alloc] initWithFrame:CGRectMake(CGRectGetMaxX(masterViewContainerFrame), 0.0f, TGScreenPixel, masterViewContainerFrame.size.height)];
        _stripeView.backgroundColor = UIColorRGBA(0x575757, 0.43f);
        [self addSubview:_stripeView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    _fakeNavigationBarView.backgroundColor = presentation.pallete.navigationPanelBackgroundColor;
    _fakeNavigationBarSeparatorView.backgroundColor = presentation.pallete.barSeparatorColor;
    
    if (_blankLogoView != nil)
        _blankLogoView.image = TGTintedImage(TGImageNamed(@"DetailLogoBlank.png"), presentation.pallete.barSeparatorColor);
    
    _stripeView.backgroundColor = presentation.pallete.padSeparatorColor;
    
    [self layoutFakeNavigationBarInFrame:[self rectForDetailViewForFrame:self.frame]];
}

- (CGFloat)statusBarHeight
{
    CGSize statusBarSize = [[LegacyComponentsGlobals provider] statusBarFrame].size;
    return MIN(TGTabletMainViewMaximumStatusBarHeight, MAX(TGTabletMainViewMinimumStatusBarHeight, MIN(statusBarSize.width, statusBarSize.height)));
}

- (void)layoutFakeNavigationBarInFrame:(CGRect)frame
{
    bool floatingBar = [TGPresentation floatingStyle];
    bool artworkBar = [TGPresentation brandedIOS6Style] || TGLegacyProvidedBarArtworkActive();
    CGFloat barHeight = iosMajorVersion() >= 12 ? TGTabletMainViewModernBarHeight : TGTabletMainViewBarHeight;
    CGFloat statusBarHeight = [self statusBarHeight];
    CGFloat overflow = iosMajorVersion() >= 7 ? statusBarHeight : 0.0f;
    CGRect barFrame = CGRectMake(frame.origin.x, statusBarHeight - overflow, frame.size.width, barHeight + overflow);
    
    _fakeNavigationBarView.hidden = floatingBar;
    _fakeNavigationBarSeparatorView.hidden = floatingBar || artworkBar;
    
    UIImage *artwork = nil;
    if (artworkBar && !_fullScreenDetail && frame.size.width >= 1.0f)
        artwork = [[LegacyComponentsGlobals provider] brandedIOS6NavigationBarBackgroundImageForSize:CGSizeMake(frame.size.width, barHeight) overflow:overflow variant:TGNavigationBarBackgroundVariantDefault];
    _fakeNavigationBarView.image = artwork;
    if (artworkBar)
        _fakeNavigationBarView.backgroundColor = [UIColor clearColor];
    if (artwork != nil)
        barFrame.size.height = artwork.size.height;
    _fakeNavigationBarView.frame = barFrame;
    
    CGFloat separatorHeight = TGScreenPixel;
    _fakeNavigationBarSeparatorView.frame = CGRectMake(barFrame.origin.x, CGRectGetMaxY(barFrame) - separatorHeight, barFrame.size.width, separatorHeight);
}

- (void)updateBottomInset:(CGFloat)inset
{
    _bottomInset = inset;
    
    CGRect masterViewContainerFrame = [self rectForMasterViewForFrame:self.frame];
    _stripeView.frame = CGRectMake(CGRectGetMaxX(masterViewContainerFrame), 0.0f, TGScreenPixel, masterViewContainerFrame.size.height - _bottomInset);
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    [self layoutForFrame:frame];
}

- (void)layoutForFrame:(CGRect)frame {
    CGRect masterViewContainerFrame = [self rectForMasterViewForFrame:frame];
    _masterViewContainer.frame = masterViewContainerFrame;
    
    _stripeView.frame = CGRectMake(CGRectGetMaxX(masterViewContainerFrame), 0.0f, TGScreenPixel, masterViewContainerFrame.size.height - _bottomInset);
    
    masterViewContainerFrame.origin = CGPointZero;
    _masterView.frame = masterViewContainerFrame;
    
    CGRect detailViewContainerFrame = [self rectForDetailViewForFrame:frame];
    
    [self layoutFakeNavigationBarInFrame:detailViewContainerFrame];
    
    _blankLogoView.frame = CGRectMake(CGFloor(CGRectGetMidX(detailViewContainerFrame) - _blankLogoView.frame.size.width / 2.0f), CGFloor(CGRectGetMidY(detailViewContainerFrame) - _blankLogoView.frame.size.height / 2.0f) + 9.0f, _blankLogoView.frame.size.width, _blankLogoView.frame.size.height);
    
    _detailViewContainer.frame = detailViewContainerFrame;
    
    detailViewContainerFrame.origin = CGPointZero;
    _detailView.frame = detailViewContainerFrame;
}

- (void)setFullScreenDetail:(bool)fullScreenDetail {
    if (fullScreenDetail != _fullScreenDetail) {
        _fullScreenDetail = fullScreenDetail;
        
        if (fullScreenDetail) {
            [_fakeNavigationBarView removeFromSuperview];
            [_fakeNavigationBarSeparatorView removeFromSuperview];
            [_blankLogoView removeFromSuperview];
            [_masterViewContainer removeFromSuperview];
            [_stripeView removeFromSuperview];
        } else {
            [self insertSubview:_fakeNavigationBarView atIndex:0];
            [self insertSubview:_fakeNavigationBarSeparatorView atIndex:1];
            [self insertSubview:_blankLogoView atIndex:2];
            [self insertSubview:_masterViewContainer aboveSubview:_detailViewContainer];
            [self addSubview:_stripeView];
        }
        
        [self layoutForFrame:self.frame];
    }
}

- (CGRect)rectForMasterViewForFrame:(CGRect)frame
{
    return CGRectMake(0.0f, 0.0f, frame.size.width >= (1024.0f - FLT_EPSILON) ? 389.0f : 320.0f, frame.size.height);
}

- (CGRect)rectForDetailViewForFrame:(CGRect)frame
{
    if (_fullScreenDetail) {
        return CGRectMake(0.0f, 0.0f, frame.size.width, frame.size.height);
    } else {
        CGRect dialogListViewFrame = [self rectForMasterViewForFrame:frame];
        return CGRectMake(dialogListViewFrame.size.width, 0.0f, MAX(0.0f, frame.size.width - dialogListViewFrame.size.width + 1.0f), frame.size.height);
    }
}

- (void)setMasterView:(UIView *)masterView
{
    [_masterView removeFromSuperview];
    
    _masterView = masterView;
    CGRect masterViewContainerFrame = [self rectForMasterViewForFrame:self.frame];
    masterViewContainerFrame.origin = CGPointZero;
    _masterView.frame = masterViewContainerFrame;
    [_masterViewContainer addSubview:_masterView];
}

- (void)setDetailView:(UIView *)detailView
{
    if (detailView == _detailView) {
        CGRect detailViewContainerFrame = [self rectForDetailViewForFrame:self.frame];
        detailViewContainerFrame.origin = CGPointZero;
        _detailView.frame = detailViewContainerFrame;
        [_detailViewContainer addSubview:_detailView];
    } else {
        [_detailView removeFromSuperview];
        
        _detailView = detailView;
        CGRect detailViewContainerFrame = [self rectForDetailViewForFrame:self.frame];
        detailViewContainerFrame.origin = CGPointZero;
        _detailView.frame = detailViewContainerFrame;
        [_detailViewContainer addSubview:_detailView];
    }
}

@end
