#import "TGPluginsController.h"
#import "TGOnegramSettings.h"

#if OG_PLUGINS_AVAILABLE

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlugins/OGPluginHost.h"
#import "../OnegramPlugins/OGPluginManager.h"
#import "../OnegramPlugins/OGPythonRuntime.h"
#import "../OnegramRuntime/OGDiagnostics.h"

#import "TGCustomAlertView.h"
#import "TGCustomActionSheet.h"
#import "TGActionSheet.h"
#import "TGPluginHost.h"
#import "TGPluginCatalogController.h"
#import "TGAppDelegate.h"
#import "TGPresentation.h"
#import "TGSwitchCollectionItem.h"
#import "TGOnegramCardOverlay.h"
#import "TGOnegramTranslationCard.h"
#import "TGStickersSignals.h"
#import "TGAnimatedStickerView.h"

static const NSTimeInterval TGPluginsAnalysisTimeout = 20.0;

static NSString *TGPluginsString(NSString *key)
{
    return TGLocalized([@"OnegramPlugins." stringByAppendingString:key]);
}

static NSString *TGPluginsText(id value)
{
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

static NSString *TGPluginsSnippet(NSString *text, NSUInteger limit)
{
    static NSRegularExpression *markup = nil;
    static NSRegularExpression *spaces = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        markup = [NSRegularExpression regularExpressionWithPattern:@"\\*\\*|__|~~|`" options:0 error:NULL];
        spaces = [NSRegularExpression regularExpressionWithPattern:@"\\s+" options:0 error:NULL];
    });
    NSString *plain = [markup stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@""];
    plain = [spaces stringByReplacingMatchesInString:plain options:0 range:NSMakeRange(0, plain.length) withTemplate:@" "];
    plain = [plain stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (plain.length <= limit)
        return plain;
    NSRange range = [plain rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, limit)];
    NSString *cut = [[plain substringToIndex:range.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [cut stringByAppendingString:@"\u2026"];
}

static NSString *TGPluginsCapabilityTitle(id value)
{
    NSDictionary *keys = @{ @"network": @"CapabilityNetwork", @"subprocess": @"CapabilitySubprocess",
                            @"request_hooks": @"CapabilityRequestHooks", @"android_method_hooks": @"CapabilityAndroidHooks",
                            @"send_messages": @"CapabilitySendMessages", @"read_updates": @"CapabilityReadUpdates",
                            @"api_requests": @"CapabilityAPIRequests", @"native_code": @"CapabilityNativeCode" };
    NSString *key = keys[TGPluginsText(value)];
    return key != nil ? TGPluginsString(key) : nil;
}

static NSArray *TGPluginsCapabilities(id values)
{
    if (![values isKindOfClass:[NSArray class]])
        return @[];
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    for (id value in values)
    {
        NSString *title = TGPluginsCapabilityTitle(value);
        if (title != nil)
            [lines addObject:title];
    }
    return lines;
}

static NSArray *TGPluginsLimitations(id values)
{
    if (![values isKindOfClass:[NSArray class]])
        return @[];
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    for (id value in values)
    {
        if (![value isKindOfClass:[NSDictionary class]])
            continue;
        NSString *code = TGPluginsText(value[@"code"]);
        NSArray *details = [value[@"details"] isKindOfClass:[NSArray class]] ? value[@"details"] : @[];
        if ([code isEqualToString:@"unbridged_android_hooks"])
        {
            NSMutableArray *examples = [[NSMutableArray alloc] init];
            for (NSUInteger index = 0; index < MIN((NSUInteger)3, details.count); index++)
                [examples addObject:TGPluginsText(details[index])];
            NSString *entry = [NSString stringWithFormat:TGPluginsString(@"LimitationUnbridged"), (unsigned long)details.count];
            if (examples.count != 0)
                entry = [entry stringByAppendingFormat:@"\n%@", [examples componentsJoinedByString:@"\n"]];
            [lines addObject:entry];
        }
        else if ([code isEqualToString:@"dynamic_android_hooks"])
            [lines addObject:[NSString stringWithFormat:TGPluginsString(@"LimitationDynamicHooks"), (unsigned long)[TGPluginsText(details.firstObject) integerValue]]];
        else if ([code isEqualToString:@"interpreted_dex"])
            [lines addObject:TGPluginsString(@"LimitationDEX")];
        else if ([code isEqualToString:@"external_requirements"])
            [lines addObject:[NSString stringWithFormat:TGPluginsString(@"LimitationRequirements"), [details componentsJoinedByString:@", "]]];
    }
    return lines;
}

static NSString *TGPluginsReviewChanges(NSDictionary *plugin)
{
    NSDictionary *changes = [plugin[@"capability_changes"] isKindOfClass:[NSDictionary class]] ? plugin[@"capability_changes"] : @{};
    NSArray *added = TGPluginsCapabilities(changes[@"added"]);
    NSArray *removed = TGPluginsCapabilities(changes[@"removed"]);
    NSMutableArray *lines = [[NSMutableArray alloc] initWithObjects:TGPluginsString(@"ReviewExplanation"), nil];
    if (added.count != 0)
        [lines addObject:[NSString stringWithFormat:@"%@: %@", TGPluginsString(@"ReviewAdded"), [added componentsJoinedByString:@", "]]];
    if (removed.count != 0)
        [lines addObject:[NSString stringWithFormat:@"%@: %@", TGPluginsString(@"ReviewRemoved"), [removed componentsJoinedByString:@", "]]];
    if (added.count == 0 && removed.count == 0)
        [lines addObject:TGPluginsString(@"ReviewSameCapabilities")];
    return [lines componentsJoinedByString:@"\n"];
}

static NSString *TGPluginsErrorSummary(NSError *error)
{
    NSArray *lines = [error.localizedDescription componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    for (NSString *line in [lines reverseObjectEnumerator])
    {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (trimmed.length != 0)
            return trimmed;
    }
    return TGPluginsString(@"Failed");
}

static void TGPluginsReportError(NSError *error)
{
    [TGCustomAlertView presentAlertWithTitle:nil message:TGPluginsErrorSummary(error) cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

static bool TGPluginsIsSettledActivation(NSNotification *notification)
{
    if (![notification.userInfo[OGPluginsEventNameKey] isEqualToString:@"activation"])
        return false;
    NSDictionary *payload = notification.userInfo[OGPluginsEventPayloadKey];
    if (![payload isKindOfClass:[NSDictionary class]] || [payload[@"busy"] boolValue])
        return false;
    return [[OGPluginManager sharedManager] isRuntimeReady];
}

static void TGPluginsScheduleInterfaceRebuild(void)
{
    static bool scheduled = false;
    if (scheduled)
        return;
    scheduled = true;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        scheduled = false;
        [TGAppDelegateInstance rebuildInterfaceApplyingChange:nil];
    });
}

static void TGPluginsCall(NSString *function, NSArray *arguments, void (^completion)(id result))
{
    void (^finish)(id) = [completion copy];
    [[OGPluginManager sharedManager] callFunction:function arguments:arguments completion:^(id result, NSError *error)
    {
        if (error != nil)
        {
            TGPluginsReportError(error);
            return;
        }
        if (finish != nil)
            finish(result);
    }];
}

static NSArray *TGPluginsArray(id value)
{
    return [value isKindOfClass:[NSArray class]] ? value : @[];
}

static TGOnegramActionCollectionItem *TGPluginsInfoItem(NSString *title, NSString *value)
{
    TGOnegramActionCollectionItem *item = [[TGOnegramActionCollectionItem alloc] initWithTitle:title variant:value pressed:nil];
    item.selectable = false;
    item.highlightable = false;
    item.hideArrow = true;
    return item;
}

static NSArray *TGPluginsSecurityFindings(NSDictionary *inspection)
{
    NSDictionary *keys = @{ @"native_code": @"ScanNativeCode", @"subprocess": @"ScanSubprocess",
                            @"dynamic_execution": @"ScanDynamicExecution", @"dex": @"ScanDEX",
                            @"python_bytecode": @"ScanBytecode", @"dependencies": @"ScanDependencies",
                            @"network_and_messages": @"ScanNetworkAndMessages" };
    NSMutableArray *findings = [[NSMutableArray alloc] init];
    for (NSString *code in TGPluginsArray(inspection[@"security_findings"]))
    {
        NSString *key = keys[code];
        if (key != nil)
            [findings addObject:TGPluginsString(key)];
    }
    return findings;
}

static bool TGPluginsInstallAllowed(NSDictionary *inspection)
{
    return TGPluginsText(inspection[@"sha256"]).length != 0 &&
        TGPluginsText(inspection[@"analysis_error"]).length == 0 &&
        TGPluginsArray(inspection[@"platform_errors"]).count == 0;
}

static UILabel *TGPluginSheetLabel(CGFloat size, UIColor *color, bool semibold)
{
    UILabel *label = [[UILabel alloc] init];
    label.font = semibold ? TGSemiboldSystemFontOfSize(size) : TGSystemFontOfSize(size);
    label.textColor = color;
    label.backgroundColor = [UIColor clearColor];
    label.numberOfLines = 0;
    return label;
}

static UIButton *TGPluginSheetButton(NSString *title, CGFloat size, UIColor *color, id target, SEL action)
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.titleLabel.font = TGSemiboldSystemFontOfSize(size);
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:color forState:UIControlStateNormal];
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

static UIImage *TGPluginSheetPuzzle(UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(16.0f, 16.0f), false, 0.0f);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(3.0f, 5.0f)];
    [path addLineToPoint:CGPointMake(6.2f, 5.0f)];
    [path addQuadCurveToPoint:CGPointMake(9.8f, 5.0f) controlPoint:CGPointMake(8.0f, -0.5f)];
    [path addLineToPoint:CGPointMake(13.0f, 5.0f)];
    [path addLineToPoint:CGPointMake(13.0f, 8.1f)];
    [path addQuadCurveToPoint:CGPointMake(13.0f, 11.9f) controlPoint:CGPointMake(16.5f, 10.0f)];
    [path addLineToPoint:CGPointMake(13.0f, 15.0f)];
    [path addLineToPoint:CGPointMake(3.0f, 15.0f)];
    [path closePath];
    [color setFill];
    [path fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGPluginSheetSymbol(NSString *symbol, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24.0f, 24.0f), false, 0.0f);
    UIBezierPath *path = [UIBezierPath bezierPath];
    if ([symbol isEqualToString:@"external"])
    {
        [path moveToPoint:CGPointMake(13.0f, 3.0f)];
        [path addLineToPoint:CGPointMake(21.0f, 3.0f)];
        [path addLineToPoint:CGPointMake(21.0f, 11.0f)];
        [path moveToPoint:CGPointMake(11.0f, 13.0f)];
        [path addLineToPoint:CGPointMake(21.0f, 3.0f)];
        [path moveToPoint:CGPointMake(9.0f, 6.0f)];
        [path addLineToPoint:CGPointMake(6.0f, 6.0f)];
        [path addQuadCurveToPoint:CGPointMake(3.0f, 9.0f) controlPoint:CGPointMake(3.0f, 6.0f)];
        [path addLineToPoint:CGPointMake(3.0f, 18.0f)];
        [path addQuadCurveToPoint:CGPointMake(6.0f, 21.0f) controlPoint:CGPointMake(3.0f, 21.0f)];
        [path addLineToPoint:CGPointMake(15.0f, 21.0f)];
        [path addQuadCurveToPoint:CGPointMake(18.0f, 18.0f) controlPoint:CGPointMake(18.0f, 21.0f)];
        [path addLineToPoint:CGPointMake(18.0f, 15.0f)];
    }
    else if ([symbol isEqualToString:@"eye"])
    {
        [path moveToPoint:CGPointMake(2.0f, 12.0f)];
        [path addQuadCurveToPoint:CGPointMake(22.0f, 12.0f) controlPoint:CGPointMake(12.0f, -1.0f)];
        [path addQuadCurveToPoint:CGPointMake(2.0f, 12.0f) controlPoint:CGPointMake(12.0f, 25.0f)];
        [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9.0f, 9.0f, 6.0f, 6.0f)]];
        [path moveToPoint:CGPointMake(4.0f, 4.0f)];
        [path addLineToPoint:CGPointMake(20.0f, 20.0f)];
    }
    else if ([symbol isEqualToString:@"device"])
    {
        [path appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(11.0f, 8.0f, 9.0f, 13.0f) cornerRadius:1.5f]];
        [path moveToPoint:CGPointMake(6.0f, 17.0f)];
        [path addLineToPoint:CGPointMake(4.0f, 17.0f)];
        [path addLineToPoint:CGPointMake(4.0f, 3.0f)];
        [path addLineToPoint:CGPointMake(14.0f, 3.0f)];
    }
    else if ([symbol isEqualToString:@"app"])
    {
        [path appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4.0f, 4.0f, 16.0f, 16.0f) cornerRadius:3.0f]];
        [path moveToPoint:CGPointMake(4.0f, 9.0f)];
        [path addLineToPoint:CGPointMake(20.0f, 9.0f)];
        [path moveToPoint:CGPointMake(9.0f, 15.0f)];
        [path addLineToPoint:CGPointMake(15.0f, 15.0f)];
    }
    else if ([symbol isEqualToString:@"messages"])
    {
        [path moveToPoint:CGPointMake(4.0f, 21.0f)];
        [path addLineToPoint:CGPointMake(5.0f, 16.0f)];
        [path addCurveToPoint:CGPointMake(12.0f, 4.0f) controlPoint1:CGPointMake(1.0f, 8.0f) controlPoint2:CGPointMake(6.0f, 4.0f)];
        [path addCurveToPoint:CGPointMake(19.0f, 16.0f) controlPoint1:CGPointMake(21.0f, 4.0f) controlPoint2:CGPointMake(23.0f, 12.0f)];
        [path addQuadCurveToPoint:CGPointMake(9.0f, 19.0f) controlPoint:CGPointMake(15.0f, 21.0f)];
        [path closePath];
    }
    else if ([symbol isEqualToString:@"network"])
    {
        [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.0f, 3.0f, 18.0f, 18.0f)]];
        [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.5f, 3.0f, 7.0f, 18.0f)]];
        [path moveToPoint:CGPointMake(3.0f, 12.0f)];
        [path addLineToPoint:CGPointMake(21.0f, 12.0f)];
    }
    else if ([symbol isEqualToString:@"files"])
    {
        [path moveToPoint:CGPointMake(5.0f, 3.0f)];
        [path addLineToPoint:CGPointMake(13.0f, 3.0f)];
        [path addLineToPoint:CGPointMake(19.0f, 9.0f)];
        [path addLineToPoint:CGPointMake(19.0f, 21.0f)];
        [path addLineToPoint:CGPointMake(5.0f, 21.0f)];
        [path closePath];
        [path moveToPoint:CGPointMake(13.0f, 3.0f)];
        [path addLineToPoint:CGPointMake(13.0f, 9.0f)];
        [path addLineToPoint:CGPointMake(19.0f, 9.0f)];
    }
    else if ([symbol isEqualToString:@"account"])
    {
        [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.0f, 3.0f, 18.0f, 18.0f)]];
        [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9.0f, 7.0f, 6.0f, 6.0f)]];
        [path moveToPoint:CGPointMake(6.5f, 18.5f)];
        [path addQuadCurveToPoint:CGPointMake(17.5f, 18.5f) controlPoint:CGPointMake(12.0f, 11.0f)];
    }
    path.lineWidth = 1.8f;
    path.lineCapStyle = kCGLineCapRound;
    path.lineJoinStyle = kCGLineJoinRound;
    [color setStroke];
    [path stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static NSArray *TGPluginSheetCategories(void)
{
    return @[
        @[@"ChipConcealment", @"eye", @[], @[@"dynamic_execution"]],
        @[@"ChipDevice", @"device", @[@"subprocess"], @[@"subprocess"]],
        @[@"ChipApplication", @"app", @[@"native_code", @"request_hooks", @"android_method_hooks"], @[@"native_code", @"dex"]],
        @[@"ChipMessages", @"messages", @[@"read_updates", @"send_messages"], @[@"network_and_messages"]],
        @[@"ChipNetwork", @"network", @[@"network"], @[@"network_and_messages"]],
        @[@"ChipFiles", @"files", @[], @[@"python_bytecode", @"dependencies"]],
        @[@"ChipAccount", @"account", @[@"api_requests"], @[]],
    ];
}

@interface TGPluginInstallSheet : TGOnegramCardView <UIDocumentInteractionControllerDelegate>
{
    NSString *_stagedPath;
    NSString *_fileName;
    NSDictionary *_preview;
    NSDictionary *_inspection;
    NSString *_inspectionError;
    NSMutableSet *_permissions;
    NSUInteger _inspectionGeneration;
    bool _analyzing;
    bool _installing;
    bool _enableAfterInstall;
    bool _readInitialEnable;
    bool _scanExpanded;
    NSArray *_selectedCategory;

    TGPresentationPallete *_palette;
    UIColor *_accent;
    UIColor *_accentText;
    UIColor *_warning;
    UIColor *_secondary;
    UIView *_tools;
    UIButton *_translateButton;
    UIButton *_shareButton;
    UIDocumentInteractionController *_fileInteraction;
    UIView *_iconTile;
    UILabel *_iconFallback;
    TGImageView *_stickerImage;
    TGAnimatedStickerView *_animatedSticker;
    UIImageView *_puzzle;
    NSString *_requestedIcon;
    id<SDisposable> _iconRequest;
    UILabel *_nameLabel;
    UILabel *_versionLabel;
    UILabel *_sourceLabel;
    UILabel *_descriptionLabel;
    UIButton *_scanButton;
    UIView *_scanIcon;
    UILabel *_scanMark;
    UILabel *_scanTitle;
    UILabel *_scanSubtitle;
    UILabel *_scanArrow;
    UILabel *_scanDetails;
    UILabel *_compatibility;
    UIView *_divider;
    NSMutableArray *_chips;
    NSMutableArray *_permissionButtons;
    UILabel *_categoryDetails;
    UIButton *_installButton;
    UIButton *_enableButton;
    UILabel *_enableMark;
    UILabel *_enableLabel;
}

- (instancetype)initWithStagedPath:(NSString *)stagedPath fileName:(NSString *)fileName;

@end

@implementation TGPluginInstallSheet

- (instancetype)initWithStagedPath:(NSString *)stagedPath fileName:(NSString *)fileName
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _stagedPath = [stagedPath copy];
        _fileName = [fileName copy];
        _palette = [TGPresentation current].pallete;
        self.backgroundColor = _palette.isDark ? [UIColor blackColor] : _palette.menuBackgroundColor;
        _accent = _palette.isDark ? UIColorRGB(0xdec2ab) : UIColorRGB(0xe8cbb4);
        _accentText = UIColorRGB(0x38291e);
        _warning = _palette.isDark ? UIColorRGB(0xe5aa6d) : UIColorRGB(0x914b14);
        _secondary = _palette.menuSecondaryTextColor;
        self.accessibilityViewIsModal = true;
        [self setupViews];
        [self updateContent];
    }
    return self;
}

- (void)dealloc
{
    [_iconRequest dispose];
    _fileInteraction.delegate = nil;
    NSError *error = nil;
    if (![[NSFileManager defaultManager] removeItemAtPath:[_stagedPath stringByDeletingLastPathComponent] error:&error] &&
        !([error.domain isEqualToString:NSCocoaErrorDomain] && error.code == NSFileNoSuchFileError))
        TGLog(@"Plugin installation staging cleanup failed: %@", error);
}

- (void)cardWillAppear
{
    [self startAnalysis];
}

- (BOOL)accessibilityPerformEscape
{
    if (_installing)
        return false;
    [self.overlay dismissAnimated:true completion:nil];
    return true;
}

- (void)setupViews
{
    UIColor *text = _palette.menuTextColor;
    UIColor *toolColor = _palette.isDark ? _accent : _accentText;
    _tools = [[UIView alloc] init];
    _tools.layer.cornerRadius = 22.0f;
    _tools.layer.borderWidth = 1.0f / [UIScreen mainScreen].scale;
    _tools.layer.borderColor = _palette.menuSeparatorColor.CGColor;
    [self addSubview:_tools];
    _translateButton = TGPluginSheetButton(@"文ᴬ", 19.0f, toolColor, self, @selector(translatePressed));
    _translateButton.accessibilityLabel = TGLocalized(@"Translator.Translate");
    [_tools addSubview:_translateButton];
    _shareButton = TGPluginSheetButton(nil, 16.0f, toolColor, self, @selector(sharePressed));
    [_shareButton setImage:TGPluginSheetSymbol(@"external", toolColor) forState:UIControlStateNormal];
    _shareButton.accessibilityLabel = TGPluginsString(@"SharePlugin");
    [_tools addSubview:_shareButton];

    _iconTile = [[UIView alloc] init];
    _iconTile.backgroundColor = UIColorRGB(0xe9f2fb);
    _iconTile.layer.cornerRadius = 12.0f;
    _iconTile.clipsToBounds = true;
    [self addSubview:_iconTile];
    _iconFallback = TGPluginSheetLabel(29.0f, UIColorRGB(0x4e91ce), true);
    _iconFallback.text = @"‹/›";
    _iconFallback.textAlignment = NSTextAlignmentCenter;
    [_iconTile addSubview:_iconFallback];
    _stickerImage = [[TGImageView alloc] init];
    _stickerImage.hidden = true;
    [_iconTile addSubview:_stickerImage];
    _animatedSticker = [[TGAnimatedStickerView alloc] initWithFrame:CGRectZero];
    _animatedSticker.hidden = true;
    _animatedSticker.loops = true;
    [_iconTile addSubview:_animatedSticker];
    _puzzle = [[UIImageView alloc] initWithImage:TGPluginSheetPuzzle(_accentText)];
    _puzzle.backgroundColor = _accent;
    _puzzle.contentMode = UIViewContentModeCenter;
    _puzzle.layer.cornerRadius = 13.0f;
    _puzzle.layer.borderWidth = 2.0f;
    _puzzle.layer.borderColor = self.backgroundColor.CGColor;
    [self addSubview:_puzzle];

    _nameLabel = TGPluginSheetLabel(20.0f, text, true);
    _nameLabel.textAlignment = NSTextAlignmentCenter;
    _nameLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [self addSubview:_nameLabel];
    _versionLabel = TGPluginSheetLabel(14.0f, _secondary, false);
    _versionLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_versionLabel];
    _sourceLabel = TGPluginSheetLabel(13.0f, _secondary, false);
    _sourceLabel.text = TGPluginsString(@"SourceUnverified");
    _sourceLabel.textAlignment = NSTextAlignmentCenter;
    _sourceLabel.backgroundColor = [_secondary colorWithAlphaComponent:0.12f];
    _sourceLabel.layer.cornerRadius = 16.0f;
    _sourceLabel.clipsToBounds = true;
    [self addSubview:_sourceLabel];
    _descriptionLabel = TGPluginSheetLabel(16.0f, text, false);
    [self addSubview:_descriptionLabel];

    _scanButton = TGPluginSheetButton(nil, 16.0f, text, self, @selector(scanPressed));
    [self addSubview:_scanButton];
    _scanIcon = [[UIView alloc] init];
    _scanIcon.layer.cornerRadius = 9.0f;
    [_scanButton addSubview:_scanIcon];
    _scanMark = TGPluginSheetLabel(13.0f, _accentText, true);
    _scanMark.textAlignment = NSTextAlignmentCenter;
    _scanMark.layer.cornerRadius = 8.0f;
    _scanMark.clipsToBounds = true;
    [_scanIcon addSubview:_scanMark];
    _scanTitle = TGPluginSheetLabel(17.0f, text, true);
    [_scanButton addSubview:_scanTitle];
    _scanSubtitle = TGPluginSheetLabel(14.0f, _secondary, false);
    [_scanButton addSubview:_scanSubtitle];
    _scanArrow = TGPluginSheetLabel(25.0f, _secondary, false);
    _scanArrow.textAlignment = NSTextAlignmentCenter;
    [_scanButton addSubview:_scanArrow];
    _scanDetails = TGPluginSheetLabel(14.0f, _secondary, false);
    [self addSubview:_scanDetails];
    _compatibility = TGPluginSheetLabel(13.0f, _secondary, false);
    [self addSubview:_compatibility];
    _divider = [[UIView alloc] init];
    _divider.backgroundColor = _palette.menuSeparatorColor;
    [self addSubview:_divider];

    _chips = [[NSMutableArray alloc] init];
    _permissionButtons = [[NSMutableArray alloc] init];
    _categoryDetails = TGPluginSheetLabel(13.0f, _secondary, false);
    [self addSubview:_categoryDetails];
    _installButton = TGPluginSheetButton(TGPluginsString(@"Install"), 16.0f, _accentText, self, @selector(installPressed));
    _installButton.layer.cornerRadius = 24.0f;
    _installButton.backgroundColor = _accent;
    [self addSubview:_installButton];
    _enableButton = TGPluginSheetButton(nil, 15.0f, text, self, @selector(enablePressed));
    [self addSubview:_enableButton];
    _enableMark = TGPluginSheetLabel(13.0f, _accentText, true);
    _enableMark.textAlignment = NSTextAlignmentCenter;
    _enableMark.layer.cornerRadius = 9.0f;
    _enableMark.layer.borderWidth = 1.5f;
    _enableMark.clipsToBounds = true;
    [_enableButton addSubview:_enableMark];
    _enableLabel = TGPluginSheetLabel(15.0f, text, false);
    _enableLabel.text = TGPluginsString(@"EnableAfterInstall");
    [_enableButton addSubview:_enableLabel];
}

- (void)translatePressed
{
    if (_descriptionLabel.text.length != 0)
        [TGOnegramTranslationCard presentForText:_descriptionLabel.text fromController:self.overlay];
}

- (void)sharePressed
{
    if (self.overlay == nil || _installing || _fileInteraction != nil)
        return;
    NSURL *file = [NSURL fileURLWithPath:_stagedPath];
    _fileInteraction = [UIDocumentInteractionController interactionControllerWithURL:file];
    _fileInteraction.delegate = self;
    if (![_fileInteraction presentOptionsMenuFromRect:_shareButton.bounds inView:_shareButton animated:true])
    {
        _fileInteraction = nil;
        [TGCustomAlertView presentAlertWithTitle:nil message:TGPluginsString(@"SharePluginUnavailable") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    }
}

- (void)documentInteractionControllerDidDismissOptionsMenu:(UIDocumentInteractionController *)controller
{
    if (_fileInteraction == controller)
        _fileInteraction = nil;
}

- (void)loadIcon:(NSString *)icon
{
    if (icon.length == 0 || [icon isEqualToString:_requestedIcon])
        return;
    [_iconRequest dispose];
    _iconRequest = nil;
    [_stickerImage reset];
    _stickerImage.hidden = true;
    [_animatedSticker reset];
    _animatedSticker.hidden = true;
    _iconFallback.hidden = false;
    _requestedIcon = [icon copy];
    NSArray *parts = [icon componentsSeparatedByString:@"/"];
    if (parts.count != 2)
        return;
    NSString *pack = parts[0];
    NSString *indexText = parts[1];
    NSCharacterSet *packCharacters = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_"];
    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    NSInteger index = [indexText integerValue];
    if (pack.length < 1 || pack.length > 64 || [pack rangeOfCharacterFromSet:packCharacters.invertedSet].location != NSNotFound ||
        indexText.length < 1 || indexText.length > 4 || [indexText rangeOfCharacterFromSet:digits.invertedSet].location != NSNotFound || index < 0)
        return;

    TGStickerPackShortnameReference *reference = [[TGStickerPackShortnameReference alloc] initWithShortName:pack];
    __weak TGPluginInstallSheet *weakSelf = self;
    _iconRequest = [[[TGStickersSignals stickerPackInfo:reference] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStickerPack *result)
    {
        __strong TGPluginInstallSheet *sheet = weakSelf;
        if (sheet == nil || ![sheet->_requestedIcon isEqualToString:icon] ||
            ![result isKindOfClass:[TGStickerPack class]] || (NSUInteger)index >= result.documents.count)
            return;
        TGDocumentMediaAttachment *sticker = result.documents[(NSUInteger)index];
        NSString *uri = [TGAnimatedStickerView placeholderUriForDocument:sticker size:CGSizeMake(144.0f, 144.0f)];
        if (uri.length == 0)
            return;
        sheet->_iconFallback.hidden = true;
        if ([TGAnimatedStickerView isAnimatedStickerDocument:sticker])
        {
            sheet->_animatedSticker.hidden = false;
            [sheet->_animatedSticker setDocument:sticker placeholderUri:uri];
            sheet->_animatedSticker.playing = true;
        }
        else
        {
            sheet->_stickerImage.hidden = false;
            [sheet->_stickerImage loadUri:uri withOptions:@{}];
        }
    } error:^(id error)
    {
        TGLog(@"Unable to load plugin icon: %@", error);
    } completed:nil];
}

- (void)scheduleAnalysisTimeoutForGeneration:(NSUInteger)generation
{
    __weak TGPluginInstallSheet *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TGPluginsAnalysisTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        __strong TGPluginInstallSheet *controller = weakSelf;
        if (controller == nil || controller->_inspectionGeneration != generation || !controller->_analyzing)
            return;
        [controller finishAnalysis:nil message:TGPluginsString(@"EngineBusy")];
        OGPythonRuntimeLogThreadStacks(@"plugin install analysis timed out");
    });
}

- (void)startAnalysis
{
    NSUInteger generation = ++_inspectionGeneration;
    _analyzing = true;
    _inspectionError = nil;
    [self updateContent];
    [self scheduleAnalysisTimeoutForGeneration:generation];

    __weak TGPluginInstallSheet *weakSelf = self;
    [[OGPluginManager sharedManager] callFunction:@"preview" arguments:@[_stagedPath] completion:^(id result, NSError *error)
    {
        __strong TGPluginInstallSheet *controller = weakSelf;
        if (controller == nil || controller->_inspectionGeneration != generation || !controller->_analyzing)
            return;
        if (error != nil || ![result isKindOfClass:[NSDictionary class]])
        {
            [controller finishAnalysis:nil message:TGPluginsErrorSummary(error)];
            return;
        }
        if ([result[@"password_required"] boolValue])
        {
            [controller finishAnalysis:nil message:TGPluginsString(@"PasswordRequired")];
            [controller requestPasswordWithMessage:TGPluginsString(@"PasswordRequired")];
            return;
        }
        controller->_preview = result;
        [controller updateContent];
        [[OGPluginManager sharedManager] callFunction:@"inspect" arguments:@[controller->_stagedPath] completion:^(id inspected, NSError *inspectionError)
        {
            __strong TGPluginInstallSheet *current = weakSelf;
            if (current == nil || current->_inspectionGeneration != generation || !current->_analyzing)
                return;
            if (inspectionError != nil || ![inspected isKindOfClass:[NSDictionary class]])
                [current finishAnalysis:nil message:TGPluginsErrorSummary(inspectionError)];
            else
                [current finishAnalysis:inspected message:nil];
        }];
    }];
}

- (void)requestPasswordWithMessage:(NSString *)message
{
    __weak TGPluginInstallSheet *weakSelf = self;
    [TGCustomAlertView presentSecureTextInputAlertWithTitle:TGPluginsString(@"PasswordTitle") message:message placeholder:TGPluginsString(@"PasswordPlaceholder") text:nil cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(NSString *password)
    {
        [weakSelf unlockWithPassword:password ?: @""];
    }];
}

- (void)unlockWithPassword:(NSString *)password
{
    if (_analyzing)
        return;
    NSUInteger generation = ++_inspectionGeneration;
    _analyzing = true;
    _inspectionError = nil;
    [self updateContent];
    [self scheduleAnalysisTimeoutForGeneration:generation];
    __weak TGPluginInstallSheet *weakSelf = self;
    [[OGPluginManager sharedManager] callFunction:@"unlock" arguments:@[_stagedPath, password] completion:^(id result, NSError *error)
    {
        __strong TGPluginInstallSheet *controller = weakSelf;
        if (controller == nil || controller->_inspectionGeneration != generation)
            return;
        if (error != nil)
            [controller finishAnalysis:nil message:TGPluginsErrorSummary(error)];
        else if ([result boolValue])
            [controller startAnalysis];
        else
        {
            [controller finishAnalysis:nil message:TGPluginsString(@"PasswordInvalid")];
            [controller requestPasswordWithMessage:TGPluginsString(@"PasswordInvalid")];
        }
    }];
}

- (void)finishAnalysis:(NSDictionary *)inspection message:(NSString *)message
{
    _analyzing = false;
    _inspection = inspection;
    _inspectionError = message;
    _permissions = [NSMutableSet setWithArray:TGPluginsArray(inspection[@"allowed_permissions"])];
    [self updateContent];
}


- (void)updateContent
{
    NSDictionary *info = _inspection ?: _preview;
    NSString *name = TGPluginsSnippet(TGPluginsText(info[@"name"]), 80);
    _nameLabel.text = name.length != 0 ? name : TGPluginsSnippet([_fileName stringByDeletingPathExtension], 80);
    NSString *version = TGPluginsText(info[@"version"]);
    NSString *installed = TGPluginsText(info[@"installed_version"]);
    NSString *byline = version.length != 0 ? [NSString stringWithFormat:TGPluginsString(@"SheetVersion"), version] : @"";
    if (installed.length != 0)
        byline = [NSString stringWithFormat:TGPluginsString(@"InstallUpdate"), installed, version];
    NSString *author = TGPluginsSnippet(TGPluginsText(info[@"author"]), 80);
    NSMutableAttributedString *versionText = [[NSMutableAttributedString alloc] initWithString:byline];
    if (author.length != 0)
    {
        if (versionText.length != 0)
            [versionText appendAttributedString:[[NSAttributedString alloc] initWithString:@" · "]];
        [versionText appendAttributedString:[[NSAttributedString alloc] initWithString:author attributes:@{NSForegroundColorAttributeName: _palette.isDark ? _accent : _accentText}]];
    }
    _versionLabel.attributedText = versionText;
    _descriptionLabel.text = [TGPluginsText(info[@"description"]) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    _translateButton.enabled = _descriptionLabel.text.length != 0;
    _translateButton.alpha = _translateButton.enabled ? 1.0f : 0.35f;
    [self loadIcon:TGPluginsText(info[@"icon"])];
    if (!_readInitialEnable && _preview != nil)
    {
        _enableAfterInstall = [info[@"installed_enabled"] boolValue];
        _readInitialEnable = true;
    }

    NSString *analysisError = _inspectionError ?: TGPluginsText(_inspection[@"analysis_error"]);
    NSArray *findings = TGPluginsSecurityFindings(_inspection);
    bool warning = analysisError.length != 0 || findings.count != 0;
    bool final = _inspection != nil;
    UIColor *statusColor = warning ? _warning : final ? UIColorRGB(0x719f4d) : _secondary;
    _scanMark.text = warning ? @"!" : final ? @"✓" : @"…";
    _scanMark.textColor = self.backgroundColor;
    _scanMark.backgroundColor = statusColor;
    _scanIcon.backgroundColor = [statusColor colorWithAlphaComponent:0.14f];
    _scanTitle.text = TGPluginsString(analysisError.length != 0 ? @"ScanUnavailable" : !final ? @"ScanTitle" : warning ? @"SheetFindings" : @"ScanNoFindings");
    _scanSubtitle.text = analysisError.length != 0 ? (_inspectionError != nil ? TGPluginsString(@"ScanRetry") : nil) :
        !final ? TGPluginsString(@"ScanRunning") :
        findings.count != 0 ? [effectiveLocalization() getPluralized:@"OnegramPlugins.SheetFindingsCount" count:(int)findings.count] : nil;
    _scanButton.enabled = final || analysisError.length != 0;
    _scanButton.accessibilityLabel = _scanTitle.text;
    _scanButton.accessibilityValue = _scanSubtitle.text;
    _scanArrow.text = _scanButton.enabled ? (_scanExpanded ? @"⌄" : @"›") : @"";
    if (_scanExpanded || _inspectionError != nil)
    {
        NSMutableArray *lines = [NSMutableArray arrayWithArray:findings];
        if (analysisError.length != 0)
            [lines addObject:analysisError];
        [lines addObject:TGPluginsString(@"ScanNote")];
        _scanDetails.text = [lines componentsJoinedByString:@"\n\n"];
    }
    else
        _scanDetails.text = nil;
    NSArray *problems = TGPluginsArray(info[@"problems"]);
    NSArray *limitations = TGPluginsLimitations(info[@"limitations"]);
    _compatibility.text = [[problems arrayByAddingObjectsFromArray:limitations] componentsJoinedByString:@"\n"];
    [self refreshChips];
    [self updateActions];
    [self setNeedsLayout];
    [self.overlay setNeedsCardLayoutAnimated:self.window != nil];
}

- (void)refreshChips
{
    for (UIView *view in _chips)
        [view removeFromSuperview];
    [_chips removeAllObjects];
    for (UIView *view in _permissionButtons)
        [view removeFromSuperview];
    [_permissionButtons removeAllObjects];
    _categoryDetails.text = nil;

    NSSet *capabilities = [NSSet setWithArray:TGPluginsArray(_inspection[@"capabilities"])];
    NSSet *findings = [NSSet setWithArray:TGPluginsArray(_inspection[@"security_findings"])];
    NSArray *options = TGPluginsArray(_inspection[@"permission_options"]);
    NSArray *categories = TGPluginSheetCategories();
    for (NSUInteger index = 0; index < categories.count; index++)
    {
        NSArray *category = categories[index];
        NSArray *available = [category[2] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *capability, __unused NSDictionary *bindings)
        {
            return [capabilities containsObject:capability];
        }]];
        bool caution = [findings intersectsSet:[NSSet setWithArray:category[3]]];
        if (available.count == 0 && !caution)
            continue;
        NSString *label = TGPluginsString(category[0]);
        bool selected = [_selectedCategory isEqual:category];
        bool permitted = [_permissions intersectsSet:[NSSet setWithArray:available]];
        UIColor *color = (caution || permitted) ? _warning : _secondary;
        UIButton *chip = TGPluginSheetButton(label, 13.0f, color, self, @selector(chipPressed:));
        [chip setImage:TGPluginSheetSymbol(category[1], color) forState:UIControlStateNormal];
        chip.imageEdgeInsets = UIEdgeInsetsMake(0.0f, -3.0f, 0.0f, 3.0f);
        chip.titleEdgeInsets = UIEdgeInsetsMake(0.0f, 3.0f, 0.0f, -3.0f);
        chip.accessibilityLabel = label;
        chip.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
        chip.tag = (NSInteger)index;
        chip.layer.cornerRadius = 8.0f;
        chip.backgroundColor = [color colorWithAlphaComponent:selected ? 0.23f : 0.14f];
        [self addSubview:chip];
        [_chips addObject:chip];
        if (!selected)
            continue;
        NSMutableArray *details = [[NSMutableArray alloc] init];
        NSArray *codes = TGPluginsArray(_inspection[@"security_findings"]);
        for (NSString *finding in category[3])
        {
            if ([codes containsObject:finding])
                [details addObjectsFromArray:TGPluginsSecurityFindings(@{@"security_findings": @[finding]})];
        }
        for (NSString *capability in available)
        {
            NSString *title = TGPluginsCapabilityTitle(capability);
            if (![options containsObject:capability])
            {
                if (title != nil)
                    [details addObject:title];
                continue;
            }
            bool allowed = [_permissions containsObject:capability];
            UIButton *permission = TGPluginSheetButton([NSString stringWithFormat:@"%@  %@", allowed ? @"✓" : @"○", title], 14.0f, _palette.menuTextColor, self, @selector(permissionPressed:));
            permission.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            permission.titleLabel.numberOfLines = 0;
            permission.tag = (NSInteger)[options indexOfObject:capability];
            permission.accessibilityLabel = title;
            permission.accessibilityTraits = UIAccessibilityTraitButton | (allowed ? UIAccessibilityTraitSelected : 0);
            [self addSubview:permission];
            [_permissionButtons addObject:permission];
        }
        _categoryDetails.text = [details componentsJoinedByString:@"\n"];
    }
}

- (void)scanPressed
{
    if (_installing)
        return;
    if (_inspectionError != nil)
    {
        _scanExpanded = false;
        [self startAnalysis];
        return;
    }
    _scanExpanded = !_scanExpanded;
    [self updateContent];
}

- (void)chipPressed:(UIButton *)button
{
    if (_installing)
        return;
    NSArray *category = TGPluginSheetCategories()[(NSUInteger)button.tag];
    _selectedCategory = [_selectedCategory isEqual:category] ? nil : category;
    [self updateContent];
}

- (void)permissionPressed:(UIButton *)button
{
    NSArray *options = TGPluginsArray(_inspection[@"permission_options"]);
    if (_installing || (NSUInteger)button.tag >= options.count)
        return;
    NSString *capability = options[(NSUInteger)button.tag];
    if ([_permissions containsObject:capability])
        [_permissions removeObject:capability];
    else
        [_permissions addObject:capability];
    [self updateContent];
}

- (void)enablePressed
{
    if (_installing)
        return;
    _readInitialEnable = true;
    _enableAfterInstall = !_enableAfterInstall;
    [self updateActions];
}

- (void)updateActions
{
    _installButton.enabled = !_installing && TGPluginsInstallAllowed(_inspection);
    _installButton.alpha = _installButton.enabled ? 1.0f : 0.5f;
    NSString *key = _installing ? @"InstallingPlugin" :
        TGPluginsText((_inspection ?: _preview)[@"installed_version"]).length > 0 ? @"Update" : @"Install";
    [_installButton setTitle:TGPluginsString(key) forState:UIControlStateNormal];
    _enableButton.enabled = !_installing;
    _enableButton.accessibilityLabel = _enableLabel.text;
    _enableButton.accessibilityTraits = UIAccessibilityTraitButton | (_enableAfterInstall ? UIAccessibilityTraitSelected : 0);
    _enableMark.layer.borderColor = (_enableAfterInstall ? _accent : _secondary).CGColor;
    _enableMark.backgroundColor = _enableAfterInstall ? _accent : [UIColor clearColor];
    _enableMark.text = _enableAfterInstall ? @"✓" : nil;
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(bool)apply
{
    CGFloat margin = 23.0f;
    CGFloat textWidth = MAX(1.0f, width - margin * 2.0f);
    CGFloat center = width * 0.5f;
    CGFloat y = 28.0f;
    CGFloat iconSide = 72.0f;
    if (apply)
    {
        _tools.frame = CGRectMake(width - 88.0f, 14.0f, 76.0f, 42.0f);
        _translateButton.frame = CGRectMake(2.0f, 0.0f, 36.0f, 42.0f);
        _shareButton.frame = CGRectMake(38.0f, 0.0f, 36.0f, 42.0f);
        _iconTile.frame = CGRectMake(center - iconSide * 0.5f, y, iconSide, iconSide);
        _iconFallback.frame = _iconTile.bounds;
        _stickerImage.frame = CGRectInset(_iconTile.bounds, 7.0f, 7.0f);
        _animatedSticker.frame = _stickerImage.frame;
        _puzzle.frame = CGRectMake(CGRectGetMaxX(_iconTile.frame) - 23.0f, CGRectGetMaxY(_iconTile.frame) - 23.0f, 26.0f, 26.0f);
    }
    y += iconSide + 15.0f;
    UILabel *labels[] = {_nameLabel, _versionLabel, _sourceLabel, _descriptionLabel};
    CGFloat gaps[] = {8.0f, 14.0f, 29.0f, 30.0f};
    for (NSUInteger index = 0; index < sizeof(labels) / sizeof(labels[0]); index++)
    {
        UILabel *label = labels[index];
        bool visible = label.text.length != 0;
        CGFloat height = visible ? ceil([label sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height) : 0.0f;
        CGFloat labelWidth = textWidth;
        if (label == _sourceLabel)
        {
            labelWidth = MIN(textWidth, ceil([label sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].width) + 28.0f);
            height = MAX(height + 10.0f, 32.0f);
        }
        if (apply)
        {
            label.hidden = !visible;
            label.frame = CGRectMake(center - labelWidth * 0.5f, y, labelWidth, height);
        }
        if (visible)
            y += height + gaps[index];
    }

    CGFloat scanTextWidth = MAX(1.0f, textWidth - 82.0f);
    CGFloat statusHeight = ceil([_scanTitle sizeThatFits:CGSizeMake(scanTextWidth, CGFLOAT_MAX)].height);
    CGFloat subtitleHeight = _scanSubtitle.text.length != 0 ? 4.0f + ceil([_scanSubtitle sizeThatFits:CGSizeMake(scanTextWidth, CGFLOAT_MAX)].height) : 0.0f;
    CGFloat scanHeight = MAX(46.0f, statusHeight + subtitleHeight + 8.0f);
    if (apply)
    {
        _scanButton.frame = CGRectMake(margin, y, textWidth, scanHeight);
        _scanIcon.frame = CGRectMake(0.0f, (scanHeight - 38.0f) * 0.5f, 38.0f, 38.0f);
        _scanMark.frame = CGRectMake(11.0f, 11.0f, 16.0f, 16.0f);
        CGFloat titleY = floor((scanHeight - statusHeight - subtitleHeight) * 0.5f);
        _scanTitle.frame = CGRectMake(50.0f, titleY, scanTextWidth, statusHeight);
        _scanSubtitle.frame = CGRectMake(50.0f, titleY + statusHeight + 4.0f, scanTextWidth, MAX(0.0f, subtitleHeight - 4.0f));
        _scanArrow.frame = CGRectMake(textWidth - 26.0f, 0.0f, 22.0f, scanHeight);
    }
    y += scanHeight + 8.0f;
    for (UILabel *label in @[_scanDetails, _compatibility])
    {
        CGFloat height = label.text.length == 0 ? 0.0f : ceil([label sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height);
        if (apply)
            label.frame = CGRectMake(margin, y, textWidth, height);
        if (height > 0.0f)
            y += height + 10.0f;
    }
    if (_chips.count != 0)
    {
        if (apply)
            _divider.frame = CGRectMake(margin, y, textWidth, 1.0f / [UIScreen mainScreen].scale);
        y += 11.0f;
        CGFloat x = margin;
        for (UIButton *chip in _chips)
        {
            CGFloat chipWidth = MIN(textWidth, ceil([chip.titleLabel sizeThatFits:CGSizeMake(textWidth, 30.0f)].width) + 38.0f);
            if (x > margin && x + chipWidth > width - margin)
            {
                x = margin;
                y += 35.0f;
            }
            if (apply)
                chip.frame = CGRectMake(x, y, chipWidth, 30.0f);
            x += chipWidth + 6.0f;
        }
        y += 32.0f;
    }
    if (apply)
        _divider.hidden = _chips.count == 0;
    CGFloat detailsHeight = _categoryDetails.text.length == 0 ? 0.0f : ceil([_categoryDetails sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height) + 4.0f;
    if (apply)
        _categoryDetails.frame = CGRectMake(margin, y, textWidth, detailsHeight);
    y += detailsHeight;
    for (UIButton *row in _permissionButtons)
    {
        CGFloat rowHeight = MAX(38.0f, ceil([row.titleLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height) + 8.0f);
        if (apply)
            row.frame = CGRectMake(margin, y, textWidth, rowHeight);
        y += rowHeight;
    }
    y += 28.0f;
    if (apply)
        _installButton.frame = CGRectMake(12.0f, y, MAX(1.0f, width - 24.0f), 48.0f);
    y += 57.0f;
    CGFloat enableWidth = MIN(textWidth - 28.0f, ceil([_enableLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].width));
    CGFloat enableHeight = MAX(40.0f, ceil([_enableLabel sizeThatFits:CGSizeMake(MAX(1.0f, enableWidth), CGFLOAT_MAX)].height) + 8.0f);
    if (apply)
    {
        _enableButton.frame = CGRectMake(center - (enableWidth + 28.0f) * 0.5f, y, enableWidth + 28.0f, enableHeight);
        _enableMark.frame = CGRectMake(0.0f, (enableHeight - 18.0f) * 0.5f, 18.0f, 18.0f);
        _enableLabel.frame = CGRectMake(28.0f, 0.0f, enableWidth, enableHeight);
    }
    return y + enableHeight + 12.0f;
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

- (void)installPressed
{
    if (_installing || !TGPluginsInstallAllowed(_inspection))
        return;
    if (TGPluginsSecurityFindings(_inspection).count == 0)
    {
        [self install];
        return;
    }
    __weak TGPluginInstallSheet *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGPluginsString(@"ScanReview") message:TGPluginsString(@"ScanConfirm") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGPluginsString(@"ContinueInstall") completionBlock:^(bool accepted)
    {
        if (accepted)
            [weakSelf install];
    }];
}

- (void)install
{
    if (_installing || !TGPluginsInstallAllowed(_inspection))
        return;
    _installing = true;
    self.overlay.dismissesOnDimTap = false;
    [self updateActions];
    NSArray *permissions = [[_permissions allObjects] sortedArrayUsingSelector:@selector(compare:)];
    [[OGPluginManager sharedManager] callFunction:@"install" arguments:@[_stagedPath, @(_enableAfterInstall), _inspection[@"sha256"], permissions] completion:^(__unused id result, NSError *error)
    {
        self->_installing = false;
        self.overlay.dismissesOnDimTap = true;
        [self updateActions];
        if (error != nil)
            TGPluginsReportError(error);
        else
            [self.overlay dismissAnimated:true completion:nil];
    }];
}

@end

@interface TGPluginLogsController : TGViewController
{
    UITextView *_textView;
    NSString *_text;
}

@end

@implementation TGPluginLogsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGPluginsString(@"Logs")];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGPluginsString(@"ClearLogs") style:UIBarButtonItemStylePlain target:self action:@selector(clearPressed)]];
    }
    return self;
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    self.view.backgroundColor = pallete.collectionMenuBackgroundColor;
    _textView = [[UITextView alloc] initWithFrame:self.view.bounds];
    _textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _textView.editable = false;
    _textView.backgroundColor = pallete.collectionMenuCellBackgroundColor;
    _textView.textColor = pallete.collectionMenuTextColor;
    _textView.font = [UIFont fontWithName:@"Courier" size:OGInterfaceFontSize(11.0f)] ?: TGSystemFontOfSize(11.0f);
    _textView.text = _text;
    [self.view addSubview:_textView];
    [self reload];
}

- (void)reload
{
    __weak TGPluginLogsController *weakSelf = self;
    TGPluginsCall(@"logs", @[], ^(id result)
    {
        __strong TGPluginLogsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_text = TGPluginsText(result);
        strongSelf->_textView.text = strongSelf->_text;
        if (strongSelf->_text.length != 0)
            [strongSelf->_textView scrollRangeToVisible:NSMakeRange(strongSelf->_text.length - 1, 1)];
    });
}

- (void)clearPressed
{
    __weak TGPluginLogsController *weakSelf = self;
    TGPluginsCall(@"clear_logs", @[], ^(__unused id result)
    {
        [weakSelf reload];
    });
}

@end

@interface TGPluginDetailsController : TGOnegramSettingsController <TGInterfaceRebuildRestorable>
{
    NSDictionary *_plugin;
    id _observer;
}

- (instancetype)initWithPlugin:(NSDictionary *)plugin;

@end

@implementation TGPluginDetailsController

- (instancetype)initWithPlugin:(NSDictionary *)plugin
{
    self = [super initWithTitle:TGPluginsText(plugin[@"name"])];
    if (self != nil)
    {
        _plugin = plugin;
        __weak TGPluginDetailsController *weakSelf = self;
        _observer = [[NSNotificationCenter defaultCenter] addObserverForName:OGPluginsEventNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification)
        {
            __strong TGPluginDetailsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            if (TGPluginsIsSettledActivation(notification) && strongSelf.navigationController.topViewController == strongSelf)
                TGPluginsScheduleInterfaceRebuild();
            [strongSelf refresh];
        }];
        [self refresh];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:_observer];
}

- (UIViewController *)controllerForInterfaceRebuild
{
    TGPluginDetailsController *controller = [[TGPluginDetailsController alloc] initWithPlugin:_plugin];
    controller.presentation = [TGPresentation current];
    return controller;
}

- (NSString *)identifier
{
    return TGPluginsText(_plugin[@"id"]);
}

- (void)refresh
{
    __weak TGPluginDetailsController *weakSelf = self;
    TGPluginsCall(@"plugin", @[[self identifier]], ^(id result)
    {
        __strong TGPluginDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (![result isKindOfClass:[NSDictionary class]])
        {
            [strongSelf removeFromNavigation];
            return;
        }
        strongSelf->_plugin = result;
        [strongSelf rebuild];
    });
}

- (void)removeFromNavigation
{
    UINavigationController *navigation = self.navigationController;
    if (navigation.topViewController == self)
        [navigation popViewControllerAnimated:true];
    else if ([navigation.viewControllers containsObject:self])
    {
        NSMutableArray *controllers = [navigation.viewControllers mutableCopy];
        [controllers removeObject:self];
        [navigation setViewControllers:controllers animated:false];
    }
}

- (void)updatePluginWithFunction:(NSString *)function arguments:(NSArray *)arguments
{
    __weak TGPluginDetailsController *weakSelf = self;
    [[OGPluginManager sharedManager] callFunction:function arguments:arguments completion:^(id result, NSError *error)
    {
        if (error != nil)
            TGPluginsReportError(error);
        __strong TGPluginDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([result isKindOfClass:[NSDictionary class]])
            strongSelf->_plugin = result;
        [strongSelf rebuild];
    }];
}

- (NSArray *)buildSections
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    NSMutableArray *details = [[NSMutableArray alloc] init];
    if (TGPluginsText(_plugin[@"author"]).length != 0)
        [details addObject:TGPluginsInfoItem(TGPluginsString(@"Author"), TGPluginsText(_plugin[@"author"]))];
    if (TGPluginsText(_plugin[@"version"]).length != 0)
        [details addObject:TGPluginsInfoItem(TGPluginsString(@"Version"), TGPluginsText(_plugin[@"version"]))];
    [details addObject:TGPluginsInfoItem(TGPluginsString(@"Identifier"), [self identifier])];
    [sections addObject:[self sectionWithHeader:nil items:details footer:TGPluginsText(_plugin[@"description"])]];

    NSArray *capabilities = TGPluginsCapabilities(_plugin[@"capabilities"]);
    NSMutableArray *capabilityItems = [[NSMutableArray alloc] init];
    for (NSString *capability in capabilities)
        [capabilityItems addObject:TGPluginsInfoItem(capability, @"")];
    if (capabilityItems.count == 0)
        [capabilityItems addObject:TGPluginsInfoItem(TGPluginsString(@"NoneDetected"), @"")];
    [sections addObject:[self sectionWithHeader:TGPluginsString(@"Capabilities") items:capabilityItems footer:TGPluginsString(@"StaticAnalysisNote")]];

    __weak TGPluginDetailsController *weakSelf = self;
    NSString *identifier = [self identifier];
    NSArray *allowedPermissions = TGPluginsArray(_plugin[@"allowed_permissions"]);
    NSArray *blockedPermissions = TGPluginsArray(_plugin[@"blocked_capabilities"]);
    NSMutableArray *permissionItems = [[NSMutableArray alloc] init];
    for (NSString *capability in TGPluginsArray(_plugin[@"permission_options"]))
    {
        NSString *title = TGPluginsCapabilityTitle(capability);
        if (title == nil)
            continue;
        TGSwitchCollectionItem *item = [self switchWithTitle:title value:[allowedPermissions containsObject:capability] toggled:^(bool value)
        {
            [weakSelf updatePluginWithFunction:@"set_capability_granted" arguments:@[identifier, capability, @(value)]];
        }];
        if ([blockedPermissions containsObject:capability])
            item.descriptionText = TGPluginsString(@"PermissionAttemptBlocked");
        [permissionItems addObject:item];
    }
    if (permissionItems.count != 0)
        [sections addObject:[self sectionWithHeader:TGPluginsString(@"Permissions") items:permissionItems footer:TGPluginsString(@"PermissionsNote")]];

    NSArray *limitations = TGPluginsLimitations(_plugin[@"limitations"]);
    NSMutableArray *limitationLines = [[NSMutableArray alloc] initWithArray:limitations];
    NSDictionary *runtimeHooks = [_plugin[@"unbridged_hooks"] isKindOfClass:[NSDictionary class]] ? _plugin[@"unbridged_hooks"] : @{};
    NSUInteger runtimeCount = [runtimeHooks[@"count"] unsignedIntegerValue];
    if (runtimeCount != 0)
    {
        NSUInteger bridgedCount = [runtimeHooks[@"bridged"] unsignedIntegerValue];
        NSString *summary = [NSString stringWithFormat:TGPluginsString(@"RuntimeUnbridgedOfTotal"), (unsigned long)runtimeCount, (unsigned long)(runtimeCount + bridgedCount)];
        NSArray *examples = [runtimeHooks[@"examples"] isKindOfClass:[NSArray class]] ? runtimeHooks[@"examples"] : @[];
        if (examples.count != 0)
            summary = [summary stringByAppendingFormat:@"\n%@", [examples componentsJoinedByString:@"\n"]];
        [limitationLines addObject:summary];
    }
    NSDictionary *expensive = [_plugin[@"expensive_request_interceptors"] isKindOfClass:[NSDictionary class]] ? _plugin[@"expensive_request_interceptors"] : @{};
    NSUInteger expensiveCount = [expensive[@"count"] unsignedIntegerValue];
    if (expensiveCount != 0)
        [limitationLines addObject:[NSString stringWithFormat:@"Python request predicates: %lu\n%@", (unsigned long)expensiveCount, TGPluginsText(expensive[@"warning"])]];
    if (limitationLines.count != 0)
    {
        NSString *footer = [[limitationLines componentsJoinedByString:@"\n\n"] stringByAppendingFormat:@"\n\n%@", TGPluginsString(@"LimitationsWarning")];
        [sections addObject:[self sectionWithHeader:TGPluginsString(@"Limitations") items:@[] footer:footer]];
    }

    NSDictionary *suspended = [_plugin[@"suspended_hooks"] isKindOfClass:[NSDictionary class]] ? _plugin[@"suspended_hooks"] : @{};
    NSArray *suspendedDetails = [suspended[@"details"] isKindOfClass:[NSArray class]] ? suspended[@"details"] : @[];
    if (suspendedDetails.count != 0)
    {
        NSMutableArray *lines = [[NSMutableArray alloc] init];
        for (NSDictionary *hook in suspendedDetails)
        {
            if (![hook isKindOfClass:[NSDictionary class]])
                continue;
            [lines addObject:[NSString stringWithFormat:TGPluginsString(@"SuspendedHookDetail"), TGPluginsText(hook[@"target"]), [hook[@"median_ms"] doubleValue]]];
        }
        [sections addObject:[self sectionWithHeader:TGPluginsString(@"SuspendedHooks") items:@[] footer:[lines componentsJoinedByString:@"\n"]]];
    }

    bool reviewRequired = [TGPluginsText(_plugin[@"state"]) isEqualToString:@"review"] || [_plugin[@"review_required"] boolValue];
    TGSwitchCollectionItem *enabledItem = [self switchWithTitle:TGPluginsString(@"Enabled") value:[_plugin[@"enabled"] boolValue] toggled:^(bool value)
    {
        [weakSelf updatePluginWithFunction:@"set_enabled" arguments:@[identifier, @(value)]];
    }];
    NSMutableArray *controls = [[NSMutableArray alloc] initWithObjects:enabledItem, nil];
    [controls addObject:[self switchWithTitle:TGPluginsString(@"Pin") value:[[TGOnegramSettings arrayForKey:TGOnegramSettingPluginsPinned] containsObject:identifier] toggled:^(bool value)
    {
        NSMutableArray *pinned = [[NSMutableArray alloc] initWithArray:[TGOnegramSettings arrayForKey:TGOnegramSettingPluginsPinned]];
        [pinned removeObject:identifier];
        if (value)
            [pinned addObject:identifier];
        [TGOnegramSettings setArray:pinned forKey:TGOnegramSettingPluginsPinned];
    }]];
    [controls addObject:[self switchWithTitle:TGPluginsString(@"AllowSlowRender") value:[_plugin[@"allow_slow_render"] boolValue] toggled:^(bool value)
    {
        [weakSelf updatePluginWithFunction:@"set_allow_slow_render" arguments:@[identifier, @(value)]];
    }]];
    if ([_plugin[@"has_settings"] boolValue] && [TGPluginsText(_plugin[@"state"]) isEqualToString:@"loaded"])
    {
        [controls addObject:[self actionWithTitle:TGPluginsString(@"Settings") variant:nil pressed:^
        {
            TGPluginsCall(@"open_settings", @[identifier], nil);
        }]];
    }
    if (reviewRequired)
    {
        [controls addObject:[self actionWithTitle:TGPluginsString(@"Approve") variant:nil pressed:^
        {
            [weakSelf updatePluginWithFunction:@"approve" arguments:@[identifier]];
        }]];
    }
    else
    {
        [controls addObject:[self actionWithTitle:TGPluginsString(@"Reload") variant:nil pressed:^
        {
            [weakSelf updatePluginWithFunction:@"reload" arguments:@[identifier]];
        }]];
    }
    NSString *error = TGPluginsText(_plugin[@"error"]);
    NSString *footer = reviewRequired ? TGPluginsReviewChanges(_plugin) : (error.length != 0 ? [NSString stringWithFormat:@"%@\n%@", TGPluginsString(@"LoadError"), error] : nil);
    if (reviewRequired && TGPluginsText(_plugin[@"inspection_error"]).length != 0)
        footer = [footer stringByAppendingFormat:@"\n\n%@: %@", TGPluginsString(@"InspectionError"), TGPluginsText(_plugin[@"inspection_error"])];
    [sections addObject:[self sectionWithHeader:nil items:controls footer:footer]];

    TGOnegramActionCollectionItem *deleteItem = [self actionWithTitle:TGPluginsString(@"Delete") variant:nil pressed:^
    {
        __strong TGPluginDetailsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf confirmDelete];
    }];
    deleteItem.titleColor = TGPresentation.current.pallete.collectionMenuDestructiveColor;
    [sections addObject:[self sectionWithHeader:nil items:@[deleteItem] footer:nil]];
    return sections;
}

- (void)confirmDelete
{
    NSString *identifier = [self identifier];
    NSString *message = [NSString stringWithFormat:TGPluginsString(@"DeleteConfirm"), TGPluginsText(_plugin[@"name"])];
    __weak TGPluginDetailsController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGPluginsString(@"Delete") completionBlock:^(bool okButtonPressed)
    {
        if (!okButtonPressed)
            return;
        TGPluginsCall(@"delete", @[identifier], ^(__unused id result)
        {
            [weakSelf removeFromNavigation];
        });
    }];
}

@end

@interface TGPluginsController () <TGInterfaceRebuildRestorable>
{
    NSDictionary *_engine;
    NSArray *_plugins;
    NSUInteger _updateCount;
    NSString *_query;
    id _observer;
    bool _loading;
    bool _reloadRequired;
}

@end

@implementation TGPluginsController

+ (void)openSettingsOfPluginWithIdentifier:(NSString *)identifier linkAlias:(NSString *)linkAlias
{
    TGPluginsCall(@"open_settings", @[identifier, linkAlias ?: @""], ^(id result)
    {
        if (![result isKindOfClass:[NSNumber class]] || ![result boolValue])
            [TGCustomAlertView presentAlertWithTitle:nil message:TGPluginsString(@"SettingsUnavailable") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    });
}

+ (void)openPluginWithIdentifier:(NSString *)identifier
{
    void (^open)(NSDictionary *) = ^(NSDictionary *plugin)
    {
        TGViewController *presenter = [TGPluginHost presentingController];
        UINavigationController *navigation = presenter.navigationController;
        if (navigation == nil)
            return;
        TGPresentation *presentation = [TGPresentation current];
        TGPluginsController *plugins = [[TGPluginsController alloc] init];
        plugins.presentation = presentation;
        [navigation pushViewController:plugins animated:plugin == nil];
        if (plugin != nil)
        {
            TGPluginDetailsController *details = [[TGPluginDetailsController alloc] initWithPlugin:plugin];
            details.presentation = presentation;
            [navigation pushViewController:details animated:true];
        }
    };
    if (identifier.length == 0)
        open(nil);
    else
        TGPluginsCall(@"plugin", @[identifier], ^(id result)
        {
            if ([result isKindOfClass:[NSDictionary class]])
                open(result);
        });
}

- (instancetype)init
{
    self = [super initWithTitle:TGPluginsString(@"Title")];
    if (self != nil)
    {
        _plugins = @[];
        __weak TGPluginsController *weakSelf = self;
        _observer = [[NSNotificationCenter defaultCenter] addObserverForName:OGPluginsEventNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification)
        {
            __strong TGPluginsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            if (TGPluginsIsSettledActivation(notification) && strongSelf.navigationController.topViewController == strongSelf)
                TGPluginsScheduleInterfaceRebuild();
            [strongSelf reload];
        }];
        [self reload];
        [TGPluginCatalogController refreshRepositories:false];
    }
    return self;
}

- (UIViewController *)controllerForInterfaceRebuild
{
    TGPluginsController *controller = [[TGPluginsController alloc] init];
    controller.presentation = [TGPresentation current];
    return controller;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:_observer];
}

- (void)reload
{
    if (_loading)
    {
        _reloadRequired = true;
        return;
    }
    _loading = true;
    __weak TGPluginsController *weakSelf = self;
    void (^fail)(NSError *) = ^(NSError *error)
    {
        TGPluginsReportError(error);
        [weakSelf finishLoading];
    };
    [[OGPluginManager sharedManager] callFunction:@"engine" arguments:@[] completion:^(id engine, NSError *engineError)
    {
        if (engineError != nil)
        {
            fail(engineError);
            return;
        }
        [[OGPluginManager sharedManager] callFunction:@"list_plugins" arguments:@[] completion:^(id plugins, NSError *listError)
        {
            if (listError != nil)
            {
                fail(listError);
                return;
            }
            __strong TGPluginsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_engine = [engine isKindOfClass:[NSDictionary class]] ? engine : nil;
            strongSelf->_plugins = [plugins isKindOfClass:[NSArray class]] ? plugins : @[];
            [strongSelf rebuild];
            TGPluginsCall(@"catalog", @[], ^(id repositories)
            {
                __strong TGPluginsController *controller = weakSelf;
                NSUInteger updateCount = [TGPluginCatalogController updatesInRepositories:repositories].count;
                if (controller == nil || controller->_updateCount == updateCount)
                    return;
                controller->_updateCount = updateCount;
                [controller rebuild];
            });
            [strongSelf finishLoading];
        }];
    }];
}

- (void)finishLoading
{
    _loading = false;
    if (_reloadRequired)
    {
        _reloadRequired = false;
        [self reload];
    }
}

- (void)updateEngineWithFunction:(NSString *)function value:(bool)value
{
    __weak TGPluginsController *weakSelf = self;
    [[OGPluginManager sharedManager] callFunction:function arguments:@[@(value)] completion:^(id result, NSError *error)
    {
        if (error != nil)
            TGPluginsReportError(error);
        __strong TGPluginsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([result isKindOfClass:[NSDictionary class]])
        {
            strongSelf->_engine = result;
            [strongSelf reload];
        }
        else
            [strongSelf rebuild];
    }];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key hasPrefix:@"Onegram.Plugins."];
}

- (bool)pluginMatchesQuery:(NSDictionary *)plugin
{
    if (_query.length == 0)
        return true;
    NSString *content = [@[TGPluginsText(plugin[@"name"]), TGPluginsText(plugin[@"id"]), TGPluginsText(plugin[@"author"]), TGPluginsText(plugin[@"description"])] componentsJoinedByString:@"\n"];
    return [content rangeOfString:_query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound;
}

- (TGOnegramActionCollectionItem *)searchItem
{
    __weak TGPluginsController *weakSelf = self;
    return [self actionWithTitle:TGLocalized(@"Common.Search") variant:_query pressed:^
    {
        __strong TGPluginsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf pushTextInputWithTitle:TGLocalized(@"Common.Search") text:strongSelf->_query placeholder:TGLocalized(@"Common.Search") secure:false footer:nil completion:^(NSString *text)
        {
            __strong TGPluginsController *controller = weakSelf;
            if (controller == nil)
                return;
            controller->_query = text;
            [controller rebuild];
        }];
    }];
}

- (void)confirmSettingWithKey:(NSString *)key value:(bool)value message:(NSString *)message
{
    __weak TGPluginsController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [TGOnegramSettings setBool:value forKey:key];
        [weakSelf rebuild];
    }];
}

- (TGCollectionMenuSection *)safetySection
{
    __weak TGPluginsController *weakSelf = self;
    TGSwitchCollectionItem *unknownSourcesItem = [self switchWithTitle:TGPluginsString(@"UnknownSources") value:[TGOnegramSettings boolForKey:TGOnegramSettingPluginsUnknownSources] toggled:^(bool value)
    {
        if (value)
            [weakSelf confirmSettingWithKey:TGOnegramSettingPluginsUnknownSources value:true message:TGPluginsString(@"UnknownSourcesWarning")];
        else
            [TGOnegramSettings setBool:false forKey:TGOnegramSettingPluginsUnknownSources];
    }];
    TGSwitchCollectionItem *confirmationItem = [self switchWithTitle:TGPluginsString(@"ConfirmSensitive") value:[TGOnegramSettings boolForKey:TGOnegramSettingPluginsConfirmSensitive] toggled:^(bool value)
    {
        if (value)
            [TGOnegramSettings setBool:true forKey:TGOnegramSettingPluginsConfirmSensitive];
        else
            [weakSelf confirmSettingWithKey:TGOnegramSettingPluginsConfirmSensitive value:false message:TGPluginsString(@"ConfirmSensitiveWarning")];
    }];
    return [self sectionWithHeader:nil items:@[[self linkedItem:unknownSourcesItem settingKey:TGOnegramSettingPluginsUnknownSources], [self linkedItem:confirmationItem settingKey:TGOnegramSettingPluginsConfirmSensitive]] footer:TGPluginsString(@"SafetyInfo")];
}

- (NSString *)stateForPlugin:(NSDictionary *)plugin
{
    if ([TGPluginsText(plugin[@"state"]) isEqualToString:@"review"] || [plugin[@"review_required"] boolValue])
        return TGPluginsString(@"StateReview");
    if (TGPluginsText(plugin[@"error"]).length != 0)
        return TGPluginsString(@"StateError");
    if (![plugin[@"enabled"] boolValue])
        return TGPluginsString(@"StateOff");
    if ([TGPluginsText(plugin[@"state"]) isEqualToString:@"loading"])
        return TGPluginsString(@"StateLoading");
    return TGPluginsText(plugin[@"version"]);
}

- (NSArray *)buildSections
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    __weak TGPluginsController *weakSelf = self;
    TGSwitchCollectionItem *engineItem = [self switchWithTitle:TGPluginsString(@"Engine") value:[_engine[@"enabled"] boolValue] toggled:^(bool value)
    {
        [weakSelf updateEngineWithFunction:@"set_engine_enabled" value:value];
    }];
    TGSwitchCollectionItem *developerItem = [self switchWithTitle:TGPluginsString(@"DeveloperMode") value:[_engine[@"developer_mode"] boolValue] toggled:^(bool value)
    {
        [weakSelf updateEngineWithFunction:@"set_developer_mode" value:value];
    }];
    NSString *versions = _engine != nil ? [NSString stringWithFormat:TGPluginsString(@"EngineFooter"), TGPluginsText(_engine[@"sdk_version"]), TGPluginsText(_engine[@"app_version"])] : nil;
    [sections addObject:[self sectionWithHeader:nil items:@[engineItem, developerItem] footer:versions]];
    [sections addObject:[self safetySection]];

    NSString *updates = _updateCount != 0 ? [[NSString alloc] initWithFormat:TGPluginsString(@"CatalogUpdateCount"), (unsigned long)_updateCount] : nil;
    TGOnegramActionCollectionItem *catalogItem = [self actionWithTitle:TGPluginsString(@"CatalogTitle") variant:updates pressed:^
    {
        __strong TGPluginsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGPluginCatalogController *controller = [[TGPluginCatalogController alloc] init];
        controller.presentation = strongSelf.presentation;
        [strongSelf.navigationController pushViewController:controller animated:true];
    }];
    [sections addObject:[self sectionWithHeader:nil items:@[catalogItem] footer:nil]];

    if (_plugins.count != 0)
        [sections addObject:[self sectionWithHeader:nil items:@[[self searchItem]] footer:nil]];

    NSArray *pinnedIdentifiers = [TGOnegramSettings arrayForKey:TGOnegramSettingPluginsPinned];
    NSMutableArray *pinnedItems = [[NSMutableArray alloc] init];
    NSMutableArray *onegramItems = [[NSMutableArray alloc] init];
    NSMutableArray *exteraGramItems = [[NSMutableArray alloc] init];
    for (NSDictionary *plugin in _plugins)
    {
        if (![plugin isKindOfClass:[NSDictionary class]])
            continue;
        if (![self pluginMatchesQuery:plugin])
            continue;
        NSDictionary *captured = plugin;
        NSMutableArray *items = [pinnedIdentifiers containsObject:TGPluginsText(plugin[@"id"])] ? pinnedItems : [TGPluginsText(plugin[@"platform"]) isEqualToString:@"onegram"] ? onegramItems : exteraGramItems;
        [items addObject:[self actionWithTitle:TGPluginsText(plugin[@"name"]) variant:[self stateForPlugin:plugin] pressed:^
        {
            __strong TGPluginsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            TGPluginDetailsController *controller = [[TGPluginDetailsController alloc] initWithPlugin:captured];
            controller.presentation = strongSelf.presentation;
            [strongSelf.navigationController pushViewController:controller animated:true];
        }]];
    }
    if (pinnedItems.count != 0)
        [sections addObject:[self sectionWithHeader:TGPluginsString(@"PinnedSection") items:pinnedItems footer:onegramItems.count == 0 && exteraGramItems.count == 0 ? TGPluginsString(@"InstallHint") : nil]];
    if (onegramItems.count != 0)
        [sections addObject:[self sectionWithHeader:TGPluginsString(@"OnegramSection") items:onegramItems footer:exteraGramItems.count == 0 ? TGPluginsString(@"InstallHint") : nil]];
    if (exteraGramItems.count != 0)
        [sections addObject:[self sectionWithHeader:TGPluginsString(@"ExteraGramSection") items:exteraGramItems footer:TGPluginsString(@"InstallHint")]];
    if (pinnedItems.count == 0 && onegramItems.count == 0 && exteraGramItems.count == 0)
        [sections addObject:[self sectionWithHeader:TGPluginsString(@"Installed") items:@[] footer:TGPluginsString(_plugins.count != 0 ? @"CatalogNothingFound" : @"Empty")]];

    TGOnegramActionCollectionItem *logsItem = [self actionWithTitle:TGPluginsString(@"Logs") variant:nil pressed:^
    {
        __strong TGPluginsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf.navigationController pushViewController:[[TGPluginLogsController alloc] init] animated:true];
    }];
    [sections addObject:[self sectionWithHeader:nil items:@[logsItem] footer:nil]];
    return sections;
}

+ (bool)isPluginArchivePath:(NSString *)path fileName:(NSString *)fileName
{
    NSString *name = [(fileName.length != 0 ? fileName : [path lastPathComponent]) lowercaseString];
    for (NSString *suffix in @[@".plugin", @".elyx", @".eaf", @".elyx.zip", @".eaf.zip"])
    {
        if ([name hasSuffix:suffix])
            return true;
    }
    return false;
}

+ (void)presentMenuItems:(NSArray *)items ofType:(NSString *)menuType context:(NSDictionary *)context fromController:(UIViewController *)controller
{
    if (items.count == 0 || controller == nil)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < items.count; index++)
    {
        TGActionSheetAction *itemAction = [[TGActionSheetAction alloc] initWithTitle:TGPluginsText(items[index][@"text"]) action:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)index]];
        if ([items[index][@"long_click"] boolValue])
            itemAction.longPressAction = [@"hold:" stringByAppendingString:itemAction.action];
        [actions addObject:itemAction];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"cancel"])
            return;
        bool longPress = [action hasPrefix:@"hold:"];
        NSUInteger index = (NSUInteger)[longPress ? [action substringFromIndex:@"hold:".length] : action integerValue];
        if (index >= items.count)
            return;
        if (longPress)
            [TGPluginHost performLongPressOnMenuItem:items[index] ofType:menuType context:context];
        else
            [TGPluginHost performMenuItem:items[index] ofType:menuType context:context];
    } target:controller];
    [actionSheet showInView:controller.view];
}

+ (void)presentInstallPromptForPath:(NSString *)path fileName:(NSString *)fileName
{
    if ([TGOnegramSettings boolForKey:TGOnegramSettingPluginsUnknownSources])
    {
        [self presentCatalogInstallPromptForPath:path fileName:fileName];
        return;
    }
    [TGCustomAlertView presentAlertWithTitle:TGPluginsString(@"UnknownSources") message:TGPluginsString(@"UnknownSourcesBlocked") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

+ (void)presentCatalogInstallPromptForPath:(NSString *)path fileName:(NSString *)fileName
{
    TGViewController *presenter = [TGPluginHost presentingController];
    if (presenter == nil)
    {
        TGPluginsReportError(nil);
        return;
    }

    NSString *name = [(fileName.length != 0 ? fileName : path) lastPathComponent];
    if (![self isPluginArchivePath:path fileName:name])
    {
        TGPluginsReportError(nil);
        return;
    }

    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"plugin-install"];
    NSString *directory = [root stringByAppendingPathComponent:[[NSProcessInfo processInfo] globallyUniqueString]];
    NSFileManager *files = [NSFileManager defaultManager];
    NSError *error = nil;
    if (![files createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:&error])
    {
        TGPluginsReportError(error);
        return;
    }

    NSString *staged = [directory stringByAppendingPathComponent:name];
    TGPluginInstallSheet *sheet = [[TGPluginInstallSheet alloc] initWithStagedPath:staged fileName:name];
    if (![files copyItemAtPath:path toPath:staged error:&error])
    {
        TGPluginsReportError(error);
        return;
    }

    [TGOnegramCardOverlay presentCardView:sheet placement:TGOnegramCardPlacementBottom parentController:presenter];
}

@end

#endif
