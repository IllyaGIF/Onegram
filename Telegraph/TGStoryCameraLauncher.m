#import "TGStoryCameraLauncher.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
#import <AVFoundation/AVFoundation.h>
#endif

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGLegacyComponentsContext.h"
#import "TGStoryCameraController.h"
#import "TGStoryComposerController.h"

static const CGFloat TGStoryCameraLauncherPhotoSide = 1920.0f;
static const NSTimeInterval TGStoryCameraLauncherVideoDuration = 60.0;

@implementation TGStoryCameraLauncher

+ (bool)canPresentModernCamera
{
    if (![PGCamera cameraAvailable] || [TGCameraController useLegacyCamera])
        return false;
    return !TGAppDelegateInstance.rootController.isSplitView;
}

+ (bool)canPresentCaptureCamera
{
#if defined(ONEGRAM_ARMV6)
    return false;
#else
    return [TGStoryCameraController isAvailable] && !TGAppDelegateInstance.rootController.isSplitView;
#endif
}

+ (bool)canPresentCamera
{
    return [self canPresentModernCamera] || [self canPresentCaptureCamera];
}

+ (bool)canPresentAssetPicker
{
#if defined(ONEGRAM_ARMV6)
    return false;
#else
    return true;
#endif
}

+ (void)presentCameraFromController:(UIViewController *)controller completion:(void (^)(TGStoryComposerController *composer))completion
{
    if (controller == nil)
        return;
    if (![[[LegacyComponentsGlobals provider] accessChecker] checkCameraAuthorizationStatusForIntent:TGCameraAccessIntentDefault alertDismissCompletion:nil])
        return;

    if ([self canPresentModernCamera])
        [self presentModernCameraFromController:controller completion:completion];
    else if ([self canPresentCaptureCamera])
        [self presentCaptureCameraFromController:controller completion:completion];
}

+ (void)presentModernCameraFromController:(UIViewController *)controller completion:(void (^)(TGStoryComposerController *composer))completion
{
    bool saveCapturedMedia = TGAppDelegateInstance.saveCapturedMedia;
    TGCameraController *cameraController = [[TGCameraController alloc] initWithContext:[TGLegacyComponentsContext shared] saveEditedPhotos:TGAppDelegateInstance.saveEditedPhotos saveCapturedMedia:saveCapturedMedia];
    cameraController.isImportant = true;
    cameraController.shouldStoreCapturedAssets = saveCapturedMedia;
    cameraController.allowCaptions = false;
    cameraController.allowCaptionEntities = false;
    cameraController.allowGrouping = false;
    cameraController.inhibitMultipleCapture = true;
    cameraController.inhibitMute = true;
    cameraController.hasTimer = false;
    cameraController.maximumVideoDuration = TGStoryCameraLauncherVideoDuration;

    __block bool dismissed = false;
    __block void (^pendingAction)(void) = nil;
    void (^performPendingAction)(void) = ^
    {
        if (!dismissed || pendingAction == nil)
            return;
        void (^action)(void) = pendingAction;
        pendingAction = nil;
        action();
    };
    cameraController.customDismissBlock = ^
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            dismissed = true;
            performPendingAction();
        });
    };

    __weak UIViewController *weakController = controller;
    __weak TGCameraController *weakCameraController = cameraController;
    cameraController.galleryPressed = ^
    {
        __strong TGCameraController *strongCameraController = weakCameraController;
        if (strongCameraController == nil || pendingAction != nil)
            return;
        pendingAction = ^
        {
            __strong UIViewController *strongController = weakController;
            if (strongController != nil)
                [TGStoryCameraLauncher presentAssetPickerFromController:strongController completion:completion];
        };
        [strongCameraController beginTransitionOutWithVelocity:0.0f];
    };
    cameraController.finishedWithResults = ^(__unused TGOverlayController *resultController, TGMediaSelectionContext *selectionContext, TGMediaEditingContext *editingContext, id<TGMediaSelectableItem> currentItem)
    {
        NSArray *signals = [TGCameraController resultSignalsForSelectionContext:selectionContext editingContext:editingContext currentItem:currentItem storeAssets:saveCapturedMedia saveEditedPhotos:TGAppDelegateInstance.saveEditedPhotos descriptionGenerator:^id(id item, __unused NSString *caption, __unused NSArray *entities, __unused NSString *hash)
        {
            return item;
        }];
        [TGStoryCameraLauncher resolveResultSignals:signals completion:^(TGStoryComposerController *composer)
        {
            pendingAction = ^
            {
                if (completion != nil)
                    completion(composer);
            };
            performPendingAction();
        }];
    };

    TGViewController *parentController = [controller isKindOfClass:[TGViewController class]] ? (TGViewController *)controller : TGAppDelegateInstance.rootController;
    TGCameraControllerWindow *controllerWindow = [[TGCameraControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:parentController contentController:cameraController];
    controllerWindow.hidden = false;

    CGSize screenSize = TGScreenSize();
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPhone)
        controllerWindow.frame = CGRectMake(0.0f, 0.0f, screenSize.width, screenSize.height);

    [cameraController beginTransitionInFromRect:CGRectMake(0.0f, screenSize.height, screenSize.width, screenSize.height)];
}

+ (void)presentCaptureCameraFromController:(UIViewController *)controller completion:(void (^)(TGStoryComposerController *composer))completion
{
#if !defined(ONEGRAM_ARMV6)
    bool saveCapturedMedia = TGAppDelegateInstance.saveCapturedMedia;
    TGStoryCameraController *cameraController = [[TGStoryCameraController alloc] init];
    cameraController.maximumVideoDuration = TGStoryCameraLauncherVideoDuration;

    __weak UIViewController *weakController = controller;
    __weak TGStoryCameraController *weakCameraController = cameraController;
    void (^finish)(TGStoryComposerController *) = ^(TGStoryComposerController *composer)
    {
        __strong UIViewController *strongController = weakController;
        if (strongController == nil)
            return;
        [TGStoryCameraLauncher dismissControllersPresentedFromController:strongController completion:^
        {
            if (completion != nil && composer != nil)
                completion(composer);
        }];
    };
    cameraController.cancelPressed = ^
    {
        finish(nil);
    };
    cameraController.galleryPressed = ^
    {
        __strong TGStoryCameraController *strongCameraController = weakCameraController;
        __strong UIViewController *strongController = weakController;
        if (strongCameraController != nil && strongController != nil)
            [TGStoryCameraLauncher presentAssetPickerFromController:strongCameraController rootController:strongController completion:completion];
    };
    cameraController.finishedWithImage = ^(UIImage *image)
    {
        if (saveCapturedMedia)
            [[[TGMediaAssetsLibrary sharedLibrary] saveAssetWithImage:image] startWithNext:nil];
        finish([[TGStoryComposerController alloc] initWithImage:image]);
    };
    cameraController.finishedWithVideoURL = ^(NSURL *videoURL)
    {
        if (saveCapturedMedia)
            [[[TGMediaAssetsLibrary sharedLibrary] saveAssetWithVideoAtUrl:videoURL] startWithNext:nil];
        finish([[TGStoryComposerController alloc] initWithVideoPath:videoURL.path previewImage:nil]);
    };

    if (iosMajorVersion() <= 4)
        [controller presentModalViewController:cameraController animated:true];
    else
        [controller presentViewController:cameraController animated:true completion:nil];
#endif
}

+ (void)presentAssetPickerFromController:(UIViewController *)controller completion:(void (^)(TGStoryComposerController *composer))completion
{
    [self presentAssetPickerFromController:controller rootController:controller completion:completion];
}

+ (void)presentAssetPickerFromController:(UIViewController *)controller rootController:(UIViewController *)rootController completion:(void (^)(TGStoryComposerController *composer))completion
{
    if (controller == nil || rootController == nil || ![self canPresentAssetPicker])
        return;
    if (![[[LegacyComponentsGlobals provider] accessChecker] checkPhotoAuthorizationStatusForIntent:TGPhotoAccessIntentRead alertDismissCompletion:nil])
        return;

    __weak UIViewController *weakController = controller;
    __weak UIViewController *weakRootController = rootController;
    void (^showPicker)(TGMediaAssetGroup *) = ^(TGMediaAssetGroup *group)
    {
        __strong UIViewController *strongController = weakController;
        if (strongController == nil)
            return;

        TGMediaAssetsController *assetsController = [TGMediaAssetsController controllerWithContext:[TGLegacyComponentsContext shared] assetGroup:group intent:TGMediaAssetsControllerSendMediaIntent recipientName:nil saveEditedPhotos:TGAppDelegateInstance.saveEditedPhotos allowGrouping:false inhibitSelection:true];
        assetsController.captionsEnabled = false;
        assetsController.allowCaptionEntities = false;
        assetsController.hasTimer = false;
        assetsController.inhibitMute = true;
        assetsController.shouldStoreAssets = false;
        assetsController.localMediaCacheEnabled = false;

        assetsController.dismissalBlock = ^
        {
            __strong UIViewController *strongController = weakController;
            if (strongController != nil)
                [TGStoryCameraLauncher dismissControllersPresentedFromController:strongController completion:nil];
        };
        assetsController.descriptionGenerator = ^NSDictionary *(id result, __unused NSString *caption, __unused NSArray *entities, __unused NSString *hash)
        {
            return [result isKindOfClass:[NSDictionary class]] ? result : nil;
        };
        assetsController.completionBlock = ^(NSArray *signals)
        {
            [TGStoryCameraLauncher resolveResultSignals:signals completion:^(TGStoryComposerController *composer)
            {
                __strong UIViewController *strongRootController = weakRootController;
                if (strongRootController == nil)
                    return;
                [TGStoryCameraLauncher dismissControllersPresentedFromController:strongRootController completion:^
                {
                    if (completion != nil)
                        completion(composer);
                }];
            }];
        };
        if (TGIsPad())
        {
            assetsController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
            assetsController.modalPresentationStyle = UIModalPresentationFormSheet;
        }
        if (iosMajorVersion() <= 4)
            [strongController presentModalViewController:assetsController animated:true];
        else
            [strongController presentViewController:assetsController animated:true completion:nil];
    };

    if ([TGMediaAssetsLibrary authorizationStatus] == TGMediaLibraryAuthorizationStatusNotDetermined)
    {
        [TGMediaAssetsLibrary requestAuthorizationForAssetType:TGMediaAssetAnyType completion:^(__unused TGMediaLibraryAuthorizationStatus status, TGMediaAssetGroup *cameraRollGroup)
        {
            TGDispatchOnMainThread(^
            {
                if ([[[LegacyComponentsGlobals provider] accessChecker] checkPhotoAuthorizationStatusForIntent:TGPhotoAccessIntentRead alertDismissCompletion:nil])
                    showPicker(cameraRollGroup);
            });
        }];
    }
    else
        showPicker(nil);
}

+ (void)dismissControllersPresentedFromController:(UIViewController *)controller completion:(void (^)(void))completion
{
    if (iosMajorVersion() <= 4)
    {
        [controller dismissModalViewControllerAnimated:true];
        if (completion != nil)
            TGDispatchAfter(0.5, dispatch_get_main_queue(), completion);
    }
    else
        [controller dismissViewControllerAnimated:true completion:completion];
}

+ (void)resolveResultSignals:(NSArray *)signals completion:(void (^)(TGStoryComposerController *composer))completion
{
    if (signals.count == 0)
        return;

    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];

    SSignal *mediaSignal = [[[(SSignal *)[signals objectAtIndex:0] take:1] mapToSignal:^SSignal *(id description)
    {
        if (![description isKindOfClass:[NSDictionary class]])
            return [SSignal fail:nil];
        return [TGStoryCameraLauncher mediaSignalForDescription:description];
    }] take:1];

    __block bool resolved = false;
    void (^fail)(void) = ^
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramStories.MediaFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    };
    [[mediaSignal deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *media)
    {
        resolved = true;
        TGStoryComposerController *composer = [TGStoryCameraLauncher composerForMedia:media];
        if (composer == nil)
        {
            fail();
            return;
        }
        [progressWindow dismiss:true];
        if (completion != nil)
            completion(composer);
    } error:^(__unused id error)
    {
        resolved = true;
        fail();
    } completed:^
    {
        if (!resolved)
            fail();
    }];
}

+ (SSignal *)mediaSignalForDescription:(NSDictionary *)description
{
    NSString *type = description[@"type"];
    UIImage *previewImage = description[@"previewImage"];
    NSArray *stickers = description[@"stickers"];

    if ([type isEqualToString:@"editedPhoto"])
    {
        UIImage *image = description[@"image"];
        if (image == nil)
            return [SSignal fail:nil];
        NSMutableDictionary *media = [[NSMutableDictionary alloc] init];
        media[@"image"] = image;
        if (stickers != nil)
            media[@"stickers"] = stickers;
        return [SSignal single:media];
    }
    else if ([type isEqualToString:@"cloudPhoto"])
    {
        TGMediaAsset *asset = description[@"asset"];
        if (asset == nil)
            return [SSignal fail:nil];
        CGSize size = CGSizeMake(TGStoryCameraLauncherPhotoSide, TGStoryCameraLauncherPhotoSide);
        SSignal *imageSignal = [[TGMediaAssetImageSignals imageForAsset:asset imageType:TGMediaAssetImageTypeScreen size:size allowNetworkAccess:false] catch:^SSignal *(__unused id error)
        {
            return [TGMediaAssetImageSignals imageForAsset:asset imageType:TGMediaAssetImageTypeScreen size:size allowNetworkAccess:true];
        }];
        return [[[imageSignal filter:^bool(id value)
        {
            return [value isKindOfClass:[UIImage class]] && !((UIImage *)value).degraded;
        }] take:1] map:^id(UIImage *image)
        {
            return @{@"image": image};
        }];
    }
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    else if ([type isEqualToString:@"cameraVideo"])
    {
        NSURL *url = description[@"url"];
        if (url == nil)
            return [SSignal fail:nil];
        NSMutableDictionary *media = [[NSMutableDictionary alloc] init];
        media[@"videoAsset"] = [[AVURLAsset alloc] initWithURL:url options:nil];
        if (description[@"adjustments"] != nil)
            media[@"adjustments"] = description[@"adjustments"];
        if (previewImage != nil)
            media[@"previewImage"] = previewImage;
        if (stickers != nil)
            media[@"stickers"] = stickers;
        return [SSignal single:media];
    }
    else if ([type isEqualToString:@"video"])
    {
        TGMediaAsset *asset = description[@"asset"];
        if (asset == nil)
            return [SSignal fail:nil];
        id adjustments = description[@"adjustments"];
        return [[[[TGMediaAssetImageSignals avAssetForVideoAsset:asset allowNetworkAccess:true] filter:^bool(id value)
        {
            return [value isKindOfClass:[AVAsset class]];
        }] take:1] map:^id(AVAsset *videoAsset)
        {
            NSMutableDictionary *media = [[NSMutableDictionary alloc] init];
            media[@"videoAsset"] = videoAsset;
            if (adjustments != nil)
                media[@"adjustments"] = adjustments;
            if (previewImage != nil)
                media[@"previewImage"] = previewImage;
            if (stickers != nil)
                media[@"stickers"] = stickers;
            return media;
        }];
    }
#endif
    else if ([type isEqualToString:@"file"])
    {
        NSURL *url = description[@"tempFileUrl"];
        if (url == nil)
            return [SSignal fail:nil];
        if ([description[@"mimeType"] hasPrefix:@"video/"])
        {
            NSMutableDictionary *media = [[NSMutableDictionary alloc] init];
            media[@"videoPath"] = url.path;
            if (previewImage != nil)
                media[@"previewImage"] = previewImage;
            return [SSignal single:media];
        }
        UIImage *image = [[UIImage alloc] initWithContentsOfFile:url.path];
        if (image == nil)
            return [SSignal fail:nil];
        return [SSignal single:@{@"image": image}];
    }
    return [SSignal fail:nil];
}

+ (TGStoryComposerController *)composerForMedia:(NSDictionary *)media
{
    TGStoryComposerController *composer = nil;
    if (media[@"image"] != nil)
        composer = [[TGStoryComposerController alloc] initWithImage:media[@"image"]];
    else if (media[@"videoAsset"] != nil)
        composer = [[TGStoryComposerController alloc] initWithVideoAsset:media[@"videoAsset"] adjustments:media[@"adjustments"] previewImage:media[@"previewImage"]];
    else if (media[@"videoPath"] != nil)
        composer = [[TGStoryComposerController alloc] initWithVideoPath:media[@"videoPath"] previewImage:media[@"previewImage"]];
    composer.stickers = media[@"stickers"];
    return composer;
}

@end
