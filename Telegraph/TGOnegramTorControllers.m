#import "TGOnegramTorControllers.h"

#ifndef ONEGRAM_ARMV6
#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGPresentation.h"
#import "TGHeaderCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomActionSheet.h"
#import "TGAccessChecker.h"
#import "TGQRCodeScanController.h"

#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "../OnegramCore/OGOnegramCore.h"
#import "../OnegramCore/OGTorBridges.h"
#import "../OnegramCore/OGTorSettings.h"
#import "../OnegramCore/OGTorCircumvention.h"

static NSString *const TGOnegramTorBridgesBotURL = @"https://t.me/GetBridgesBot";
static NSString *const TGOnegramTorBridgesSiteURL = @"https://bridges.torproject.org/options";

static NSString *TGOnegramTorCountryName(NSString *code)
{
    NSString *name = [[NSLocale currentLocale] displayNameForKey:NSLocaleCountryCode value:[code uppercaseString]];
    return name.length != 0 ? name : [code uppercaseString];
}

static NSArray *TGOnegramTorScannedBridgeLines(NSString *payload)
{
    NSMutableArray *candidates = [[NSMutableArray alloc] init];
    NSScanner *scanner = [NSScanner scannerWithString:payload];
    NSCharacterSet *quotes = [NSCharacterSet characterSetWithCharactersInString:@"'\""];
    while (![scanner isAtEnd])
    {
        NSString *quoted = nil;
        [scanner scanUpToCharactersFromSet:quotes intoString:NULL];
        if (![scanner scanCharactersFromSet:quotes intoString:NULL])
            break;
        if ([scanner scanUpToCharactersFromSet:quotes intoString:&quoted])
            [candidates addObject:quoted];
        [scanner scanCharactersFromSet:quotes intoString:NULL];
    }
    if (candidates.count == 0)
        [candidates addObjectsFromArray:[payload componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]];
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    for (NSString *candidate in candidates)
    {
        NSString *line = [candidate stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length != 0 && [OGTorBridges bridgesWithLines:@[line]].count == 1 && ![lines containsObject:line])
            [lines addObject:line];
    }
    return lines;
}

@interface TGOnegramTorTextController : TGViewController <UITextViewDelegate>
{
    UITextView *_field;
    UILabel *_hint;
    UIButton *_scanButton;
    UIBarButtonItem *_save;
    UIBarButtonItem *_cancel;
    NSString *_initialText;
    NSString *_hintText;
    NSString *_editorTitle;
    bool _saving;
}

@property (nonatomic, copy) NSString *(^load)(void);
@property (nonatomic, copy) NSString *(^store)(NSString *text);
@property (nonatomic, copy) void (^stored)(NSString *text);
@property (nonatomic, copy) NSString *loadFailure;
@property (nonatomic) bool scansBridges;

- (instancetype)initWithTitle:(NSString *)title hint:(NSString *)hint;

@end

@implementation TGOnegramTorTextController

- (instancetype)initWithTitle:(NSString *)title hint:(NSString *)hint
{
    self = [super init];
    if (self)
    {
        if (iosMajorVersion() >= 7)
            self.automaticallyAdjustsScrollViewInsets = false;
        _hintText = hint;
        _editorTitle = title;
        [self setTitleText:title];
        _cancel = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(closePressed)];
        _save = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Save") style:UIBarButtonItemStyleDone target:self action:@selector(savePressed)];
        _save.enabled = false;
        [self setLeftBarButtonItem:_cancel];
        [self setRightBarButtonItem:_save];
    }
    return self;
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    self.view.backgroundColor = pallete.collectionMenuBackgroundColor;
    _hint = [[UILabel alloc] init];
    _hint.backgroundColor = [UIColor clearColor];
    _hint.textColor = pallete.collectionMenuCommentColor;
    _hint.font = TGSystemFontOfSize(14.0f);
    _hint.numberOfLines = 0;
    _hint.text = _hintText;
    [self.view addSubview:_hint];

    _field = [[UITextView alloc] init];
    _field.editable = false;
    _field.delegate = self;
    _field.font = TGSystemFontOfSize(15.0f);
    _field.backgroundColor = pallete.collectionMenuCellBackgroundColor;
    _field.textColor = pallete.collectionMenuTextColor;
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _field.keyboardType = UIKeyboardTypeASCIICapable;
    _field.accessibilityLabel = _editorTitle;
    _field.layer.cornerRadius = 12.0f;
    _field.clipsToBounds = true;
    [self.view addSubview:_field];

    if (_scansBridges)
    {
        _scanButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_scanButton setTitle:TGLocalized(@"OnegramCore.TorBridgeScan") forState:UIControlStateNormal];
        [_scanButton setTitleColor:TGAccentColor() forState:UIControlStateNormal];
        [_scanButton setTitleColor:[TGAccentColor() colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
        _scanButton.titleLabel.font = TGSystemFontOfSize(16.0f);
        _scanButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        [_scanButton addTarget:self action:@selector(scanPressed) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:_scanButton];
    }
    [self _updateControllerInset:false];
    [self layoutEditor];

    NSString *(^load)(void) = _load;
    __weak TGOnegramTorTextController *weakSelf = self;
    dispatch_async(OGPlatformBackgroundQueue(), ^
    {
        NSString *text = load != nil ? load() : @"";
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGOnegramTorTextController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf textLoaded:text];
        });
    });
}

- (void)textLoaded:(NSString *)text
{
    _initialText = text;
    _field.text = text;
    _field.editable = text != nil;
    _scanButton.enabled = text != nil;
    if (text == nil && _loadFailure.length != 0)
        _hint.text = _loadFailure;
    [self layoutEditor];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self layoutEditor];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutEditor];
}

- (void)layoutEditor
{
    if (![self isViewLoaded] || _field == nil)
        return;
    UIEdgeInsets inset = self.controllerInset;
    CGSize size = self.view.bounds.size;
    CGFloat width = MAX(1.0f, size.width - inset.left - inset.right - 28.0f);
    CGFloat scanHeight = _scanButton != nil ? 44.0f : 0.0f;
    CGFloat available = MAX(0.0f, size.height - inset.top - inset.bottom - 20.0f - scanHeight);
    CGFloat hintHeight = CGCeil([_hint sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    _hint.hidden = _field.editable && available < hintHeight + 84.0f;
    CGFloat fieldHeight = MAX(0.0f, available - (_hint.hidden ? 0.0f : hintHeight + 10.0f));
    _field.frame = CGRectMake(inset.left + 14.0f, inset.top + 10.0f, width, fieldHeight);
    _scanButton.frame = CGRectMake(inset.left + 18.0f, CGRectGetMaxY(_field.frame), width - 8.0f, scanHeight);
    _hint.frame = CGRectMake(inset.left + 14.0f, CGRectGetMaxY(_field.frame) + scanHeight + 10.0f, width, hintHeight);
}

- (void)textViewDidChange:(UITextView *)textView
{
    _save.enabled = !_saving && _initialText != nil && ![textView.text isEqualToString:_initialText];
}

- (void)closePressed
{
    if (_saving)
        return;
    [_field resignFirstResponder];
    [self.navigationController popViewControllerAnimated:true];
}

- (void)showMessage:(NSString *)message
{
    if (self.view.window != nil)
        [[[UIAlertView alloc] initWithTitle:_editorTitle message:message delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
}

- (void)savePressed
{
    if (!_save.enabled || _saving || _initialText == nil)
        return;
    NSString *text = [_field.text copy] ?: @"";
    _saving = true;
    _save.enabled = false;
    _cancel.enabled = false;
    _field.editable = false;
    NSString *(^store)(NSString *) = _store;
    __weak TGOnegramTorTextController *weakSelf = self;
    dispatch_async(OGPlatformBackgroundQueue(), ^
    {
        NSString *failure = store != nil ? store(text) : nil;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGOnegramTorTextController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf finishSaving:text failure:failure];
        });
    });
}

- (void)finishSaving:(NSString *)text failure:(NSString *)failure
{
    _saving = false;
    if (failure == nil)
    {
        _initialText = text;
        if (_stored != nil)
            _stored(text);
        if (self.navigationController.topViewController == self)
            [self closePressed];
        return;
    }
    _cancel.enabled = true;
    _field.editable = true;
    [self textViewDidChange:_field];
    [self showMessage:failure];
}

- (void)scanPressed
{
    if (self.presentedViewController != nil || !_field.editable)
        return;
    if (![[[TGAccessChecker alloc] init] checkCameraAuthorizationStatusForIntent:TGCameraAccessIntentDefault alertDismissCompletion:nil])
        return;
    if (![TGQRCodeScanController isAvailable])
    {
        [self showMessage:TGLocalized(@"Devices.CameraUnavailable")];
        return;
    }
    TGQRCodeScanController *scanController = [[TGQRCodeScanController alloc] initWithTitle:TGLocalized(@"OnegramCore.TorBridgeScan") hint:TGLocalized(@"OnegramCore.TorBridgeScanHint") invalidHint:TGLocalized(@"OnegramCore.TorBridgeScanInvalid")];
    scanController.payloadFilter = ^bool(NSString *payload)
    {
        return TGOnegramTorScannedBridgeLines(payload).count != 0;
    };
    __weak TGOnegramTorTextController *weakSelf = self;
    scanController.completion = ^(NSString *payload)
    {
        __strong TGOnegramTorTextController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGDismissViewController(strongSelf, true, nil);
        if (payload != nil)
            [strongSelf appendLines:TGOnegramTorScannedBridgeLines(payload)];
    };
    TGPresentViewController(self, scanController, true, nil);
}

- (void)appendLines:(NSArray *)lines
{
    NSMutableArray *existing = [[NSMutableArray alloc] initWithArray:[_field.text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]];
    for (NSString *line in lines)
    {
        if (![existing containsObject:line])
            [existing addObject:line];
    }
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    for (NSString *row in existing)
    {
        if ([row stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length != 0)
            [rows addObject:row];
    }
    _field.text = [rows componentsJoinedByString:@"\n"];
    [self textViewDidChange:_field];
}

@end

static TGOnegramTorTextController *TGOnegramTorBridgesEditor(void (^stored)(NSString *text))
{
    TGOnegramTorTextController *controller = [[TGOnegramTorTextController alloc] initWithTitle:TGLocalized(@"OnegramCore.TorMyBridges") hint:TGLocalized(@"OnegramCore.TorBridgeHint")];
    controller.scansBridges = true;
    controller.loadFailure = TGLocalized(@"OnegramCore.TorBridgeStorage");
    controller.load = ^NSString *
    {
        return [OGTorBridges storedText];
    };
    controller.store = ^NSString *(NSString *text)
    {
        if (text.length > 65536)
            return TGLocalized(@"OnegramCore.TorBridgeTooLong");
        NSUInteger line = 0;
        if ([OGTorBridges saveText:text invalidLine:&line])
            return nil;
        return line != 0 ? [NSString stringWithFormat:TGLocalized(@"OnegramCore.TorBridgeInvalid"), (unsigned long)line] : TGLocalized(@"OnegramCore.TorBridgeStorage");
    };
    controller.stored = ^(NSString *text)
    {
        if (stored != nil)
            stored(text);
        OGOnegramCore *core = [OGOnegramCore sharedCore];
        if (core.mode == OGOnegramCoreModeTor)
            [core reconnect];
    };
    return controller;
}

@interface TGOnegramTorConnectionController ()
{
    TGCheckCollectionItem *_automaticItem;
    TGCheckCollectionItem *_customItem;
    TGCommentCollectionItem *_modeInfoItem;
    TGVariantCollectionItem *_bridgesItem;
    TGSwitchCollectionItem *_concealItem;
    NSUInteger _customCount;
    bool _customLoaded;
}
@end

@implementation TGOnegramTorConnectionController

+ (NSString *)modeTitle
{
    return TGLocalized([OGTorSettings bridgeMode] == OGTorBridgeModeCustom ? @"OnegramCore.TorBridgeCustom" : @"OnegramCore.TorBridgeAutomatic");
}

+ (NSString *)routeTitle
{
    OGOnegramCore *core = [OGOnegramCore sharedCore];
    if (core.mode != OGOnegramCoreModeTor)
        return nil;
    NSString *route = core.torRoute;
    if (route == nil)
        return nil;
    return route.length != 0 ? route : TGLocalized(@"OnegramCore.TorRouteDirect");
}

- (instancetype)init
{
    return [self initModal:false];
}

- (instancetype)initModal:(bool)modal
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"OnegramCore.TorBridges")];
        if (modal)
            [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];

        _automaticItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorBridgeAutomatic") action:@selector(automaticPressed)];
        _customItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorBridgeCustom") action:@selector(customPressed)];
        _modeInfoItem = [[TGCommentCollectionItem alloc] initWithText:@""];
        _bridgesItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorMyBridges") variant:@"" action:@selector(bridgesPressed)];
        _bridgesItem.deselectAutomatically = true;

        __weak TGOnegramTorConnectionController *weakSelf = self;
        _concealItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorConceal") isOn:[OGTorSettings concealsTor]];
        _concealItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            [OGTorSettings setConcealsTor:value];
            [weakSelf updateItems];
        };

        TGButtonCollectionItem *botItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorGetBridgesBot") action:@selector(botPressed)];
        botItem.deselectAutomatically = true;
        TGButtonCollectionItem *siteItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorGetBridgesSite") action:@selector(sitePressed)];
        siteItem.deselectAutomatically = true;

        TGCollectionMenuSection *modeSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.ModeHeader")], _automaticItem, _customItem, _modeInfoItem]];
        UIEdgeInsets insets = modeSection.insets;
        insets.top = 32.0f;
        modeSection.insets = insets;
        [self.menuSections addSection:modeSection];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_bridgesItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorMyBridgesInfo")]]]];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_concealItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorConcealInfo")]]]];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorGetBridges")], botItem, siteItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorGetBridgesInfo")]]]];

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(settingsChanged:) name:OGOnegramCoreDidChangeNotification object:nil];
        [center addObserver:self selector:@selector(settingsChanged:) name:OGTorSettingsDidChangeNotification object:nil];
        [self updateItems];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self reloadCustomBridges];
}

- (void)reloadCustomBridges
{
    __weak TGOnegramTorConnectionController *weakSelf = self;
    dispatch_async(OGPlatformBackgroundQueue(), ^
    {
        NSUInteger count = [OGTorBridges loadBridges].count;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGOnegramTorConnectionController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_customCount = count;
            strongSelf->_customLoaded = true;
            [strongSelf updateItems];
        });
    });
}

- (void)settingsChanged:(NSNotification *)__unused notification
{
    [self updateItems];
}

- (void)updateItems
{
    bool custom = [OGTorSettings bridgeMode] == OGTorBridgeModeCustom;
    _automaticItem.isChecked = !custom;
    _customItem.isChecked = custom;
    NSString *info = TGLocalized(custom ? @"OnegramCore.TorBridgeCustomInfo" : @"OnegramCore.TorBridgeAutomaticInfo");
    NSString *route = [TGOnegramTorConnectionController routeTitle];
    if (route != nil)
        info = [NSString stringWithFormat:@"%@\n\n%@", info, [NSString stringWithFormat:TGLocalized(@"OnegramCore.TorRouteCurrent"), route]];
    _modeInfoItem.text = info;
    _bridgesItem.variant = !_customLoaded ? @"" : _customCount != 0 ? [NSString stringWithFormat:@"%lu", (unsigned long)_customCount] : TGLocalized(@"OnegramCore.TorNotSet");
    [_concealItem setIsOn:[OGTorSettings concealsTor] animated:false];
    _concealItem.isEnabled = !custom;
    [self.collectionView reloadData];
}

- (void)automaticPressed
{
    [OGTorSettings setBridgeMode:OGTorBridgeModeAutomatic];
    [self updateItems];
}

- (void)customPressed
{
    if (_customLoaded && _customCount != 0)
    {
        [OGTorSettings setBridgeMode:OGTorBridgeModeCustom];
        [self updateItems];
        return;
    }
    [self presentEditorSelectingCustom:true];
}

- (void)bridgesPressed
{
    [self presentEditorSelectingCustom:false];
}

- (void)presentEditorSelectingCustom:(bool)selectsCustom
{
    __weak TGOnegramTorConnectionController *weakSelf = self;
    TGOnegramTorTextController *editor = TGOnegramTorBridgesEditor(^(NSString *__unused text)
    {
        __strong TGOnegramTorConnectionController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        dispatch_async(OGPlatformBackgroundQueue(), ^
        {
            NSUInteger count = [OGTorBridges loadBridges].count;
            dispatch_async(dispatch_get_main_queue(), ^
            {
                __strong TGOnegramTorConnectionController *controller = weakSelf;
                if (controller == nil)
                    return;
                controller->_customCount = count;
                controller->_customLoaded = true;
                if (count == 0 && [OGTorSettings bridgeMode] == OGTorBridgeModeCustom)
                    [OGTorSettings setBridgeMode:OGTorBridgeModeAutomatic];
                else if (count != 0 && selectsCustom)
                    [OGTorSettings setBridgeMode:OGTorBridgeModeCustom];
                [controller updateItems];
            });
        });
    });
    [self.navigationController pushViewController:editor animated:true];
}

- (void)botPressed
{
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:TGOnegramTorBridgesBotURL]];
}

- (void)sitePressed
{
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:TGOnegramTorBridgesSiteURL]];
}

- (void)donePressed
{
    TGDismissViewController(self, true, _dismissed);
}

@end

@interface TGOnegramTorExitController ()
{
    NSArray *_codes;
    NSMutableArray *_countryItems;
}
@end

@implementation TGOnegramTorExitController

+ (NSString *)countryTitle
{
    NSString *country = [OGTorSettings exitCountry];
    return country != nil ? TGOnegramTorCountryName(country) : TGLocalized(@"OnegramCore.TorExitAny");
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"OnegramCore.TorExitCountry")];
        NSMutableArray *items = [[NSMutableArray alloc] init];
        _countryItems = [[NSMutableArray alloc] init];
        TGCheckCollectionItem *anyItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorExitAny") action:@selector(countryPressed:)];
        anyItem.isChecked = [OGTorSettings exitCountry] == nil;
        [items addObject:anyItem];
        [_countryItems addObject:anyItem];
        NSArray *codes = [[OGTorSettings exitCountries] sortedArrayUsingComparator:^NSComparisonResult(NSString *first, NSString *second)
        {
            return [TGOnegramTorCountryName(first) localizedCaseInsensitiveCompare:TGOnegramTorCountryName(second)];
        }];
        for (NSString *code in codes)
        {
            TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:TGOnegramTorCountryName(code) action:@selector(countryPressed:)];
            item.isChecked = [code isEqualToString:[OGTorSettings exitCountry]];
            [items addObject:item];
            [_countryItems addObject:item];
        }
        _codes = codes;
        [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorExitInfo")]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        UIEdgeInsets insets = section.insets;
        insets.top = 32.0f;
        section.insets = insets;
        [self.menuSections addSection:section];
    }
    return self;
}

- (void)countryPressed:(TGCheckCollectionItem *)selected
{
    NSUInteger index = [_countryItems indexOfObject:selected];
    if (index == NSNotFound)
        return;
    [OGTorSettings setExitCountry:index != 0 ? [_codes objectAtIndex:index - 1] : nil];
    for (TGCheckCollectionItem *item in _countryItems)
        item.isChecked = item == selected;
    [self.navigationController popViewControllerAnimated:true];
}

@end

@interface TGOnegramTorCircuitsController ()
{
    TGButtonCollectionItem *_identityItem;
    bool _loading;
}
@end

@implementation TGOnegramTorCircuitsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"OnegramCore.TorCircuits")];
        _identityItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorNewIdentity") action:@selector(identityPressed)];
        _identityItem.deselectAutomatically = true;
        [self showCircuits:@[]];
    }
    return self;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self reloadCircuits];
}

- (void)reloadCircuits
{
    if (_loading)
        return;
    _loading = true;
    __weak TGOnegramTorCircuitsController *weakSelf = self;
    dispatch_async(OGPlatformBackgroundQueue(), ^
    {
        NSArray *circuits = [[OGOnegramCore sharedCore] torCircuits] ?: @[];
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGOnegramTorCircuitsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_loading = false;
            [strongSelf showCircuits:circuits];
        });
    });
}

- (NSString *)roleForIndex:(NSUInteger)index count:(NSUInteger)count
{
    if (index + 1 == count && count > 1)
        return TGLocalized(@"OnegramCore.TorNodeExit");
    if (index == 0)
        return TGLocalized([[OGOnegramCore sharedCore].torRoute length] != 0 ? @"OnegramCore.TorNodeBridge" : @"OnegramCore.TorNodeGuard");
    return TGLocalized(@"OnegramCore.TorNodeMiddle");
}

- (void)showCircuits:(NSArray *)circuits
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];
    TGCollectionMenuSection *identitySection = [[TGCollectionMenuSection alloc] initWithItems:@[_identityItem,
        [[TGCommentCollectionItem alloc] initWithText:TGLocalized(circuits.count != 0 ? @"OnegramCore.TorNewIdentityInfo" : @"OnegramCore.TorNoCircuits")]]];
    UIEdgeInsets insets = identitySection.insets;
    insets.top = 32.0f;
    identitySection.insets = insets;
    [self.menuSections addSection:identitySection];
    NSUInteger number = 0;
    for (NSDictionary *circuit in circuits)
    {
        NSArray *nodes = [circuit objectForKey:@"nodes"];
        NSMutableArray *items = [[NSMutableArray alloc] initWithObjects:[[TGHeaderCollectionItem alloc] initWithTitle:[NSString stringWithFormat:TGLocalized(@"OnegramCore.TorCircuitHeader"), (unsigned long)++number]], nil];
        for (NSUInteger index = 0; index < nodes.count; index++)
        {
            NSDictionary *node = [nodes objectAtIndex:index];
            NSString *name = [node objectForKey:@"name"];
            if (name.length == 0)
                name = [[node objectForKey:@"fingerprint"] substringToIndex:8];
            NSString *country = [node objectForKey:@"country"];
            NSString *variant = country != nil ? [NSString stringWithFormat:@"%@ · %@", name, TGOnegramTorCountryName(country)] : name;
            TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:[self roleForIndex:index count:nodes.count] variant:variant action:NULL];
            item.hideArrow = true;
            item.selectable = false;
            item.highlightable = false;
            [items addObject:item];
        }
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:items]];
    }
    [self.collectionView reloadData];
}

- (void)identityPressed
{
    __weak TGOnegramTorCircuitsController *weakSelf = self;
    dispatch_async(OGPlatformBackgroundQueue(), ^
    {
        bool renewed = [[OGOnegramCore sharedCore] torNewIdentity];
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGOnegramTorCircuitsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            [[[UIAlertView alloc] initWithTitle:nil message:TGLocalized(renewed ? @"OnegramCore.TorNewIdentityDone" : @"OnegramCore.TorNotConnected") delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
            TGDispatchAfter(1.5, dispatch_get_main_queue(), ^
            {
                [weakSelf reloadCircuits];
            });
        });
    });
}

@end

@interface TGOnegramTorAdvancedController ()
{
    TGSwitchCollectionItem *_isolationItem;
    TGVariantCollectionItem *_entryItem;
    TGVariantCollectionItem *_excludedItem;
    TGSwitchCollectionItem *_strictItem;
    TGVariantCollectionItem *_optionsItem;
}
@end

@implementation TGOnegramTorAdvancedController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"OnegramCore.TorAdvanced")];
        _isolationItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorIsolate") isOn:[OGTorSettings isolatesDestinations]];
        _isolationItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            [OGTorSettings setIsolatesDestinations:value];
        };
        _entryItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorEntryNodes") variant:@"" action:@selector(entryPressed)];
        _entryItem.deselectAutomatically = true;
        _excludedItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorExcludedNodes") variant:@"" action:@selector(excludedPressed)];
        _excludedItem.deselectAutomatically = true;
        _strictItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorStrictNodes") isOn:[OGTorSettings strictNodes]];
        _strictItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            [OGTorSettings setStrictNodes:value];
        };
        _optionsItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorOptions") variant:@"" action:@selector(optionsPressed)];
        _optionsItem.deselectAutomatically = true;
        TGButtonCollectionItem *cacheItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorClearCache") action:@selector(clearCachePressed)];
        cacheItem.titleColor = TGPresentation.current.pallete.collectionMenuDestructiveColor;
        cacheItem.deselectAutomatically = true;

        TGCollectionMenuSection *isolationSection = [[TGCollectionMenuSection alloc] initWithItems:@[_isolationItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorIsolateInfo")]]];
        UIEdgeInsets insets = isolationSection.insets;
        insets.top = 32.0f;
        isolationSection.insets = insets;
        [self.menuSections addSection:isolationSection];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorNodes")], _entryItem, _excludedItem, _strictItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorNodesInfo")]]]];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_optionsItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorOptionsInfo")]]]];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[cacheItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.TorClearCacheInfo")]]]];
        [self updateItems];
    }
    return self;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self updateItems];
}

- (NSString *)nodesVariant:(NSString *)nodes
{
    NSUInteger count = nodes.length != 0 ? [nodes componentsSeparatedByString:@","].count : 0;
    return count != 0 ? [NSString stringWithFormat:@"%lu", (unsigned long)count] : TGLocalized(@"OnegramCore.TorNotSet");
}

- (void)updateItems
{
    _entryItem.variant = [self nodesVariant:[OGTorSettings entryNodes]];
    _excludedItem.variant = [self nodesVariant:[OGTorSettings excludedNodes]];
    NSUInteger options = [OGTorSettings advancedOptionPairs].count;
    _optionsItem.variant = options != 0 ? [NSString stringWithFormat:@"%lu", (unsigned long)options] : TGLocalized(@"OnegramCore.TorNotSet");
    [_isolationItem setIsOn:[OGTorSettings isolatesDestinations] animated:false];
    [_strictItem setIsOn:[OGTorSettings strictNodes] animated:false];
    [self.collectionView reloadData];
}

- (void)pushNodesEditorWithTitle:(NSString *)title load:(NSString *(^)(void))load store:(BOOL (^)(NSString *))store
{
    TGOnegramTorTextController *editor = [[TGOnegramTorTextController alloc] initWithTitle:title hint:TGLocalized(@"OnegramCore.TorNodesInfo")];
    editor.load = ^NSString *
    {
        return [load() stringByReplacingOccurrencesOfString:@"," withString:@"\n"];
    };
    editor.store = ^NSString *(NSString *text)
    {
        return store(text) ? nil : TGLocalized(@"OnegramCore.TorNodesInvalid");
    };
    [self.navigationController pushViewController:editor animated:true];
}

- (void)entryPressed
{
    [self pushNodesEditorWithTitle:TGLocalized(@"OnegramCore.TorEntryNodes") load:^NSString *
    {
        return [OGTorSettings entryNodes];
    } store:^BOOL(NSString *text)
    {
        return [OGTorSettings setEntryNodes:text];
    }];
}

- (void)excludedPressed
{
    [self pushNodesEditorWithTitle:TGLocalized(@"OnegramCore.TorExcludedNodes") load:^NSString *
    {
        return [OGTorSettings excludedNodes];
    } store:^BOOL(NSString *text)
    {
        return [OGTorSettings setExcludedNodes:text];
    }];
}

- (void)optionsPressed
{
    TGOnegramTorTextController *editor = [[TGOnegramTorTextController alloc] initWithTitle:TGLocalized(@"OnegramCore.TorOptions") hint:TGLocalized(@"OnegramCore.TorOptionsInfo")];
    editor.load = ^NSString *
    {
        return [OGTorSettings advancedOptions];
    };
    editor.store = ^NSString *(NSString *text)
    {
        NSUInteger line = 0;
        if ([OGTorSettings setAdvancedOptions:text invalidLine:&line])
            return nil;
        return [NSString stringWithFormat:TGLocalized(@"OnegramCore.TorOptionsInvalid"), (unsigned long)MAX(line, (NSUInteger)1)];
    };
    [self.navigationController pushViewController:editor animated:true];
}

- (void)clearCachePressed
{
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramCore.TorClearCacheConfirm") action:@"clear" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramCore.TorClearCacheInfo") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if (![action isEqualToString:@"clear"])
            return;
        [OGTorSettings scheduleCacheClearing];
        dispatch_async(OGPlatformBackgroundQueue(), ^
        {
            [OGTorCircumvention forgetRoutes];
        });
        [[[UIAlertView alloc] initWithTitle:nil message:TGLocalized(@"OnegramCore.TorClearCacheScheduled") delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
    } target:self] showInView:self.view];
}

@end
#endif
