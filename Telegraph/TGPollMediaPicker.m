#import "TGPollMediaPicker.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import <MobileCoreServices/MobileCoreServices.h>

#import "TGPollMediaSignals.h"
#import "TGPollMediaSourceControllers.h"
#import "TGCustomEmojiKeyboardView.h"
#import "TGCustomEmojiSignals.h"
#import "TGRichMessageInlineImageStore.h"
#import "TGActionSheet.h"
#import "TGCustomActionSheet.h"
#import "TGPresentation.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

@interface TGPollEmojiPickerController : TGViewController
{
    TGCustomEmojiKeyboardView *_emojiView;
}

@property (nonatomic, copy) void (^emojiSelected)(TGCustomEmojiItem *item, UIImage *image);

@end

@implementation TGPollEmojiPickerController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"CreatePoll.EmojiTitle");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
    }
    return self;
}

- (void)loadView
{
    [super loadView];

    TGPresentation *presentation = TGPresentation.current;
    self.view.backgroundColor = presentation.pallete.backgroundColor;

    _emojiView = [[TGCustomEmojiKeyboardView alloc] initWithFrame:self.view.bounds];
    _emojiView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _emojiView.hidesHint = true;
    _emojiView.presentation = presentation;
    __weak TGPollEmojiPickerController *weakSelf = self;
    _emojiView.itemSelected = ^(TGCustomEmojiItem *item, UIImage *image)
    {
        __strong TGPollEmojiPickerController *strongSelf = weakSelf;
        if (strongSelf != nil && item != nil)
            [strongSelf completeWithEmoji:item image:image];
    };
    [self.view addSubview:_emojiView];

    [self controllerInsetUpdated:UIEdgeInsetsZero];
    [_emojiView loadIfNeeded];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _emojiView.contentInset = self.controllerInset;
}

- (void)cancelPressed
{
    TGDismissViewController(self, true, nil);
}

- (void)completeWithEmoji:(TGCustomEmojiItem *)item image:(UIImage *)image
{
    void (^emojiSelected)(TGCustomEmojiItem *, UIImage *) = _emojiSelected;
    TGDismissViewController(self, true, nil);
    if (emojiSelected)
        emojiSelected(item, image ?: [TGRichMessageInlineImageStore imageForKey:[TGCustomEmojiSignals imageKeyForItem:item]]);
}

@end

@interface TGPollMediaPicker () <UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIDocumentPickerDelegate>
{
    __weak UIViewController *_controller;
    int64_t _peerId;
    int64_t _accessHash;
}

@property (nonatomic, copy) void (^selected)(SSignal *mediaSignal, UIImage *previewImage, NSString *fileName);
@property (nonatomic, copy) void (^removed)(void);

@end

static NSMutableSet *TGPollMediaActivePickers(void)
{
    static NSMutableSet *pickers = nil;
    if (pickers == nil)
        pickers = [[NSMutableSet alloc] init];
    return pickers;
}

static NSString *TGPollMediaMimeType(NSString *path)
{
    NSString *mimeType = nil;
    NSString *extension = [path pathExtension];
    if (extension.length != 0)
    {
        CFStringRef type = UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension, (__bridge CFStringRef)extension, NULL);
        if (type != NULL)
        {
            mimeType = (__bridge_transfer NSString *)UTTypeCopyPreferredTagWithClass(type, kUTTagClassMIMEType);
            CFRelease(type);
        }
    }
    return mimeType.length != 0 ? mimeType : @"application/octet-stream";
}

static void TGPollPresentController(UIViewController *parentController, UIViewController *controller)
{
    if (TGIsPad() && [controller isKindOfClass:[TGNavigationController class]])
    {
        ((TGNavigationController *)controller).presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        controller.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    TGPresentViewController(parentController, controller, true, nil);
}

@implementation TGPollMediaPicker

+ (void)presentFromController:(UIViewController *)controller peerId:(int64_t)peerId accessHash:(int64_t)accessHash allowRemove:(bool)allowRemove selected:(void (^)(SSignal *, UIImage *, NSString *))selected removed:(void (^)(void))removed
{
    if (controller == nil)
        return;
    TGPollMediaPicker *picker = [[TGPollMediaPicker alloc] init];
    picker->_controller = controller;
    picker->_peerId = peerId;
    picker->_accessHash = accessHash;
    picker.selected = selected;
    picker.removed = removed;

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.MediaLibrary") action:@"library"]];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.MediaCamera") action:@"camera"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.MediaSticker") action:@"sticker"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.MediaFile") action:@"file"]];
    if (OGPlatformSupportsDocumentPicker())
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.MediaCloudFile") action:@"cloudFile"]];
    if (allowRemove)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.MediaRemove") action:@"remove" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"library"])
            [picker presentImagePickerWithSourceType:UIImagePickerControllerSourceTypePhotoLibrary];
        else if ([action isEqualToString:@"camera"])
            [picker presentImagePickerWithSourceType:UIImagePickerControllerSourceTypeCamera];
        else if ([action isEqualToString:@"sticker"])
            [picker presentStickerPicker];
        else if ([action isEqualToString:@"file"])
            [picker presentFilePicker];
        else if ([action isEqualToString:@"cloudFile"])
            [picker presentDocumentPicker];
        else if ([action isEqualToString:@"remove"] && picker.removed)
            picker.removed();
    } target:controller] showInView:controller.view];
}

+ (void)presentEmojiPickerFromController:(UIViewController *)controller selected:(void (^)(TGCustomEmojiItem *, UIImage *))selected
{
    if (controller == nil)
        return;
    TGPollEmojiPickerController *pickerController = [[TGPollEmojiPickerController alloc] init];
    pickerController.emojiSelected = selected;
    TGPollPresentController(controller, [TGNavigationController navigationControllerWithControllers:@[pickerController]]);
}

- (void)retainUntilFinished
{
    [TGPollMediaActivePickers() addObject:self];
}

- (void)finish
{
    [TGPollMediaActivePickers() removeObject:self];
}

- (void)presentImagePickerWithSourceType:(UIImagePickerControllerSourceType)sourceType
{
    UIViewController *controller = _controller;
    if (controller == nil || ![UIImagePickerController isSourceTypeAvailable:sourceType])
        return;
    UIImagePickerController *imagePicker = [[UIImagePickerController alloc] init];
    imagePicker.sourceType = sourceType;
    NSArray *availableTypes = [UIImagePickerController availableMediaTypesForSourceType:sourceType];
    NSMutableArray *mediaTypes = [[NSMutableArray alloc] init];
    for (NSString *type in @[(__bridge NSString *)kUTTypeImage, (__bridge NSString *)kUTTypeMovie])
    {
        if ([availableTypes containsObject:type])
            [mediaTypes addObject:type];
    }
    if (mediaTypes.count != 0)
        imagePicker.mediaTypes = mediaTypes;
    imagePicker.delegate = self;
    [self retainUntilFinished];
    TGPresentViewController(controller, imagePicker, true, nil);
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    TGDismissViewController(picker, true, nil);
    [self finish];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info
{
    NSString *mediaType = [info objectForKey:UIImagePickerControllerMediaType];
    SSignal *mediaSignal = nil;
    UIImage *previewImage = nil;
    if ([mediaType isEqualToString:(__bridge NSString *)kUTTypeMovie])
    {
        NSURL *url = [info objectForKey:UIImagePickerControllerMediaURL];
        if (url.path.length != 0)
            mediaSignal = [TGPollMediaSignals uploadedVideoWithPath:url.path peerId:_peerId accessHash:_accessHash];
    }
    else
    {
        UIImage *image = [info objectForKey:UIImagePickerControllerOriginalImage];
        if (image != nil)
        {
            previewImage = image;
            mediaSignal = [TGPollMediaSignals uploadedPhotoWithImage:image peerId:_peerId accessHash:_accessHash];
        }
    }
    TGDismissViewController(picker, true, nil);
    if (mediaSignal != nil && _selected)
        _selected(mediaSignal, previewImage, nil);
    [self finish];
}

+ (void (^)(TGDocumentMediaAttachment *))documentHandlerWithSelected:(void (^)(SSignal *, UIImage *, NSString *))selected
{
    return ^(TGDocumentMediaAttachment *document)
    {
        TGPollAttachedMedia *media = [TGPollMediaSignals attachedMediaWithDocument:document];
        if (media != nil && selected)
            selected([SSignal single:media], nil, nil);
    };
}

- (void)presentStickerPicker
{
    UIViewController *controller = _controller;
    if (controller == nil)
        return;
    TGPollStickerPickerController *pickerController = [[TGPollStickerPickerController alloc] init];
    pickerController.documentSelected = [TGPollMediaPicker documentHandlerWithSelected:_selected];
    TGPollPresentController(controller, [TGNavigationController navigationControllerWithControllers:@[pickerController]]);
}

- (void)presentFilePicker
{
    UIViewController *controller = _controller;
    if (controller == nil)
        return;
    TGPollFilePickerController *pickerController = [[TGPollFilePickerController alloc] initWithPeerId:_peerId];
    void (^selected)(SSignal *, UIImage *, NSString *) = _selected;
    int64_t peerId = _peerId;
    int64_t accessHash = _accessHash;
    pickerController.documentSelected = [TGPollMediaPicker documentHandlerWithSelected:selected];
    pickerController.fileSelected = ^(NSString *path, NSString *fileName)
    {
        if (path.length != 0 && selected)
            selected([TGPollMediaSignals uploadedDocumentWithPath:path fileName:fileName mimeType:TGPollMediaMimeType(path) peerId:peerId accessHash:accessHash], nil, fileName);
    };
    TGPollPresentController(controller, [TGNavigationController navigationControllerWithControllers:@[pickerController]]);
}

- (void)presentDocumentPicker
{
    UIViewController *controller = _controller;
    if (controller == nil || !OGPlatformSupportsDocumentPicker())
        return;
    UIDocumentPickerViewController *documentPicker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[(__bridge NSString *)kUTTypeData] inMode:UIDocumentPickerModeImport];
    documentPicker.delegate = self;
    if (TGIsPad())
        documentPicker.modalPresentationStyle = UIModalPresentationFormSheet;
    [self retainUntilFinished];
    TGPresentViewController(controller, documentPicker, true, nil);
}

- (void)completeWithDocumentUrl:(NSURL *)url
{
    NSString *path = url.path;
    if (path.length != 0 && _selected)
        _selected([TGPollMediaSignals uploadedDocumentWithPath:path fileName:[path lastPathComponent] mimeType:TGPollMediaMimeType(path) peerId:_peerId accessHash:_accessHash], nil, [path lastPathComponent]);
    [self finish];
}

- (void)documentPicker:(UIDocumentPickerViewController *)__unused controller didPickDocumentAtURL:(NSURL *)url
{
    [self completeWithDocumentUrl:url];
}

- (void)documentPicker:(UIDocumentPickerViewController *)__unused controller didPickDocumentsAtURLs:(NSArray *)urls
{
    if (iosMajorVersion() >= 11)
        [self completeWithDocumentUrl:urls.count != 0 ? [urls objectAtIndex:0] : nil];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)__unused controller
{
    [self finish];
}

@end
