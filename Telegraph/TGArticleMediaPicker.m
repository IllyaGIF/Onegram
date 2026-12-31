#import "TGArticleMediaPicker.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocationPickerController.h"
#import <MobileCoreServices/MobileCoreServices.h>

#import "TGArticleMedia.h"
#import "TGCustomActionSheet.h"
#import "TGLegacyComponentsContext.h"
#import "TGPollMediaSourceControllers.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"

static TGArticleMediaPicker *TGArticleMediaActivePicker = nil;

@interface TGArticleMediaPicker () <UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIPopoverControllerDelegate>
{
    __weak UIViewController *_controller;
    UIPopoverController *_popover;
}

@property (nonatomic, copy) void (^completion)(TGArticleMedia *media);

@end

@implementation TGArticleMediaPicker

+ (void)presentFromController:(UIViewController *)controller visualOnly:(bool)visualOnly completion:(void (^)(TGArticleMedia *))completion
{
    if (controller == nil || completion == nil)
        return;
    TGArticleMediaPicker *picker = [[TGArticleMediaPicker alloc] init];
    picker->_controller = controller;
    picker.completion = completion;

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"AttachmentMenu.PhotoOrVideo") action:@"library"]];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.MediaCamera") action:@"camera"]];
    if (!visualOnly)
    {
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"AttachmentMenu.File") action:@"file"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.Location") action:@"location"]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"library"])
            [picker presentImagePickerWithSource:UIImagePickerControllerSourceTypePhotoLibrary];
        else if ([action isEqualToString:@"camera"])
            [picker presentImagePickerWithSource:UIImagePickerControllerSourceTypeCamera];
        else if ([action isEqualToString:@"file"])
            [picker presentFilePicker];
        else if ([action isEqualToString:@"location"])
            [picker presentLocationPicker];
    } target:controller] showInView:controller.view];
}

- (void)finishWithMedia:(TGArticleMedia *)media
{
    if (media != nil && self.completion != nil)
        self.completion(media);
}

- (void)presentImagePickerWithSource:(UIImagePickerControllerSourceType)source
{
    UIViewController *controller = _controller;
    if (controller == nil)
        return;
    UIImagePickerController *imagePicker = [[UIImagePickerController alloc] init];
    imagePicker.sourceType = source;
    NSArray *availableTypes = [UIImagePickerController availableMediaTypesForSourceType:source];
    NSMutableArray *mediaTypes = [[NSMutableArray alloc] init];
    for (NSString *type in @[(__bridge NSString *)kUTTypeImage, (__bridge NSString *)kUTTypeMovie])
    {
        if ([availableTypes containsObject:type])
            [mediaTypes addObject:type];
    }
    if (mediaTypes.count != 0)
        imagePicker.mediaTypes = mediaTypes;
    imagePicker.delegate = self;
    TGArticleMediaActivePicker = self;

    if (!TGIsPad() || source == UIImagePickerControllerSourceTypeCamera || iosMajorVersion() >= 8)
    {
        TGPresentViewController(controller, imagePicker, true, nil);
        return;
    }
    _popover = [[UIPopoverController alloc] initWithContentViewController:imagePicker];
    _popover.delegate = self;
    CGRect bounds = controller.view.bounds;
    [_popover presentPopoverFromRect:CGRectMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds), 1.0f, 1.0f) inView:controller.view permittedArrowDirections:UIPopoverArrowDirectionAny animated:true];
}

- (void)popoverControllerDidDismissPopover:(UIPopoverController *)__unused popoverController
{
    TGArticleMediaActivePicker = nil;
}

- (void)closeImagePicker:(UIImagePickerController *)imagePicker
{
    if (_popover != nil)
        [_popover dismissPopoverAnimated:true];
    else
        TGDismissViewController(imagePicker, true, nil);
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)imagePicker
{
    [self closeImagePicker:imagePicker];
    TGArticleMediaActivePicker = nil;
}

- (void)imagePickerController:(UIImagePickerController *)imagePicker didFinishPickingMediaWithInfo:(NSDictionary *)info
{
    TGArticleMedia *media = nil;
    if ([info[UIImagePickerControllerMediaType] isEqualToString:(__bridge NSString *)kUTTypeMovie])
        media = [TGArticleMedia mediaWithVideoPath:((NSURL *)info[UIImagePickerControllerMediaURL]).path];
    else if (info[UIImagePickerControllerOriginalImage] != nil)
        media = [TGArticleMedia mediaWithImage:info[UIImagePickerControllerOriginalImage]];
    [self closeImagePicker:imagePicker];
    [self finishWithMedia:media];
    TGArticleMediaActivePicker = nil;
}

- (void)presentControllerInNavigation:(UIViewController *)controller
{
    UIViewController *parentController = _controller;
    if (parentController == nil)
        return;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    TGPresentViewController(parentController, navigationController, true, nil);
}

- (void)presentFilePicker
{
    void (^completion)(TGArticleMedia *) = self.completion;
    TGPollFilePickerController *pickerController = [[TGPollFilePickerController alloc] initWithPeerId:TGTelegraphInstance.clientUserId];
    pickerController.documentSelected = ^(TGDocumentMediaAttachment *document)
    {
        TGArticleMedia *media = [TGArticleMedia mediaWithDocument:document];
        if (media != nil)
            completion(media);
    };
    pickerController.fileSelected = ^(NSString *path, NSString *fileName)
    {
        TGArticleMedia *media = [TGArticleMedia mediaWithFilePath:path fileName:fileName];
        if (media != nil)
            completion(media);
    };
    [self presentControllerInNavigation:pickerController];
}

- (void)presentLocationPicker
{
    void (^completion)(TGArticleMedia *) = self.completion;
    TGLocationPickerController *locationController = [[TGLocationPickerController alloc] initWithContext:[TGLegacyComponentsContext shared] intent:TGLocationPickerControllerCustomLocationIntent];
    locationController.pallete = TGPresentation.current.locationPallete;
    locationController.nearbyPlacesSignal = ^SSignal *(__unused NSString *query, __unused CLLocation *location)
    {
        return [SSignal fail:nil];
    };
    __weak TGLocationPickerController *weakController = locationController;
    locationController.locationPicked = ^(CLLocationCoordinate2D coordinate, TGVenueAttachment *venue)
    {
        __strong TGLocationPickerController *strongController = weakController;
        completion([TGArticleMedia mediaWithLatitude:coordinate.latitude longitude:coordinate.longitude title:venue.title]);
        if (strongController != nil)
            TGDismissViewController(strongController, true, nil);
    };
    [self presentControllerInNavigation:locationController];
}

@end
