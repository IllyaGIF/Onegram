#import "TGCacheUsageClearCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"

static const CGFloat TGCacheUsageClearButtonHeight = 50.0f;
static const CGFloat TGCacheUsageClearTopInset = 16.0f;
static const CGFloat TGCacheUsageClearSideInset = 15.0f;

@interface TGCacheUsageClearCollectionItemView : TGCollectionItemView
{
    TGModernButton *_button;
    NSString *_title;
    NSString *_sizeText;
}

@property (nonatomic, copy) void (^pressed)(void);

- (void)setTitle:(NSString *)title sizeText:(NSString *)sizeText enabled:(bool)enabled animated:(bool)animated;

@end

@implementation TGCacheUsageClearCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;

        _button = [[TGModernButton alloc] init];
        _button.modernHighlight = true;
        _button.layer.cornerRadius = 10.0f;
        _button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_button addTarget:self action:@selector(buttonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_button];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _button.backgroundColor = presentation.pallete.collectionMenuAccentColor;
    [self updateTitle];
}

- (void)buttonPressed
{
    if (_pressed != nil)
        _pressed();
}

- (void)updateTitle
{
    UIColor *color = self.presentation.pallete.accentContrastColor ?: [UIColor whiteColor];
    if (![_button respondsToSelector:@selector(setAttributedTitle:forState:)])
    {
        _button.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        [_button setTitleColor:color forState:UIControlStateNormal];
        [_button setTitle:_sizeText.length == 0 ? _title : [[NSString alloc] initWithFormat:@"%@  %@", _title ?: @"", _sizeText] forState:UIControlStateNormal];
        return;
    }
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc] initWithString:_title ?: @"" attributes:@{NSFontAttributeName: TGSemiboldSystemFontOfSize(17.0f), NSForegroundColorAttributeName: color}];
    if (_sizeText.length != 0)
    {
        [title appendAttributedString:[[NSAttributedString alloc] initWithString:[@"  " stringByAppendingString:_sizeText] attributes:@{NSFontAttributeName: TGSystemFontOfSize(17.0f), NSForegroundColorAttributeName: [color colorWithAlphaComponent:0.75f]}]];
    }
    [_button setAttributedTitle:title forState:UIControlStateNormal];
}

- (void)setTitle:(NSString *)title sizeText:(NSString *)sizeText enabled:(bool)enabled animated:(bool)animated
{
    bool changed = !TGStringCompare(_title, title) || !TGStringCompare(_sizeText, sizeText);
    _title = title;
    _sizeText = sizeText;
    if (changed)
    {
        if (animated)
        {
            CATransition *transition = [CATransition animation];
            transition.type = kCATransitionFade;
            transition.duration = 0.2;
            [_button.titleLabel.layer addAnimation:transition forKey:@"text"];
        }
        [self updateTitle];
    }
    if (_button.enabled != enabled)
    {
        if (animated)
        {
            [UIView animateWithDuration:0.2 animations:^
            {
                _button.enabled = enabled;
            }];
        }
        else
        {
            _button.enabled = enabled;
        }
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat classicInset = [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
    CGFloat left = TGCacheUsageClearSideInset + classicInset + self.safeAreaInset.left;
    CGFloat width = MAX(0.0f, bounds.size.width - left - TGCacheUsageClearSideInset - classicInset - self.safeAreaInset.right);
    _button.frame = CGRectMake(left, TGCacheUsageClearTopInset, width, TGCacheUsageClearButtonHeight);
}

@end

@interface TGCacheUsageClearCollectionItem ()
{
    NSString *_title;
    NSString *_sizeText;
    bool _enabled;
}

@end

@implementation TGCacheUsageClearCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGCacheUsageClearCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGCacheUsageClearTopInset + TGCacheUsageClearButtonHeight);
}

- (void)bindView:(TGCacheUsageClearCollectionItemView *)view
{
    [super bindView:view];
    view.pressed = _pressed;
    [view setTitle:_title sizeText:_sizeText enabled:_enabled animated:false];
}

- (void)unbindView
{
    ((TGCacheUsageClearCollectionItemView *)[self boundView]).pressed = nil;
    [super unbindView];
}

- (void)setTitle:(NSString *)title sizeText:(NSString *)sizeText enabled:(bool)enabled
{
    bool animated = [self boundView] != nil;
    _title = title;
    _sizeText = sizeText;
    _enabled = enabled;
    [(TGCacheUsageClearCollectionItemView *)[self boundView] setTitle:title sizeText:sizeText enabled:enabled animated:animated];
}

@end
