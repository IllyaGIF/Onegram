#import "TGCloudThemeCardsCollectionItem.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGPresentationAssets.h"
#import "TGCloudTheme.h"

const CGFloat TGCloudThemeCardWidth = 104.0f;
const CGFloat TGCloudThemeCardHeight = 90.0f;

static const CGFloat TGCloudThemeCardRingInset = 3.0f;
static const CGFloat TGCloudThemeCardTitleHeight = 22.0f;
static const CGFloat TGCloudThemeCardBubbleScale = 0.62f;
static const CGFloat TGCloudThemeCardBubbleHeight = 34.0f;
static const CGFloat TGCloudThemeCardCornerRadius = 14.0f;
static const CGFloat TGCloudThemeCardSpacing = 6.0f;
static const CGFloat TGCloudThemeCardsHorizontalInset = 11.0f;
static const CGFloat TGCloudThemeCardsVerticalInset = 10.0f;

static CGSize TGCloudThemeCardImageSize(void)
{
    return CGSizeMake(TGCloudThemeCardWidth - TGCloudThemeCardRingInset * 2.0f, TGCloudThemeCardHeight - TGCloudThemeCardTitleHeight - TGCloudThemeCardRingInset * 2.0f);
}

static UIImage *TGCloudThemeCardBubbleImage(TGCloudTheme *theme, bool outgoing, CGSize size)
{
    NSString *prefix = outgoing ? @"chatOutgoing" : @"chatIncoming";
    UIColor *color = [theme colorForSelectorName:[prefix stringByAppendingString:@"BubbleColor"]];
    UIColor *borderColor = [theme colorForSelectorName:[prefix stringByAppendingString:@"BubbleBorderColor"]];
    CGFloat radius = [TGPresentationAssets defaultChatBubbleRadius];
    UIImage *bubble = [TGPresentationAssets chatBubbleImage:color borderColor:borderColor outgoing:outgoing hasTail:true mergedTop:false mainRadius:radius auxiliaryRadius:radius];
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    [bubble drawInRect:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGCloudThemeCardImage(TGCloudTheme *theme, UIImage *wallpaper)
{
    CGSize size = TGCloudThemeCardImageSize();
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
    CGContextBeginPath(context);
    OGPlatformAddRoundedRectPath(context, bounds, TGCloudThemeCardCornerRadius);
    CGContextClip(context);
    CGContextSetFillColorWithColor(context, [theme colorForSelectorName:@"backgroundColor"].CGColor);
    CGContextFillRect(context, bounds);
    CGSize wallpaperSize = wallpaper.size;
    if (wallpaperSize.width > 0.0f && wallpaperSize.height > 0.0f)
    {
        CGFloat scale = MAX(size.width / wallpaperSize.width, size.height / wallpaperSize.height);
        CGSize scaledSize = CGSizeMake(wallpaperSize.width * scale, wallpaperSize.height * scale);
        [wallpaper drawInRect:CGRectMake((size.width - scaledSize.width) / 2.0f, (size.height - scaledSize.height) / 2.0f, scaledSize.width, scaledSize.height)];
    }

    CGFloat canvasWidth = size.width / TGCloudThemeCardBubbleScale;
    CGFloat canvasHeight = size.height / TGCloudThemeCardBubbleScale;
    CGFloat bubbleWidth = CGFloor(canvasWidth * 0.6f);
    CGFloat spacing = (canvasHeight - TGCloudThemeCardBubbleHeight * 2.0f) / 3.0f;
    CGSize bubbleSize = CGSizeMake(bubbleWidth, TGCloudThemeCardBubbleHeight);
    UIImage *incomingBubble = TGCloudThemeCardBubbleImage(theme, false, bubbleSize);
    UIImage *outgoingBubble = TGCloudThemeCardBubbleImage(theme, true, bubbleSize);
    CGContextSaveGState(context);
    CGContextScaleCTM(context, TGCloudThemeCardBubbleScale, TGCloudThemeCardBubbleScale);
    [incomingBubble drawInRect:CGRectMake(spacing, spacing, bubbleWidth, TGCloudThemeCardBubbleHeight)];
    [outgoingBubble drawInRect:CGRectMake(canvasWidth - spacing - bubbleWidth, spacing * 2.0f + TGCloudThemeCardBubbleHeight, bubbleWidth, TGCloudThemeCardBubbleHeight)];
    CGContextRestoreGState(context);

    CGContextSetStrokeColorWithColor(context, [UIColor colorWithWhite:0.5f alpha:0.35f].CGColor);
    CGContextSetLineWidth(context, TGScreenPixel * 2.0f);
    CGContextBeginPath(context);
    OGPlatformAddRoundedRectPath(context, bounds, TGCloudThemeCardCornerRadius);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@implementation TGCloudThemeCard

- (instancetype)initWithTheme:(TGCloudTheme *)theme title:(NSString *)title active:(bool)active
{
    self = [super init];
    if (self != nil)
    {
        _theme = theme;
        _title = title;
        _active = active;
    }
    return self;
}

@end

@interface TGCloudThemeCardView ()
{
    UIView *_ringView;
    UIImageView *_imageView;
    UILabel *_titleLabel;
    uint32_t _renderedBackground;
}

@end

@implementation TGCloudThemeCardView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _ringView = [[UIView alloc] init];
        _ringView.userInteractionEnabled = false;
        _ringView.backgroundColor = [UIColor clearColor];
        _ringView.layer.cornerRadius = TGCloudThemeCardCornerRadius + TGCloudThemeCardRingInset;
        _ringView.layer.borderWidth = 2.0f;
        [self addSubview:_ringView];

        _imageView = [[UIImageView alloc] init];
        [self addSubview:_imageView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        [self addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressed:)]];
    }
    return self;
}

- (void)setTheme:(TGCloudTheme *)theme title:(NSString *)title active:(bool)active pallete:(TGPresentationPallete *)pallete
{
    uint32_t background = TGColorHexCode([theme colorForSelectorName:@"barBackgroundColor"]);
    bool needsRender = _imageView.image == nil || background != _renderedBackground || ![theme hasSameAppearanceAsTheme:_theme];
    _theme = theme;
    _renderedBackground = background;
    if (needsRender)
        [self render];
    _titleLabel.text = title;
    _titleLabel.font = active ? TGMediumSystemFontOfSize(12.0f) : TGSystemFontOfSize(12.0f);
    _titleLabel.textColor = active ? pallete.collectionMenuAccentColor : pallete.collectionMenuTextColor;
    _ringView.layer.borderColor = pallete.collectionMenuAccentColor.CGColor;
    _ringView.hidden = !active;
}

- (void)render
{
    TGCloudTheme *theme = _theme;
    NSString *path = [theme wallpaperFilePath];
    if (path == nil)
    {
        _imageView.image = TGCloudThemeCardImage(theme, [theme wallpaperThumbnail]);
        return;
    }
    _imageView.image = TGCloudThemeCardImage(theme, nil);
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)] ? [UIScreen mainScreen].scale : 1.0f;
    size_t pixelSize = (size_t)(TGCloudThemeCardWidth * scale * 2.0f);
    __weak TGCloudThemeCardView *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        UIImage *wallpaper = OGPlatformThumbnailFromImageFile(path, pixelSize);
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGCloudThemeCardView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_theme == theme && wallpaper != nil)
                strongSelf->_imageView.image = TGCloudThemeCardImage(theme, wallpaper);
        });
    });
}

- (void)longPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan && _menuRequested != nil)
        _menuRequested(self);
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _imageView.alpha = highlighted ? 0.7f : 1.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize imageSize = TGCloudThemeCardImageSize();
    _imageView.frame = CGRectMake(TGCloudThemeCardRingInset, TGCloudThemeCardRingInset, imageSize.width, imageSize.height);
    _ringView.frame = CGRectMake(0.0f, 0.0f, imageSize.width + TGCloudThemeCardRingInset * 2.0f, imageSize.height + TGCloudThemeCardRingInset * 2.0f);
    _titleLabel.frame = CGRectMake(0.0f, TGCloudThemeCardHeight - TGCloudThemeCardTitleHeight, TGCloudThemeCardWidth, TGCloudThemeCardTitleHeight);
}

@end

@interface TGCloudThemeCardsCollectionItemView : TGCollectionItemView
{
    UIScrollView *_scrollView;
    NSMutableArray *_cardViews;
    NSArray *_cards;
    bool _scrolledToActiveCard;
}

@property (nonatomic, copy) void (^pressed)(TGCloudTheme *theme);
@property (nonatomic, copy) void (^menuRequested)(TGCloudTheme *theme, UIView *sourceView);

- (void)setCards:(NSArray *)cards;

@end

@implementation TGCloudThemeCardsCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _cardViews = [[NSMutableArray alloc] init];
        _scrollView = [[UIScrollView alloc] init];
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.alwaysBounceHorizontal = true;
        _scrollView.scrollsToTop = false;
        _scrollView.backgroundColor = [UIColor clearColor];
        [self addSubview:_scrollView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self updateCardViews];
}

- (void)setCards:(NSArray *)cards
{
    _cards = cards;
    [self updateCardViews];
    [self setNeedsLayout];
}

- (void)updateCardViews
{
    while (_cardViews.count > _cards.count)
    {
        [_cardViews.lastObject removeFromSuperview];
        [_cardViews removeLastObject];
    }
    __weak TGCloudThemeCardsCollectionItemView *weakSelf = self;
    while (_cardViews.count < _cards.count)
    {
        TGCloudThemeCardView *cardView = [[TGCloudThemeCardView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGCloudThemeCardWidth, TGCloudThemeCardHeight)];
        [cardView addTarget:self action:@selector(cardPressed:) forControlEvents:UIControlEventTouchUpInside];
        cardView.menuRequested = ^(TGCloudThemeCardView *sourceView)
        {
            __strong TGCloudThemeCardsCollectionItemView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_menuRequested != nil)
                strongSelf->_menuRequested(sourceView.theme, sourceView);
        };
        [_scrollView addSubview:cardView];
        [_cardViews addObject:cardView];
    }
    for (NSUInteger i = 0; i < _cards.count; i++)
    {
        TGCloudThemeCard *card = _cards[i];
        [(TGCloudThemeCardView *)_cardViews[i] setTheme:card.theme title:card.title active:card.active pallete:self.presentation.pallete];
    }
}

- (void)cardPressed:(TGCloudThemeCardView *)cardView
{
    if (_pressed != nil)
        _pressed(cardView.theme);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat groupInset = [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
    CGFloat left = groupInset + self.safeAreaInset.left;
    CGSize size = self.bounds.size;
    _scrollView.frame = CGRectMake(left, 0.0f, MAX(0.0f, size.width - left - groupInset - self.safeAreaInset.right), size.height);
    CGFloat x = TGCloudThemeCardsHorizontalInset;
    CGRect activeFrame = CGRectNull;
    for (NSUInteger i = 0; i < _cardViews.count; i++)
    {
        TGCloudThemeCardView *cardView = _cardViews[i];
        cardView.frame = CGRectMake(x, TGCloudThemeCardsVerticalInset, TGCloudThemeCardWidth, TGCloudThemeCardHeight);
        if (((TGCloudThemeCard *)_cards[i]).active)
            activeFrame = cardView.frame;
        x += TGCloudThemeCardWidth + TGCloudThemeCardSpacing;
    }
    _scrollView.contentSize = CGSizeMake(x - TGCloudThemeCardSpacing + TGCloudThemeCardsHorizontalInset, size.height);
    if (!_scrolledToActiveCard && !CGRectIsNull(activeFrame) && _scrollView.bounds.size.width > 1.0f)
    {
        _scrolledToActiveCard = true;
        [_scrollView scrollRectToVisible:CGRectInset(activeFrame, -TGCloudThemeCardsHorizontalInset, 0.0f) animated:false];
    }
}

@end

@implementation TGCloudThemeCardsCollectionItem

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
    return [TGCloudThemeCardsCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGCloudThemeCardHeight + TGCloudThemeCardsVerticalInset * 2.0f);
}

- (bool)scalesWithInterface
{
    return false;
}

- (void)setCards:(NSArray *)cards
{
    _cards = cards;
    [(TGCloudThemeCardsCollectionItemView *)[self boundView] setCards:cards];
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    TGCloudThemeCardsCollectionItemView *itemView = (TGCloudThemeCardsCollectionItemView *)view;
    itemView.pressed = _pressed;
    itemView.menuRequested = _menuRequested;
    [itemView setCards:_cards];
}

- (void)unbindView
{
    TGCloudThemeCardsCollectionItemView *itemView = (TGCloudThemeCardsCollectionItemView *)[self boundView];
    itemView.pressed = nil;
    itemView.menuRequested = nil;
    [super unbindView];
}

@end
