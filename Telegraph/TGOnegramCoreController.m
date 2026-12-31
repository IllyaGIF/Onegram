#import "TGOnegramCoreController.h"
#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGTelegramNetworking.h"
#import "TGCollectionItem.h"
#import "TGCollectionItemView.h"
#import "TGHeaderCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGVLESSServersController.h"
#import "TGOnegramCoreHealthMonitor.h"
#import "TGOnegramCoreSheet.h"

#import "../OnegramCore/VLESSSubscriptions.h"
#import "../OnegramCore/OGPublicServers.h"
#import "../OnegramCore/OGVLESSTunnel.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "TGOnegramTorControllers.h"
#import "../OnegramCore/OGTorSettings.h"

static const CGFloat TGOnegramCoreMethodRowHeight = 58.0f;
static const CGFloat TGOnegramCoreMethodHorizontalInset = 15.0f;
static const CGFloat TGOnegramCoreMethodCheckSpacing = 10.0f;
static const CGFloat TGOnegramCoreMethodTitleTop = 9.0f;
static const CGFloat TGOnegramCoreMethodSubtitleTop = 32.0f;

@interface TGOnegramCoreMethodCollectionItemView : TGCollectionItemView
{
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIImageView *_checkView;
}

- (void)setTitle:(NSString *)title;
- (void)setSubtitle:(NSString *)subtitle;
- (void)setIsChecked:(bool)isChecked;

@end

@implementation TGOnegramCoreMethodCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSystemFontOfSize(17.0f);
        [self addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.font = TGSystemFontOfSize(13.0f);
        [self addSubview:_subtitleLabel];

        _checkView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 14.0f, 11.0f)];
        [self addSubview:_checkView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];

    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _subtitleLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    _checkView.image = presentation.images.collectionMenuCheckImage;
    [self setNeedsLayout];
}

- (void)setTitle:(NSString *)title
{
    _titleLabel.text = title;
    [self setNeedsLayout];
}

- (void)setSubtitle:(NSString *)subtitle
{
    _subtitleLabel.text = subtitle;
    [self setNeedsLayout];
}

- (void)setIsChecked:(bool)isChecked
{
    _checkView.hidden = !isChecked;
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    bool classic = [TGPresentation classicThemeStyle];
    CGRect contentFrame = [self classicIOS6GroupedFrame];
    CGFloat originX = contentFrame.origin.x + TGOnegramCoreMethodHorizontalInset + (classic ? 0.0f : self.safeAreaInset.left);
    CGFloat maxX = CGRectGetMaxX(contentFrame) - TGOnegramCoreMethodHorizontalInset - (classic ? 0.0f : self.safeAreaInset.right);

    CGSize checkSize = _checkView.frame.size;
    _checkView.frame = CGRectMake(maxX - checkSize.width, CGFloor((self.bounds.size.height - checkSize.height) / 2.0f), checkSize.width, checkSize.height);

    CGFloat labelWidth = MAX(0.0f, maxX - checkSize.width - TGOnegramCoreMethodCheckSpacing - originX);
    _titleLabel.frame = CGRectMake(originX, TGOnegramCoreMethodTitleTop, labelWidth, CGCeil(OGPlatformFontLineHeight(_titleLabel.font)));
    _subtitleLabel.frame = CGRectMake(originX, TGOnegramCoreMethodSubtitleTop, labelWidth, CGCeil(OGPlatformFontLineHeight(_subtitleLabel.font)));
}

@end

@interface TGOnegramCoreMethodCollectionItem : TGCollectionItem

@property (nonatomic, readonly) OGOnegramCoreMode mode;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *subtitle;
@property (nonatomic) bool isChecked;
@property (nonatomic, copy) void (^pressed)(OGOnegramCoreMode mode);

- (instancetype)initWithMode:(OGOnegramCoreMode)mode title:(NSString *)title subtitle:(NSString *)subtitle;

@end

@implementation TGOnegramCoreMethodCollectionItem

- (instancetype)initWithMode:(OGOnegramCoreMode)mode title:(NSString *)title subtitle:(NSString *)subtitle
{
    self = [super init];
    if (self != nil)
    {
        _mode = mode;
        _title = title;
        _subtitle = subtitle;
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGOnegramCoreMethodCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGOnegramCoreMethodRowHeight);
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];

    TGOnegramCoreMethodCollectionItemView *methodView = (TGOnegramCoreMethodCollectionItemView *)view;
    [methodView setTitle:_title];
    [methodView setSubtitle:_subtitle];
    [methodView setIsChecked:_isChecked];
}

- (void)setIsChecked:(bool)isChecked
{
    _isChecked = isChecked;
    [(TGOnegramCoreMethodCollectionItemView *)self.boundView setIsChecked:isChecked];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed(_mode);
}

@end

static bool TGOnegramCoreModeUsesTunnel(OGOnegramCoreMode mode)
{
    return OGCoreUsesSOCKS(mode);
}

static NSString *TGOnegramCoreModeInfo(OGOnegramCoreMode mode)
{
    switch (mode)
    {
        case OGOnegramCoreModeWebSocket:
            return TGLocalized(@"OnegramCore.WebSocketInfo");
        case OGOnegramCoreModeWARP:
            return TGLocalized(@"OnegramCore.WarpInfo");
        case OGOnegramCoreModeTor:
            return TGLocalized(@"OnegramCore.TorInfo");
        case OGOnegramCoreModeVLESS:
            return TGLocalized(@"OnegramCore.VLESSInfo");
        default:
            return TGLocalized(@"OnegramCore.OffInfo");
    }
}


@interface TGOnegramCoreController ()
{
    TGSwitchCollectionItem *_enabledItem;
    TGCommentCollectionItem *_enabledInfoItem;
    TGCollectionMenuSection *_enabledSection;

    NSArray *_methodItems;
    TGCommentCollectionItem *_methodInfoItem;
    TGCollectionMenuSection *_methodSection;

    TGOnegramCoreHealthMonitor *_monitor;
    NSArray *_metricsItems;
    bool _visibleForMetrics;
    TGVariantCollectionItem *_statusItem;
    TGButtonCollectionItem *_reconnectItem;
    TGCommentCollectionItem *_errorItem;
    TGCollectionMenuSection *_statusSection;

    TGVariantCollectionItem *_vlessServersItem;
#ifndef ONEGRAM_ARMV6
    TGVariantCollectionItem *_torRouteItem;
    TGVariantCollectionItem *_torBridgesItem;
    TGVariantCollectionItem *_torExitItem;
    TGVariantCollectionItem *_torCircuitsItem;
    TGVariantCollectionItem *_torAdvancedItem;
#endif
    TGCollectionMenuSection *_vlessSection;
}
@end

@implementation TGOnegramCoreController

- (instancetype)init
{
    return [self initModal:false];
}

- (instancetype)initModal:(bool)modal
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"OnegramCore.Title")];

        if (modal)
            [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];

        __weak TGOnegramCoreController *weakSelf = self;
        _enabledItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.Title") isOn:false];
        _enabledItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            __strong TGOnegramCoreController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf selectMode:value ? [OGOnegramCore sharedCore].preferredMode : OGOnegramCoreModeNone];
        };
        _enabledInfoItem = [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramCore.OffInfo")];
        _enabledSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        _methodItems = @[
            [[TGOnegramCoreMethodCollectionItem alloc] initWithMode:OGOnegramCoreModeWebSocket title:TGLocalized(@"OnegramCore.Mode.WebSocket") subtitle:TGLocalized(@"OnegramCore.Mode.WebSocketSubtitle")],
            [[TGOnegramCoreMethodCollectionItem alloc] initWithMode:OGOnegramCoreModeWARP title:TGLocalized(@"OnegramCore.Mode.WARP") subtitle:TGLocalized(@"OnegramCore.Mode.WARPSubtitle")],
            [[TGOnegramCoreMethodCollectionItem alloc] initWithMode:OGOnegramCoreModeVLESS title:TGLocalized(@"OnegramCore.Mode.VLESS") subtitle:TGLocalized(@"OnegramCore.Mode.VLESSSubtitle")],
#ifndef ONEGRAM_ARMV6
            [[TGOnegramCoreMethodCollectionItem alloc] initWithMode:OGOnegramCoreModeTor title:TGLocalized(@"OnegramCore.Mode.Tor") subtitle:TGLocalized(@"OnegramCore.Mode.TorSubtitle")],
#endif
        ];
        for (TGOnegramCoreMethodCollectionItem *item in _methodItems)
        {
            item.pressed = ^(OGOnegramCoreMode mode)
            {
                __strong TGOnegramCoreController *strongSelf = weakSelf;
                if (strongSelf != nil && mode != [OGOnegramCore sharedCore].mode)
                    [strongSelf selectMode:mode];
            };
        }
        _methodInfoItem = [[TGCommentCollectionItem alloc] initWithText:@""];
        NSMutableArray *methodSectionItems = [[NSMutableArray alloc] initWithObjects:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.ModeHeader")], nil];
        [methodSectionItems addObjectsFromArray:_methodItems];
        [methodSectionItems addObject:_methodInfoItem];
        _methodSection = [[TGCollectionMenuSection alloc] initWithItems:methodSectionItems];

        _statusItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.Status") variant:@"" action:NULL];
        _monitor = [[TGOnegramCoreHealthMonitor alloc] init];
        _monitor.updated = ^{
            [weakSelf updateMetrics];
        };
        NSMutableArray *rows = [[NSMutableArray alloc] init];
        for (NSString *title in @[TGLocalized(@"OnegramCore.Duration"), TGLocalized(@"OnegramCore.Ping"),
                                 TGLocalized(@"OnegramCore.Download"), TGLocalized(@"OnegramCore.Upload"),
                                 TGLocalized(@"OnegramCore.Received"), TGLocalized(@"OnegramCore.Sent")]) {
            TGVariantCollectionItem *row = [[TGVariantCollectionItem alloc] initWithTitle:title variant:@"—" action:NULL];
            row.hideArrow = true;
            row.selectable = false;
            row.highlightable = false;
            [rows addObject:row];
        }
        _metricsItems = rows;
        _statusItem.hideArrow = true;
        _statusItem.selectable = false;
        _statusItem.highlightable = false;
        _reconnectItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.Reconnect") action:@selector(reconnectPressed)];
        _reconnectItem.deselectAutomatically = true;
        _errorItem = [[TGCommentCollectionItem alloc] initWithText:@""];
        _statusSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];

        _vlessServersItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.VLESSServers") variant:@"" action:@selector(vlessServersPressed)];
        _vlessServersItem.deselectAutomatically = true;
#ifndef ONEGRAM_ARMV6
        _torRouteItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorRoute") variant:@"" action:NULL];
        _torRouteItem.hideArrow = true;
        _torRouteItem.selectable = false;
        _torRouteItem.highlightable = false;
        _torBridgesItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorBridges") variant:@"" action:@selector(torBridgesPressed)];
        _torBridgesItem.deselectAutomatically = true;
        _torExitItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorExitCountry") variant:@"" action:@selector(torExitPressed)];
        _torExitItem.deselectAutomatically = true;
        _torCircuitsItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorCircuits") variant:@"" action:@selector(torCircuitsPressed)];
        _torCircuitsItem.deselectAutomatically = true;
        _torAdvancedItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramCore.TorAdvanced") variant:@"" action:@selector(torAdvancedPressed)];
        _torAdvancedItem.deselectAutomatically = true;
#endif
        _vlessSection = [[TGCollectionMenuSection alloc] initWithItems:@[_vlessServersItem]];

        UIEdgeInsets insets = _enabledSection.insets;
        insets.top = 32.0f;
        _enabledSection.insets = insets;

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(proxyChanged:) name:OGOnegramCoreDidChangeNotification object:nil];
        [center addObserver:self selector:@selector(proxyChanged:) name:VLESSSubscriptionsDidChangeNotification object:nil];
#ifndef ONEGRAM_ARMV6
        [center addObserver:self selector:@selector(proxyChanged:) name:OGTorSettingsDidChangeNotification object:nil];
#endif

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
    _visibleForMetrics = true;
    [super viewWillAppear:animated];
    [self updateItems];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    _visibleForMetrics = false;
    [_monitor stop];
}

- (void)updateMetrics
{
    if (!OGCoreHasMetrics([OGOnegramCore sharedCore].mode)) return;
    OGWarpMetrics metrics = _monitor.metrics;
    _statusItem.variant = [TGOnegramCoreController statusText];
    NSString *ping = metrics.latency && !metrics.waiting ?
        [NSString stringWithFormat:TGLocalized(@"OnegramCore.Milliseconds"), (unsigned long)metrics.latency] : @"—";
    NSArray *values = @[_monitor.durationText, ping, _monitor.downloadText, _monitor.uploadText,
                        [TGStringUtils stringForFileSize:metrics.incoming], [TGStringUtils stringForFileSize:metrics.outgoing]];
    for (NSUInteger i = 0; i < _metricsItems.count; ++i)
        [[_metricsItems objectAtIndex:i] setVariant:[values objectAtIndex:i]];
}

- (void)proxyChanged:(NSNotification *)__unused notification
{
    [self updateItems];
}

- (void)updateItems
{
    OGOnegramCore *proxy = [OGOnegramCore sharedCore];
    OGOnegramCoreMode mode = proxy.mode;
    bool enabled = mode != OGOnegramCoreModeNone;

    if (_visibleForMetrics && OGCoreHasMetrics(mode) && proxy.state == OGOnegramCoreStateConnected)
        [_monitor start];
    else
        [_monitor stop];
    [_enabledItem setIsOn:enabled animated:false];
    [_enabledSection replaceItems:enabled ? @[_enabledItem] : @[_enabledItem, _enabledInfoItem]];

    NSMutableArray *sections = [[NSMutableArray alloc] initWithObjects:_enabledSection, nil];
    if (enabled)
    {
        for (TGOnegramCoreMethodCollectionItem *item in _methodItems)
            item.isChecked = item.mode == mode;
        _methodInfoItem.text = TGOnegramCoreModeInfo(mode);
        [sections addObject:_methodSection];

        _statusItem.variant = [TGOnegramCoreController statusText];
        NSMutableArray *statusItems = [[NSMutableArray alloc] initWithObjects:_statusItem, nil];
        if (OGCoreHasMetrics(mode) && proxy.state == OGOnegramCoreStateConnected)
            [statusItems addObjectsFromArray:_metricsItems];
#ifndef ONEGRAM_ARMV6
        if (mode == OGOnegramCoreModeTor)
        {
            NSString *route = [TGOnegramTorConnectionController routeTitle];
            if (route != nil)
            {
                _torRouteItem.variant = route;
                [statusItems addObject:_torRouteItem];
            }
            _torBridgesItem.variant = [TGOnegramTorConnectionController modeTitle];
            _torExitItem.variant = [TGOnegramTorExitController countryTitle];
            [statusItems addObjectsFromArray:@[_torBridgesItem, _torExitItem]];
            if (proxy.state == OGOnegramCoreStateConnected)
                [statusItems addObject:_torCircuitsItem];
            [statusItems addObject:_torAdvancedItem];
        }
#endif
        if (TGOnegramCoreModeUsesTunnel(mode))
            [statusItems addObject:_reconnectItem];
        NSError *error = proxy.lastError;
        if (proxy.state == OGOnegramCoreStateFailed && error.localizedDescription.length != 0)
        {
            _errorItem.text = mode == OGOnegramCoreModeWebSocket ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramCore.WebSocketFallback"), error.localizedDescription] : [TGOnegramCoreController errorText:error];
            [statusItems addObject:_errorItem];
        }
        [_statusSection replaceItems:statusItems];
        [sections addObject:_statusSection];
    }
    if (mode == OGOnegramCoreModeVLESS)
    {
        _vlessServersItem.variant = [TGVLESSServersController selectedServerTitle];
        [sections addObject:_vlessSection];
    }

    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];
    for (TGCollectionMenuSection *section in sections)
        [self.menuSections addSection:section];
    [self.collectionView reloadData];
}

- (void)selectMode:(OGOnegramCoreMode)mode
{
    if (mode == OGOnegramCoreModeVLESS && ![OGPublicServers enabled] && [[VLESSSubscriptions shared] allLines].count == 0)
    {
        [self updateItems];
        TGVLESSServersController *controller = [[TGVLESSServersController alloc] init];
        controller.enablesVLESSAfterAddingServers = true;
        [self.navigationController pushViewController:controller animated:true];
        return;
    }

    [[TGTelegramNetworking instance] setOnegramCoreMode:mode];
    [self updateItems];
}

- (void)reconnectPressed
{
    [[OGOnegramCore sharedCore] reconnect];
}

- (void)vlessServersPressed
{
    [self.navigationController pushViewController:[[TGVLESSServersController alloc] init] animated:true];
}

- (void)donePressed
{
    [self dismissViewControllerAnimated:true completion:nil];
}

#ifndef ONEGRAM_ARMV6
- (void)torBridgesPressed
{
    [self.navigationController pushViewController:[[TGOnegramTorConnectionController alloc] initModal:false] animated:true];
}

- (void)torExitPressed
{
    [self.navigationController pushViewController:[[TGOnegramTorExitController alloc] init] animated:true];
}

- (void)torCircuitsPressed
{
    [self.navigationController pushViewController:[[TGOnegramTorCircuitsController alloc] init] animated:true];
}

- (void)torAdvancedPressed
{
    [self.navigationController pushViewController:[[TGOnegramTorAdvancedController alloc] init] animated:true];
}

+ (UIViewController *)torBridgesControllerWithDismissed:(void (^)(void))dismissed
{
    TGOnegramTorConnectionController *controller = [[TGOnegramTorConnectionController alloc] initModal:true];
    controller.dismissed = dismissed;
    return controller;
}
#endif

+ (void)presentFromViewController:(UIViewController *)viewController
{
    [TGOnegramCoreSheet presentFromViewController:viewController];
}

+ (NSString *)errorText:(NSError *)error
{
    if ([error.domain isEqualToString:@"OnegramTor"])
    {
        if (error.code == 4) return TGLocalized(@"OnegramCore.TorOptionsRejected");
        if (error.code == 3) return TGLocalized(@"OnegramCore.TorBridgeFailed");
        return error.code == 2 ? TGLocalized(@"OnegramCore.TorStalled") : TGLocalized(@"OnegramCore.TorUnavailable");
    }
    if ([error.domain isEqualToString:@"Onegram.VLESS"] && error.code == OGVLESSFailurePublicServers)
        return TGLocalized(@"VLESS.PublicNoneWorking");
    if ([error.domain isEqualToString:@"Onegram.VLESS"] && error.code == OGVLESSFailurePublicLists)
        return TGLocalized(@"VLESS.PublicNoLists");
    if ([error.domain isEqualToString:@"AWGTunnel"] && error.code == 7)
        return TGLocalized(@"OnegramCore.HandshakeTimeout");
    NSString *stage = [error.userInfo objectForKey:@"OGWarpStage"];
    if (!stage.length)
        return error.localizedDescription;
    return [NSString stringWithFormat:@"%@ · %@", TGLocalized(stage), error.localizedDescription];
}

+ (NSString *)torPhaseText:(NSString *)phase
{
    if (phase.length == 0)
        return nil;
    if ([phase hasPrefix:@"conn"] || [phase isEqualToString:@"handshake"] || [phase isEqualToString:@"onehop_create"])
        return TGLocalized(@"OnegramCore.TorPhase.Relay");
    if ([phase hasSuffix:@"_status"] || [phase isEqualToString:@"loading_keys"])
        return TGLocalized(@"OnegramCore.TorPhase.Directory");
    if ([phase hasSuffix:@"_descriptors"] || [phase isEqualToString:@"enough_dirinfo"])
        return TGLocalized(@"OnegramCore.TorPhase.Relays");
    if ([phase hasPrefix:@"ap_"] || [phase isEqualToString:@"circuit_create"])
        return TGLocalized(@"OnegramCore.TorPhase.Circuit");
    return nil;
}

+ (NSString *)statusText
{
    OGOnegramCore *proxy = [OGOnegramCore sharedCore];
    OGOnegramCoreMode mode = proxy.mode;
    if (mode == OGOnegramCoreModeNone)
        return TGLocalized(@"OnegramCore.Off");

    if (OGCoreHasMetrics(mode)) {
        OGWarpMetrics metrics = proxy.connectionMetrics;
        if (metrics.offline) return TGLocalized(@"OnegramCore.Offline");
        if (mode == OGOnegramCoreModeTor && proxy.state == OGOnegramCoreStateConnecting) {
            NSUInteger progress = proxy.torProgress;
            NSString *phase = [self torPhaseText:proxy.torPhase];
            if (progress && progress < 100 && phase != nil)
                return [NSString stringWithFormat:@"%@ · %lu%%", phase, (unsigned long)progress];
            if (progress && progress < 100)
                return [NSString stringWithFormat:TGLocalized(@"OnegramCore.TorProgress"), (unsigned long)progress];
            return TGLocalized(@"OnegramCore.Connecting");
        }
        if (metrics.waiting) return TGLocalized(@"OnegramCore.Waiting");
        if (mode == OGOnegramCoreModeWARP && proxy.state == OGOnegramCoreStateConnected && !metrics.incoming)
            return TGLocalized(@"OnegramCore.Checking");
    }

    switch (proxy.state)
    {
        case OGOnegramCoreStateConnected:
            return TGLocalized(@"OnegramCore.Connected");
        case OGOnegramCoreStateFailed:
            return mode == OGOnegramCoreModeWebSocket ? TGLocalized(@"OnegramCore.WebSocketUnavailable") : TGLocalized(@"OnegramCore.Failed");
        default:
            return TGLocalized(@"OnegramCore.Connecting");
    }
}

+ (UIImage *)lockImageEnabled:(bool)enabled highlighted:(bool)highlighted tintColor:(UIColor *)tintColor
{
    CGSize size = CGSizeMake(32.0f, 32.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef contextRef = UIGraphicsGetCurrentContext();
    UIColor *color = enabled ? TGAccentColor() : UIColorRGB(0x7f8c97);
    if (tintColor != nil)
        color = enabled ? tintColor : [tintColor colorWithAlphaComponent:0.75f];
    if (highlighted)
        color = [color colorWithAlphaComponent:0.55f];

    CGContextSetStrokeColorWithColor(contextRef, color.CGColor);
    CGContextSetFillColorWithColor(contextRef, color.CGColor);
    CGContextSetLineWidth(contextRef, 2.4f);
    CGContextSetLineCap(contextRef, kCGLineCapRound);
    CGContextSetLineJoin(contextRef, kCGLineJoinRound);

    if (enabled)
    {
        CGContextMoveToPoint(contextRef, 10.0f, 14.5f);
        CGContextAddLineToPoint(contextRef, 10.0f, 11.5f);
        CGContextAddCurveToPoint(contextRef, 10.0f, 7.5f, 13.0f, 5.5f, 16.0f, 5.5f);
        CGContextAddCurveToPoint(contextRef, 19.0f, 5.5f, 21.0f, 7.5f, 21.0f, 9.5f);
        CGContextStrokePath(contextRef);
    }
    else
    {
        CGContextMoveToPoint(contextRef, 10.0f, 14.5f);
        CGContextAddLineToPoint(contextRef, 10.0f, 11.5f);
        CGContextAddCurveToPoint(contextRef, 10.0f, 7.5f, 12.5f, 5.5f, 16.0f, 5.5f);
        CGContextAddCurveToPoint(contextRef, 19.5f, 5.5f, 22.0f, 7.5f, 22.0f, 11.5f);
        CGContextAddLineToPoint(contextRef, 22.0f, 14.5f);
        CGContextStrokePath(contextRef);
    }

    UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(7.0f, 13.0f, 18.0f, 14.0f) cornerRadius:3.0f];
    [body fill];

    CGContextSetFillColorWithColor(contextRef, [UIColor whiteColor].CGColor);
    if (tintColor != nil)
        CGContextSetBlendMode(contextRef, kCGBlendModeClear);
    CGContextFillEllipseInRect(contextRef, CGRectMake(14.5f, 17.0f, 3.0f, 3.0f));
    CGContextFillRect(contextRef, CGRectMake(15.25f, 19.0f, 1.5f, 4.0f));

    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIButton *)lockButtonWithTarget:(id)target action:(SEL)action
{
    UIButton *button = [[UIButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 44.0f, 44.0f)];
    button.adjustsImageWhenHighlighted = false;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [self updateLockButton:button];
    return button;
}

+ (void)updateLockButton:(UIButton *)button
{
    [self updateLockButton:button navigationTintColor:nil];
}

+ (void)updateLockButton:(UIButton *)button navigationTintColor:(UIColor *)tintColor
{
    if (button == nil)
        return;

    bool enabled = [OGOnegramCore sharedCore].mode != OGOnegramCoreModeNone;
    [button setImage:[self lockImageEnabled:enabled highlighted:false tintColor:tintColor] forState:UIControlStateNormal];
    [button setImage:[self lockImageEnabled:enabled highlighted:true tintColor:tintColor] forState:UIControlStateHighlighted];
    button.accessibilityLabel = @"Onegram Core";
    button.accessibilityValue = [self statusText];
}

@end
