#import "TGOnegramChatWallpapers.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponentsGlobals.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAssetsController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAssetsLibrary.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAssetImageSignals.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGTelegraph.h"
#import "TGLegacyComponentsContext.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGOwnGradientWallpaper.h"
#import "TGGradientWallpaperController.h"

NSString *const TGOnegramChatWallpaperDidChangeNotification = @"TGOnegramChatWallpaperDidChangeNotification";

@implementation TGOnegramChatWallpapers

+ (NSMutableDictionary *)cache
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    if (cache.count > 4)
        [cache removeAllObjects];
    return cache;
}

+ (NSString *)directory
{
    NSString *documents = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, true) firstObject];
    return [documents stringByAppendingPathComponent:@"onegram-chat-wallpapers"];
}

+ (NSString *)pathForPeerId:(int64_t)peerId
{
    return [[self directory] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"%lld_%lld.jpg", (long long)TGTelegraphInstance.clientUserId, (long long)peerId]];
}

+ (bool)hasImageForPeerId:(int64_t)peerId
{
    return peerId != 0 && [[NSFileManager defaultManager] fileExistsAtPath:[self pathForPeerId:peerId]];
}

+ (UIImage *)imageForPeerId:(int64_t)peerId
{
    if (peerId == 0)
        return nil;
    NSString *path = [self pathForPeerId:peerId];
    UIImage *image = [[self cache] objectForKey:path];
    if (image != nil)
        return image;
    if (![[NSFileManager defaultManager] fileExistsAtPath:path])
        return nil;
    image = [[UIImage alloc] initWithContentsOfFile:path];
    if (image != nil)
        [[self cache] setObject:image forKey:path];
    return image;
}

+ (UIImage *)scaledImage:(UIImage *)image
{
    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)] ? [UIScreen mainScreen].scale : 1.0f;
    CGFloat maxSide = MAX(screenSize.width, screenSize.height) * scale;
    CGSize size = image.size;
    CGFloat factor = MIN(1.0f, maxSide / MAX(1.0f, MAX(size.width, size.height)));
    CGSize targetSize = CGSizeMake(CGFloor(size.width * factor), CGFloor(size.height * factor));
    UIGraphicsBeginImageContext(targetSize);
    [image drawInRect:CGRectMake(0.0f, 0.0f, targetSize.width, targetSize.height)];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

+ (bool)setImage:(UIImage *)image forPeerId:(int64_t)peerId
{
    if (image == nil || peerId == 0)
        return false;
    NSError *error = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:[self directory] withIntermediateDirectories:true attributes:nil error:&error])
    {
        TGLog(@"[Onegram] chat wallpaper directory failed: %@", error);
        return false;
    }
    UIImage *scaled = [self scaledImage:image];
    NSData *data = UIImageJPEGRepresentation(scaled, 0.85f);
    NSString *path = [self pathForPeerId:peerId];
    if (data.length == 0 || ![data writeToFile:path atomically:true])
    {
        TGLog(@"[Onegram] chat wallpaper write failed: %@", error);
        return false;
    }
    [[self cache] setObject:scaled forKey:path];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramChatWallpaperDidChangeNotification object:nil userInfo:@{@"peerId": @(peerId)}];
    return true;
}

+ (void)removeImageForPeerId:(int64_t)peerId
{
    NSString *path = [self pathForPeerId:peerId];
    [[self cache] removeObjectForKey:path];
    NSError *error = nil;
    if ([[NSFileManager defaultManager] fileExistsAtPath:path] && ![[NSFileManager defaultManager] removeItemAtPath:path error:&error])
        TGLog(@"[Onegram] chat wallpaper remove failed: %@", error);
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramChatWallpaperDidChangeNotification object:nil userInfo:@{@"peerId": @(peerId)}];
}

+ (void)presentFailureAlert
{
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramChatWallpaper.Failed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

+ (void)loadImageForAsset:(TGMediaAsset *)asset completion:(void (^)(UIImage *image))completion
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    SSignal *imageSignal = [[[TGMediaAssetImageSignals imageForAsset:asset imageType:TGMediaAssetImageTypeFullSize size:CGSizeZero] filter:^bool(id value)
    {
        return [value isKindOfClass:[UIImage class]];
    }] takeLast];
    [[imageSignal deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
    {
        [progressWindow dismiss:true];
        completion(image);
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [self presentFailureAlert];
    } completed:^
    {
        [progressWindow dismiss:true];
    }];
}

+ (void)presentPhotoLibraryFromController:(UIViewController *)controller completion:(void (^)(UINavigationController *libraryController, UIImage *image))completion
{
    if (![[[LegacyComponentsGlobals provider] accessChecker] checkPhotoAuthorizationStatusForIntent:TGPhotoAccessIntentRead alertDismissCompletion:nil])
        return;
    
    __weak UIViewController *weakController = controller;
    void (^showLibrary)(TGMediaAssetGroup *) = ^(TGMediaAssetGroup *group)
    {
        UIViewController *strongController = weakController;
        if (strongController == nil)
            return;
        TGMediaAssetsController *assetsController = [TGMediaAssetsController controllerWithContext:[TGLegacyComponentsContext shared] assetGroup:group intent:TGMediaAssetsControllerSetCustomWallpaperIntent recipientName:nil saveEditedPhotos:false allowGrouping:false];
        __weak TGMediaAssetsController *weakAssetsController = assetsController;
        assetsController.dismissalBlock = ^
        {
            [weakAssetsController.presentingViewController dismissViewControllerAnimated:true completion:nil];
        };
        assetsController.singleCompletionBlock = ^(id<TGMediaEditableItem> item, __unused TGMediaEditingContext *editingContext)
        {
            [TGOnegramChatWallpapers loadImageForAsset:(TGMediaAsset *)item completion:^(UIImage *image)
            {
                TGMediaAssetsController *strongAssetsController = weakAssetsController;
                if (strongAssetsController != nil)
                    completion(strongAssetsController, image);
            }];
        };
        if (TGIsPad())
        {
            assetsController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
            assetsController.modalPresentationStyle = UIModalPresentationFormSheet;
        }
        [strongController presentViewController:assetsController animated:true completion:nil];
    };
    
    if ([TGMediaAssetsLibrary authorizationStatus] != TGMediaLibraryAuthorizationStatusNotDetermined)
    {
        showLibrary(nil);
        return;
    }
    [TGMediaAssetsLibrary requestAuthorizationForAssetType:TGMediaAssetPhotoType completion:^(__unused TGMediaLibraryAuthorizationStatus status, TGMediaAssetGroup *cameraRollGroup)
    {
        TGDispatchOnMainThread(^
        {
            if ([[[LegacyComponentsGlobals provider] accessChecker] checkPhotoAuthorizationStatusForIntent:TGPhotoAccessIntentRead alertDismissCompletion:nil])
                showLibrary(cameraRollGroup);
        });
    }];
}

+ (void)presentPickerForPeerId:(int64_t)peerId fromController:(UIViewController *)controller
{
    if (peerId == 0 || controller == nil)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramChatWallpaper.Choose") action:@"choose"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Wallpaper.SetColor") action:@"color"]];
    if ([self hasImageForPeerId:peerId])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramChatWallpaper.Remove") action:@"remove" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak UIViewController *weakController = controller;
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramChatWallpaper.Title") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"remove"])
            [TGOnegramChatWallpapers removeImageForPeerId:peerId];
        else if ([action isEqualToString:@"color"])
        {
            UIViewController *strongController = weakController;
            if (strongController == nil)
                return;
            [TGGradientWallpaperController presentFromController:strongController completion:^(TGOwnGradientWallpaperInfo *wallpaper)
            {
                if (![TGOnegramChatWallpapers setImage:[wallpaper image] forPeerId:peerId])
                    [TGOnegramChatWallpapers presentFailureAlert];
            }];
        }
        else if ([action isEqualToString:@"choose"])
        {
            UIViewController *strongController = weakController;
            if (strongController == nil)
                return;
            [TGOnegramChatWallpapers presentPhotoLibraryFromController:strongController completion:^(UINavigationController *libraryController, UIImage *image)
            {
                [libraryController.presentingViewController dismissViewControllerAnimated:true completion:nil];
                if (![TGOnegramChatWallpapers setImage:image forPeerId:peerId])
                    [TGOnegramChatWallpapers presentFailureAlert];
            }];
        }
    } target:controller] showInView:controller.view];
}

@end
