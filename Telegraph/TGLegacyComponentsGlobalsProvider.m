#import "TGLegacyComponentsGlobalsProvider.h"

#import "TGAccessChecker.h"

#import "TGAppDelegate.h"
#import "TGApplication.h"
#import "TGTelegraph.h"
#import "TGAudioSessionManager.h"
#import "TGOnegramSettings.h"
#import "TGAudioPlayer.h"
#import "../submodules/LegacyComponents/LegacyComponents/ASQueue.h"

#import "TGStickersSignals.h"
#import "TGMaskStickersSignals.h"
#import "TGRecentMaskStickersSignal.h"

#import "TGWallpaperManager.h"

#import "TGSharedPhotoSignals.h"
#import "TGSharedMediaUtils.h"

#import "TGRemoteHttpLocationSignal.h"
#import "TGOpenStreetMapTileStore.h"

#import "TGEmbedPIPController.h"

#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"
#import "TGMaterialDesign.h"
#import "TGMaterialMainTabBar.h"
#import "TGMainTabsController.h"
#import "TGCurrentMainTabBar.h"
#import "TGCurrentNavigationBarDecorator.h"
#import "TGCurrentStyle.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialNavigationBarDecorator.h"
#endif
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGNavigationAppearance.h"

#import "../submodules/MtProtoKit/MTProtoKit/AFHTTPRequestOperation.h"

@interface AFHTTPRequestOperation (TG) <LegacyHTTPRequestOperation>

@end

@implementation AFHTTPRequestOperation (TG)

@dynamic outputStream;

@end

static __strong NSTimer *userInteractionEnableTimer = nil;
static bool userInteractionIgnoredByProvider = false;

@interface OGCurrentGlassView (TGLegacyComponents) <TGCurrentGlassSurface>

@end

@implementation OGCurrentGlassView (TGLegacyComponents)

@dynamic cornerRadius;

@end

@implementation TGLegacyComponentsGlobalsProvider

- (TGLocalization *)effectiveLocalization {
    return effectiveLocalization();
}

- (void)log:(NSString *)string {
}

- (UIViewController *)rootController {
    return TGAppDelegateInstance.rootController;
}

- (NSArray *)applicationWindows {
    return [[UIApplication sharedApplication] windows];
}

- (UIWindow *)applicationStatusBarWindow {
    if (iosMajorVersion() >= 13)
        return nil;
    
    static SEL selector = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *str1 = @"rs`str";
        NSString *str2 = @"A`qVhmcnv";
        
        selector = NSSelectorFromString([[NSString alloc] initWithFormat:@"%@%@", TGEncodeText(str1, 1), TGEncodeText(str2, 1)]);
    });
    
    if ([[UIApplication sharedApplication] respondsToSelector:selector]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        UIWindow *window = [[UIApplication sharedApplication] performSelector:selector];
#pragma clang diagnostic pop
        return window;
    }
    return nil;
}

- (UIWindow *)applicationKeyboardWindow {
    static Class keyboardWindowClass = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (iosMajorVersion() >= 9) {
            keyboardWindowClass = NSClassFromString(TGEncodeText(@"VJSfnpufLfzcpbseXjoepx", -1));
        } else {
            keyboardWindowClass = NSClassFromString(TGEncodeText(@"VJUfyuFggfdutXjoepx", -1));
        }
    });
    
    for (UIWindow *window in [[UIApplication sharedApplication] windows])
    {
        if ([[window class] isEqual:keyboardWindowClass])
            return window;
    }
    
    return nil;
}

- (UIApplication *)applicationInstance {
    return [UIApplication sharedApplication];
}

- (UIInterfaceOrientation)applicationStatusBarOrientation {
    return [[UIApplication sharedApplication] statusBarOrientation];
}

- (CGRect)statusBarFrame {
    return [[UIApplication sharedApplication] statusBarFrame];
}

- (bool)isStatusBarHidden {
    return [[UIApplication sharedApplication] isStatusBarHidden];
}

- (void)setStatusBarHidden:(BOOL)hidden withAnimation:(UIStatusBarAnimation)animation {
    OGPlatformSetStatusBarHidden([UIApplication sharedApplication], hidden, animation);
}

- (UIStatusBarStyle)statusBarStyle {
    return [[UIApplication sharedApplication] statusBarStyle];
}

- (void)setStatusBarStyle:(UIStatusBarStyle)statusBarStyle animated:(BOOL)animated {
    [[UIApplication sharedApplication] setStatusBarStyle:statusBarStyle animated:animated];
}

- (void)forceStatusBarAppearanceUpdate {
    static void (*methodImpl)(id, SEL) = NULL;
    static dispatch_once_t onceToken;
    static SEL methodSelector = NULL;
    dispatch_once(&onceToken, ^
    {
        methodImpl = (void (*)(id, SEL))freedomImpl([UIApplication sharedApplication], 0xa7a8dd8a, NULL);
    });
    
    if (methodImpl != NULL)
        methodImpl([UIApplication sharedApplication], methodSelector);
}

- (void)disableUserInteractionFor:(NSTimeInterval)timeInterval
{
    if (userInteractionEnableTimer != nil)
    {
        [userInteractionEnableTimer invalidate];
        userInteractionEnableTimer = nil;
    }

    if (userInteractionIgnoredByProvider)
    {
        [[UIApplication sharedApplication] endIgnoringInteractionEvents];
        userInteractionIgnoredByProvider = false;
    }
    
    [[UIApplication sharedApplication] beginIgnoringInteractionEvents];
    userInteractionIgnoredByProvider = true;
    
    userInteractionEnableTimer = [[NSTimer alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:timeInterval] interval:0 target:self selector:@selector(userInteractionEnableTimerEvent) userInfo:nil repeats:false];
    [[NSRunLoop mainRunLoop] addTimer:userInteractionEnableTimer forMode:NSRunLoopCommonModes];
}

- (void)setIdleTimerDisabled:(bool)value {
    [[UIApplication sharedApplication] setIdleTimerDisabled:value];
}

- (void)userInteractionEnableTimerEvent
{
    if (userInteractionIgnoredByProvider)
    {
        [[UIApplication sharedApplication] endIgnoringInteractionEvents];
        userInteractionIgnoredByProvider = false;
    }
    
    userInteractionEnableTimer = nil;
}

- (void)pauseMusicPlayback {
    [TGTelegraphInstance.musicPlayer controlPause];
}

- (NSString *)dataStoragePath {
    return [TGAppDelegate documentsPath];
}

- (NSString *)dataCachePath {
    return [TGAppDelegate cachePath];
}

- (id<LegacyComponentsAccessChecker>)accessChecker {
    static TGAccessChecker *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[TGAccessChecker alloc] init];
    });
    return instance;
}

- (id<SDisposable>)requestAudioSession:(TGAudioSessionType)type interrupted:(void (^)())interrupted {
    return [[TGAudioSessionManager instance] requestSessionWithType:type interrupted:interrupted];
}

- (id<SDisposable>)requestRecordingAudioSession:(TGAudioSessionType)type interrupted:(void (^)())interrupted {
    if ([TGOnegramSettings boolForKey:TGOnegramSettingPauseMusicOnRecording])
        return [self requestAudioSession:type interrupted:interrupted];
    return [[TGAudioSessionManager instance] requestRecordingSessionMixedWithMusic:type interrupted:interrupted];
}

- (void)prepareAudioForVideoCapture:(void (^)(void))completion {
    void (^releaseSession)(void) = ^{
        if ([TGOnegramSettings boolForKey:TGOnegramSettingPauseMusicOnRecording])
            [[TGAudioSessionManager instance] cancelCurrentSession];
        [[TGAudioPlayer _playerQueue] dispatchOnQueue:^{
            if (completion != nil)
                completion();
        }];
    };
    if (TGTelegraphInstance.musicPlayer != nil)
        [TGTelegraphInstance.musicPlayer prepareForRecording:releaseSession];
    else
        releaseSession();
}

- (id<SDisposable>)suppressNotificationSoundsForCapture {
    return [[TGAudioSessionManager instance] suppressNotificationSounds];
}

- (SSignal *)stickerPacksSignal {
    return [TGStickersSignals stickerPacks];
}

- (SSignal *)maskStickerPacksSignal {
    return [TGMaskStickersSignals stickerPacks];
}

- (SSignal *)recentStickerMasksSignal {
    return [TGRecentMaskStickersSignal recentStickers];
}

- (TGWallpaperInfo *)currentWallpaperInfo {
    return [[TGWallpaperManager instance] currentWallpaperInfo];
}

- (UIImage *)currentWallpaperImage {
    return [[TGWallpaperManager instance] currentWallpaperImage];
}

- (bool)canOpenURL:(NSURL *)url {
    return [[UIApplication sharedApplication] canOpenURL:url];
}

- (void)openURL:(NSURL *)url {
    [[UIApplication sharedApplication] openURL:url];
}

- (void)openURLNative:(NSURL *)url {
    [(TGApplication *)[UIApplication sharedApplication] openURL:url forceNative:true];
}

- (SThreadPool *)sharedMediaImageProcessingThreadPool {
    return [TGSharedMediaUtils sharedMediaImageProcessingThreadPool];
}

- (TGMemoryImageCache *)sharedMediaMemoryImageCache {
    return [TGSharedMediaUtils sharedMediaMemoryImageCache];
}

- (SSignal *)squarePhotoThumbnail:(TGImageMediaAttachment *)imageAttachment ofSize:(CGSize)size threadPool:(SThreadPool *)threadPool memoryCache:(TGMemoryImageCache *)memoryCache pixelProcessingBlock:(void (^)(void *, int, int, int))pixelProcessingBlock downloadLargeImage:(bool)downloadLargeImage placeholder:(SSignal *)placeholder {
    return [TGSharedPhotoSignals squarePhotoThumbnail:imageAttachment ofSize:size threadPool:threadPool memoryCache:memoryCache pixelProcessingBlock:pixelProcessingBlock downloadLargeImage:downloadLargeImage placeholder:placeholder];
}

- (NSString *)localDocumentDirectoryForLocalDocumentId:(int64_t)localDocumentId version:(int32_t)version
{
    NSString *documentsDirectory = [TGAppDelegate documentsPath];
    NSString *filesDirectory = [documentsDirectory stringByAppendingPathComponent:@"files"];
    NSString *versionString = @"";
    if (version > 0) {
        versionString = [NSString stringWithFormat:@"-%d", version];
    }
    return [[filesDirectory stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"local%llx", localDocumentId]] stringByAppendingString:versionString];
}

- (NSString *)localDocumentDirectoryForDocumentId:(int64_t)documentId version:(int32_t)version
{
    NSString *documentsDirectory = [TGAppDelegate documentsPath];
    NSString *filesDirectory = [documentsDirectory stringByAppendingPathComponent:@"files"];
    NSString *versionString = @"";
    if (version > 0) {
        versionString = [NSString stringWithFormat:@"-%d", version];
    }
    return [[filesDirectory stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"%llx", documentId]]  stringByAppendingString:versionString];
}

- (SSignal *)jsonForHttpLocation:(NSString *)httpLocation {
    return [TGRemoteHttpLocationSignal jsonForHttpLocation:httpLocation];
}

- (SSignal *)dataForHttpLocation:(NSString *)httpLocation {
    return [TGRemoteHttpLocationSignal dataForHttpLocation:httpLocation];
}

- (bool)usesOpenStreetMap {
    return iosMajorVersion() < 7 && [TGOnegramSettings boolForKey:TGOnegramSettingOpenStreetMap];
}

- (UIImage *)cachedOpenStreetMapTileWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom {
    return [[TGOpenStreetMapTileStore instance] cachedTileWithX:x y:y zoom:zoom];
}

- (SSignal *)openStreetMapTileWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom {
    return [[TGOpenStreetMapTileStore instance] tileWithX:x y:y zoom:zoom];
}

- (NSOperation<LegacyHTTPRequestOperation> *)makeHTTPRequestOperationWithRequest:(NSURLRequest *)request {
    return [[AFHTTPRequestOperation alloc] initWithRequest:request];
}

- (void)pausePictureInPicturePlayback {
    [TGEmbedPIPController pausePictureInPicturePlayback];
}

- (void)resumePictureInPicturePlayback {
    [TGEmbedPIPController resumePictureInPicturePlayback];
}

- (void)maybeReleaseVolumeOverlay {
    [TGEmbedPIPController maybeReleaseVolumeOverlay];
}

- (TGNavigationBarPallete *)navigationBarPallete
{
    return TGPresentation.current.navigationBarPallete;
}

- (UIImage *)brandedIOS6NavigationBarBackgroundImageForSize:(CGSize)size overflow:(CGFloat)overflow variant:(TGNavigationBarBackgroundVariant)variant
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationBarImageForSize:size overflow:overflow];
    if ([TGPresentation classicTelegramStyle])
        return size.width < 1.0f || size.height < 1.0f ? nil : [TGPresentation.current.images classicNavigationBarImageForHeight:size.height overflow:overflow];
    if (variant == TGNavigationBarBackgroundVariantContacts)
        return [TGPresentation brandedIOS6ContactNavigationBarImageForSize:size overflow:overflow];
    return [TGPresentation brandedIOS6NavigationBarBackgroundImageForSize:size overflow:overflow gloss:variant == TGNavigationBarBackgroundVariantGloss];
}

- (UIImage *)brandedIOS6NavigationBarBackButtonImageForWidth:(CGFloat)width highlighted:(bool)highlighted
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationButtonImageBack:true highlighted:highlighted landscape:false];
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicTelegramNavigationBackButtonImageHighlighted:highlighted];
    return [TGPresentation brandedIOS6NavigationButtonImage:true highlighted:highlighted landscape:false width:width];
}

- (UIFont *)brandedIOS6NavigationBarTitleFont
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationTitleFont];
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicTelegramNavigationTitleFont];
    return [TGPresentation brandedIOS6NavigationTitleFont];
}

- (UIColor *)brandedIOS6NavigationBarTitleShadowColor
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationShadowColor];
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicTelegramNavigationTitleShadowColor];
    return [TGPresentation brandedIOS6NavigationTitleShadowColor];
}

- (UIFont *)brandedIOS6NavigationBarButtonFont
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationButtonFont];
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicTelegramBoldFontOfSize:12.0f];
    return [TGPresentation brandedIOS6NavigationButtonFont];
}

- (UIColor *)brandedIOS6NavigationBarButtonShadowColor
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationShadowColor];
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicTelegramNavigationButtonShadowColor];
    return [TGPresentation brandedIOS6NavigationButtonShadowColor];
}

- (UIColor *)brandedIOS6NavigationBarTintColor
{
    if ([TGPresentation glossyMessagesStyle])
        return iosMajorVersion() >= 7 ? [TGGlossyMessagesStyle navigationTextColor] : UIColorRGB(0x6d84a2);
    if ([TGPresentation classicTelegramStyle])
        return iosMajorVersion() >= 7 ? [UIColor whiteColor] : UIColorRGB(0x5f89ad);
    return [OGTheme brandedTheme].navigationAppearance.tintColor;
}

- (bool)brandedIOS6NavigationBarHidesBottomStripe
{
    if ([TGPresentation glossyMessagesStyle])
        return true;
    if ([TGPresentation classicTelegramStyle])
        return true;
    return [OGTheme brandedTheme].navigationAppearance.hidesBottomStripe;
}

- (UIColor *)brandedIOS6NavigationBarTitleColor
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationTextColor];
    if ([TGPresentation classicTelegramStyle])
        return [UIColor whiteColor];
    return [OGTheme brandedTheme].navigationAppearance.titleColor;
}

- (UIColor *)brandedIOS6NavigationBarButtonTitleColor
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle navigationTextColor];
    if ([TGPresentation classicTelegramStyle])
        return [UIColor whiteColor];
    return [OGTheme brandedTheme].navigationAppearance.buttonTitleColor;
}

- (UIImage *)brandedIOS6SearchBarBackgroundImageForSize:(CGSize)size
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle searchBarImageForSize:size];
    if ([TGPresentation classicTelegramStyle])
        return size.width < 1.0f || size.height < 1.0f ? nil : [TGPresentation.current.images classicSearchBarImageForHeight:size.height];
    return [TGPresentation brandedIOS6SearchBarBackgroundImageForSize:size];
}

- (UIImage *)brandedIOS6SearchBarFieldImageForSize:(CGSize)size
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle searchFieldImage];
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation.current.images classicSearchFieldImageForWidth:size.width];
    return [TGPresentation brandedIOS6SearchBarFieldImageForSize:size];
}

- (UIImage *)brandedIOS6SearchBarIconImage
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle searchIconImage];
    if ([TGPresentation classicTelegramStyle])
        return [TGPresentation classicIOS6ResourceImage:@"SearchBarIcon"];
    return [TGPresentation brandedIOS6SearchBarIconImage];
}

- (UIImage *)brandedIOS6SearchBarCancelImageHighlighted:(bool)highlighted
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle searchCancelImageHighlighted:highlighted];
    return [TGPresentation classicTelegramStyle] ? [TGPresentation.current.images classicSearchCancelImageHighlighted:highlighted] : nil;
}

- (UIOffset)brandedIOS6SearchBarIconOffset
{
    if ([TGPresentation glossyMessagesStyle])
        return UIOffsetMake(8.0f, 0.0f);
    if ([TGPresentation classicTelegramStyle])
        return UIOffsetMake(8.0f, 0.0f);
    return [TGPresentation brandedIOS6SearchBarIconOffset];
}

- (UIOffset)brandedIOS6SearchBarPlaceholderOffset
{
    if ([TGPresentation glossyMessagesStyle])
        return UIOffsetMake(28.0f, 0.0f);
    if ([TGPresentation classicTelegramStyle])
        return UIOffsetMake(28.0f, 0.0f);
    return [TGPresentation brandedIOS6SearchBarPlaceholderOffset];
}

- (TGMenuSheetPallete *)menuSheetPallete
{
    return TGPresentation.current.menuSheetPallete;
}

- (bool)prefersSystemActionSheets
{
    return [TGPresentation interfaceStyle] == TGInterfaceStyleClassic;
}

- (bool)prefersMaterialInterface
{
    return [TGPresentation materialStyle];
}

- (bool)providesBarArtwork
{
    return [TGPresentation glossyMessagesStyle] || [TGPresentation classicTelegramStyle];
}

- (UIImage *)checkButtonImageSelected:(bool)selected
{
    if (![TGPresentation classicTelegramStyle])
        return nil;
    return [TGPresentation classicIOS6ResourceImage:selected ? @"Contact_Checked" : @"Contact_Check"];
}

- (bool)prefersMaterialProgress
{
    return [TGMaterialDesign loadingEnabled];
}

- (bool)prefersCurrentInterface
{
    return [TGPresentation currentStyle];
}

- (UIView<TGCurrentGlassSurface> *)makeCurrentGlassView
{
    return [[OGCurrentGlassView alloc] init];
}

- (void)configureCurrentGlassView:(UIView<TGCurrentGlassSurface> *)glassView dark:(bool)dark
{
    if ([glassView isKindOfClass:[OGCurrentGlassView class]])
        [TGCurrentStyle configureGlassView:(OGCurrentGlassView *)glassView dark:dark];
}

- (CGFloat)tabBarHeightForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset landscape:(bool)landscape
{
    if ([TGMaterialDesign navigationBarEnabled])
        return [TGMaterialMainTabBar barHeight] + [TGMainTabsController accessoryBottomInset];
    if (![TGPresentation currentStyle])
        return [TGMainTabsController tabBarHeightForLandscape:landscape] + [TGMainTabsController accessoryBottomInset];
    CGSize orientedSize = containerSize;
    if ((landscape && orientedSize.width < orientedSize.height) || (!landscape && orientedSize.width > orientedSize.height))
        orientedSize = CGSizeMake(orientedSize.height, orientedSize.width);
    return [TGCurrentMainTabBar contentInsetForContainerSize:orientedSize safeAreaInset:safeAreaInset] + [TGMainTabsController accessoryBottomInset];
}

- (id<TGNavigationBarDecorator>)navigationBarDecoratorForNavigationBar:(TGNavigationBar *)__unused navigationBar
{
#if ONEGRAM_MATERIAL
    if ([TGPresentation materialStyle])
        return [[TGMaterialNavigationBarDecorator alloc] init];
#endif
    if (![TGPresentation currentStyle])
        return nil;
    return [[TGCurrentNavigationBarDecorator alloc] init];
}

- (TGMediaAssetsPallete *)mediaAssetsPallete
{
    return TGPresentation.current.mediaAssetsPallete;
}

- (TGImageBorderPallete *)imageBorderPallete
{
    return TGPresentation.current.imageBorderPallete;
}

- (TGCheckButtonPallete *)checkButtonPallete
{
    return TGPresentation.current.checkButtonPallete;
}

@end
