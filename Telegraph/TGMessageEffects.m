#import "TGMessageEffects.h"
#import "TGImageInfo+Telegraph.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGAppDelegate.h"
#import "TGTelegramNetworking.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TL/TLMetaScheme.h"
#import "TGAnimatedStickerView.h"
#import "TGMediaPreviewTask.h"
#import "TGOnegramPowerSaving.h"
#import "TGOnegramSettings.h"

NSString *const TGMessageEffectsCatalogDidUpdateNotification = @"TGMessageEffectsCatalogDidUpdateNotification";
NSString *const TGMessageEffectsPendingDidChangeNotification = @"TGMessageEffectsPendingDidChangeNotification";
NSString *const TGMessageEffectContentPropertyKey = @"onegramEffect";

static const NSUInteger TGMessageEffectsPlayedLimit = 512;
static const NSTimeInterval TGMessageEffectsRecentInterval = 60.0;
static const NSUInteger TGMessageEffectsConcurrentLimit = 2;
static const NSTimeInterval TGMessageEffectsPlaybackTimeout = 15.0;
static const NSTimeInterval TGMessageEffectsTrackingInterval = 1.0 / 60.0;
static const CGFloat TGMessageEffectsAnimationSide = 380.0f;
static const CGFloat TGMessageEffectsHorizontalOffsetFraction = 0.3f;
static const CGFloat TGMessageEffectsVerticalOffset = -10.0f;

static TGDocumentMediaAttachment *TGMessageEffectDocument(id document)
{
    if (![document isKindOfClass:[TLDocument class]])
        return nil;
    TGDocumentMediaAttachment *attachment = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:document];
    if (attachment.documentId == 0)
        return nil;
    attachment.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:document];
    return attachment;
}

static NSString *TGMessageEffectStickerEffectUri(id document)
{
    if (![document isKindOfClass:[TLDocument$document class]])
        return nil;
    TLDocument$document *concreteDocument = document;
    if (concreteDocument.dc_id == 0 || concreteDocument.n_id == 0)
        return nil;
    for (id size in concreteDocument.video_thumbs)
    {
        if (![size isKindOfClass:[TLPhotoSize$photoSize class]])
            continue;
        TLPhotoSize$photoSize *videoSize = size;
        if (videoSize.type.length == 0)
            continue;
        return TGFileReferenceUri(@"documentthumb", concreteDocument.dc_id, concreteDocument.n_id, concreteDocument.access_hash, videoSize.size, videoSize.type, concreteDocument.file_reference);
    }
    return nil;
}

static UIView *TGMessageEffectsHostView(UIView *view)
{
    UIView *current = view;
    while (current != nil)
    {
        if ([[current nextResponder] isKindOfClass:[UIViewController class]])
            return current;
        current = current.superview;
    }
    return nil;
}

@interface TGMessageEffectOverlayView : UIView
{
    TGAnimatedStickerView *_stickerView;
    __weak UIView *_anchorView;
    NSTimer *_trackingTimer;
    bool _mirrored;
    bool _finished;
}

@property (nonatomic, copy) void (^onFinish)(TGMessageEffectOverlayView *overlayView);

- (instancetype)initWithAnchorView:(UIView *)anchorView mirrored:(bool)mirrored;
- (bool)tracksView:(UIView *)view;
- (void)playDocument:(TGDocumentMediaAttachment *)document;
- (void)playFilePath:(NSString *)filePath key:(NSString *)key;
- (void)finish;

@end

@implementation TGMessageEffectOverlayView

- (instancetype)initWithAnchorView:(UIView *)anchorView mirrored:(bool)mirrored
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, TGMessageEffectsAnimationSide, TGMessageEffectsAnimationSide)];
    if (self != nil)
    {
        _anchorView = anchorView;
        _mirrored = mirrored;
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        
        CGFloat renderScale = iosMajorVersion() >= 7 ? 1.0f : 2.0f;
        CGFloat renderSide = TGMessageEffectsAnimationSide / renderScale;
        _stickerView = [[TGAnimatedStickerView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, renderSide, renderSide)];
        _stickerView.center = CGPointMake(TGMessageEffectsAnimationSide / 2.0f, TGMessageEffectsAnimationSide / 2.0f);
        _stickerView.transform = CGAffineTransformMakeScale(mirrored ? -renderScale : renderScale, renderScale);
        _stickerView.userInteractionEnabled = false;
        _stickerView.loops = false;
        _stickerView.usesSourceFrameRate = true;
        [self addSubview:_stickerView];
        
        __weak TGMessageEffectOverlayView *weakSelf = self;
        _stickerView.playbackFinished = ^
        {
            dispatch_async(dispatch_get_main_queue(), ^
            {
                __strong TGMessageEffectOverlayView *strongSelf = weakSelf;
                [strongSelf finish];
            });
        };
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TGMessageEffectsPlaybackTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
        {
            __strong TGMessageEffectOverlayView *strongSelf = weakSelf;
            [strongSelf finish];
        });
    }
    return self;
}

- (bool)tracksView:(UIView *)view
{
    return view != nil && _anchorView == view;
}

- (bool)updatePosition
{
    UIView *anchorView = _anchorView;
    UIView *hostView = self.superview;
    if (anchorView == nil || anchorView.window == nil || hostView == nil || hostView.window == nil)
        return false;
    CGRect anchorFrame = [anchorView convertRect:anchorView.bounds toView:hostView];
    if (!CGRectIntersectsRect(hostView.bounds, anchorFrame))
        return false;
    CGFloat horizontalOffset = TGMessageEffectsAnimationSide * TGMessageEffectsHorizontalOffsetFraction;
    self.center = CGPointMake(CGRectGetMidX(anchorFrame) + (_mirrored ? horizontalOffset : -horizontalOffset), CGRectGetMidY(anchorFrame) + TGMessageEffectsVerticalOffset);
    return true;
}

- (void)didMoveToSuperview
{
    [super didMoveToSuperview];
    if (self.superview == nil || _finished || _trackingTimer != nil)
        return;
    [self updatePosition];
    _trackingTimer = [NSTimer timerWithTimeInterval:TGMessageEffectsTrackingInterval target:self selector:@selector(trackingTimerFired) userInfo:nil repeats:true];
    [[NSRunLoop mainRunLoop] addTimer:_trackingTimer forMode:NSRunLoopCommonModes];
}

- (void)trackingTimerFired
{
    if (![self updatePosition])
        [self finish];
}

- (void)playDocument:(TGDocumentMediaAttachment *)document
{
    if (_finished)
        return;
    [_stickerView setDocument:document placeholderUri:nil];
    _stickerView.playing = true;
}

- (void)playFilePath:(NSString *)filePath key:(NSString *)key
{
    if (_finished)
        return;
    [_stickerView setAnimationFilePath:filePath key:key placeholderImage:nil];
    _stickerView.playing = true;
}

- (void)finish
{
    if (_finished)
        return;
    _finished = true;
    [_trackingTimer invalidate];
    _trackingTimer = nil;
    _stickerView.playbackFinished = nil;
    if (_onFinish != nil)
        _onFinish(self);
    if (iosMajorVersion() >= 4 && self.window != nil)
    {
        [UIView animateWithDuration:0.2 animations:^
        {
            self.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [self removeFromSuperview];
        }];
    }
    else
        [self removeFromSuperview];
}

@end

@interface TGMessageEffect ()

- (instancetype)initWithEffectId:(int64_t)effectId emoticon:(NSString *)emoticon premiumRequired:(bool)premiumRequired staticIcon:(TGDocumentMediaAttachment *)staticIcon sticker:(TGDocumentMediaAttachment *)sticker animation:(TGDocumentMediaAttachment *)animation stickerEffectUri:(NSString *)stickerEffectUri;
- (instancetype)initWithDictionary:(NSDictionary *)dictionary;
- (NSDictionary *)dictionary;

@end

@implementation TGMessageEffect

- (instancetype)initWithEffectId:(int64_t)effectId emoticon:(NSString *)emoticon premiumRequired:(bool)premiumRequired staticIcon:(TGDocumentMediaAttachment *)staticIcon sticker:(TGDocumentMediaAttachment *)sticker animation:(TGDocumentMediaAttachment *)animation stickerEffectUri:(NSString *)stickerEffectUri
{
    self = [super init];
    if (self != nil)
    {
        _effectId = effectId;
        _emoticon = [emoticon copy];
        _premiumRequired = premiumRequired;
        _staticIcon = staticIcon;
        _sticker = sticker;
        _animation = animation;
        _stickerEffectUri = [stickerEffectUri copy];
    }
    return self;
}

- (instancetype)initWithDictionary:(NSDictionary *)dictionary
{
    id staticIcon = dictionary[@"icon"];
    id sticker = dictionary[@"sticker"];
    id animation = dictionary[@"animation"];
    return [self initWithEffectId:[dictionary[@"id"] longLongValue] emoticon:[dictionary[@"emoticon"] isKindOfClass:[NSString class]] ? dictionary[@"emoticon"] : @"" premiumRequired:[dictionary[@"premium"] boolValue] staticIcon:[staticIcon isKindOfClass:[TGDocumentMediaAttachment class]] ? staticIcon : nil sticker:[sticker isKindOfClass:[TGDocumentMediaAttachment class]] ? sticker : nil animation:[animation isKindOfClass:[TGDocumentMediaAttachment class]] ? animation : nil stickerEffectUri:[dictionary[@"stickerEffectUri"] isKindOfClass:[NSString class]] ? dictionary[@"stickerEffectUri"] : nil];
}

- (NSDictionary *)dictionary
{
    NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] init];
    dictionary[@"id"] = @(_effectId);
    dictionary[@"emoticon"] = _emoticon ?: @"";
    dictionary[@"premium"] = @(_premiumRequired);
    if (_staticIcon != nil)
        dictionary[@"icon"] = _staticIcon;
    if (_sticker != nil)
        dictionary[@"sticker"] = _sticker;
    if (_animation != nil)
        dictionary[@"animation"] = _animation;
    if (_stickerEffectUri.length != 0)
        dictionary[@"stickerEffectUri"] = _stickerEffectUri;
    return dictionary;
}

@end

@implementation TGMessageEffects

static NSArray *TGMessageEffectsCatalog = nil;
static NSDictionary *TGMessageEffectsById = nil;
static int32_t TGMessageEffectsHash = 0;
static bool TGMessageEffectsDiskLoaded = false;
static bool TGMessageEffectsRequested = false;
static NSMutableDictionary *TGMessageEffectsPending = nil;
static NSMutableArray *TGMessageEffectsPlayedOrder = nil;
static NSMutableSet *TGMessageEffectsPlayed = nil;
static NSMutableArray *TGMessageEffectsActiveOverlays = nil;
static NSMutableDictionary *TGMessageEffectsFileFetches = nil;

+ (NSString *)catalogPath
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"messageeffects.catalog"];
}

+ (NSString *)playedPath
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"messageeffects.played"];
}

+ (void)applyCatalog:(NSArray *)catalog hash:(int32_t)hash
{
    NSMutableDictionary *effectsById = [[NSMutableDictionary alloc] init];
    for (TGMessageEffect *effect in catalog)
        effectsById[@(effect.effectId)] = effect;
    TGMessageEffectsCatalog = [catalog copy];
    TGMessageEffectsById = effectsById;
    TGMessageEffectsHash = hash;
}

+ (void)loadFromDiskIfNeeded
{
    if (TGMessageEffectsDiskLoaded)
        return;
    TGMessageEffectsDiskLoaded = true;
    NSData *data = [[NSData alloc] initWithContentsOfFile:[self catalogPath]];
    if (data.length == 0)
        return;
    id stored = nil;
    @try
    {
        stored = [NSKeyedUnarchiver unarchiveObjectWithData:data];
    }
    @catch (NSException *exception)
    {
        stored = nil;
    }
    if (![stored isKindOfClass:[NSDictionary class]])
        return;
    NSArray *items = stored[@"effects"];
    if (![items isKindOfClass:[NSArray class]])
        return;
    NSMutableArray *catalog = [[NSMutableArray alloc] init];
    for (id item in items)
    {
        if (![item isKindOfClass:[NSDictionary class]])
            continue;
        TGMessageEffect *effect = [[TGMessageEffect alloc] initWithDictionary:item];
        if (effect.effectId != 0)
            [catalog addObject:effect];
    }
    [self applyCatalog:catalog hash:[stored[@"hash"] intValue]];
}

+ (void)storeCatalog:(NSArray *)catalog hash:(int32_t)hash
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGMessageEffect *effect in catalog)
        [items addObject:[effect dictionary]];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:@{@"hash": @(hash), @"effects": items}];
    [data writeToFile:[self catalogPath] atomically:true];
}

+ (void)processResponse:(id)result
{
    if (![result isKindOfClass:[TGTLDynamicObject class]] || ![(TGTLDynamicObject *)result isConstructor:@"messages.availableEffects"])
        return;
    TGTLDynamicObject *response = result;
    NSMutableDictionary *documents = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *stickerEffectUris = [[NSMutableDictionary alloc] init];
    for (id document in [response arrayField:@"documents"])
    {
        TGDocumentMediaAttachment *attachment = TGMessageEffectDocument(document);
        if (attachment == nil)
            continue;
        documents[@(attachment.documentId)] = attachment;
        NSString *stickerEffectUri = TGMessageEffectStickerEffectUri(document);
        if (stickerEffectUri != nil)
            stickerEffectUris[@(attachment.documentId)] = stickerEffectUri;
    }
    NSMutableArray *catalog = [[NSMutableArray alloc] init];
    for (id item in [response arrayField:@"effects"])
    {
        if (![item isKindOfClass:[TGTLDynamicObject class]] || ![(TGTLDynamicObject *)item isConstructor:@"availableEffect"])
            continue;
        TGTLDynamicObject *object = item;
        int64_t effectId = [object int64Field:@"id"];
        if (effectId == 0)
            continue;
        [catalog addObject:[[TGMessageEffect alloc] initWithEffectId:effectId emoticon:[object stringField:@"emoticon"] ?: @"" premiumRequired:[object flag:@"premium_required"] staticIcon:documents[@([object int64Field:@"static_icon_id"])] sticker:documents[@([object int64Field:@"effect_sticker_id"])] animation:documents[@([object int64Field:@"effect_animation_id"])] stickerEffectUri:stickerEffectUris[@([object int64Field:@"effect_sticker_id"])]]];
    }
    int32_t hash = [response int32Field:@"hash"];
    @synchronized (self)
    {
        [self applyCatalog:catalog hash:hash];
        [self storeCatalog:catalog hash:hash];
    }
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGMessageEffectsCatalogDidUpdateNotification object:nil];
    });
}

+ (void)refreshIfNeeded
{
    int32_t hash = 0;
    @synchronized (self)
    {
        [self loadFromDiskIfNeeded];
        if (TGMessageEffectsRequested)
            return;
        TGMessageEffectsRequested = true;
        hash = TGMessageEffectsHash;
    }
    [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getAvailableEffects" parameters:@{@"hash": @(hash)}] startWithNext:^(id result)
    {
        [self processResponse:result];
    } error:^(__unused id error)
    {
        @synchronized (self)
        {
            TGMessageEffectsRequested = false;
        }
    } completed:nil];
}

+ (NSArray *)catalog
{
    [self refreshIfNeeded];
    @synchronized (self)
    {
        return TGMessageEffectsCatalog ?: @[];
    }
}

+ (NSArray *)selectableEffects
{
    NSArray *catalog = [self catalog];
    if ([self premiumEffectsAvailable])
        return catalog;
    NSMutableArray *effects = [[NSMutableArray alloc] init];
    for (TGMessageEffect *effect in catalog)
    {
        if (!effect.premiumRequired)
            [effects addObject:effect];
    }
    return effects;
}

+ (TGMessageEffect *)effectWithId:(int64_t)effectId
{
    if (effectId == 0)
        return nil;
    [self refreshIfNeeded];
    @synchronized (self)
    {
        return TGMessageEffectsById[@(effectId)];
    }
}

+ (bool)premiumEffectsAvailable
{
    if ([TGOnegramSettings boolForKey:TGOnegramSettingGeneralLocalPremium])
        return true;
    return [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId].hasPremium;
}

+ (bool)isRecentMessageDate:(NSTimeInterval)date
{
    return fabs([[TGTelegramNetworking instance] approximateRemoteTime] - date) < TGMessageEffectsRecentInterval;
}

+ (int64_t)effectIdForMessage:(TGMessage *)message
{
    id property = message.contentProperties[TGMessageEffectContentPropertyKey];
    return [property isKindOfClass:[TGMessageEffectContentProperty class]] ? ((TGMessageEffectContentProperty *)property).effectId : 0;
}

+ (int64_t)pendingEffectIdForPeerId:(int64_t)peerId
{
    @synchronized (self)
    {
        return [TGMessageEffectsPending[@(peerId)] longLongValue];
    }
}

+ (void)setPendingEffectId:(int64_t)effectId forPeerId:(int64_t)peerId
{
    @synchronized (self)
    {
        if ([TGMessageEffectsPending[@(peerId)] longLongValue] == effectId)
            return;
        if (TGMessageEffectsPending == nil)
            TGMessageEffectsPending = [[NSMutableDictionary alloc] init];
        if (effectId != 0)
            TGMessageEffectsPending[@(peerId)] = @(effectId);
        else
            [TGMessageEffectsPending removeObjectForKey:@(peerId)];
    }
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGMessageEffectsPendingDidChangeNotification object:nil userInfo:@{@"peerId": @(peerId)}];
    });
}

+ (int64_t)takePendingEffectIdForPeerId:(int64_t)peerId
{
    int64_t effectId = [self pendingEffectIdForPeerId:peerId];
    if (effectId != 0)
        [self setPendingEffectId:0 forPeerId:peerId];
    return effectId;
}

+ (void)loadPlayedIfNeeded
{
    if (TGMessageEffectsPlayed != nil)
        return;
    NSArray *stored = [[NSArray alloc] initWithContentsOfFile:[self playedPath]];
    TGMessageEffectsPlayedOrder = [[NSMutableArray alloc] init];
    TGMessageEffectsPlayed = [[NSMutableSet alloc] init];
    for (id key in stored)
    {
        if (![key isKindOfClass:[NSString class]] || [TGMessageEffectsPlayed containsObject:key])
            continue;
        [TGMessageEffectsPlayedOrder addObject:key];
        [TGMessageEffectsPlayed addObject:key];
    }
}

+ (void)markPlayed:(NSString *)key
{
    [self loadPlayedIfNeeded];
    if ([TGMessageEffectsPlayed containsObject:key])
        return;
    [TGMessageEffectsPlayedOrder addObject:key];
    [TGMessageEffectsPlayed addObject:key];
    while (TGMessageEffectsPlayedOrder.count > TGMessageEffectsPlayedLimit)
    {
        [TGMessageEffectsPlayed removeObject:TGMessageEffectsPlayedOrder[0]];
        [TGMessageEffectsPlayedOrder removeObjectAtIndex:0];
    }
    [TGMessageEffectsPlayedOrder writeToFile:[self playedPath] atomically:true];
}

+ (NSString *)stickerEffectFilePath:(TGMessageEffect *)effect
{
    NSString *stickerPath = [TGAnimatedStickerView filePathForDocument:effect.sticker];
    if (stickerPath.length == 0)
        return nil;
    return [[stickerPath stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"effect.tgs"];
}

+ (void)fetchStickerEffect:(TGMessageEffect *)effect path:(NSString *)path completion:(void (^)(bool success))completion
{
    if (TGMessageEffectsFileFetches == nil)
        TGMessageEffectsFileFetches = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *fetch = TGMessageEffectsFileFetches[path];
    if (fetch != nil)
    {
        [(NSMutableArray *)fetch[@"completions"] addObject:[completion copy]];
        return;
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:true attributes:nil error:NULL];
    TGMediaPreviewTask *task = [[TGMediaPreviewTask alloc] init];
    fetch = [[NSMutableDictionary alloc] init];
    fetch[@"task"] = task;
    fetch[@"completions"] = [[NSMutableArray alloc] initWithObjects:[completion copy], nil];
    TGMessageEffectsFileFetches[path] = fetch;
    [task executeMultipartWithImageUri:effect.stickerEffectUri identifier:effect.sticker.documentId originInfo:effect.sticker.originInfo targetFilePath:path progress:nil completion:^(bool success)
    {
        TGDispatchOnMainThread(^
        {
            NSArray *completions = TGMessageEffectsFileFetches[path][@"completions"];
            [TGMessageEffectsFileFetches removeObjectForKey:path];
            bool available = success && [[NSFileManager defaultManager] fileExistsAtPath:path];
            for (void (^block)(bool) in completions)
                block(available);
        });
    }];
}

+ (void)cancelEffectsFromView:(UIView *)view
{
    if (view == nil)
        return;
    for (TGMessageEffectOverlayView *overlayView in [TGMessageEffectsActiveOverlays copy])
    {
        if ([overlayView tracksView:view])
            [overlayView finish];
    }
}

+ (bool)playEffectWithId:(int64_t)effectId fromView:(UIView *)view mirrored:(bool)mirrored
{
    TGMessageEffect *effect = [self effectWithId:effectId];
    if (effect == nil || (effect.animation == nil && effect.stickerEffectUri.length == 0))
        return false;
    UIView *hostView = TGMessageEffectsHostView(view);
    if (hostView == nil || view.window == nil)
        return false;
    if (TGMessageEffectsActiveOverlays == nil)
        TGMessageEffectsActiveOverlays = [[NSMutableArray alloc] init];
    if (TGMessageEffectsActiveOverlays.count >= TGMessageEffectsConcurrentLimit)
        return false;
    NSString *stickerEffectPath = effect.animation == nil ? [self stickerEffectFilePath:effect] : nil;
    if (effect.animation == nil && stickerEffectPath == nil)
        return false;
    
    TGMessageEffectOverlayView *overlayView = [[TGMessageEffectOverlayView alloc] initWithAnchorView:view mirrored:mirrored];
    overlayView.onFinish = ^(TGMessageEffectOverlayView *finishedView)
    {
        [TGMessageEffectsActiveOverlays removeObjectIdenticalTo:finishedView];
    };
    [TGMessageEffectsActiveOverlays addObject:overlayView];
    [hostView addSubview:overlayView];
    
    if (effect.animation != nil)
        [overlayView playDocument:effect.animation];
    else
    {
        NSString *key = [[NSString alloc] initWithFormat:@"fx%lld", (long long)effect.effectId];
        if ([[NSFileManager defaultManager] fileExistsAtPath:stickerEffectPath])
            [overlayView playFilePath:stickerEffectPath key:key];
        else
        {
            __weak TGMessageEffectOverlayView *weakOverlayView = overlayView;
            [self fetchStickerEffect:effect path:stickerEffectPath completion:^(bool success)
            {
                __strong TGMessageEffectOverlayView *strongOverlayView = weakOverlayView;
                if (success)
                    [strongOverlayView playFilePath:stickerEffectPath key:key];
                else
                    [strongOverlayView finish];
            }];
        }
    }
    return true;
}

+ (void)playAutomaticallyForMessageId:(int32_t)messageId peerId:(int64_t)peerId effectId:(int64_t)effectId fromView:(UIView *)view mirrored:(bool)mirrored
{
    if (effectId == 0 || view == nil || [TGOnegramPowerSaving restricts:TGOnegramPowerSavingOptionEffects])
        return;
    NSString *key = [[NSString alloc] initWithFormat:@"%lld_%d", (long long)peerId, (int)messageId];
    [self loadPlayedIfNeeded];
    if ([TGMessageEffectsPlayed containsObject:key])
        return;
    __weak UIView *weakView = view;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong UIView *strongView = weakView;
        if (strongView == nil || strongView.window == nil)
            return;
        if ([TGMessageEffects playEffectWithId:effectId fromView:strongView mirrored:mirrored])
            [TGMessageEffects markPlayed:key];
    });
}

@end
