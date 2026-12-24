#import "TGWalletTransactionCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGWalletCard.h"
#import "TGWalletCardView.h"
#import "TGWalletModels.h"
#import "TGWalletUI.h"

static const CGFloat TGWalletTransactionRowHeight = 79.0f;
static const CGFloat TGWalletTransactionCollectibleExtraHeight = 31.0f;
static const CGFloat TGWalletTransactionTopInset = 9.0f;
static const CGFloat TGWalletTransactionSideInset = 16.0f;
static const CGFloat TGWalletTransactionTextOffset = 46.0f;
static const CGFloat TGWalletTransactionCollectibleHeight = 44.0f;
static const CGFloat TGWalletTransactionCollectibleImageSide = 40.0f;

@interface TGWalletAddressTitleView : UIView
{
    NSArray *_backgrounds;
    NSArray *_labels;
}

- (void)setAddress:(NSString *)address textColor:(UIColor *)textColor backgroundColor:(UIColor *)backgroundColor;

@end

@implementation TGWalletAddressTitleView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        NSMutableArray *backgrounds = [[NSMutableArray alloc] init];
        NSMutableArray *labels = [[NSMutableArray alloc] init];
        for (int index = 0; index < 3; index++)
        {
            UIView *background = [[UIView alloc] initWithFrame:CGRectMake(index * 52.0f, 0.0f, 48.0f, 22.0f)];
            background.layer.cornerRadius = 6.0f;
            [self addSubview:background];
            [backgrounds addObject:background];
            UILabel *label = [[UILabel alloc] initWithFrame:background.bounds];
            label.backgroundColor = [UIColor clearColor];
            label.font = TGWalletMonospaceFont(16.0f, true);
            label.textAlignment = NSTextAlignmentCenter;
            [background addSubview:label];
            [labels addObject:label];
            if (index == 1)
            {
                CAGradientLayer *mask = [CAGradientLayer layer];
                mask.frame = label.bounds;
                mask.startPoint = CGPointMake(0.0f, 0.5f);
                mask.endPoint = CGPointMake(1.0f, 0.5f);
                mask.colors = @[(__bridge id)[UIColor blackColor].CGColor, (__bridge id)[UIColor blackColor].CGColor, (__bridge id)[UIColor clearColor].CGColor, (__bridge id)[UIColor blackColor].CGColor, (__bridge id)[UIColor blackColor].CGColor];
                mask.locations = @[@0.0f, @0.15f, @0.5f, @0.85f, @1.0f];
                label.layer.mask = mask;
            }
        }
        _backgrounds = backgrounds;
        _labels = labels;
    }
    return self;
}

- (void)setAddress:(NSString *)address textColor:(UIColor *)textColor backgroundColor:(UIColor *)backgroundColor
{
    NSArray *groups = @[
        [address substringToIndex:4],
        [[address substringWithRange:NSMakeRange(4, 2)] stringByAppendingString:[address substringWithRange:NSMakeRange(address.length - 6, 2)]],
        [address substringFromIndex:address.length - 4]
    ];
    for (NSUInteger index = 0; index < groups.count; index++)
    {
        UILabel *label = [_labels objectAtIndex:index];
        label.text = [groups objectAtIndex:index];
        label.textColor = textColor;
        ((UIView *)[_backgrounds objectAtIndex:index]).backgroundColor = backgroundColor;
    }
    self.accessibilityLabel = address;
}

- (CGSize)sizeThatFits:(CGSize)__unused size
{
    return CGSizeMake(152.0f, 22.0f);
}

@end

@interface TGWalletTransactionCollectionItemView : TGCollectionItemView
{
    TGWalletTransactionAvatarView *_avatarView;
    UILabel *_titleLabel;
    TGWalletAddressTitleView *_addressTitleView;
    UILabel *_subtitleLabel;
    UILabel *_dateLabel;
    TGWalletAmountView *_amountView;
    UIView *_collectibleBackgroundView;
    TGImageView *_collectibleImageView;
    UILabel *_collectibleTitleLabel;
    UILabel *_collectibleSubtitleLabel;
    TGWalletTransaction *_transaction;
    NSString *_walletAddress;
    NSString *_titleAddress;
    NSString *_collectibleAddress;
}

- (void)setTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress;

@end

@implementation TGWalletTransactionCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _avatarView = [[TGWalletTransactionAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 40.0f, 40.0f)];
        [self addSubview:_avatarView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        _addressTitleView = [[TGWalletAddressTitleView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 152.0f, 22.0f)];
        _addressTitleView.hidden = true;
        [self addSubview:_addressTitleView];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.font = TGSystemFontOfSize(15.0f);
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_subtitleLabel];

        _dateLabel = [[UILabel alloc] init];
        _dateLabel.backgroundColor = [UIColor clearColor];
        _dateLabel.font = TGSystemFontOfSize(14.0f);
        _dateLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_dateLabel];

        _amountView = [[TGWalletAmountView alloc] init];
        _amountView.iconSpacing = 1.0f;
        [self addSubview:_amountView];

        _collectibleBackgroundView = [[UIView alloc] init];
        _collectibleBackgroundView.layer.cornerRadius = 10.0f;
        _collectibleBackgroundView.userInteractionEnabled = false;
        _collectibleBackgroundView.hidden = true;
        [self addSubview:_collectibleBackgroundView];

        _collectibleImageView = [[TGImageView alloc] init];
        _collectibleImageView.userInteractionEnabled = false;
        _collectibleImageView.hidden = true;
        [self addSubview:_collectibleImageView];

        _collectibleTitleLabel = [[UILabel alloc] init];
        _collectibleTitleLabel.backgroundColor = [UIColor clearColor];
        _collectibleTitleLabel.font = TGSystemFontOfSize(14.0f);
        _collectibleTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _collectibleTitleLabel.hidden = true;
        [self addSubview:_collectibleTitleLabel];

        _collectibleSubtitleLabel = [[UILabel alloc] init];
        _collectibleSubtitleLabel.backgroundColor = [UIColor clearColor];
        _collectibleSubtitleLabel.font = TGSemiboldSystemFontOfSize(14.0f);
        _collectibleSubtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _collectibleSubtitleLabel.hidden = true;
        [self addSubview:_collectibleSubtitleLabel];

        self.isAccessibilityElement = true;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        self.separatorInset = TGWalletTransactionSideInset + TGWalletTransactionTextOffset;
#endif
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    if (_transaction != nil)
        [self updateContent];
}

- (void)setTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress
{
    _transaction = transaction;
    _walletAddress = walletAddress;
    [self updateContent];
}

- (void)updateContent
{
    TGPresentation *presentation = self.presentation;
    TGWalletTransaction *transaction = _transaction;
    if (presentation == nil || transaction == nil)
        return;

    UIColor *primaryColor = presentation.pallete.collectionMenuTextColor;
    UIColor *secondaryColor = presentation.pallete.collectionMenuVariantColor;
    UIColor *destructiveColor = presentation.pallete.collectionMenuDestructiveColor;
    UIColor *constructiveColor = TGWalletConstructiveColor(presentation);

    [_avatarView setTransaction:transaction walletAddress:_walletAddress presentation:presentation];

    bool selfTransfer = [TGWalletTransactionAvatarView transaction:transaction isSelfTransferForWalletAddress:_walletAddress];
    bool incoming = selfTransfer || transaction.direction == TGWalletTransactionDirectionIncoming;
    TGWalletNftItem *nft = transaction.nft;

    NSString *subtitle = nil;
    int64_t amountValue = 0;
    UIColor *amountColor = primaryColor;
    if (transaction.keyChange)
    {
        subtitle = TGLocalized(@"Wallet.Transaction.KeyUpdate");
        amountValue = [transaction signedDisplayAmount];
    }
    else
    {
        if (incoming)
        {
            if (nft != nil)
                subtitle = TGLocalized(@"Wallet.Transaction.IncomingCollectible");
            else
                subtitle = TGLocalized(transaction.peer.kind == TGWalletTransactionPeerKindUser ? @"Wallet.Transaction.IncomingTransfer" : @"Wallet.Transaction.Deposit");
            amountColor = constructiveColor;
        }
        else
        {
            if (nft != nil)
                subtitle = TGLocalized(@"Wallet.Transaction.OutgoingCollectible");
            else
                subtitle = TGLocalized(transaction.peer.kind == TGWalletTransactionPeerKindUser ? @"Wallet.Transaction.OutgoingTransfer" : @"Wallet.Transaction.Withdrawal");
        }
        amountValue = selfTransfer ? llabs(transaction.amount) : [transaction signedDisplayAmount];
        if (transaction.peer.kind == TGWalletTransactionPeerKindOnramp && transaction.peer.providerName.length != 0)
            subtitle = transaction.peer.providerName;
        if (transaction.peer.kind == TGWalletTransactionPeerKindTelegramGift && transaction.peer.ownProfile)
            subtitle = TGLocalized(incoming ? @"Wallet.Transaction.MovedFromProfile" : @"Wallet.Transaction.MovedToProfile");
    }
    UIColor *amountIconColor = nft != nil ? amountColor : nil;
    if (transaction.failed)
    {
        subtitle = TGLocalized(@"Wallet.Transaction.Failed");
        amountColor = destructiveColor;
        amountIconColor = destructiveColor;
    }

    _titleLabel.textColor = primaryColor;
    _titleAddress = nil;
    NSString *title = [TGWalletTransactionCollectionItem titleForTransaction:transaction];
    if (transaction.peer.kind == TGWalletTransactionPeerKindAddress && transaction.peer.domain == nil && transaction.peer.address.length > 12)
        _titleAddress = transaction.peer.address;
    _titleLabel.text = title;
    _titleLabel.hidden = _titleAddress != nil;
    _addressTitleView.hidden = _titleAddress == nil;
    if (_titleAddress != nil)
        [_addressTitleView setAddress:_titleAddress textColor:primaryColor backgroundColor:[secondaryColor colorWithAlphaComponent:0.08f]];

    _subtitleLabel.text = subtitle;
    _subtitleLabel.textColor = primaryColor;
    _subtitleLabel.hidden = nft != nil;

    _dateLabel.text = TGWalletTransactionDateText(transaction.date);
    _dateLabel.textColor = secondaryColor;

    NSString *amountText = nil;
    UIImage *amountIcon = nil;
    if (nft != nil && !transaction.keyChange)
    {
        amountText = [(incoming ? @"+" : @"–") stringByAppendingString:[effectiveLocalization() getPluralized:@"Wallet.Transaction.ItemCount" count:1]];
        amountIcon = TGWalletTintedIcon(@"WalletTransactionCollectible.png", amountIconColor);
    }
    else
    {
        amountText = TGWalletSignedGramAmountText(amountValue, transaction.keyChange ? 5 : 3);
        amountIcon = TGWalletTintedIcon(@"WalletTransactionGram.png", amountIconColor);
    }
    _amountView.icon = amountIcon;
    _amountView.iconOffsetY = TGScreenPixel;
    [_amountView setText:amountText integralFont:TGSemiboldSystemFontOfSize(15.0f) fractionalFont:TGSemiboldSystemFontOfSize(12.0f) color:amountColor];

    _collectibleBackgroundView.hidden = nft == nil;
    _collectibleImageView.hidden = nft == nil;
    _collectibleTitleLabel.hidden = nft == nil;
    _collectibleSubtitleLabel.hidden = nft == nil;
    if (nft != nil)
    {
        _collectibleBackgroundView.backgroundColor = [secondaryColor colorWithAlphaComponent:0.08f];
        _collectibleTitleLabel.text = [nft displayTitle];
        _collectibleTitleLabel.textColor = primaryColor;
        bool movedWithinProfile = transaction.peer.kind == TGWalletTransactionPeerKindTelegramGift && transaction.peer.ownProfile;
        NSString *action = nil;
        if (incoming)
            action = TGLocalized(movedWithinProfile ? @"Wallet.Transaction.CollectibleMovedFromProfile" : @"Wallet.Transaction.CollectibleReceived");
        else
            action = TGLocalized(movedWithinProfile ? @"Wallet.Transaction.CollectibleMovedToProfile" : @"Wallet.Transaction.CollectibleSent");
        _collectibleSubtitleLabel.text = transaction.failed ? [[NSString alloc] initWithFormat:TGLocalized(@"Wallet.Transaction.FailedOperation"), action] : action;
        _collectibleSubtitleLabel.textColor = transaction.failed ? destructiveColor : primaryColor;
        if (![_collectibleAddress isEqualToString:nft.address])
        {
            _collectibleAddress = nft.address;
            CGSize imageSize = CGSizeMake(TGWalletTransactionCollectibleImageSide, TGWalletTransactionCollectibleImageSide);
            SSignal *signal = TGWalletNftImageSignal(nft, imageSize, 8.0f, false);
            UIImage *placeholder = TGWalletNftPlaceholderImage(nft, imageSize, 8.0f, [secondaryColor colorWithAlphaComponent:0.15f]);
            if (signal != nil)
                [_collectibleImageView setSignal:[[SSignal single:placeholder] then:signal]];
            else
            {
                [_collectibleImageView reset];
                _collectibleImageView.image = placeholder;
            }
        }
    }
    else if (_collectibleAddress != nil)
    {
        _collectibleAddress = nil;
        [_collectibleImageView reset];
    }

    self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@, %@, %@, %@", title ?: @"", nft != nil ? (_collectibleTitleLabel.text ?: @"") : (subtitle ?: @""), amountText ?: @"", _dateLabel.text ?: @""];
    [self setNeedsLayout];
}

static CGFloat TGWalletLineHeight(UIFont *font)
{
    return CGCeil(OGPlatformFontLineHeight(font));
}

static CGFloat TGWalletTextWidth(UILabel *label, CGFloat maxWidth)
{
    if (label.text.length == 0)
        return 0.0f;
    return MIN(maxWidth, CGCeil(OGPlatformTextSize(label.text, label.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width));
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (_transaction == nil)
        return;

    CGRect contentFrame = TGWalletCollectionContentFrame(self);
    CGFloat left = CGRectGetMinX(contentFrame) + TGWalletTransactionSideInset;
    CGFloat right = CGRectGetMaxX(contentFrame) - TGWalletTransactionSideInset;
    CGFloat top = TGWalletTransactionTopInset;
    CGFloat textX = left + TGWalletTransactionTextOffset;
    CGFloat textWidth = MAX(0.0f, right - textX);

    _avatarView.frame = CGRectMake(left - 4.0f, top + 2.0f, 40.0f, 40.0f);

    CGFloat titleHeight = TGWalletLineHeight(_titleLabel.font);
    CGFloat subtitleHeight = TGWalletLineHeight(_subtitleLabel.font);
    CGFloat dateHeight = TGWalletLineHeight(_dateLabel.font);

    CGSize amountSize = [_amountView sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    amountSize.width = MIN(amountSize.width, textWidth);
    CGFloat titleWidth = MAX(0.0f, textWidth - amountSize.width - 12.0f);
    CGFloat y = top + 2.0f;
    _amountView.frame = CGRectMake(right - amountSize.width, y + CGFloor((titleHeight - amountSize.height) / 2.0f), amountSize.width, amountSize.height);

    _titleLabel.frame = CGRectMake(textX, y, titleWidth, titleHeight);
    if (_titleAddress != nil)
    {
        CGFloat scale = MIN(1.0f, titleWidth / 152.0f);
        _addressTitleView.transform = CGAffineTransformIdentity;
        _addressTitleView.frame = CGRectMake(0.0f, 0.0f, 152.0f, 22.0f);
        _addressTitleView.transform = CGAffineTransformMakeScale(scale, scale);
        _addressTitleView.center = CGPointMake(textX + 152.0f * scale / 2.0f, y + titleHeight / 2.0f);
    }
    y += titleHeight + 2.0f;

    if (_transaction.nft != nil)
    {
        y += 4.0f;
        CGFloat textMax = MAX(0.0f, textWidth - 50.0f - 8.0f);
        CGFloat contentWidth = MIN(textWidth, 50.0f + MAX(TGWalletTextWidth(_collectibleTitleLabel, textMax), TGWalletTextWidth(_collectibleSubtitleLabel, textMax)) + 10.0f);
        CGRect cardFrame = CGRectMake(textX, y, contentWidth, TGWalletTransactionCollectibleHeight);
        _collectibleBackgroundView.frame = cardFrame;
        _collectibleImageView.frame = CGRectMake(cardFrame.origin.x + 2.0f, cardFrame.origin.y + 2.0f, TGWalletTransactionCollectibleImageSide, TGWalletTransactionCollectibleImageSide);
        CGFloat labelWidth = MAX(0.0f, contentWidth - 50.0f - 8.0f);
        _collectibleTitleLabel.frame = CGRectMake(cardFrame.origin.x + 50.0f, cardFrame.origin.y + 5.0f + TGScreenPixel, labelWidth, TGWalletLineHeight(_collectibleTitleLabel.font));
        _collectibleSubtitleLabel.frame = CGRectMake(cardFrame.origin.x + 50.0f, cardFrame.origin.y + 23.0f, labelWidth, TGWalletLineHeight(_collectibleSubtitleLabel.font));
        y = top + 2.0f + titleHeight + 2.0f + subtitleHeight + 4.0f + TGWalletTransactionCollectibleExtraHeight;
    }
    else
    {
        _subtitleLabel.frame = CGRectMake(textX, y, textWidth, subtitleHeight);
        y += subtitleHeight + 4.0f;
    }
    _dateLabel.frame = CGRectMake(textX, y, textWidth, dateHeight);
}

@end

@implementation TGWalletTransactionCollectionItem


- (bool)scalesWithInterface
{
    return false;
}
- (instancetype)initWithTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress
{
    self = [super init];
    if (self != nil)
    {
        _transaction = transaction;
        _walletAddress = walletAddress;
        self.selectable = true;
        self.highlightable = true;
        self.deselectAutomatically = true;
    }
    return self;
}

+ (NSString *)titleForTransaction:(TGWalletTransaction *)transaction
{
    TGWalletTransactionPeer *peer = transaction.peer;
    switch (peer.kind)
    {
        case TGWalletTransactionPeerKindUser:
        case TGWalletTransactionPeerKindChannel:
            return TGWalletPeerDisplayName(peer.peerId) ?: (peer.domain ?: TGWalletShortAddress(peer.address));
        case TGWalletTransactionPeerKindTelegramGift:
            return TGLocalized(@"Wallet.Transaction.Telegram");
        case TGWalletTransactionPeerKindAddress:
            return peer.domain ?: TGWalletShortAddress(peer.address);
        case TGWalletTransactionPeerKindOnramp:
            return TGLocalized([peer.providerName isEqualToString:@"MoonPay"] ? @"Wallet.Transaction.CardTopUp" : @"Wallet.Transaction.CryptoTopUp");
        case TGWalletTransactionPeerKindUnsupported:
            return TGWalletShortAddress(nil);
    }
    return TGWalletShortAddress(peer.address);
}

- (void)setTransaction:(TGWalletTransaction *)transaction
{
    _transaction = transaction;
    if (self.boundView != nil)
        [(TGWalletTransactionCollectionItemView *)self.boundView setTransaction:_transaction walletAddress:_walletAddress];
}

- (void)setWalletAddress:(NSString *)walletAddress
{
    _walletAddress = walletAddress;
    if (self.boundView != nil)
        [(TGWalletTransactionCollectionItemView *)self.boundView setTransaction:_transaction walletAddress:_walletAddress];
}

- (Class)itemViewClass
{
    return [TGWalletTransactionCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGWalletTransactionRowHeight + (_transaction.nft != nil ? TGWalletTransactionCollectibleExtraHeight : 0.0f));
}

- (void)bindView:(TGWalletTransactionCollectionItemView *)view
{
    [super bindView:view];
    [view setTransaction:_transaction walletAddress:_walletAddress];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed(_transaction);
}

@end
