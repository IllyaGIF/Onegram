#import "TGWalletCollectibleSheetView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGPresentation.h"
#import "TGWalletModels.h"
#import "TGWalletUI.h"

static const CGFloat TGWalletCollectibleSheetSideInset = 16.0f;
static const CGFloat TGWalletCollectibleSheetImageSide = 200.0f;
static const CGFloat TGWalletCollectibleSheetButtonHeight = 52.0f;
static const NSInteger TGWalletCollectibleSheetDescriptionLines = 6;

@interface TGWalletCollectibleSheetView ()
{
    TGWalletNftItem *_item;
    TGPresentationPallete *_pallete;
    TGModernButton *_closeButton;
    TGImageView *_imageView;
    UILabel *_titleLabel;
    UILabel *_descriptionLabel;
    TGWalletInfoTableView *_tableView;
    UILabel *_copiedLabel;
    TGModernButton *_explorerButton;
    NSURL *_explorerUrl;
}

@end

@implementation TGWalletCollectibleSheetView

- (instancetype)initWithItem:(TGWalletNftItem *)item configuration:(TGWalletConfiguration *)configuration
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _item = item;
        _pallete = [TGPresentation current].pallete;
        self.backgroundColor = _pallete.menuBackgroundColor;

        _closeButton = [[TGModernButton alloc] init];
        _closeButton.layer.cornerRadius = 22.0f;
        _closeButton.adjustsImageWhenHighlighted = false;
        _closeButton.backgroundColor = TGWalletSheetControlColor(_pallete);
        [_closeButton setImage:TGTintedImage(TGImageNamed(@"StarGiftCloseIcon"), _pallete.menuSecondaryTextColor) forState:UIControlStateNormal];
        _closeButton.accessibilityLabel = TGLocalized(@"Common.Close");
        [_closeButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_closeButton];

        _imageView = [[TGImageView alloc] init];
        CGSize imageSize = CGSizeMake(TGWalletCollectibleSheetImageSide, TGWalletCollectibleSheetImageSide);
        UIImage *placeholder = TGWalletNftPlaceholderImage(item, imageSize, 16.0f, [_pallete.menuSecondaryTextColor colorWithAlphaComponent:0.15f]);
        SSignal *signal = TGWalletNftImageSignal(item, imageSize, 16.0f, true);
        if (signal != nil)
            [_imageView setSignal:[[SSignal single:placeholder] then:signal]];
        else
            _imageView.image = placeholder;
        [self addSubview:_imageView];

        _titleLabel = [self labelWithFont:TGBoldSystemFontOfSize(20.0f) color:_pallete.menuTextColor];
        _titleLabel.text = [item displayTitle];
        _titleLabel.numberOfLines = 2;

        if (item.itemDescription.length != 0)
        {
            _descriptionLabel = [self labelWithFont:TGSystemFontOfSize(15.0f) color:_pallete.menuSecondaryTextColor];
            _descriptionLabel.numberOfLines = TGWalletCollectibleSheetDescriptionLines;
            _descriptionLabel.text = item.itemDescription;
        }

        _tableView = [[TGWalletInfoTableView alloc] initWithPallete:_pallete];
        for (TGWalletNftAttribute *attribute in item.attributes)
            [_tableView addRowWithTitle:attribute.traitType valueView:TGWalletInfoTableLabel(attribute.value, _pallete.menuTextColor)];
        TGWalletAddressValueView *addressView = [[TGWalletAddressValueView alloc] initWithAddress:item.address primaryColor:_pallete.menuTextColor secondaryColor:_pallete.menuSecondaryTextColor];
        [addressView addTarget:self action:@selector(addressPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_tableView addRowWithTitle:TGLocalized(@"Wallet.Transaction.Address") valueView:addressView];
        [self addSubview:_tableView];

        _copiedLabel = [self labelWithFont:TGMediumSystemFontOfSize(14.0f) color:_pallete.menuAccentColor];
        _copiedLabel.text = TGLocalized(@"OnegramWallet.AddressCopied");
        _copiedLabel.alpha = 0.0f;

        _explorerUrl = [configuration explorerUrlForAddress:item.address];
        if (_explorerUrl != nil)
        {
            _explorerButton = [[TGModernButton alloc] init];
            _explorerButton.backgroundColor = _pallete.menuAccentColor;
            _explorerButton.layer.cornerRadius = TGWalletCollectibleSheetButtonHeight / 2.0f;
            _explorerButton.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
            [_explorerButton setTitleColor:_pallete.accentContrastColor];
            [_explorerButton setTitle:TGLocalized(@"Wallet.ViewInExplorer") forState:UIControlStateNormal];
            [_explorerButton addTarget:self action:@selector(explorerPressed) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:_explorerButton];
        }
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textColor = color;
    label.textAlignment = NSTextAlignmentCenter;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:label];
    return label;
}

- (void)presentFromController:(UIViewController *)controller
{
    [TGOnegramCardOverlay presentCardView:self placement:TGOnegramCardPlacementSheet parentController:controller];
}

static CGFloat TGWalletCollectibleSheetTextHeight(UILabel *label, CGFloat width)
{
    if (label.text.length == 0)
        return 0.0f;
    CGFloat lineHeight = CGCeil(OGPlatformFontLineHeight(label.font));
    CGFloat height = CGCeil(OGPlatformTextSize(label.text, label.font, CGSizeMake(MAX(1.0f, width), CGFLOAT_MAX), NSLineBreakByWordWrapping).height);
    if (label.numberOfLines > 0)
        height = MIN(height, lineHeight * label.numberOfLines);
    return MAX(lineHeight, height);
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(bool)apply
{
    CGFloat centerX = width / 2.0f;
    CGFloat contentWidth = MAX(1.0f, width - TGWalletCollectibleSheetSideInset * 2.0f);
    if (apply)
        _closeButton.frame = CGRectMake(16.0f, 16.0f, 44.0f, 44.0f);
    CGFloat y = 44.0f;
    if (apply)
        _imageView.frame = CGRectMake(CGFloor(centerX - TGWalletCollectibleSheetImageSide / 2.0f), y, TGWalletCollectibleSheetImageSide, TGWalletCollectibleSheetImageSide);
    y += TGWalletCollectibleSheetImageSide + 16.0f;

    CGFloat titleWidth = MAX(1.0f, contentWidth - 60.0f);
    CGFloat titleHeight = TGWalletCollectibleSheetTextHeight(_titleLabel, titleWidth);
    if (apply)
        _titleLabel.frame = CGRectMake(CGFloor(centerX - titleWidth / 2.0f), y, titleWidth, titleHeight);
    y += titleHeight;

    if (_descriptionLabel != nil)
    {
        y += 6.0f;
        CGFloat descriptionHeight = TGWalletCollectibleSheetTextHeight(_descriptionLabel, titleWidth);
        if (apply)
            _descriptionLabel.frame = CGRectMake(CGFloor(centerX - titleWidth / 2.0f), y, titleWidth, descriptionHeight);
        y += descriptionHeight;
    }

    y += 24.0f;
    CGFloat tableHeight = [_tableView layoutForWidth:contentWidth apply:apply];
    if (apply)
        _tableView.frame = CGRectMake(TGWalletCollectibleSheetSideInset, y, contentWidth, tableHeight);
    y += tableHeight + 8.0f;

    CGFloat copiedHeight = CGCeil(OGPlatformFontLineHeight(_copiedLabel.font));
    if (apply)
        _copiedLabel.frame = CGRectMake(TGWalletCollectibleSheetSideInset, y, contentWidth, copiedHeight);
    y += copiedHeight + 8.0f;

    if (_explorerButton != nil)
    {
        if (apply)
            _explorerButton.frame = CGRectMake(30.0f, y, width - 60.0f, TGWalletCollectibleSheetButtonHeight);
        y += TGWalletCollectibleSheetButtonHeight;
    }
    y += 12.0f;
    return CGCeil(y);
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    return [self layoutForWidth:width apply:false];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self layoutForWidth:self.bounds.size.width apply:true];
}

- (void)closePressed
{
    [self.overlay dismissAnimated:true completion:nil];
}

- (void)addressPressed:(TGWalletAddressValueView *)view
{
    if (view.address.length == 0)
        return;
    [[UIPasteboard generalPasteboard] setString:view.address];
    [_copiedLabel.layer removeAllAnimations];
    _copiedLabel.alpha = 1.0f;
    UILabel *copiedLabel = _copiedLabel;
    [UIView animateWithDuration:0.3 delay:1.5 options:UIViewAnimationOptionBeginFromCurrentState animations:^
    {
        copiedLabel.alpha = 0.0f;
    } completion:nil];
}

- (void)explorerPressed
{
    NSURL *url = _explorerUrl;
    if (url == nil)
        return;
    [self.overlay dismissAnimated:true completion:^
    {
        [[UIApplication sharedApplication] openURL:url];
    }];
}

@end
