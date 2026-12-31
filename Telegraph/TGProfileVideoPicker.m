#import "TGProfileVideoPicker.h"

#import <AVFoundation/AVFoundation.h>
#import <MobileCoreServices/MobileCoreServices.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

#import "TGPrivacyInterface.h"
#import "TGProfileVideoCropController.h"

static const NSTimeInterval TGProfileVideoPickerMaximumDuration = 10.0;

static TGProfileVideoPicker *TGProfileVideoActivePicker = nil;

@interface TGProfileVideoPicker () <UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIPopoverControllerDelegate>
{
    __weak UIViewController *_controller;
    UIPopoverController *_popover;
    void (^_completion)(AVAsset *asset, TGVideoEditAdjustments *adjustments);
}

@end

@implementation TGProfileVideoPicker

+ (NSString *)movieType
{
    return (__bridge NSString *)kUTTypeMovie;
}

+ (bool)isAvailableForSource:(UIImagePickerControllerSourceType)source
{
#if defined(ONEGRAM_ARMV6)
    return false;
#else
    return [UIImagePickerController isSourceTypeAvailable:source] && [[UIImagePickerController availableMediaTypesForSourceType:source] containsObject:[self movieType]];
#endif
}

+ (void)presentFromController:(UIViewController *)controller source:(UIImagePickerControllerSourceType)source sourceRect:(CGRect)sourceRect completion:(void (^)(AVAsset *asset, TGVideoEditAdjustments *adjustments))completion
{
    if (controller == nil || ![self isAvailableForSource:source])
        return;
    TGProfileVideoPicker *picker = [[TGProfileVideoPicker alloc] init];
    picker->_controller = controller;
    picker->_completion = [completion copy];
    TGProfileVideoActivePicker = picker;
    [picker presentWithSource:source sourceRect:sourceRect];
}

- (void)presentWithSource:(UIImagePickerControllerSourceType)source sourceRect:(CGRect)sourceRect
{
    UIImagePickerController *imagePicker = [[UIImagePickerController alloc] init];
    imagePicker.sourceType = source;
    imagePicker.mediaTypes = @[[TGProfileVideoPicker movieType]];
    imagePicker.allowsEditing = true;
    imagePicker.videoMaximumDuration = TGProfileVideoPickerMaximumDuration;
    imagePicker.videoQuality = UIImagePickerControllerQualityTypeHigh;
    imagePicker.delegate = self;

    bool needsPopover = [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad && source != UIImagePickerControllerSourceTypeCamera && iosMajorVersion() < 8;
    if (!needsPopover)
    {
        TGPresentViewController(_controller, imagePicker, true, nil);
        return;
    }
    _popover = [[UIPopoverController alloc] initWithContentViewController:imagePicker];
    _popover.delegate = self;
    [_popover presentPopoverFromRect:sourceRect inView:_controller.view permittedArrowDirections:UIPopoverArrowDirectionAny animated:true];
}

- (void)popoverControllerDidDismissPopover:(UIPopoverController *)__unused popoverController
{
    TGProfileVideoActivePicker = nil;
}

- (void)closeImagePicker:(UIImagePickerController *)imagePicker completion:(void (^)(void))completion
{
    if (_popover == nil)
    {
        TGDismissViewController(imagePicker, true, completion);
        return;
    }
    [_popover dismissPopoverAnimated:false];
    if (completion != nil)
        completion();
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)imagePicker
{
    [self closeImagePicker:imagePicker completion:nil];
    TGProfileVideoActivePicker = nil;
}

- (void)imagePickerController:(UIImagePickerController *)imagePicker didFinishPickingMediaWithInfo:(NSDictionary *)info
{
    NSURL *url = info[UIImagePickerControllerMediaURL];
    AVAsset *asset = url == nil ? nil : [NSClassFromString(@"AVURLAsset") URLAssetWithURL:url options:nil];
    [self closeImagePicker:imagePicker completion:^
    {
        [self cropAsset:asset];
        TGProfileVideoActivePicker = nil;
    }];
}

- (void)cropAsset:(AVAsset *)asset
{
    if (![TGProfileVideoCropController canCropAsset:asset])
    {
        [TGPrivacyInterface presentNotice:TGLocalized(@"Login.UnknownError")];
        return;
    }
    void (^completion)(AVAsset *, TGVideoEditAdjustments *) = _completion;
    TGProfileVideoCropController *cropController = [[TGProfileVideoCropController alloc] initWithAsset:asset completion:^(TGVideoEditAdjustments *adjustments)
    {
        if (completion != nil)
            completion(asset, adjustments);
    }];
    cropController.modalPresentationStyle = UIModalPresentationFullScreen;
    TGPresentViewController(_controller, cropController, true, nil);
}

@end
