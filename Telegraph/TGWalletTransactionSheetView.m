#import "TGWalletTransactionSheetView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGInterfaceManager.h"
#import "TGPresentation.h"
#import "TGStarGiftTileView.h"
#import "TGWalletCard.h"
#import "TGWalletCardView.h"
#import "TGWalletModels.h"
#import "TGWalletTransactionCollectionItem.h"
#import "TGWalletUI.h"

static const CGFloat TGWalletTransactionSheetSideInset = 16.0f;
static const CGFloat TGWalletTransactionSheetButtonHeight = 52.0f;
static const CGFloat TGWalletTransactionSheetDiamondSide = 118.0f;
static const CGFloat TGWalletTransactionSheetCollectibleSide = 120.0f;
static const CGFloat TGWalletTransactionSheetPeerAvatarSide = 24.0f;

@interface TGWalletPeerValueView : UIControl
{
    TGLetteredAvatarView *_avatarView;
    UILabel *_nameLabel;
}

@property (nonatomic, readonly) int64_t peerId;

- (instancetype)initWithPeerId:(int64_t)peerId name:(NSString *)name color:(UIColor *)color presentation:(TGPresentation *)presentation;

@end

@implementation TGWalletPeerValueView

- (instancetype)initWithPeerId:(int64_t)peerId name:(NSString *)name color:(UIColor *)color presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _peerId = peerId;
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGWalletTransactionSheetPeerAvatarSide, TGWalletTransactionSheetPeerAvatarSide)];
        [_avatarView setSingleFontSize:10.0f doubleFontSize:10.0f useBoldFont:true];
        _avatarView.userInteractionEnabled = false;
        TGStarGiftSetPeerAvatar(_avatarView, peerId, TGWalletTransactionSheetPeerAvatarSide, presentation);
        [self addSubview:_avatarView];
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.backgroundColor = [UIColor clearColor];
        _nameLabel.font = TGSystemFontOfSize(15.0f);
        _nameLabel.textColor = color;
        _nameLabel.text = name;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _nameLabel.userInteractionEnabled = false;
        [self addSubview:_nameLabel];
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = name;
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size
{
    CGFloat nameWidth = CGCeil(OGPlatformTextSize(_nameLabel.text ?: @"", _nameLabel.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width);
    return CGSizeMake(MIN(size.width, TGWalletTransactionSheetPeerAvatarSide + 6.0f + nameWidth), TGWalletTransactionSheetPeerAvatarSide);
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6f : 1.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _avatarView.frame = CGRectMake(0.0f, CGFloor((bounds.size.height - TGWalletTransactionSheetPeerAvatarSide) / 2.0f), TGWalletTransactionSheetPeerAvatarSide, TGWalletTransactionSheetPeerAvatarSide);
    CGFloat nameX = TGWalletTransactionSheetPeerAvatarSide + 6.0f;
    CGFloat nameHeight = CGCeil(OGPlatformFontLineHeight(_nameLabel.font));
    _nameLabel.frame = CGRectMake(nameX, CGFloor((bounds.size.height - nameHeight) / 2.0f), MAX(0.0f, bounds.size.width - nameX), nameHeight);
}

@end

@interface TGWalletTransactionSheetView ()
{
    TGWalletTransaction *_transaction;
    NSString *_walletAddress;
    TGWalletConfiguration *_configuration;
    TGPresentationPallete *_pallete;
    TGPresentation *_presentation;

    TGModernButton *_closeButton;
    UIImageView *_diamondView;
    TGImageView *_collectibleImageView;
    UILabel *_headerTitleLabel;
    TGWalletAmountView *_amountView;
    UILabel *_fiatLabel;
    UILabel *_statusLabel;
    UIView *_commentBackgroundView;
    UILabel *_commentLabel;
    TGWalletInfoTableView *_tableView;
    UILabel *_copiedLabel;
    TGModernButton *_explorerButton;
    NSURL *_explorerUrl;
}

@end

@implementation TGWalletTransactionSheetView

- (instancetype)initWithTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress configuration:(TGWalletConfiguration *)configuration unitsPerGram:(double)unitsPerGram fiatSymbol:(NSString *)fiatSymbol
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _transaction = transaction;
        _walletAddress = walletAddress;
        _configuration = configuration;
        _presentation = [TGPresentation current];
        _pallete = _presentation.pallete;
        self.backgroundColor = _pallete.menuBackgroundColor;

        bool selfTransfer = [TGWalletTransactionAvatarView transaction:transaction isSelfTransferForWalletAddress:walletAddress];
        bool incoming = selfTransfer || transaction.direction == TGWalletTransactionDirectionIncoming;
        TGWalletNftItem *nft = transaction.nft;

        _closeButton = [[TGModernButton alloc] init];
        _closeButton.layer.cornerRadius = 22.0f;
        _closeButton.adjustsImageWhenHighlighted = false;
        _closeButton.backgroundColor = TGWalletSheetControlColor(_pallete);
        [_closeButton setImage:TGTintedImage(TGImageNamed(@"StarGiftCloseIcon"), _pallete.menuSecondaryTextColor) forState:UIControlStateNormal];
        _closeButton.accessibilityLabel = TGLocalized(@"Common.Close");
        [_closeButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_closeButton];

        if (nft != nil && !transaction.keyChange)
        {
            _collectibleImageView = [[TGImageView alloc] init];
            CGSize imageSize = CGSizeMake(TGWalletTransactionSheetCollectibleSide, TGWalletTransactionSheetCollectibleSide);
            UIImage *placeholder = TGWalletNftPlaceholderImage(nft, imageSize, 16.0f, [_pallete.menuSecondaryTextColor colorWithAlphaComponent:0.15f]);
            SSignal *signal = TGWalletNftImageSignal(nft, imageSize, 16.0f, true);
            if (signal != nil)
                [_collectibleImageView setSignal:[[SSignal single:placeholder] then:signal]];
            else
                _collectibleImageView.image = placeholder;
            [self addSubview:_collectibleImageView];

            _headerTitleLabel = [self labelWithFont:TGBoldSystemFontOfSize(20.0f) color:_pallete.menuTextColor];
            _headerTitleLabel.text = [nft displayTitle];
            bool movedWithinProfile = transaction.peer.kind == TGWalletTransactionPeerKindTelegramGift && transaction.peer.ownProfile;
            NSString *action = nil;
            if (incoming)
                action = TGLocalized(movedWithinProfile ? @"Wallet.Transaction.CollectibleMovedFromProfile" : @"Wallet.Transaction.CollectibleReceived");
            else
                action = TGLocalized(movedWithinProfile ? @"Wallet.Transaction.CollectibleMovedToProfile" : @"Wallet.Transaction.CollectibleSent");
            _statusLabel = [self labelWithFont:TGSystemFontOfSize(15.0f) color:transaction.failed ? _pallete.menuDestructiveColor : _pallete.menuSecondaryTextColor];
            _statusLabel.text = transaction.failed ? [[NSString alloc] initWithFormat:TGLocalized(@"Wallet.Transaction.FailedOperation"), action] : action;
        }
        else
        {
            _diamondView = [[UIImageView alloc] initWithImage:[TGWalletCardView gramIconWithSize:78.0f color:UIColorRGB(0x129eea) highlightColor:UIColorRGBA(0xffffff, 0.55f)]];
            _diamondView.contentMode = UIViewContentModeCenter;
            [self addSubview:_diamondView];

            if (transaction.keyChange)
            {
                _headerTitleLabel = [self labelWithFont:TGSemiboldSystemFontOfSize(17.0f) color:_pallete.menuTextColor];
                _headerTitleLabel.text = TGLocalized(@"Wallet.Transaction.KeyUpdate");
            }

            int64_t amount = transaction.keyChange ? [transaction signedDisplayAmount] : (selfTransfer ? llabs(transaction.amount) : [transaction signedDisplayAmount]);
            NSString *magnitude = TGWalletFormatGramAmount(llabs(amount), transaction.keyChange ? 5 : 3);
            NSString *amountText = amount < 0 ? [@"\u2212" stringByAppendingString:magnitude] : (incoming && !transaction.keyChange ? [@"+" stringByAppendingString:magnitude] : magnitude);
            UIColor *amountColor = incoming && !transaction.keyChange ? TGWalletConstructiveColor(_presentation) : _pallete.menuTextColor;
            _amountView = [[TGWalletAmountView alloc] init];
            _amountView.suffix = @"GRAM";
            _amountView.suffixColor = _pallete.isDark ? UIColorRGB(0x30a1f5) : UIColorRGB(0x0088ff);
            [_amountView setText:amountText integralFont:TGBoldSystemFontOfSize(48.0f) fractionalFont:TGBoldSystemFontOfSize(32.0f) color:amountColor];
            [self addSubview:_amountView];

            _fiatLabel = [self labelWithFont:TGSystemFontOfSize(15.0f) color:_pallete.menuSecondaryTextColor];
            _fiatLabel.text = unitsPerGram > 0.0 ? TGWalletFormatFiatAmount(llabs(amount), unitsPerGram, fiatSymbol, 2) : @"\u2014";
            if (transaction.failed)
            {
                _statusLabel = [self labelWithFont:TGSystemFontOfSize(15.0f) color:_pallete.menuDestructiveColor];
                _statusLabel.text = [@"\u2022 " stringByAppendingString:TGLocalized(@"Wallet.Transaction.Failed")];
            }
        }

        NSString *comment = [transaction.comment stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!transaction.commentEncrypted && comment.length != 0 && transaction.peer.kind != TGWalletTransactionPeerKindTelegramGift)
        {
            _commentBackgroundView = [[UIView alloc] init];
            _commentBackgroundView.layer.cornerRadius = 17.0f;
            _commentBackgroundView.backgroundColor = incoming ? TGWalletSheetControlColor(_pallete) : [_pallete.menuAccentColor colorWithAlphaComponent:0.15f];
            [self addSubview:_commentBackgroundView];
            _commentLabel = [self labelWithFont:TGSystemFontOfSize(15.0f) color:_pallete.menuTextColor];
            _commentLabel.numberOfLines = 0;
            _commentLabel.lineBreakMode = NSLineBreakByWordWrapping;
            _commentLabel.textAlignment = NSTextAlignmentCenter;
            _commentLabel.text = comment;
        }

        [self buildTableWithIncoming:incoming selfTransfer:selfTransfer unitsPerGram:unitsPerGram fiatSymbol:fiatSymbol];

        _copiedLabel = [self labelWithFont:TGMediumSystemFontOfSize(14.0f) color:_pallete.menuAccentColor];
        _copiedLabel.textAlignment = NSTextAlignmentCenter;
        _copiedLabel.text = TGLocalized(@"OnegramWallet.AddressCopied");
        _copiedLabel.alpha = 0.0f;

        _explorerUrl = [configuration explorerUrlForTransactionHash:transaction.transactionHash ?: transaction.transactionId];
        if (_explorerUrl != nil)
        {
            _explorerButton = [[TGModernButton alloc] init];
            _explorerButton.backgroundColor = _pallete.menuAccentColor;
            _explorerButton.layer.cornerRadius = TGWalletTransactionSheetButtonHeight / 2.0f;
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

- (void)buildTableWithIncoming:(bool)incoming selfTransfer:(bool)selfTransfer unitsPerGram:(double)unitsPerGram fiatSymbol:(NSString *)fiatSymbol
{
    TGWalletTransaction *transaction = _transaction;
    TGWalletTransactionPeer *peer = transaction.peer;
    _tableView = [[TGWalletInfoTableView alloc] initWithPallete:_pallete];
    UIColor *primaryColor = _pallete.menuTextColor;

    NSString *counterpartyTitle = TGLocalized(incoming ? @"Wallet.Transaction.Sender" : @"Wallet.Transaction.Recipient");
    bool hasPeer = (peer.kind == TGWalletTransactionPeerKindUser || peer.kind == TGWalletTransactionPeerKindChannel) && peer.peerId != 0;
    NSString *peerName = hasPeer ? TGWalletPeerDisplayName(peer.peerId) : nil;
    if (hasPeer && peerName != nil)
    {
        TGWalletPeerValueView *peerView = [[TGWalletPeerValueView alloc] initWithPeerId:peer.peerId name:peerName color:primaryColor presentation:_presentation];
        [peerView addTarget:self action:@selector(peerPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_tableView addRowWithTitle:counterpartyTitle valueView:peerView];
    }
    else if (peer.kind == TGWalletTransactionPeerKindTelegramGift || peer.kind == TGWalletTransactionPeerKindOnramp || peer.domain != nil)
    {
        [_tableView addRowWithTitle:counterpartyTitle valueView:TGWalletInfoTableLabel([TGWalletTransactionCollectionItem titleForTransaction:transaction], primaryColor)];
    }
    else if (peer.address != nil)
    {
        [_tableView addRowWithTitle:counterpartyTitle valueView:[self addressViewWithAddress:peer.address]];
    }
    else
    {
        [_tableView addRowWithTitle:counterpartyTitle valueView:TGWalletInfoTableLabel(TGWalletShortAddress(nil), primaryColor)];
    }

    bool showsSeparateAddress = peer.address != nil && (hasPeer ? peerName != nil : (peer.kind == TGWalletTransactionPeerKindOnramp || (peer.kind == TGWalletTransactionPeerKindAddress && peer.domain != nil)));
    if (showsSeparateAddress)
        [_tableView addRowWithTitle:TGLocalized(@"Wallet.Transaction.Address") valueView:[self addressViewWithAddress:peer.address]];

    if (selfTransfer || (transaction.direction == TGWalletTransactionDirectionOutgoing && !transaction.gasless))
    {
        NSString *feeText = TGWalletGramAmountWithCurrencyString(transaction.fee, 9);
        if (unitsPerGram > 0.0)
            feeText = [[NSString alloc] initWithFormat:@"%@ (%@)", feeText, TGWalletFormatFiatAmount(transaction.fee, unitsPerGram, fiatSymbol, 2)];
        [_tableView addRowWithTitle:TGLocalized(@"Wallet.Transaction.Fee") valueView:TGWalletInfoTableLabel(feeText, primaryColor)];
    }

    [_tableView addRowWithTitle:TGLocalized(@"Wallet.Transaction.Date") valueView:TGWalletInfoTableLabel(TGWalletTransactionDateText(transaction.date), primaryColor)];
    [self addSubview:_tableView];
}

- (TGWalletAddressValueView *)addressViewWithAddress:(NSString *)address
{
    TGWalletAddressValueView *view = [[TGWalletAddressValueView alloc] initWithAddress:address primaryColor:_pallete.menuTextColor secondaryColor:_pallete.menuSecondaryTextColor];
    [view addTarget:self action:@selector(addressPressed:) forControlEvents:UIControlEventTouchUpInside];
    return view;
}

- (void)presentFromController:(UIViewController *)controller
{
    [TGOnegramCardOverlay presentCardView:self placement:TGOnegramCardPlacementSheet parentController:controller];
}

static CGFloat TGWalletSheetTextHeight(UILabel *label, CGFloat width)
{
    if (label.text.length == 0)
        return 0.0f;
    if (label.numberOfLines == 1)
        return CGCeil(OGPlatformFontLineHeight(label.font));
    return CGCeil(OGPlatformTextSize(label.text, label.font, CGSizeMake(MAX(1.0f, width), CGFLOAT_MAX), NSLineBreakByWordWrapping).height);
}

static CGFloat TGWalletSheetTextWidth(UILabel *label, CGFloat maxWidth)
{
    if (label.text.length == 0)
        return 0.0f;
    return MIN(maxWidth, CGCeil(OGPlatformTextSize(label.text, label.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width));
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(bool)apply
{
    CGFloat centerX = width / 2.0f;
    CGFloat contentWidth = MAX(1.0f, width - TGWalletTransactionSheetSideInset * 2.0f);
    if (apply)
        _closeButton.frame = CGRectMake(16.0f, 16.0f, 44.0f, 44.0f);

    CGFloat y = 0.0f;
    if (_collectibleImageView != nil)
    {
        y = 44.0f;
        if (apply)
            _collectibleImageView.frame = CGRectMake(CGFloor(centerX - TGWalletTransactionSheetCollectibleSide / 2.0f), y, TGWalletTransactionSheetCollectibleSide, TGWalletTransactionSheetCollectibleSide);
        y += TGWalletTransactionSheetCollectibleSide + 16.0f;
        CGFloat titleHeight = TGWalletSheetTextHeight(_headerTitleLabel, contentWidth);
        if (apply)
            _headerTitleLabel.frame = CGRectMake(TGWalletTransactionSheetSideInset + 44.0f, y, contentWidth - 88.0f, titleHeight);
        y += titleHeight + 4.0f;
        CGFloat statusHeight = TGWalletSheetTextHeight(_statusLabel, contentWidth);
        if (apply)
            _statusLabel.frame = CGRectMake(TGWalletTransactionSheetSideInset, y, contentWidth, statusHeight);
        y += statusHeight;
    }
    else
    {
        y = 10.0f;
        if (apply)
            _diamondView.frame = CGRectMake(CGFloor(centerX - TGWalletTransactionSheetDiamondSide / 2.0f), y, TGWalletTransactionSheetDiamondSide, TGWalletTransactionSheetDiamondSide);
        y += TGWalletTransactionSheetDiamondSide - 16.0f;
        if (_headerTitleLabel != nil)
        {
            CGFloat titleHeight = TGWalletSheetTextHeight(_headerTitleLabel, contentWidth);
            if (apply)
                _headerTitleLabel.frame = CGRectMake(TGWalletTransactionSheetSideInset, y, contentWidth, titleHeight);
            y += titleHeight + 6.0f;
        }
        CGSize amountSize = [_amountView sizeThatFits:CGSizeMake(contentWidth, CGFLOAT_MAX)];
        amountSize.width = MIN(contentWidth, amountSize.width);
        if (apply)
            _amountView.frame = CGRectMake(CGFloor(centerX - amountSize.width / 2.0f), y, amountSize.width, amountSize.height);
        y += amountSize.height + 7.0f;
        CGFloat fiatWidth = TGWalletSheetTextWidth(_fiatLabel, contentWidth);
        CGFloat statusWidth = _statusLabel != nil ? TGWalletSheetTextWidth(_statusLabel, contentWidth / 2.0f) : 0.0f;
        CGFloat combinedWidth = fiatWidth + (_statusLabel != nil ? 6.0f + statusWidth : 0.0f);
        CGFloat lineHeight = TGWalletSheetTextHeight(_fiatLabel, contentWidth);
        CGFloat x = CGFloor(centerX - combinedWidth / 2.0f);
        if (apply)
        {
            _fiatLabel.frame = CGRectMake(x, y, fiatWidth, lineHeight);
            _statusLabel.frame = CGRectMake(x + fiatWidth + 6.0f, y, statusWidth, lineHeight);
        }
        y += lineHeight;
    }

    if (_commentLabel != nil)
    {
        y += 22.0f;
        CGFloat maxTextWidth = MAX(1.0f, width - 122.0f);
        CGSize textSize = OGPlatformTextSize(_commentLabel.text, _commentLabel.font, CGSizeMake(maxTextWidth, CGFLOAT_MAX), NSLineBreakByWordWrapping);
        textSize = CGSizeMake(MIN(maxTextWidth, CGCeil(textSize.width)), CGCeil(textSize.height));
        CGSize bubbleSize = CGSizeMake(textSize.width + 34.0f, MAX(34.0f, textSize.height + 14.0f));
        CGRect bubbleFrame = CGRectMake(CGFloor(centerX - bubbleSize.width / 2.0f), y, bubbleSize.width, bubbleSize.height);
        if (apply)
        {
            _commentBackgroundView.frame = bubbleFrame;
            _commentLabel.frame = CGRectMake(CGFloor(centerX - textSize.width / 2.0f), y + CGFloor((bubbleSize.height - textSize.height) / 2.0f), textSize.width, textSize.height);
        }
        y += bubbleSize.height;
    }

    y += 24.0f;
    CGFloat tableHeight = [_tableView layoutForWidth:contentWidth apply:apply];
    if (apply)
        _tableView.frame = CGRectMake(TGWalletTransactionSheetSideInset, y, contentWidth, tableHeight);
    y += tableHeight + 8.0f;

    CGFloat copiedHeight = TGWalletSheetTextHeight(_copiedLabel, contentWidth);
    if (apply)
        _copiedLabel.frame = CGRectMake(TGWalletTransactionSheetSideInset, y, contentWidth, copiedHeight);
    y += copiedHeight + 8.0f;

    if (_explorerButton != nil)
    {
        if (apply)
            _explorerButton.frame = CGRectMake(30.0f, y, width - 60.0f, TGWalletTransactionSheetButtonHeight);
        y += TGWalletTransactionSheetButtonHeight;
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

- (void)peerPressed:(TGWalletPeerValueView *)view
{
    int64_t peerId = view.peerId;
    if (peerId == 0)
        return;
    [self.overlay dismissAnimated:true completion:^
    {
        [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:nil];
    }];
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
