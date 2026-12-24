#import "TGWalletInfoParagraphCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGWalletUI.h"

static const CGFloat TGWalletInfoParagraphSideInset = 16.0f;
static const CGFloat TGWalletInfoParagraphOuterInset = 32.0f;
static const CGFloat TGWalletInfoParagraphMaxWidth = 430.0f;
static const CGFloat TGWalletInfoParagraphTextLeft = 40.0f;
static const CGFloat TGWalletInfoParagraphTextRight = 24.0f;
static const CGFloat TGWalletInfoParagraphTopInset = 9.0f;
static const CGFloat TGWalletInfoParagraphSpacing = 5.0f;
static const CGFloat TGWalletInfoParagraphBottomInset = 20.0f;

static UIFont *TGWalletInfoParagraphTitleFont(void)
{
    return TGSemiboldSystemFontOfSize(16.0f);
}

static UIFont *TGWalletInfoParagraphTextFont(void)
{
    return TGSystemFontOfSize(15.0f);
}

static CGRect TGWalletInfoParagraphFrame(CGFloat containerWidth, UIEdgeInsets safeAreaInset)
{
    CGFloat available = MAX(1.0f, containerWidth - safeAreaInset.left - safeAreaInset.right - TGWalletInfoParagraphSideInset * 2.0f);
    CGFloat width = MAX(1.0f, CGFloor(MIN(TGWalletInfoParagraphMaxWidth, available)) - TGWalletInfoParagraphOuterInset * 2.0f);
    CGFloat left = CGFloor(safeAreaInset.left + (containerWidth - safeAreaInset.left - safeAreaInset.right - width) / 2.0f);
    return CGRectMake(left, 0.0f, width, 0.0f);
}

static CGSize TGWalletInfoParagraphTextSize(NSString *text, UIFont *font, CGFloat width)
{
    if (text.length == 0)
        return CGSizeZero;
    CGSize size = OGPlatformTextSize(text, font, CGSizeMake(width, CGFLOAT_MAX), NSLineBreakByWordWrapping);
    return CGSizeMake(MIN(width, CGCeil(size.width)), CGCeil(size.height));
}

@interface TGWalletInfoParagraphCollectionItemView : TGCollectionItemView
{
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UILabel *_textLabel;
    NSString *_iconName;
}

- (void)setIconName:(NSString *)iconName title:(NSString *)title text:(NSString *)text;

@end

@implementation TGWalletInfoParagraphCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;
        _iconView = [[UIImageView alloc] init];
        [self addSubview:_iconView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGWalletInfoParagraphTitleFont();
        _titleLabel.numberOfLines = 0;
        [self addSubview:_titleLabel];
        _textLabel = [[UILabel alloc] init];
        _textLabel.backgroundColor = [UIColor clearColor];
        _textLabel.font = TGWalletInfoParagraphTextFont();
        _textLabel.numberOfLines = 0;
        [self addSubview:_textLabel];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _textLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    [self updateIcon];
}

- (void)updateIcon
{
    _iconView.image = _iconName == nil ? nil : TGWalletTintedIcon(_iconName, self.presentation.pallete.collectionMenuAccentColor);
    [self setNeedsLayout];
}

- (void)setIconName:(NSString *)iconName title:(NSString *)title text:(NSString *)text
{
    _iconName = iconName;
    _titleLabel.text = title;
    _textLabel.text = text;
    [self updateIcon];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect frame = TGWalletInfoParagraphFrame(self.bounds.size.width, self.safeAreaInset);
    CGFloat textWidth = MAX(1.0f, frame.size.width - TGWalletInfoParagraphTextLeft - TGWalletInfoParagraphTextRight);
    CGSize titleSize = TGWalletInfoParagraphTextSize(_titleLabel.text, _titleLabel.font, textWidth);
    CGSize textSize = TGWalletInfoParagraphTextSize(_textLabel.text, _textLabel.font, textWidth);
    _titleLabel.frame = CGRectMake(frame.origin.x + TGWalletInfoParagraphTextLeft, TGWalletInfoParagraphTopInset, textWidth, titleSize.height);
    _textLabel.frame = CGRectMake(frame.origin.x + TGWalletInfoParagraphTextLeft, TGWalletInfoParagraphTopInset + titleSize.height + TGWalletInfoParagraphSpacing, textWidth, textSize.height);
    CGSize iconSize = _iconView.image.size;
    _iconView.frame = CGRectMake(CGFloor(frame.origin.x + 15.0f - iconSize.width / 2.0f), CGFloor(TGWalletInfoParagraphTopInset + 18.0f - iconSize.height / 2.0f), iconSize.width, iconSize.height);
}

@end

@interface TGWalletInfoParagraphCollectionItem ()
{
    NSString *_iconName;
    NSString *_title;
    NSString *_text;
}

@end

@implementation TGWalletInfoParagraphCollectionItem


- (bool)scalesWithInterface
{
    return false;
}
- (instancetype)initWithIconName:(NSString *)iconName title:(NSString *)title text:(NSString *)text
{
    self = [super init];
    if (self != nil)
    {
        _iconName = iconName;
        _title = title;
        _text = text;
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletInfoParagraphCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return [self itemSizeForContainerSize:containerSize safeAreaInset:UIEdgeInsetsZero];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    CGRect frame = TGWalletInfoParagraphFrame(containerSize.width, safeAreaInset);
    CGFloat textWidth = MAX(1.0f, frame.size.width - TGWalletInfoParagraphTextLeft - TGWalletInfoParagraphTextRight);
    CGFloat titleHeight = TGWalletInfoParagraphTextSize(_title, TGWalletInfoParagraphTitleFont(), textWidth).height;
    CGFloat textHeight = TGWalletInfoParagraphTextSize(_text, TGWalletInfoParagraphTextFont(), textWidth).height;
    return CGSizeMake(containerSize.width, TGWalletInfoParagraphTopInset + titleHeight + textHeight + TGWalletInfoParagraphBottomInset);
}

- (void)bindView:(TGWalletInfoParagraphCollectionItemView *)view
{
    [super bindView:view];
    [view setIconName:_iconName title:_title text:_text];
}

@end
