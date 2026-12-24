#import "TGPaymentCheckoutController.h"
#import "TGOnegramSettings.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGBotSignals.h"
#import "TGStarsPaymentSignals.h"

#import "TGPaymentCheckoutHeaderItem.h"
#import "TGPaymentCheckoutPriceItem.h"
#import "TGVariantCollectionItem.h"

#import "TGPaymentCheckoutInfoController.h"
#import "TGPaymentMethodController.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGTwoStepConfigSignal.h"
#import "TGTwoStepVerifyPasswordSignal.h"

#import "TGStoredTmpPassword.h"
#import "TGTelegramNetworking.h"

#import "TGCustomAlertView.h"

#import "TGPaymentWebController.h"

#import "TGPaymentPasswordEntryController.h"
#import "TGAppDelegate.h"

#import "TGPasscodeSettingsController.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
#import <LocalAuthentication/LocalAuthentication.h>
#import <PassKit/PassKit.h>
#endif
#import "Stripe.h"

#import "TGCurrencyFormatter.h"
#import "NSString+Stripe_CardBrands.h"

#import "TGShareSheetWindow.h"
#import "TGAttachmentSheetCheckmarkVariantItemView.h"
#import "TGShareSheetButtonItemView.h"

#import "TGAddPaymentCardController.h"

#import "TGShareSheetTitleItemView.h"

#import "TGPresentation.h"
#import "../OnegramRuntime/OGRemoteClock.h"

static const NSTimeInterval TGPaymentPasswordLifetime = 1.0 * 60.0 * 60.0;
static const NSTimeInterval TGPaymentBiometricPasswordLifetime = 5.0 * 60.0 * 60.0;
static const int32_t TGPaymentPasswordExpirationMargin = 10;
static const NSTimeInterval TGPaymentPasswordPromptDelay = 0.3;
static const NSTimeInterval TGPaymentContentFadeDuration = 0.2;
static const int32_t TGPaymentSilentErrorCode = 406;

static const CGFloat TGPaymentHeaderHeight = 163.0f;
static const CGFloat TGPaymentButtonSideInset = 15.0f;
static const CGFloat TGPaymentButtonTopInset = 14.0f;
static const CGFloat TGPaymentButtonHeight = 48.0f;
static const CGFloat TGPaymentButtonContainerHeight = 76.0f;

static NSString *const TGPaymentUsedApplePayProperty = @"payment.usedApplePay";
static NSString *const TGPaymentTmpPasswordProperty = @"paymentsTmpPassword";
static NSString *const TGPaymentLiabilityAlertProperty = @"PaymentLiabilityAlertDisplayed";
static NSString *const TGPaymentStripeProvider = @"stripe";
static NSString *const TGPaymentApplePayMarkImageName = @"Apple_Pay_Payment_Mark.png";

static NSString *const TGPaymentFormKey = @"paymentForm";
static NSString *const TGPaymentValidatedInfoKey = @"validatedInfo";

static NSTimeInterval TGPaymentPasswordSaveDuration(void) {
    static dispatch_once_t onceToken;
    static NSTimeInterval duration = 0.0;
    dispatch_once(&onceToken, ^{
        duration = [TGPasscodeSettingsController supportsBiometrics:NULL] ? TGPaymentBiometricPasswordLifetime : TGPaymentPasswordLifetime;
    });
    return duration;
}

static bool TGPaymentProviderSupportsApplePay(NSString *provider) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    return provider != nil && [@[TGPaymentStripeProvider, @"sberbank", @"yandex"] containsObject:provider];
#else
    return false;
#endif
}

static NSData *TGPaymentFlagData(bool value) {
    uint8_t flag = 1;
    return value ? [NSData dataWithBytes:&flag length:1] : [NSData data];
}

static int64_t TGPaymentTotalAmount(NSArray *prices) {
    int64_t totalAmount = 0;
    for (TGInvoicePrice *price in prices) {
        totalAmount += price.amount;
    }
    return totalAmount;
}

static UIImage *TGPaymentButtonBackgroundImage(UIColor *color) {
    NSInteger capSize = (NSInteger)(TGPaymentButtonHeight / 2.0f);
    return [TGCircleImage(TGPaymentButtonHeight, color) stretchableImageWithLeftCapWidth:capSize topCapHeight:capSize];
}

static void TGPaymentPresentError(id error, NSDictionary *messageKeys, NSString *defaultMessageKey) {
    NSString *errorType = error != nil ? [[TGTelegramNetworking instance] extractNetworkErrorType:error] : nil;
    NSString *messageKey = errorType != nil ? messageKeys[errorType] : nil;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(messageKey ?: defaultMessageKey) cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
static id TGPaymentSummaryItem(NSString *label, int64_t cents) {
    return [(id)NSClassFromString(@"PKPaymentSummaryItem") summaryItemWithLabel:label amount:[[NSDecimalNumber alloc] initWithDouble:cents * 0.01]];
}

@interface TGPaymentCheckoutController () <PKPaymentAuthorizationViewControllerDelegate> {
#else
@interface TGPaymentCheckoutController () {
#endif
    SMetaDisposable *_disposable;
    
    TGTLDynamicObject *_inputInvoice;
    TGStarsPaymentStatus _status;
    TGImageMediaAttachment *_productPhoto;
    NSString *_productTitle;
    NSString *_productText;
    TGUser *_bot;
    
    TGCollectionMenuSection *_headerSection;
    TGCollectionMenuSection *_priceSection;
    TGCollectionMenuSection *_dataSection;
    
    TGPaymentForm *_paymentForm;
    
    UIView *_payButtonContainer;
    UIButton *_payButton;
    UIView *_applePayButton;
    
    TGPaymentRequestedInfo *_currentInfo;
    TGValidatedRequestedInfo *_validatedInfo;
    TGShippingOption *_currentShippingOption;
    
    TGPaymentMethods *_paymentMethods;
    
    TGActivityIndicatorView *_activityIndicator;
    
    TGShareSheetWindow *_attachmentSheetWindow;
    
    TGVariantCollectionItem *_shippingMethodItem;
    
    bool _saveInfo;
    
    STPAPIClient *_apiClient;
    
    bool _overridePasswordMissing;
}

@end

@implementation TGPaymentCheckoutController

- (instancetype)initWithMessage:(TGMessage *)message {
    TGInvoiceMediaAttachment *invoiceMedia = nil;
    for (id attachment in message.mediaAttachments) {
        if ([attachment isKindOfClass:[TGInvoiceMediaAttachment class]]) {
            invoiceMedia = attachment;
            break;
        }
    }
    return [self initWithInputInvoice:[TGStarsPaymentSignals inputInvoiceForPeerId:message.cid messageId:message.mid] bot:[TGDatabaseInstance() loadUser:message.fromUid] invoiceMedia:invoiceMedia];
}

- (instancetype)initWithInputInvoice:(TGTLDynamicObject *)inputInvoice {
    return [self initWithInputInvoice:inputInvoice bot:nil invoiceMedia:nil];
}

- (instancetype)initWithInputInvoice:(TGTLDynamicObject *)inputInvoice bot:(TGUser *)bot invoiceMedia:(TGInvoiceMediaAttachment *)invoiceMedia {
    self = [super init];
    if (self != nil) {
        _inputInvoice = inputInvoice;
        _status = TGStarsPaymentStatusCancelled;
        _bot = bot;
        _productPhoto = [invoiceMedia webpage].photo;
        _productTitle = invoiceMedia.title;
        _productText = invoiceMedia.text;
        _saveInfo = true;
        _disposable = [[SMetaDisposable alloc] init];
        
        [self updateTitleForTestInvoice:invoiceMedia.isTest];
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)];
        
        _headerSection = [self addSectionWithInsets:UIEdgeInsetsZero];
        _priceSection = [self addSectionWithInsets:UIEdgeInsetsMake(8.0f, 0.0f, 8.0f, 0.0f)];
        _dataSection = [self addSectionWithInsets:UIEdgeInsetsMake(0.0f, 0.0f, 16.0f, 0.0f)];
        
        [self createPayButtons];
        [self reloadItems];
        [self requestPaymentForm];
    }
    return self;
}

- (void)dealloc {
    [_disposable dispose];
}

- (TGCollectionMenuSection *)addSectionWithInsets:(UIEdgeInsets)insets {
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[]];
    section.insets = insets;
    [self.menuSections addSection:section];
    return section;
}

- (void)createPayButtons {
    _payButton = [[UIButton alloc] init];
    _payButton.adjustsImageWhenDisabled = false;
    _payButton.adjustsImageWhenHighlighted = false;
    [_payButton addTarget:self action:@selector(payPressed) forControlEvents:UIControlEventTouchUpInside];
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    if (NSClassFromString(@"PKPaymentButton") != nil) {
        _applePayButton = [[PKPaymentButton alloc] initWithPaymentButtonType:PKPaymentButtonTypeBuy paymentButtonStyle:self.presentation.pallete.isDark ? PKPaymentButtonStyleWhite : PKPaymentButtonStyleBlack];
        [(UIControl *)_applePayButton addTarget:self action:@selector(payPressed) forControlEvents:UIControlEventTouchUpInside];
    }
#endif
}

- (void)updateTitleForTestInvoice:(bool)isTest {
    self.title = [TGLocalized(@"Checkout.Title") stringByAppendingString:isTest ? @" (Test)" : @""];
}

- (void)finishWithStatus:(TGStarsPaymentStatus)status {
    void (^finished)(TGStarsPaymentStatus) = _finished;
    _finished = nil;
    if (finished != nil) {
        finished(status);
    }
}

#pragma mark - Payment form

+ (SSignal *)paymentFormSignalForInvoice:(TGTLDynamicObject *)inputInvoice {
    return [[TGBotSignals paymentFormForInvoice:inputInvoice] mapToSignal:^SSignal *(TGPaymentForm *paymentForm) {
        NSDictionary *unvalidatedResult = @{TGPaymentFormKey: paymentForm};
        if (paymentForm.savedInfo == nil || ![paymentForm.savedInfo satisfiesInvoice:paymentForm.invoice]) {
            return [SSignal single:unvalidatedResult];
        }
        return [[[TGBotSignals validateRequestedPaymentInfo:paymentForm.savedInfo invoice:inputInvoice saveInfo:true] catch:^SSignal *(__unused id error) {
            return [SSignal single:nil];
        }] map:^id(TGValidatedRequestedInfo *validatedInfo) {
            return validatedInfo != nil ? @{TGPaymentFormKey: paymentForm, TGPaymentValidatedInfoKey: validatedInfo} : unvalidatedResult;
        }];
    }];
}

- (void)requestPaymentForm {
    __weak TGPaymentCheckoutController *weakSelf = self;
    [_disposable setDisposable:[[[TGPaymentCheckoutController paymentFormSignalForInvoice:_inputInvoice] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *result) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf applyPaymentForm:result[TGPaymentFormKey] validatedInfo:result[TGPaymentValidatedInfoKey]];
        }
    } error:^(id error) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_status = TGStarsPaymentStatusFailed;
            [strongSelf->_activityIndicator stopAnimating];
        }
        TGPaymentPresentError(error, @{
            @"PROVIDER_ACCOUNT_INVALID": @"Checkout.ErrorProviderAccountInvalid",
            @"PROVIDER_ACCOUNT_TIMEOUT": @"Checkout.ErrorProviderAccountTimeout",
            @"INVOICE_ALREADY_PAID": @"Checkout.ErrorInvoiceAlreadyPaid"
        }, @"Login.UnknownError");
    } completed:nil]];
}

- (void)applyPaymentForm:(TGPaymentForm *)paymentForm validatedInfo:(TGValidatedRequestedInfo *)validatedInfo {
    _paymentForm = paymentForm;
    _productPhoto = paymentForm.photo ?: _productPhoto;
    _productTitle = paymentForm.title;
    _productText = paymentForm.text;
    _bot = [TGDatabaseInstance() loadUser:paymentForm.botId] ?: _bot;
    _currentInfo = paymentForm.savedInfo;
    _saveInfo = paymentForm.savedInfo != nil;
    _validatedInfo = validatedInfo;
    _paymentMethods = [self initialPaymentMethods];
    [self updateTitleForTestInvoice:paymentForm.invoice.isTest];
    
    if ([self isViewLoaded]) {
        [self revealLoadedContent];
    }
    [self reloadItems];
}

- (TGPaymentMethods *)initialPaymentMethods {
    NSMutableArray *methods = [[NSMutableArray alloc] init];
    if ([self canPayWithApplePay] && [TGDatabaseInstance() customProperty:TGPaymentUsedApplePayProperty].length != 0) {
        [methods addObject:[[TGPaymentMethodApplePay alloc] init]];
    }
    if (_paymentForm.savedCredentials != nil) {
        [methods addObject:[[TGPaymentMethodSavedCredentialsCard alloc] initWithCard:_paymentForm.savedCredentials]];
    }
    return methods.count != 0 ? [[TGPaymentMethods alloc] initWithMethods:methods selectedIndex:0] : nil;
}

- (void)revealLoadedContent {
    [self fadeOutContentSnapshot:[self.collectionView snapshotViewAfterScreenUpdates:false]];
    
    _payButtonContainer.hidden = false;
    _payButtonContainer.alpha = 0.0f;
    UIView *payButtonContainer = _payButtonContainer;
    [UIView animateWithDuration:TGPaymentContentFadeDuration animations:^{
        payButtonContainer.alpha = 1.0f;
    }];
    
    self.collectionView.scrollEnabled = true;
    [_activityIndicator stopAnimating];
    [_activityIndicator removeFromSuperview];
    _activityIndicator = nil;
}

- (void)fadeOutContentSnapshot:(UIView *)snapshot {
    [self.view insertSubview:snapshot aboveSubview:self.collectionView];
    [UIView animateWithDuration:TGPaymentContentFadeDuration animations:^{
        snapshot.alpha = 0.0f;
    } completion:^(__unused BOOL finished) {
        [snapshot removeFromSuperview];
    }];
}

- (NSDictionary *)nativePaymentParameters {
    NSData *data = [_paymentForm.nativeParams dataUsingEncoding:NSUTF8StringEncoding];
    if (data == nil) {
        return nil;
    }
    id parameters = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [parameters isKindOfClass:[NSDictionary class]] ? parameters : nil;
}

#pragma mark - Layout

- (void)loadView {
    [super loadView];
    
    TGPresentationPallete *pallete = self.presentation.pallete;
    
    if (_paymentForm == nil) {
        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityIndicator.color = pallete.collectionMenuCommentColor;
        [self.view addSubview:_activityIndicator];
        [_activityIndicator startAnimating];
    }
    
    self.collectionView.backgroundColor = pallete.backgroundColor;
    self.collectionView.scrollEnabled = _paymentForm != nil;
    
    _payButtonContainer = [[UIView alloc] init];
    _payButtonContainer.backgroundColor = [pallete.backgroundColor colorWithAlphaComponent:0.75f];
    _payButtonContainer.hidden = _paymentForm == nil;
    [self layoutPayButtonsForSize:self.view.frame.size safeAreaInset:self.controllerSafeAreaInset];
    _payButtonContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    [self.view addSubview:_payButtonContainer];
    
    [_payButton setTitleColor:pallete.accentContrastColor forState:UIControlStateNormal];
    _payButton.titleLabel.font = [UIFont boldSystemFontOfSize:OGInterfaceFontSize(17.0f)];
    [_payButton setBackgroundImage:TGPaymentButtonBackgroundImage(pallete.paymentsPayButtonColor) forState:UIControlStateNormal];
    [_payButton setBackgroundImage:TGPaymentButtonBackgroundImage([pallete.paymentsPayButtonColor colorWithHueMultiplier:1.0f saturationMultiplier:1.0f brightnessMultiplier:0.8f]) forState:UIControlStateHighlighted];
    [_payButton setBackgroundImage:TGPaymentButtonBackgroundImage(pallete.paymentsPayButtonDisabledColor) forState:UIControlStateDisabled];
    _payButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_payButtonContainer addSubview:_payButton];
    
    if (_applePayButton != nil) {
        _applePayButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [_payButtonContainer addSubview:_applePayButton];
    }
    
    UIEdgeInsets buttonInset = UIEdgeInsetsMake(0.0f, 0.0f, TGPaymentButtonContainerHeight, 0.0f);
    [self setExplicitTableInset:buttonInset];
    [self setExplicitScrollIndicatorInset:buttonInset];
    if (![self _updateControllerInset:false]) {
        [self controllerInsetUpdated:UIEdgeInsetsZero];
    }
}

- (void)layoutPayButtonsForSize:(CGSize)size safeAreaInset:(UIEdgeInsets)safeAreaInset {
    CGFloat containerHeight = TGPaymentButtonContainerHeight + safeAreaInset.bottom;
    _payButtonContainer.frame = CGRectMake(0.0f, size.height - containerHeight, size.width, containerHeight);
    
    CGRect buttonFrame = CGRectMake(TGPaymentButtonSideInset + safeAreaInset.left, TGPaymentButtonTopInset, size.width - TGPaymentButtonSideInset * 2.0f - safeAreaInset.left - safeAreaInset.right, TGPaymentButtonHeight);
    _payButton.frame = buttonFrame;
    _applePayButton.frame = buttonFrame;
}

- (void)layoutActivityIndicatorForSize:(CGSize)size {
    CGFloat topInset = self.controllerInset.top + TGPaymentHeaderHeight;
    _activityIndicator.center = CGPointMake(size.width / 2.0f, topInset + CGFloor((size.height - topInset) / 2.0f));
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset {
    [super controllerInsetUpdated:previousInset];
    
    [self layoutActivityIndicatorForSize:self.view.frame.size];
}

- (void)layoutControllerForSize:(CGSize)size duration:(NSTimeInterval)duration {
    [super layoutControllerForSize:size duration:duration];
    
    [self layoutActivityIndicatorForSize:size];
    [self layoutPayButtonsForSize:size safeAreaInset:[self calculatedSafeAreaInset]];
}

#pragma mark - Items

- (void)reloadItems {
    [_headerSection replaceItems:[self headerItems]];
    [_priceSection replaceItems:[self priceItems]];
    [_dataSection replaceItems:[self dataItems]];
    [self updatePayButtons];
    [self.collectionView reloadData];
}

- (NSArray *)headerItems {
    if (_productTitle.length == 0 && _productText.length == 0) {
        return @[];
    }
    return @[[[TGPaymentCheckoutHeaderItem alloc] initWithPhoto:_productPhoto title:_productTitle text:_productText label:_bot.displayName]];
}

- (NSArray *)priceLines {
    NSArray *invoicePrices = _paymentForm.invoice.prices ?: @[];
    return [invoicePrices arrayByAddingObjectsFromArray:_currentShippingOption.prices ?: @[]];
}

- (NSString *)formattedAmount:(int64_t)amount {
    return [[TGCurrencyFormatter shared] formatAmount:amount currency:_paymentForm.invoice.currency];
}

- (NSArray *)priceItems {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if (_paymentForm == nil) {
        return items;
    }
    
    NSArray *priceLines = [self priceLines];
    for (TGInvoicePrice *price in priceLines) {
        [items addObject:[[TGPaymentCheckoutPriceItem alloc] initWithTitle:price.label value:[self formattedAmount:price.amount] bold:false]];
    }
    int64_t totalAmount = TGPaymentTotalAmount(priceLines);
    if (totalAmount != 0) {
        [items addObject:[[TGPaymentCheckoutPriceItem alloc] initWithTitle:TGLocalized(@"Checkout.TotalAmount") value:[self formattedAmount:totalAmount] bold:true]];
    }
    return items;
}

- (NSArray *)dataItems {
    _shippingMethodItem = nil;
    if (_paymentForm == nil) {
        return @[];
    }
    
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[self paymentMethodItem]];
    
    TGInvoice *invoice = _paymentForm.invoice;
    if (invoice.shippingAddressRequested) {
        [items addObject:[self infoItemWithTitle:TGLocalized(@"Checkout.ShippingAddress") value:[_currentInfo.shippingAddress descriptionWithSeparator:@", "] action:@selector(shippingAddressPressed)]];
        
        if (_validatedInfo.shippingOptions.count != 0) {
            _shippingMethodItem = [self infoItemWithTitle:TGLocalized(@"Checkout.ShippingMethod") value:_currentShippingOption.title action:@selector(shippingMethodPressed)];
            _shippingMethodItem.deselectAutomatically = true;
            [items addObject:_shippingMethodItem];
        }
    }
    if (invoice.nameRequested) {
        [items addObject:[self infoItemWithTitle:TGLocalized(@"Checkout.Name") value:_currentInfo.name action:@selector(namePressed)]];
    }
    if (invoice.emailRequested) {
        [items addObject:[self infoItemWithTitle:TGLocalized(@"Checkout.Email") value:_currentInfo.email action:@selector(emailPressed)]];
    }
    if (invoice.phoneRequested) {
        [items addObject:[self infoItemWithTitle:TGLocalized(@"Checkout.Phone") value:_currentInfo.phone action:@selector(phonePressed)]];
    }
    return items;
}

- (TGVariantCollectionItem *)infoItemWithTitle:(NSString *)title value:(NSString *)value action:(SEL)action {
    return [[TGVariantCollectionItem alloc] initWithTitle:title variant:value ?: @"" action:action];
}

- (TGVariantCollectionItem *)paymentMethodItem {
    TGVariantCollectionItem *item = [self infoItemWithTitle:TGLocalized(@"Checkout.PaymentMethod") value:[[self selectedPaymentMethod] title] action:@selector(paymentMethodPressed)];
    item.variantIcon = [self isApplePaySelected] ? [UIImage imageNamed:TGPaymentApplePayMarkImageName] : nil;
    item.deselectAutomatically = true;
    return item;
}

- (void)updatePayButtons {
    if (_paymentForm != nil) {
        int64_t totalAmount = TGPaymentTotalAmount([self priceLines]);
        NSString *title = totalAmount != 0 ? [NSString stringWithFormat:TGLocalized(@"Checkout.PayPrice"), [self formattedAmount:totalAmount]] : TGLocalized(@"Checkout.PayNone");
        [_payButton setTitle:title forState:UIControlStateNormal];
    }
    
    bool isApplePay = [self isApplePaySelected];
    _payButton.hidden = isApplePay;
    _applePayButton.hidden = !isApplePay;
    
    bool enabled = !_paymentForm.invoice.requiresShippingInfo || _validatedInfo != nil;
    _payButton.enabled = enabled;
    ((UIControl *)_applePayButton).enabled = enabled;
}

#pragma mark - Payment methods

- (id<TGPaymentMethod>)selectedPaymentMethod {
    if (_paymentMethods == nil || _paymentMethods.selectedIndex == NSNotFound) {
        return nil;
    }
    return _paymentMethods.methods[_paymentMethods.selectedIndex];
}

- (bool)isApplePaySelected {
    return [[self selectedPaymentMethod] isKindOfClass:[TGPaymentMethodApplePay class]];
}

- (bool)canPayWithApplePay {
    return TGPaymentProviderSupportsApplePay(_paymentForm.nativeProvider) && [TGPaymentMethodController supportsApplePay];
}

- (void)selectAddedPaymentMethod:(id<TGPaymentMethod>)addedMethod {
    NSMutableArray *methods = [[NSMutableArray alloc] init];
    if ([self canPayWithApplePay]) {
        [methods addObject:[[TGPaymentMethodApplePay alloc] init]];
    }
    [methods addObject:addedMethod];
    _paymentMethods = [[TGPaymentMethods alloc] initWithMethods:methods selectedIndex:methods.count - 1];
}

#pragma mark - Actions

- (void)cancelPressed {
    [self.presentingViewController dismissViewControllerAnimated:true completion:^{
        [self finishWithStatus:self->_status];
    }];
}

- (void)shippingMethodPressed {
    if (_validatedInfo.shippingOptions.count != 0) {
        [self showShippingMethodSheet];
    }
}

- (void)paymentMethodPressed {
    [self showPaymentMethodSheet];
}

- (void)shippingAddressPressed {
    [self openInfoController:TGPaymentCheckoutInfoControllerFocusAddress];
}

- (void)namePressed {
    [self openInfoController:TGPaymentCheckoutInfoControllerFocusName];
}

- (void)emailPressed {
    [self openInfoController:TGPaymentCheckoutInfoControllerFocusEmail];
}

- (void)phonePressed {
    [self openInfoController:TGPaymentCheckoutInfoControllerFocusPhone];
}

- (void)openInfoController:(TGPaymentCheckoutInfoControllerFocus)focus {
    TGPaymentCheckoutInfoController *infoController = [[TGPaymentCheckoutInfoController alloc] initWithInputInvoice:_inputInvoice invoice:_paymentForm.invoice canSaveInfo:true enableSaveInfoByDefault:_saveInfo currentInfo:_currentInfo focus:focus];
    __weak TGPaymentCheckoutController *weakSelf = self;
    infoController.completed = ^(TGPaymentRequestedInfo *info, TGValidatedRequestedInfo *validatedInfo, bool saveInfo) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_saveInfo = saveInfo;
            [strongSelf applyRequestedInfo:info validatedInfo:validatedInfo];
            [strongSelf dismissViewControllerAnimated:true completion:nil];
            [strongSelf reloadItems];
        }
    };
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:infoController];
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleDefault;
        navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (bool)applyRequestedInfo:(TGPaymentRequestedInfo *)info validatedInfo:(TGValidatedRequestedInfo *)validatedInfo {
    _currentInfo = info;
    _validatedInfo = validatedInfo;
    
    bool shippingOptionAvailable = _currentShippingOption == nil || [validatedInfo.shippingOptions containsObject:_currentShippingOption];
    if (!shippingOptionAvailable) {
        _currentShippingOption = nil;
    }
    return shippingOptionAvailable;
}

- (void)payPressed {
    [self requestPaymentWithConfirmation:[TGOnegramSettings boolForKey:TGOnegramSettingConfirmPayments]];
}

- (void)requestPaymentWithConfirmation:(bool)requiresConfirmation {
    if ([self selectedPaymentMethod] == nil) {
        [self showPaymentMethodSheet];
    } else if (_shippingMethodItem != nil && _currentShippingOption == nil) {
        [self showShippingMethodSheet];
    } else if (requiresConfirmation) {
        [self presentPaymentConfirmation];
    } else if ([self requiresLiabilityAlert]) {
        [self presentLiabilityAlert];
    } else {
        [self proceedToPayment];
    }
}

- (void)presentPaymentConfirmation {
    NSString *payTitle = [_payButton titleForState:UIControlStateNormal];
    NSString *message = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramConfirm.PaymentText"), payTitle ?: @"", _bot.displayName ?: @""];
    __weak TGPaymentCheckoutController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramConfirm.PaymentTitle") message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramConfirm.PaymentConfirm") completionBlock:^(bool okButtonPressed) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed) {
            [strongSelf requestPaymentWithConfirmation:false];
        }
    }];
}

- (bool)requiresLiabilityAlert {
    if ([self isApplePaySelected]) {
        return false;
    }
#ifdef DEBUG
    return true;
#else
    return !_bot.isVerified && [TGDatabaseInstance() conversationCustomPropertySync:_bot.uid name:murMurHash32(TGPaymentLiabilityAlertProperty)].length == 0;
#endif
}

- (void)presentLiabilityAlert {
    TGUser *provider = [TGDatabaseInstance() loadUser:_paymentForm.providerId];
    NSString *message = [NSString stringWithFormat:TGLocalized(@"Checkout.LiabilityAlert"), _bot.displayName, provider == nil ? @"" : provider.displayName];
    __weak TGPaymentCheckoutController *weakSelf = self;
    TGCustomAlertView *alertView = [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Checkout.LiabilityAlertTitle") message:[@"\n" stringByAppendingString:message] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed) {
            [TGDatabaseInstance() setConversationCustomProperty:strongSelf->_bot.uid name:murMurHash32(TGPaymentLiabilityAlertProperty) value:TGPaymentFlagData(true)];
            [strongSelf proceedToPayment];
        }
    }];
    alertView.messageLabel.textAlignment = NSTextAlignmentLeft;
}

#pragma mark - Payment

- (void)proceedToPayment {
    id<TGPaymentMethod> paymentMethod = [self selectedPaymentMethod];
    if ([paymentMethod isKindOfClass:[TGPaymentMethodApplePay class]]) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
        [self presentApplePayAuthorization];
#endif
    } else if ([paymentMethod isKindOfClass:[TGPaymentMethodStripeToken class]]) {
        [self payWithCredentials:((TGPaymentMethodStripeToken *)paymentMethod).token isApplePay:false completion:nil];
    } else if ([paymentMethod isKindOfClass:[TGPaymentMethodWebToken class]]) {
        TGPaymentMethodWebToken *webToken = (TGPaymentMethodWebToken *)paymentMethod;
        [self payWithCredentials:[[TGPaymentCredentialsWebToken alloc] initWithData:webToken.jsonData saveCredentials:webToken.saveCredentials] isApplePay:false completion:nil];
    } else if ([paymentMethod isKindOfClass:[TGPaymentMethodSavedCredentialsCard class]]) {
        [self authorizePaymentWithSavedCard:(TGPaymentMethodSavedCredentialsCard *)paymentMethod];
    }
}

- (TGStoredTmpPassword *)validStoredPassword {
    NSData *data = [TGDatabaseInstance() customProperty:TGPaymentTmpPasswordProperty];
    if (data.length == 0) {
        return nil;
    }
    TGStoredTmpPassword *password = [NSKeyedUnarchiver unarchiveObjectWithData:data];
    int32_t timestamp = (int32_t)OGRemoteClockTime();
    return timestamp < password.validUntil - TGPaymentPasswordExpirationMargin ? password : nil;
}

- (void)authorizePaymentWithSavedCard:(TGPaymentMethodSavedCredentialsCard *)card {
    TGStoredTmpPassword *password = [self validStoredPassword];
    if (password == nil) {
        [self requestPasswordAndPay:card];
        return;
    }
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    bool hasFaceId = false;
    if ([TGPasscodeSettingsController supportsBiometrics:&hasFaceId]) {
        [self authorizePaymentWithBiometrics:card password:password hasFaceId:hasFaceId];
        return;
    }
#endif
    [self payWithSavedCard:card password:password];
}

- (void)payWithSavedCard:(TGPaymentMethodSavedCredentialsCard *)card password:(TGStoredTmpPassword *)password {
    [self payWithCredentials:[[TGPaymentCredentialsSaved alloc] initWithCardId:card.card.cardId tmpPassword:password.data] isApplePay:false completion:nil];
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
- (void)authorizePaymentWithBiometrics:(TGPaymentMethodSavedCredentialsCard *)card password:(TGStoredTmpPassword *)password hasFaceId:(bool)hasFaceId {
    LAContext *context = [[LAContext alloc] init];
    if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:NULL]) {
        [self requestPasswordAndPay:card];
        return;
    }
    
    context.localizedFallbackTitle = TGLocalized(@"Checkout.EnterPassword");
    NSString *reason = hasFaceId ? TGLocalized(@"Checkout.PayWithFaceId") : TGLocalized(@"Checkout.PayWithTouchId");
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics localizedReason:reason reply:^(BOOL success, NSError *error) {
        bool authenticated = error == nil && success;
        bool passwordRequested = error == nil ? !success : error.code == LAErrorUserFallback;
        TGDispatchOnMainThread(^{
            if (authenticated) {
                [self payWithSavedCard:card password:password];
            } else if (passwordRequested) {
                [self requestPasswordAndPayAfterBiometrics:card];
            }
        });
    }];
}

- (void)requestPasswordAndPayAfterBiometrics:(TGPaymentMethodSavedCredentialsCard *)card {
    __weak TGPaymentCheckoutController *weakSelf = self;
    TGDispatchAfter(TGPaymentPasswordPromptDelay, dispatch_get_main_queue(), ^{
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf requestPasswordAndPay:card];
        }
    });
}
#endif

- (void)requestPasswordAndPay:(TGPaymentMethodSavedCredentialsCard *)card {
    __weak TGPaymentCheckoutController *weakSelf = self;
    
    TGPaymentPasswordEntryController *controller = [[TGPaymentPasswordEntryController alloc] initWithCardTitle:_paymentForm.savedCredentials.title];
    controller.presentation = self.presentation;
    __weak TGPaymentPasswordEntryController *weakController = controller;
    controller.payWithPassword = ^SSignal *(NSString *password) {
        if (weakSelf == nil) {
            return [SSignal fail:nil];
        }
        SSignal *signal = [[TGTwoStepConfigSignal twoStepConfig] mapToSignal:^SSignal *(TGTwoStepConfig *config) {
            return [TGTwoStepVerifyPasswordSignal tmpPassword:password config:config durationSeconds:(int32_t)TGPaymentPasswordSaveDuration()];
        }];
        return [[signal onNext:^(TGStoredTmpPassword *tmpPassword) {
            TGDispatchOnMainThread(^{
                __strong TGPaymentCheckoutController *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf payWithObtainedTmpPassword:tmpPassword card:card];
                }
            });
        }] onError:^(id error) {
            TGDispatchOnMainThread(^{
                NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
                if ([errorType hasPrefix:@"FLOOD_"]) {
                    __strong TGPaymentPasswordEntryController *strongController = weakController;
                    [strongController dismissAnimated];
                    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"LoginPassword.FloodError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
                }
            });
        }];
    };
    [TGAppDelegateInstance.window presentOverlayController:controller];
}

- (NSString *)savePasswordPromptFormat {
    bool hasFaceId = false;
    if (![TGPasscodeSettingsController supportsBiometrics:&hasFaceId]) {
        return TGLocalized(@"Checkout.SavePasswordTimeout");
    }
    return hasFaceId ? TGLocalized(@"Checkout.SavePasswordTimeoutAndFaceId") : TGLocalized(@"Checkout.SavePasswordTimeoutAndTouchId");
}

- (void)payWithObtainedTmpPassword:(TGStoredTmpPassword *)tmpPassword card:(TGPaymentMethodSavedCredentialsCard *)card {
    NSString *duration = [TGStringUtils stringForMessageTimerSeconds:(int32_t)TGPaymentPasswordSaveDuration()];
    NSString *message = [NSString stringWithFormat:[self savePasswordPromptFormat], duration];
    
    __weak TGPaymentCheckoutController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.No") okButtonTitle:TGLocalized(@"Common.Yes") completionBlock:^(bool okButtonPressed) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            NSData *storedData = okButtonPressed ? [NSKeyedArchiver archivedDataWithRootObject:tmpPassword] : [NSData data];
            [TGDatabaseInstance() setCustomProperty:TGPaymentTmpPasswordProperty value:storedData];
            [strongSelf payWithSavedCard:card password:tmpPassword];
        }
    }];
}

- (void)payWithCredentials:(id)credentials isApplePay:(bool)isApplePay completion:(void (^)(bool))completion {
    [TGDatabaseInstance() setCustomProperty:TGPaymentUsedApplePayProperty value:TGPaymentFlagData(isApplePay)];
    
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    if (completion == nil) {
        [progressWindow showWithDelay:0.1];
    }
    
    SSignal *paymentSignal = [[[TGBotSignals sendPaymentFormWithId:_paymentForm.formId invoice:_inputInvoice infoId:_validatedInfo.infoId shippingOptionId:_currentShippingOption.optionId credentials:credentials] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }];
    [_disposable setDisposable:[paymentSignal startWithNext:^(NSString *confirmationUrl) {
        if (completion != nil) {
            completion(true);
        }
        if (confirmationUrl != nil) {
            [self finishWithStatus:TGStarsPaymentStatusPending];
            [progressWindow dismiss:true];
            [self openPaymentConfirmation:confirmationUrl];
        } else {
            self->_status = TGStarsPaymentStatusPaid;
            [progressWindow dismissWithSuccess];
            [self cancelPressed];
        }
    } error:^(id error) {
        if (completion != nil) {
            completion(false);
        }
        self->_status = TGStarsPaymentStatusFailed;
        
        bool isSilent = [error isKindOfClass:[MTRpcError class]] && ((MTRpcError *)error).errorCode == TGPaymentSilentErrorCode;
        if (!isSilent) {
            TGPaymentPresentError(error, @{
                @"BOT_PRECHECKOUT_FAILED": @"Checkout.ErrorPrecheckoutFailed",
                @"PAYMENT_FAILED": @"Checkout.ErrorPaymentFailed",
                @"INVOICE_ALREADY_PAID": @"Checkout.ErrorInvoiceAlreadyPaid"
            }, @"Checkout.ErrorGeneric");
        }
    } completed:nil]];
}

- (void)openPaymentConfirmation:(NSString *)confirmationUrl {
    if (self.presentedViewController != nil) {
        [self dismissViewControllerAnimated:true completion:nil];
    }
    
    TGPaymentWebController *confirmationController = [[TGPaymentWebController alloc] initWithUrl:confirmationUrl confirmation:true canSave:false allowSaving:false];
    __weak TGPaymentWebController *weakConfirmationController = confirmationController;
    confirmationController.completedConfirmation = ^{
        __strong TGPaymentWebController *strongConfirmationController = weakConfirmationController;
        [strongConfirmationController.presentingViewController dismissViewControllerAnimated:true completion:nil];
    };
    [self.navigationController setViewControllers:@[confirmationController] animated:true];
}

#pragma mark - Apple Pay

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
- (void)presentApplePayAuthorization {
    NSString *merchantIdentifier = [self nativePaymentParameters][@"apple_pay_merchant_id"];
    if (merchantIdentifier == nil) {
        return;
    }
    
    PKPaymentRequest *request = [[PKPaymentRequest alloc] init];
    request.merchantIdentifier = merchantIdentifier;
    request.supportedNetworks = @[PKPaymentNetworkVisa, PKPaymentNetworkAmex, PKPaymentNetworkMasterCard];
    request.merchantCapabilities = PKMerchantCapability3DS;
    request.countryCode = @"US";
    request.currencyCode = [_paymentForm.invoice.currency uppercaseString];
    request.paymentSummaryItems = [self applePaySummaryItems];
    if (_paymentForm.invoice.requiresShippingInfo) {
        request.requiredShippingAddressFields = [self applePayRequiredFields];
        request.shippingContact = [self applePayContact];
    }
    
    PKPaymentAuthorizationViewController *controller = [[PKPaymentAuthorizationViewController alloc] initWithPaymentRequest:request];
    if (controller != nil) {
        controller.delegate = self;
        [self presentViewController:controller animated:true completion:nil];
    }
}

- (NSArray *)applePaySummaryItems {
    NSArray *priceLines = [self priceLines];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGInvoicePrice *price in priceLines) {
        [items addObject:TGPaymentSummaryItem(price.label, price.amount)];
    }
    [items addObject:TGPaymentSummaryItem(_bot.displayName, TGPaymentTotalAmount(priceLines))];
    return items;
}

- (PKAddressField)applePayRequiredFields {
    TGInvoice *invoice = _paymentForm.invoice;
    PKAddressField fields = PKAddressFieldNone;
    if (invoice.shippingAddressRequested) {
        fields |= PKAddressFieldPostalAddress;
    }
    if (invoice.nameRequested) {
        fields |= PKAddressFieldName;
    }
    if (invoice.emailRequested) {
        fields |= PKAddressFieldEmail;
    }
    if (invoice.phoneRequested) {
        fields |= PKAddressFieldPhone;
    }
    return fields;
}

- (PKContact *)applePayContact {
    TGInvoice *invoice = _paymentForm.invoice;
    PKContact *contact = [[PKContact alloc] init];
    if (invoice.shippingAddressRequested) {
        contact.postalAddress = [self applePayPostalAddress];
    }
    if (invoice.nameRequested) {
        NSPersonNameComponents *nameComponents = [[NSPersonNameComponents alloc] init];
        nameComponents.givenName = _currentInfo.name;
        contact.name = nameComponents;
    }
    if (invoice.emailRequested) {
        contact.emailAddress = _currentInfo.email;
    }
    if (invoice.phoneRequested) {
        contact.phoneNumber = [[CNPhoneNumber alloc] initWithStringValue:_currentInfo.phone];
    }
    return contact;
}

- (CNPostalAddress *)applePayPostalAddress {
    TGPostAddress *address = _currentInfo.shippingAddress;
    NSString *street = address.streetLine1;
    if (address.streetLine2.length != 0) {
        street = [street stringByAppendingFormat:@"\n%@", address.streetLine2];
    }
    
    CNMutablePostalAddress *postalAddress = [[CNMutablePostalAddress alloc] init];
    postalAddress.street = street;
    postalAddress.state = address.state;
    postalAddress.city = address.city;
    postalAddress.ISOCountryCode = address.countryIso2;
    postalAddress.postalCode = address.postCode;
    return postalAddress;
}

- (TGPaymentRequestedInfo *)requestedInfoFromContact:(PKContact *)contact {
    TGInvoice *invoice = _paymentForm.invoice;
    TGPostAddress *shippingAddress = nil;
    if (invoice.shippingAddressRequested) {
        CNPostalAddress *postalAddress = contact.postalAddress;
        shippingAddress = [[TGPostAddress alloc] initWithStreetLine1:postalAddress.street streetLine2:postalAddress.subLocality city:postalAddress.city state:postalAddress.state countryIso2:postalAddress.ISOCountryCode postCode:postalAddress.postalCode];
    }
    
    NSString *name = nil;
    if (invoice.nameRequested) {
        NSPersonNameComponentsFormatter *formatter = [[NSPersonNameComponentsFormatter alloc] init];
        formatter.style = NSPersonNameComponentsFormatterStyleDefault;
        name = [formatter stringFromPersonNameComponents:contact.name];
    }
    NSString *email = invoice.emailRequested ? contact.emailAddress : nil;
    NSString *phone = invoice.phoneRequested ? [contact.phoneNumber stringValue] : nil;
    return [[TGPaymentRequestedInfo alloc] initWithName:name phone:phone email:email shippingAddress:shippingAddress];
}

- (bool)matchesCurrentInfo:(TGPaymentRequestedInfo *)info {
    return TGObjectCompare(info.shippingAddress, _currentInfo.shippingAddress) && TGObjectCompare(info.name, _currentInfo.name) && TGObjectCompare(info.email, _currentInfo.email) && TGObjectCompare(info.phone, _currentInfo.phone);
}

- (void)paymentAuthorizationViewController:(PKPaymentAuthorizationViewController *)__unused controller
                       didAuthorizePayment:(PKPayment *)payment
                                completion:(void (^)(PKPaymentAuthorizationStatus status))completion {
    if (!_paymentForm.invoice.requiresShippingInfo) {
        [self continuePassKitPayment:payment completion:completion];
        return;
    }
    
    TGPaymentRequestedInfo *info = [self requestedInfoFromContact:payment.shippingContact];
    if ([self matchesCurrentInfo:info]) {
        [self continuePassKitPayment:payment completion:completion];
        return;
    }
    
    __weak TGPaymentCheckoutController *weakSelf = self;
    [_disposable setDisposable:[[[TGBotSignals validateRequestedPaymentInfo:info invoice:_inputInvoice saveInfo:_saveInfo] deliverOn:[SQueue mainQueue]] startWithNext:^(TGValidatedRequestedInfo *validatedInfo) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            bool shippingOptionAvailable = [strongSelf applyRequestedInfo:info validatedInfo:validatedInfo];
            [strongSelf reloadItems];
            
            if (shippingOptionAvailable) {
                [strongSelf continuePassKitPayment:payment completion:completion];
            } else {
                completion(PKPaymentAuthorizationStatusFailure);
            }
        }
    } error:^(__unused id error) {
        completion(PKPaymentAuthorizationStatusFailure);
    } completed:nil]];
}

- (void)continuePassKitPayment:(PKPayment *)payment completion:(void (^)(PKPaymentAuthorizationStatus status))completion {
    if ([_paymentForm.nativeProvider isEqualToString:TGPaymentStripeProvider]) {
        [self payWithStripePassKitPayment:payment completion:completion];
        return;
    }
    
    NSString *paymentString = [[NSString alloc] initWithData:payment.token.paymentData encoding:NSUTF8StringEncoding];
    if (paymentString == nil) {
        completion(PKPaymentAuthorizationStatusFailure);
        return;
    }
    [self payWithPassKitCredentials:[[TGPaymentCredentialsApplePay alloc] initWithData:paymentString] completion:completion];
}

- (void)payWithStripePassKitPayment:(PKPayment *)payment completion:(void (^)(PKPaymentAuthorizationStatus status))completion {
    NSString *publishableKey = [self nativePaymentParameters][@"publishable_key"];
    if (publishableKey == nil) {
        completion(PKPaymentAuthorizationStatusFailure);
        return;
    }
    
    STPPaymentConfiguration *configuration = [[STPPaymentConfiguration sharedConfiguration] copy];
    configuration.smsAutofillDisabled = true;
    configuration.publishableKey = publishableKey;
    configuration.appleMerchantIdentifier = @"";
    _apiClient = [[STPAPIClient alloc] initWithConfiguration:configuration];
    
    __weak TGPaymentCheckoutController *weakSelf = self;
    [_apiClient createTokenWithPayment:payment completion:^(STPToken *token, NSError *error) {
        TGDispatchOnMainThread(^{
            __strong TGPaymentCheckoutController *strongSelf = weakSelf;
            if (strongSelf == nil || error != nil || token == nil) {
                completion(PKPaymentAuthorizationStatusFailure);
                return;
            }
            NSString *brand = [NSString stp_stringWithCardBrand:token.card.brand];
            NSString *title = [[brand stringByAppendingString:@"*"] stringByAppendingString:token.card.last4];
            [strongSelf payWithPassKitCredentials:[[TGPaymentCredentialsStripeToken alloc] initWithTokenId:token.tokenId title:title saveCredentials:false] completion:completion];
        });
    }];
}

- (void)payWithPassKitCredentials:(id)credentials completion:(void (^)(PKPaymentAuthorizationStatus status))completion {
    [self payWithCredentials:credentials isApplePay:true completion:^(bool success) {
        completion(success ? PKPaymentAuthorizationStatusSuccess : PKPaymentAuthorizationStatusFailure);
    }];
}

- (void)paymentAuthorizationViewControllerDidFinish:(PKPaymentAuthorizationViewController *)__unused controller {
    [_disposable setDisposable:nil];
    [self dismissViewControllerAnimated:true completion:nil];
}
#endif

#pragma mark - Sheets

- (void)presentAttachmentSheetWithItems:(NSArray *)items {
    [self dismissAttachmentSheet];
    
    __weak TGPaymentCheckoutController *weakSelf = self;
    TGShareSheetWindow *sheetWindow = [[TGShareSheetWindow alloc] init];
    sheetWindow.dismissalBlock = ^{
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_attachmentSheetWindow.rootViewController = nil;
            strongSelf->_attachmentSheetWindow = nil;
        }
    };
    sheetWindow.view.cancel = ^{
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf dismissAttachmentSheet];
        }
    };
    sheetWindow.view.items = items;
    
    _attachmentSheetWindow = sheetWindow;
    [sheetWindow showAnimated:true completion:nil];
}

- (void)dismissAttachmentSheet {
    [_attachmentSheetWindow dismissAnimated:true completion:nil];
    _attachmentSheetWindow = nil;
}

- (void)showShippingMethodSheet {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGShareSheetTitleItemView alloc] initWithTitle:TGLocalized(@"Checkout.ShippingOption.Title")]];
    
    __weak TGPaymentCheckoutController *weakSelf = self;
    for (TGShippingOption *option in _validatedInfo.shippingOptions) {
        NSString *price = [self formattedAmount:TGPaymentTotalAmount(option.prices)];
        TGAttachmentSheetCheckmarkVariantItemView *itemView = [[TGAttachmentSheetCheckmarkVariantItemView alloc] initWithTitle:option.title variant:price checked:[_currentShippingOption isEqual:option]];
        itemView.disableAutoCheck = true;
        itemView.disableInsetIfNotChecked = _currentShippingOption == nil;
        itemView.onCheckedChanged = ^(bool value) {
            __strong TGPaymentCheckoutController *strongSelf = weakSelf;
            if (strongSelf != nil && value) {
                [strongSelf selectShippingOption:option];
                [strongSelf dismissAttachmentSheet];
            }
        };
        [items addObject:itemView];
    }
    [self presentAttachmentSheetWithItems:items];
}

- (void)selectShippingOption:(TGShippingOption *)option {
    _currentShippingOption = option;
    
    NSIndexPath *previousIndexPath = [self indexPathForItem:_shippingMethodItem];
    if (previousIndexPath == nil) {
        [self reloadItems];
        return;
    }
    
    PSUICollectionViewCell *cell = [self.collectionView cellForItemAtIndexPath:previousIndexPath];
    CGFloat previousOffset = [cell convertRect:[cell bounds] toView:self.view].origin.y;
    UIView *snapshot = [self.collectionView snapshotViewAfterScreenUpdates:false];
    
    [self reloadItems];
    [self.collectionView layoutSubviews];
    
    NSIndexPath *updatedIndexPath = [self indexPathForItem:_shippingMethodItem];
    if (updatedIndexPath != nil) {
        [self fadeOutContentSnapshot:snapshot];
        [self scrollItemAtIndexPath:updatedIndexPath toVerticalOffset:previousOffset];
    }
}

- (void)scrollItemAtIndexPath:(NSIndexPath *)indexPath toVerticalOffset:(CGFloat)verticalOffset {
    CGRect itemFrame = [self.collectionView layoutAttributesForItemAtIndexPath:indexPath].frame;
    CGFloat currentOffset = [self.collectionView convertRect:itemFrame toView:self.view].origin.y;
    UIEdgeInsets contentInset = self.collectionView.contentInset;
    CGFloat minContentOffset = -contentInset.top;
    CGFloat maxContentOffset = self.collectionLayout.collectionViewContentSize.height + contentInset.bottom - self.collectionView.frame.size.height;
    CGFloat contentOffset = self.collectionView.contentOffset.y + currentOffset - verticalOffset;
    [self.collectionView setContentOffset:CGPointMake(0.0f, MAX(minContentOffset, MIN(maxContentOffset, contentOffset))) animated:false];
}

- (void)showPaymentMethodSheet {
    NSMutableArray *methods = [[NSMutableArray alloc] initWithArray:_paymentMethods.methods ?: @[]];
    NSUInteger selectedIndex = _paymentMethods.selectedIndex;
    bool containsApplePay = false;
    for (id<TGPaymentMethod> method in methods) {
        if ([method isKindOfClass:[TGPaymentMethodApplePay class]]) {
            containsApplePay = true;
            break;
        }
    }
    if (!containsApplePay && [self canPayWithApplePay]) {
        [methods insertObject:[[TGPaymentMethodApplePay alloc] init] atIndex:0];
        selectedIndex += 1;
    }
    
    if (methods.count == 0) {
        [self showAddNewPaymentMethodController];
        return;
    }
    
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGShareSheetTitleItemView alloc] initWithTitle:TGLocalized(@"Checkout.PaymentMethod.Title")]];
    
    __weak TGPaymentCheckoutController *weakSelf = self;
    UIImage *applePayImage = [UIImage imageNamed:TGPaymentApplePayMarkImageName];
    bool hasSelection = [self selectedPaymentMethod] != nil;
    [methods enumerateObjectsUsingBlock:^(id<TGPaymentMethod> method, NSUInteger index, __unused BOOL *stop) {
        UIImage *image = [method isKindOfClass:[TGPaymentMethodApplePay class]] ? applePayImage : nil;
        TGAttachmentSheetCheckmarkVariantItemView *itemView = [[TGAttachmentSheetCheckmarkVariantItemView alloc] initWithTitle:[method title] variant:@"" checked:index == selectedIndex image:image];
        itemView.disableAutoCheck = true;
        itemView.disableInsetIfNotChecked = !hasSelection;
        itemView.onCheckedChanged = ^(bool value) {
            __strong TGPaymentCheckoutController *strongSelf = weakSelf;
            if (strongSelf != nil && value) {
                strongSelf->_paymentMethods = [[TGPaymentMethods alloc] initWithMethods:methods selectedIndex:index];
                [strongSelf reloadItems];
                [strongSelf dismissAttachmentSheet];
            }
        };
        [items addObject:itemView];
    }];
    
    [items addObject:[[TGShareSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Checkout.PaymentMethod.New") pressed:^{
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf dismissAttachmentSheet];
            [strongSelf showAddNewPaymentMethodController];
        }
    }]];
    [self presentAttachmentSheetWithItems:items];
}

#pragma mark - Adding a payment method

- (void)showAddNewPaymentMethodController {
    bool usesNativeCardForm = [_paymentForm.nativeProvider isEqualToString:TGPaymentStripeProvider] && _paymentForm.nativeParams.length != 0;
    if (!usesNativeCardForm && _paymentForm.url != nil) {
        [self presentWebCardForm];
    } else {
        [self presentNativeCardForm];
    }
}

- (void)presentWebCardForm {
    bool canSave = _paymentForm.canSaveCredentials || _paymentForm.passwordMissing;
    bool allowSaving = _paymentForm.canSaveCredentials && !_paymentForm.passwordMissing;
    
    TGPaymentWebController *controller = [[TGPaymentWebController alloc] initWithUrl:_paymentForm.url confirmation:false canSave:canSave allowSaving:allowSaving];
    __weak TGPaymentCheckoutController *weakSelf = self;
    controller.completed = ^(NSString *data, NSString *title, bool save) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil && data != nil && title != nil) {
            [strongSelf selectAddedPaymentMethod:[[TGPaymentMethodWebToken alloc] initWithJsonData:data title:title saveCredentials:save]];
            [strongSelf dismissViewControllerAnimated:true completion:nil];
            [strongSelf reloadItems];
        }
    };
    [self presentViewController:[TGNavigationController navigationControllerWithRootController:controller] animated:true completion:nil];
}

- (void)presentNativeCardForm {
    NSDictionary *parameters = [self nativePaymentParameters];
    if (parameters == nil) {
        return;
    }
    
    bool passwordMissing = _paymentForm.passwordMissing;
    bool canSave = _paymentForm.canSaveCredentials || passwordMissing || _overridePasswordMissing;
    bool allowSaving = !passwordMissing || _overridePasswordMissing;
    TGAddPaymentCardController *controller = [[TGAddPaymentCardController alloc] initWithCanSave:canSave allowSaving:allowSaving requestCountry:[parameters[@"need_country"] boolValue] requestPostcode:[parameters[@"need_zip"] boolValue] requestName:[parameters[@"need_cardholder_name"] boolValue] publishableKey:parameters[@"publishable_key"]];
    __weak TGPaymentCheckoutController *weakSelf = self;
    controller.canSaveUpdated = ^(bool value) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil && value) {
            strongSelf->_overridePasswordMissing = true;
        }
    };
    controller.completion = ^(TGPaymentMethodStripeToken *token) {
        __strong TGPaymentCheckoutController *strongSelf = weakSelf;
        if (strongSelf != nil && token != nil) {
            [strongSelf selectAddedPaymentMethod:token];
            [strongSelf reloadItems];
        }
    };
    [self presentViewController:[TGNavigationController navigationControllerWithRootController:controller] animated:true completion:nil];
}

@end
