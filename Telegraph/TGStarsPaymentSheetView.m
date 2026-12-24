#import "TGStarsPaymentSheetView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCustomAlertView.h"
#import "TGPaidMessagesConfirmation.h"
#import "TGPaidMessagesSignals.h"
#import "TGPresentation.h"
#import "TGSharedMediaSignals.h"
#import "TGSharedMediaUtils.h"
#import "TGSharedPhotoSignals.h"
#import "TGStarGiftTileView.h"
#import "TGStarsPaymentSignals.h"
#import "TGTelegramNetworking.h"
#import "TGWalletUI.h"

static const CGFloat TGStarsPaymentSheetSideInset = 16.0f;
static const CGFloat TGStarsPaymentSheetButtonHeight = 52.0f;
static const CGFloat TGStarsPaymentSheetIconSide = 90.0f;
static const CGFloat TGStarsPaymentSheetIconTop = 34.0f;

static UILabel *TGStarsPaymentLabel(UIFont *font, UIColor *color, NSInteger numberOfLines)
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textColor = color;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = numberOfLines;
    label.lineBreakMode = numberOfLines == 1 ? NSLineBreakByTruncatingTail : NSLineBreakByWordWrapping;
    return label;
}

static TGModernButton *TGStarsPaymentCloseButton(TGPresentationPallete *pallete)
{
    TGModernButton *button = [[TGModernButton alloc] init];
    button.layer.cornerRadius = 22.0f;
    button.adjustsImageWhenHighlighted = false;
    button.backgroundColor = TGWalletSheetControlColor(pallete);
    [button setImage:TGTintedImage(TGImageNamed(@"StarGiftCloseIcon"), pallete.menuSecondaryTextColor) forState:UIControlStateNormal];
    button.accessibilityLabel = TGLocalized(@"Common.Close");
    return button;
}

static UIView *TGStarsPaymentIconView(TGImageMediaAttachment *photo, int64_t botId, TGPresentation *presentation)
{
    CGRect frame = CGRectMake(0.0f, 0.0f, TGStarsPaymentSheetIconSide, TGStarsPaymentSheetIconSide);
    if (photo != nil)
    {
        TGImageView *imageView = [[TGImageView alloc] initWithFrame:frame];
        [imageView setSignal:[TGSharedPhotoSignals squarePhotoThumbnail:photo ofSize:frame.size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:[TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:18.0f] downloadLargeImage:true placeholder:nil]];
        return imageView;
    }
    TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] initWithFrame:frame];
    [avatarView setSingleFontSize:36.0f doubleFontSize:36.0f useBoldFont:true];
    avatarView.userInteractionEnabled = false;
    TGStarGiftSetPeerAvatar(avatarView, botId, TGStarsPaymentSheetIconSide, presentation);
    return avatarView;
}

static void TGStarsPaymentSetText(UILabel *label, NSString *format, NSArray *values)
{
    NSMutableString *text = [[NSMutableString alloc] initWithString:format];
    NSMutableArray *ranges = [[NSMutableArray alloc] init];
    NSUInteger position = 0;
    while (true)
    {
        NSUInteger valueIndex = NSNotFound;
        NSRange nearest = NSMakeRange(NSNotFound, 0);
        for (NSUInteger index = 0; index < values.count; index++)
        {
            NSString *token = [[NSString alloc] initWithFormat:@"{%d}", (int)index];
            NSRange range = [text rangeOfString:token options:0 range:NSMakeRange(position, text.length - position)];
            if (range.location != NSNotFound && (nearest.location == NSNotFound || range.location < nearest.location))
            {
                nearest = range;
                valueIndex = index;
            }
        }
        if (nearest.location == NSNotFound)
            break;
        NSString *value = [values objectAtIndex:valueIndex];
        [text replaceCharactersInRange:nearest withString:value];
        [ranges addObject:[NSValue valueWithRange:NSMakeRange(nearest.location, value.length)]];
        position = nearest.location + value.length;
    }
    if (![label respondsToSelector:@selector(setAttributedText:)])
    {
        label.text = text;
        return;
    }
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.lineBreakMode = NSLineBreakByWordWrapping;
    style.alignment = NSTextAlignmentCenter;
    NSMutableAttributedString *attributedText = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: label.font, NSForegroundColorAttributeName: label.textColor, NSParagraphStyleAttributeName: style}];
    UIFont *boldFont = TGSemiboldSystemFontOfSize(label.font.pointSize);
    for (NSValue *range in ranges)
        [attributedText addAttribute:NSFontAttributeName value:boldFont range:[range rangeValue]];
    label.attributedText = attributedText;
}

static CGFloat TGStarsPaymentLayoutLabel(UILabel *label, CGFloat width, CGFloat inset, CGFloat y)
{
    CGFloat labelWidth = MAX(1.0f, width - inset * 2.0f);
    CGFloat height = CGCeil([label sizeThatFits:CGSizeMake(labelWidth, CGFLOAT_MAX)].height);
    label.frame = CGRectMake(inset, y, labelWidth, height);
    return y + height;
}

@interface TGStarsPaymentButton : TGModernButton
{
    UILabel *_prefixLabel;
    UIImageView *_starView;
    UILabel *_starsLabel;
    UIActivityIndicatorView *_progressView;
}

- (instancetype)initWithPallete:(TGPresentationPallete *)pallete;
- (void)setPrefix:(NSString *)prefix stars:(NSString *)stars;
- (void)setInProgress:(bool)inProgress;

@end

@implementation TGStarsPaymentButton

- (instancetype)initWithPallete:(TGPresentationPallete *)pallete
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.backgroundColor = pallete.menuAccentColor;
        self.layer.cornerRadius = TGStarsPaymentSheetButtonHeight / 2.0f;
        _prefixLabel = TGStarsPaymentLabel(TGSemiboldSystemFontOfSize(17.0f), pallete.accentContrastColor, 1);
        _starsLabel = TGStarsPaymentLabel(TGSemiboldSystemFontOfSize(17.0f), pallete.accentContrastColor, 1);
        _starView = [[UIImageView alloc] initWithImage:TGTintedImage(TGImageNamed(@"PaidMessageStar"), pallete.accentContrastColor)];
        [self addSubview:_prefixLabel];
        [self addSubview:_starView];
        [self addSubview:_starsLabel];
        _progressView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        _progressView.userInteractionEnabled = false;
        [self addSubview:_progressView];
        self.isAccessibilityElement = true;
    }
    return self;
}

- (void)setPrefix:(NSString *)prefix stars:(NSString *)stars
{
    _prefixLabel.text = prefix;
    _starsLabel.text = stars;
    self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@ %@", prefix, stars];
    [self setNeedsLayout];
}

- (void)setInProgress:(bool)inProgress
{
    _prefixLabel.hidden = inProgress;
    _starView.hidden = inProgress;
    _starsLabel.hidden = inProgress;
    self.userInteractionEnabled = !inProgress;
    if (inProgress)
        [_progressView startAnimating];
    else
        [_progressView stopAnimating];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat maxWidth = size.width - 28.0f;
    CGFloat fontSize = 17.0f;
    CGSize prefixSize = CGSizeZero;
    CGSize starsSize = CGSizeZero;
    CGFloat starSide = 0.0f;
    CGFloat totalWidth = 0.0f;
    while (true)
    {
        UIFont *font = TGSemiboldSystemFontOfSize(fontSize);
        _prefixLabel.font = font;
        _starsLabel.font = font;
        prefixSize = OGPlatformSingleLineTextSize(_prefixLabel.text ?: @"", font);
        starsSize = OGPlatformSingleLineTextSize(_starsLabel.text ?: @"", font);
        starSide = CGFloor(fontSize);
        totalWidth = CGCeil(prefixSize.width) + 6.0f + starSide + 3.0f + CGCeil(starsSize.width);
        if (totalWidth <= maxWidth || fontSize <= 11.0f)
            break;
        fontSize -= 1.0f;
    }
    CGFloat x = CGFloor((size.width - totalWidth) / 2.0f);
    _prefixLabel.frame = CGRectMake(x, CGFloor((size.height - prefixSize.height) / 2.0f), CGCeil(prefixSize.width), CGCeil(prefixSize.height));
    x += CGCeil(prefixSize.width) + 6.0f;
    _starView.frame = CGRectMake(x, CGFloor((size.height - starSide) / 2.0f), starSide, starSide);
    x += starSide + 3.0f;
    _starsLabel.frame = CGRectMake(x, CGFloor((size.height - starsSize.height) / 2.0f), CGCeil(starsSize.width), CGCeil(starsSize.height));
    _progressView.center = CGPointMake(CGFloor(size.width / 2.0f), CGFloor(size.height / 2.0f));
}

@end

@interface TGStarsPaymentSheetView ()
{
    TGStarsPaymentForm *_form;
    TGPresentation *_presentation;
    TGStarsPaymentStatus _status;
    int64_t _balance;
    bool _balanceKnown;
    bool _inProgress;
    bool _dismissed;
    bool _formRenewed;
    SMetaDisposable *_balanceDisposable;
    SMetaDisposable *_paymentDisposable;

    TGModernButton *_closeButton;
    UILabel *_balanceTitleLabel;
    UIImageView *_balanceStarView;
    UILabel *_balanceLabel;
    UIView *_iconView;
    UILabel *_titleLabel;
    UILabel *_textLabel;
    TGStarsPaymentButton *_payButton;
}

@end

@implementation TGStarsPaymentSheetView

- (instancetype)initWithForm:(TGStarsPaymentForm *)form
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _form = form;
        _status = TGStarsPaymentStatusCancelled;
        _balanceDisposable = [[SMetaDisposable alloc] init];
        _paymentDisposable = [[SMetaDisposable alloc] init];
        _presentation = [TGPresentation current];
        TGPresentationPallete *pallete = _presentation.pallete;
        self.backgroundColor = pallete.menuBackgroundColor;

        _closeButton = TGStarsPaymentCloseButton(pallete);
        [_closeButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_closeButton];

        _balanceTitleLabel = TGStarsPaymentLabel(TGSystemFontOfSize(13.0f), pallete.menuTextColor, 1);
        _balanceTitleLabel.text = TGLocalized(@"OnegramStars.Balance");
        _balanceStarView = [[UIImageView alloc] initWithImage:TGImageNamed(@"PaidMessageStar")];
        _balanceLabel = TGStarsPaymentLabel(TGSemiboldSystemFontOfSize(15.0f), pallete.menuTextColor, 1);
        _balanceTitleLabel.hidden = true;
        _balanceStarView.hidden = true;
        _balanceLabel.hidden = true;
        [self addSubview:_balanceTitleLabel];
        [self addSubview:_balanceStarView];
        [self addSubview:_balanceLabel];

        _iconView = TGStarsPaymentIconView(form.photo, form.botId, _presentation);
        [self addSubview:_iconView];

        _titleLabel = TGStarsPaymentLabel(TGBoldSystemFontOfSize(24.0f), pallete.menuTextColor, 0);
        [self addSubview:_titleLabel];
        _textLabel = TGStarsPaymentLabel(TGSystemFontOfSize(15.0f), pallete.menuTextColor, 0);
        [self addSubview:_textLabel];

        _payButton = [[TGStarsPaymentButton alloc] initWithPallete:pallete];
        [_payButton addTarget:self action:@selector(payPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_payButton];

        [self updateFormText];
        [self requestBalance];
    }
    return self;
}

- (void)dealloc
{
    [_balanceDisposable dispose];
    [_paymentDisposable dispose];
}

- (void)presentFromController:(UIViewController *)controller
{
    TGOnegramCardOverlay *overlay = [TGOnegramCardOverlay presentCardView:self placement:TGOnegramCardPlacementSheet parentController:controller];
    __weak TGStarsPaymentSheetView *weakSelf = self;
    overlay.onDismiss = ^
    {
        __strong TGStarsPaymentSheetView *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_dismissed = true;
        if (!strongSelf->_inProgress)
            [strongSelf finish];
    };
}

- (void)finish
{
    void (^finished)(TGStarsPaymentStatus) = _finished;
    _finished = nil;
    if (finished != nil)
        finished(_status);
}

- (void)updateFormText
{
    NSString *botName = TGWalletPeerDisplayName(_form.botId) ?: @"";
    NSString *price = [TGPaidMessagesSignals starsCountString:_form.stars];
    NSString *formattedStars = TGStarGiftFormattedNumber(_form.stars);
    bool subscription = _form.subscriptionPeriod > 0;
    _titleLabel.text = TGLocalized(subscription ? @"OnegramStars.SubscribeTitle" : @"OnegramStars.ConfirmTitle");
    TGStarsPaymentSetText(_textLabel, TGLocalized(subscription ? @"OnegramStars.SubscribeText" : @"OnegramStars.ConfirmText"), @[_form.title, botName, price]);
    [_payButton setPrefix:TGLocalized(subscription ? @"OnegramStars.SubscribeAction" : @"OnegramStars.ConfirmAction") stars:formattedStars];
}

- (void)applyBalance:(int64_t)balance
{
    _balance = balance;
    _balanceKnown = true;
    _balanceLabel.text = TGStarGiftFormattedNumber(balance);
    _balanceTitleLabel.hidden = false;
    _balanceStarView.hidden = false;
    _balanceLabel.hidden = false;
    [self setNeedsLayout];
}

- (void)requestBalance
{
    __weak TGStarsPaymentSheetView *weakSelf = self;
    [_balanceDisposable setDisposable:[[[TGPaidMessagesSignals starsBalance] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *balance)
    {
        [weakSelf applyBalance:[balance longLongValue]];
    }]];
}

- (void)setInProgress:(bool)inProgress
{
    _inProgress = inProgress;
    [_payButton setInProgress:inProgress];
    _closeButton.userInteractionEnabled = !inProgress;
    self.overlay.dismissesOnDimTap = !inProgress;
}

- (void)closePressed
{
    [self.overlay dismissAnimated:true completion:nil];
}

- (void)payPressed
{
    if (_inProgress)
        return;
    _formRenewed = false;
    if (_balanceKnown && _balance < _form.stars)
    {
        [self setInProgress:true];
        [self refreshBalanceBeforeTopUp];
    }
    else
        [self pay];
}

- (void)pay
{
    [self setInProgress:true];
    [_paymentDisposable setDisposable:[[[TGStarsPaymentSignals payStarsForm:_form] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id result)
    {
        [self paymentSucceeded];
    } error:^(id error)
    {
        [self paymentFailedWithError:error];
    } completed:nil]];
}

- (void)paymentSucceeded
{
    _status = TGStarsPaymentStatusPaid;
    [self setInProgress:false];
    [self close];
}

- (void)close
{
    if (_dismissed)
        [self finish];
    else
        [self.overlay dismissAnimated:true completion:nil];
}

- (void)paymentFailedWithError:(id)error
{
    NSString *errorType = error != nil ? [[TGTelegramNetworking instance] extractNetworkErrorType:error] : nil;
    if (!_dismissed && !_formRenewed && ([errorType isEqualToString:@"FORM_EXPIRED"] || [errorType isEqualToString:@"FORM_ID_EXPIRED"]))
    {
        [self renewForm];
        return;
    }
    if (!_dismissed && [errorType isEqualToString:@"BALANCE_TOO_LOW"])
    {
        [self refreshBalanceBeforeTopUp];
        return;
    }
    [self setInProgress:false];
    bool alreadyPaid = [errorType isEqualToString:@"INVOICE_ALREADY_PAID"];
    _status = TGStarsPaymentStatusFailed;
    NSString *message = nil;
    if (alreadyPaid)
        message = TGLocalized(@"Checkout.ErrorInvoiceAlreadyPaid");
    else if ([errorType isEqualToString:@"BOT_PRECHECKOUT_FAILED"] || [errorType isEqualToString:@"BOT_PRECHECKOUT_TIMEOUT"])
        message = TGLocalized(@"OnegramStars.ErrorPrecheckout");
    else if ([errorType isEqualToString:@"BALANCE_TOO_LOW"])
        message = TGLocalized(@"PaidMessages.NotEnoughStars");
    else
        message = TGLocalized(@"OnegramStars.ErrorGeneric");
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    if (alreadyPaid || _dismissed)
        [self close];
}

- (void)renewForm
{
    _formRenewed = true;
    int64_t confirmedStars = _form.stars;
    [_paymentDisposable setDisposable:[[[TGStarsPaymentSignals starsFormForInvoice:_form.inputInvoice] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStarsPaymentForm *form)
    {
        if (form == nil)
        {
            [self paymentFailedWithError:nil];
            return;
        }
        _form = form;
        if (form.stars == confirmedStars && !_dismissed)
        {
            [self pay];
            return;
        }
        [self setInProgress:false];
        [self updateFormText];
        [self.overlay setNeedsCardLayoutAnimated:true];
        if (_dismissed)
            [self finish];
    } error:^(id error)
    {
        [self paymentFailedWithError:error];
    } completed:nil]];
}

- (void)refreshBalanceBeforeTopUp
{
    [_balanceDisposable setDisposable:[[[TGPaidMessagesSignals starsBalance] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *balance)
    {
        bool replenished = _balanceKnown && _balance < _form.stars && [balance longLongValue] >= _form.stars;
        [self applyBalance:[balance longLongValue]];
        if (replenished && !_dismissed)
            [self pay];
        else
            [self offerTopUp];
    } error:^(__unused id error)
    {
        [self offerTopUp];
    } completed:nil]];
}

- (void)offerTopUp
{
    [self setInProgress:false];
    if (_dismissed)
        [self finish];
    else
        [self topUp];
}

- (void)topUp
{
    int64_t missingStars = MAX((int64_t)1, _balanceKnown ? _form.stars - _balance : _form.stars);
    NSString *title = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramStars.TopUpText"), [TGPaidMessagesSignals starsCountString:missingStars], _form.title];
    __weak TGStarsPaymentSheetView *weakSelf = self;
    [TGPaidMessagesConfirmation presentTopUpFromController:self.overlay title:title requiredStars:missingStars completion:^(bool toppedUp)
    {
        __strong TGStarsPaymentSheetView *strongSelf = weakSelf;
        if (strongSelf == nil || !toppedUp || strongSelf->_dismissed)
            return;
        [strongSelf requestBalance];
        [strongSelf pay];
    }];
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    _closeButton.frame = CGRectMake(16.0f, 16.0f, 44.0f, 44.0f);

    CGFloat balanceRight = width - 20.0f;
    CGSize balanceTitleSize = OGPlatformSingleLineTextSize(_balanceTitleLabel.text ?: @"", _balanceTitleLabel.font);
    CGSize balanceSize = OGPlatformSingleLineTextSize(_balanceLabel.text ?: @"", _balanceLabel.font);
    _balanceTitleLabel.frame = CGRectMake(balanceRight - CGCeil(balanceTitleSize.width), 20.0f, CGCeil(balanceTitleSize.width), CGCeil(balanceTitleSize.height));
    _balanceLabel.frame = CGRectMake(balanceRight - CGCeil(balanceSize.width), 37.0f, CGCeil(balanceSize.width), CGCeil(balanceSize.height));
    _balanceStarView.frame = CGRectMake(_balanceLabel.frame.origin.x - 18.0f, 37.0f + CGFloor((CGCeil(balanceSize.height) - 15.0f) / 2.0f), 15.0f, 15.0f);

    _iconView.frame = CGRectMake(CGFloor((width - TGStarsPaymentSheetIconSide) / 2.0f), TGStarsPaymentSheetIconTop, TGStarsPaymentSheetIconSide, TGStarsPaymentSheetIconSide);
    CGFloat y = TGStarsPaymentSheetIconTop + TGStarsPaymentSheetIconSide + 20.0f;
    y = TGStarsPaymentLayoutLabel(_titleLabel, width, TGStarsPaymentSheetSideInset, y) + 12.0f;
    y = TGStarsPaymentLayoutLabel(_textLabel, width, 32.0f, y) + 24.0f;
    _payButton.frame = CGRectMake(30.0f, y, width - 60.0f, TGStarsPaymentSheetButtonHeight);
    return y + TGStarsPaymentSheetButtonHeight + 24.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self heightForWidth:self.bounds.size.width];
}

@end

@interface TGStarsPaymentReceiptSheetView ()
{
    TGStarsPaymentReceipt *_receipt;

    TGModernButton *_closeButton;
    UIView *_iconView;
    UILabel *_titleLabel;
    UILabel *_amountLabel;
    UILabel *_textLabel;
    TGWalletInfoTableView *_tableView;
    TGModernButton *_actionButton;
}

@end

@implementation TGStarsPaymentReceiptSheetView

- (instancetype)initWithReceipt:(TGStarsPaymentReceipt *)receipt
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _receipt = receipt;
        TGPresentation *presentation = [TGPresentation current];
        TGPresentationPallete *pallete = presentation.pallete;
        self.backgroundColor = pallete.menuBackgroundColor;

        _closeButton = TGStarsPaymentCloseButton(pallete);
        [_closeButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_closeButton];

        _iconView = TGStarsPaymentIconView(receipt.photo, receipt.botId, presentation);
        [self addSubview:_iconView];

        _titleLabel = TGStarsPaymentLabel(TGBoldSystemFontOfSize(24.0f), pallete.menuTextColor, 0);
        _titleLabel.text = receipt.title;
        [self addSubview:_titleLabel];

        _amountLabel = TGStarsPaymentLabel(TGSemiboldSystemFontOfSize(17.0f), pallete.menuDestructiveColor, 1);
        _amountLabel.text = [@"\u2212" stringByAppendingString:[TGPaidMessagesSignals starsCountString:llabs(receipt.stars)]];
        [self addSubview:_amountLabel];

        if (receipt.text.length != 0)
        {
            _textLabel = TGStarsPaymentLabel(TGSystemFontOfSize(15.0f), pallete.menuTextColor, 0);
            _textLabel.text = receipt.text;
            [self addSubview:_textLabel];
        }

        _tableView = [[TGWalletInfoTableView alloc] initWithPallete:pallete];
        NSString *botName = TGWalletPeerDisplayName(receipt.botId);
        if (botName.length != 0)
            [_tableView addRowWithTitle:TGLocalized(@"OnegramStars.ReceiptRecipient") valueView:TGWalletInfoTableLabel(botName, pallete.menuTextColor)];
        if (receipt.transactionId.length != 0)
        {
            UILabel *transactionLabel = TGWalletInfoTableLabel(receipt.transactionId, pallete.menuTextColor);
            transactionLabel.userInteractionEnabled = true;
            [transactionLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(transactionTapped:)]];
            [_tableView addRowWithTitle:TGLocalized(@"OnegramStars.ReceiptTransaction") valueView:transactionLabel];
        }
        [_tableView addRowWithTitle:TGLocalized(@"OnegramStars.ReceiptDate") valueView:TGWalletInfoTableLabel(TGWalletTransactionDateText(receipt.date), pallete.menuTextColor)];
        [self addSubview:_tableView];

        _actionButton = [[TGModernButton alloc] init];
        _actionButton.backgroundColor = pallete.menuAccentColor;
        _actionButton.layer.cornerRadius = TGStarsPaymentSheetButtonHeight / 2.0f;
        _actionButton.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        [_actionButton setTitleColor:pallete.accentContrastColor];
        [_actionButton setTitle:TGLocalized(@"Common.OK") forState:UIControlStateNormal];
        [_actionButton addTarget:self action:@selector(closePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_actionButton];
    }
    return self;
}

- (void)presentFromController:(UIViewController *)controller
{
    [TGOnegramCardOverlay presentCardView:self placement:TGOnegramCardPlacementSheet parentController:controller];
}

- (void)closePressed
{
    [self.overlay dismissAnimated:true completion:nil];
}

- (void)transactionTapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateRecognized)
        return;
    [UIPasteboard generalPasteboard].string = _receipt.transactionId;
    [[[TGProgressWindow alloc] init] dismissWithSuccess];
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    _closeButton.frame = CGRectMake(16.0f, 16.0f, 44.0f, 44.0f);
    _iconView.frame = CGRectMake(CGFloor((width - TGStarsPaymentSheetIconSide) / 2.0f), TGStarsPaymentSheetIconTop, TGStarsPaymentSheetIconSide, TGStarsPaymentSheetIconSide);
    CGFloat y = TGStarsPaymentSheetIconTop + TGStarsPaymentSheetIconSide + 20.0f;
    y = TGStarsPaymentLayoutLabel(_titleLabel, width, TGStarsPaymentSheetSideInset, y) + 6.0f;
    y = TGStarsPaymentLayoutLabel(_amountLabel, width, TGStarsPaymentSheetSideInset, y);
    if (_textLabel != nil)
        y = TGStarsPaymentLayoutLabel(_textLabel, width, 32.0f, y + 12.0f);
    y += 24.0f;
    CGFloat tableWidth = width - TGStarsPaymentSheetSideInset * 2.0f;
    CGFloat tableHeight = [_tableView layoutForWidth:tableWidth apply:true];
    _tableView.frame = CGRectMake(TGStarsPaymentSheetSideInset, y, tableWidth, tableHeight);
    y += tableHeight + 24.0f;
    _actionButton.frame = CGRectMake(30.0f, y, width - 60.0f, TGStarsPaymentSheetButtonHeight);
    return y + TGStarsPaymentSheetButtonHeight + 24.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self heightForWidth:self.bounds.size.width];
}

@end
