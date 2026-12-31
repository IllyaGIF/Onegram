#import "TGMaterialChatAttachments.h"

#import <AVFoundation/AVFoundation.h>
#import <MobileCoreServices/MobileCoreServices.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponentsGlobals.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAssetsController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAssetsLibrary.h"

#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGLegacyComponentsContext.h"
#import "TGModernConversationCompanion.h"
#import "TGGenericModernConversationCompanion.h"
#import "TGPrivateModernConversationCompanion.h"
#import "TGGroupModernConversationCompanion.h"
#import "TGChannelConversationCompanion.h"
#import "TGActionSheet.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGOnegramSettings.h"
#import "TGArticleDocument.h"
#import "TGArticleEditorController.h"
#import "TGPresentation.h"

@interface TGMaterialChatAttachments () <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
{
    int64_t _peerId;
    __weak UIViewController *_hostController;
    TGConversation *_conversation;
    TGGenericModernConversationCompanion *_companion;
    SMetaDisposable *_processDisposable;
    int32_t _replyToMessageId;
}

@end

@implementation TGMaterialChatAttachments

- (instancetype)initWithPeerId:(int64_t)peerId hostController:(UIViewController *)hostController
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _hostController = hostController;
        _processDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_processDisposable dispose];
}

- (void)updateConversation:(TGConversation *)conversation
{
    if (_companion != nil && TGPeerIdIsChannel(_peerId) && _conversation.kind != conversation.kind)
        _companion = nil;
    _conversation = conversation;
}

- (TGGenericModernConversationCompanion *)companion
{
    if (_companion != nil)
        return _companion;

    if (TGPeerIdIsChannel(_peerId))
    {
        if (_conversation == nil)
            return nil;
        _companion = [[TGChannelConversationCompanion alloc] initWithConversation:_conversation userActivities:[TGTelegraphInstance typingUserActivitiesInConversationFromMainThread:_peerId]];
        return _companion;
    }

    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_peerId];
    if (conversation == nil)
        conversation = [[TGConversation alloc] initWithConversationId:_peerId unreadCount:0 serviceUnreadCount:0];
    if (TGPeerIdIsGroup(_peerId))
        _companion = [[TGGroupModernConversationCompanion alloc] initWithConversation:conversation userActivities:[TGTelegraphInstance typingUserActivitiesInConversationFromMainThread:_peerId] mayHaveUnreadMessages:false];
    else if (TGPeerIdIsUser(_peerId))
        _companion = [[TGPrivateModernConversationCompanion alloc] initWithConversation:conversation activity:[TGTelegraphInstance typingUserActivitiesInConversationFromMainThread:_peerId][@(_peerId)] mayHaveUnreadMessages:false];
    return _companion;
}

- (bool)canSendMedia
{
    TGGenericModernConversationCompanion *companion = [self companion];
    return companion != nil && [companion canSendMedia];
}

- (void)presentMenuFromRect:(CGRect)rect inView:(UIView *)view replyToMessageId:(int32_t)replyToMessageId
{
    if (![self canSendMedia])
        return;
    _replyToMessageId = replyToMessageId;

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"AttachmentMenu.PhotoOrVideo") action:@"gallery"]];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.TakePhotoOrVideo") action:@"camera"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"AttachmentMenu.File") action:@"file"]];
    if ([[self companion] allowRichMessageSending])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Attachment.Article") action:@"article"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    __weak TGMaterialChatAttachments *weakSelf = self;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"gallery"])
            [strongSelf presentMediaPicker:false];
        else if ([action isEqualToString:@"file"])
            [strongSelf presentMediaPicker:true];
        else if ([action isEqualToString:@"camera"])
            [strongSelf presentCamera];
        else if ([action isEqualToString:@"article"])
            [strongSelf presentArticleEditor];
    } target:self];
    [sheet showFromRect:rect inView:view animated:true];
}

- (void)presentArticleEditor
{
    UIViewController *host = _hostController;
    if (host == nil)
        return;
    int32_t replyToMessageId = _replyToMessageId;
    __weak TGMaterialChatAttachments *weakSelf = self;
    TGArticleEditorController *articleController = [[TGArticleEditorController alloc] initWithDraftKey:[TGArticleDocument draftKeyForPeerId:_peerId topicId:0] presentation:TGPresentation.current];
    articleController.sendRichMessage = ^(TGRichMessage *richMessage)
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        [[strongSelf companion] controllerWantsToSendRichMessage:richMessage asReplyToMessageId:replyToMessageId];
        if (strongSelf.didSend != nil)
            strongSelf.didSend();
    };
    articleController.sendText = ^(NSString *text, NSArray *entities)
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        [[strongSelf companion] controllerWantsToSendTextMessage:text entities:entities asReplyToMessageId:replyToMessageId withAttachedMessages:@[] completeGroups:nil disableLinkPreviews:false botContextResult:nil botReplyMarkup:nil];
        if (strongSelf.didSend != nil)
            strongSelf.didSend();
    };
    articleController.sendMedia = ^(TGMediaAttachment *attachment)
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
            [[strongSelf companion] controllerWantsToSendRemoteImage:(TGImageMediaAttachment *)attachment text:nil entities:nil asReplyToMessageId:0 botContextResult:nil botReplyMarkup:nil];
        else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
            [[strongSelf companion] controllerWantsToSendRemoteDocument:(TGDocumentMediaAttachment *)attachment asReplyToMessageId:0 text:nil entities:nil botContextResult:nil botReplyMarkup:nil];
        if (strongSelf.didSend != nil)
            strongSelf.didSend();
    };
    articleController.sendLocation = ^(double latitude, double longitude)
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        [[strongSelf companion] controllerWantsToSendMapWithLatitude:latitude longitude:longitude venue:nil period:0 asReplyToMessageId:0 botContextResult:nil botReplyMarkup:nil];
        if (strongSelf.didSend != nil)
            strongSelf.didSend();
    };
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[articleController]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [host presentViewController:navigationController animated:true completion:nil];
}

- (void)presentMediaPicker:(bool)file
{
    if (![[[LegacyComponentsGlobals provider] accessChecker] checkPhotoAuthorizationStatusForIntent:TGPhotoAccessIntentRead alertDismissCompletion:nil])
        return;

    __weak TGMaterialChatAttachments *weakSelf = self;
    void (^showPicker)(TGMediaAssetGroup *) = ^(TGMediaAssetGroup *group)
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        TGGenericModernConversationCompanion *companion = [strongSelf companion];
        UIViewController *host = strongSelf->_hostController;
        if (companion == nil || host == nil)
            return;

        TGMediaAssetsControllerIntent intent = file ? TGMediaAssetsControllerSendFileIntent : TGMediaAssetsControllerSendMediaIntent;
        TGMediaAssetsController *assetsController = [TGMediaAssetsController controllerWithContext:[TGLegacyComponentsContext shared] assetGroup:group intent:intent recipientName:[companion title] saveEditedPhotos:TGAppDelegateInstance.saveEditedPhotos allowGrouping:[companion allowMediaGrouping]];
        assetsController.captionsEnabled = [companion allowCaptionedMedia];
        assetsController.allowCaptionEntities = [companion allowCaptionEntities];
        assetsController.inhibitDocumentCaptions = ![companion allowCaptionedDocuments];
        assetsController.localMediaCacheEnabled = [companion controllerShouldCacheServerAssets];
        assetsController.shouldStoreAssets = [companion controllerShouldStoreCapturedAssets];
        assetsController.editingContext.spoilersAllowed = [companion allowMediaSpoilers];
        assetsController.hasTimer = [companion allowSelfDescructingMedia];
        bool allowRemoteCache = [companion controllerShouldCacheServerAssets];

        __weak UIViewController *weakHost = host;
        void (^dismiss)(void) = ^
        {
            [weakHost dismissViewControllerAnimated:true completion:nil];
        };
        assetsController.dismissalBlock = dismiss;
        assetsController.descriptionGenerator = ^NSDictionary *(id result, NSString *caption, NSArray *entities, NSString *hash)
        {
            __strong TGMaterialChatAttachments *strongSelf = weakSelf;
            return [strongSelf descriptionForItem:result caption:caption entities:entities hash:hash allowRemoteCache:allowRemoteCache];
        };
        assetsController.completionBlock = ^(NSArray *signals)
        {
            dismiss();
            __strong TGMaterialChatAttachments *strongSelf = weakSelf;
            [strongSelf confirmAndProcessSignals:signals];
        };
        if (TGIsPad())
        {
            assetsController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
            assetsController.modalPresentationStyle = UIModalPresentationFormSheet;
        }
        [host presentViewController:assetsController animated:true completion:nil];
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

- (NSDictionary *)descriptionForItem:(id)item caption:(NSString *)caption entities:(NSArray *)entities hash:(NSString *)hash allowRemoteCache:(bool)allowRemoteCache
{
    TGGenericModernConversationCompanion *companion = _companion;
    if (item == nil || companion == nil)
        return nil;

    NSString *assetUrl = hash != nil ? [[NSString alloc] initWithFormat:@"image-%@", hash] : nil;
    if ([item isKindOfClass:[UIImage class]])
        return [companion imageDescriptionFromImage:item stickers:nil caption:caption entities:entities optionalAssetUrl:assetUrl allowRemoteCache:allowRemoteCache timer:0];
    if (![item isKindOfClass:[NSDictionary class]])
        return nil;

    NSDictionary *dict = item;
    NSString *type = dict[@"type"];
    int32_t timer = [dict[@"timer"] intValue];
    if (timer > 0)
        allowRemoteCache = false;

    NSDictionary *description = nil;
    if ([type isEqualToString:@"editedPhoto"])
        description = [companion imageDescriptionFromImage:dict[@"image"] stickers:dict[@"stickers"] caption:caption entities:entities optionalAssetUrl:assetUrl allowRemoteCache:allowRemoteCache timer:timer];
    else if ([type isEqualToString:@"cloudPhoto"])
    {
        if ([dict[@"livePhoto"] boolValue])
            description = [companion videoDescriptionFromMediaAsset:dict[@"asset"] previewImage:dict[@"previewImage"] dimensions:[dict[@"dimensions"] CGSizeValue] duration:[dict[@"duration"] doubleValue] adjustments:dict[@"adjustments"] document:false fileName:dict[@"fileName"] stickers:dict[@"stickers"] caption:caption entities:entities timer:timer];
        else
            description = [companion imageDescriptionFromMediaAsset:dict[@"asset"] previewImage:dict[@"previewImage"] document:[dict[@"document"] boolValue] fileName:dict[@"fileName"] caption:caption entities:entities allowRemoteCache:allowRemoteCache];
    }
    else if ([type isEqualToString:@"video"])
        description = [companion videoDescriptionFromMediaAsset:dict[@"asset"] previewImage:dict[@"previewImage"] dimensions:[dict[@"dimensions"] CGSizeValue] duration:[dict[@"duration"] doubleValue] adjustments:dict[@"adjustments"] document:[dict[@"document"] boolValue] fileName:dict[@"fileName"] stickers:dict[@"stickers"] caption:caption entities:entities timer:timer];
    else if ([type isEqualToString:@"file"])
        description = [companion documentDescriptionFromFileAtTempUrl:dict[@"tempFileUrl"] fileName:dict[@"fileName"] mimeType:dict[@"mimeType"] isAnimation:[dict[@"isAnimation"] boolValue] caption:caption entities:entities];
    else if ([type isEqualToString:@"webPhoto"])
        description = [companion imageDescriptionFromImage:dict[@"image"] stickers:dict[@"stickers"] caption:caption entities:entities optionalAssetUrl:nil allowRemoteCache:allowRemoteCache && timer == 0 timer:timer];
    else if ([type isEqualToString:@"cameraVideo"])
        description = [companion videoDescriptionFromVideoURL:dict[@"url"] previewImage:dict[@"previewImage"] dimensions:[dict[@"dimensions"] CGSizeValue] duration:[dict[@"duration"] doubleValue] adjustments:dict[@"adjustments"] stickers:dict[@"stickers"] caption:caption entities:entities roundMessage:false liveUploadData:nil timer:timer];

    if (description != nil && (dict[@"timer"] != nil || dict[@"groupedId"] != nil || dict[@"spoiler"] != nil))
    {
        NSMutableDictionary *extended = [description mutableCopy];
        if (dict[@"spoiler"] != nil)
            extended[@"spoiler"] = dict[@"spoiler"];
        if (dict[@"timer"] != nil)
            extended[@"timer"] = dict[@"timer"];
        if (dict[@"groupedId"] != nil)
            extended[@"groupedId"] = dict[@"groupedId"];
        description = extended;
    }
    return description;
}

- (void)confirmAndProcessSignals:(NSArray *)signals
{
    if (signals.count == 0)
        return;
    __weak TGMaterialChatAttachments *weakSelf = self;
    dispatch_block_t action = ^
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        [strongSelf processSignals:signals];
    };
    if (![TGOnegramSettings boolForKey:TGOnegramSettingConfirmMedia])
    {
        action();
        return;
    }
    NSString *message = signals.count == 1 ? TGLocalized(@"OnegramConfirm.Media") : [[NSString alloc] initWithFormat:TGLocalized(@"OnegramConfirm.MediaCount"), (int)signals.count];
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramConfirm.Send") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            action();
    }];
}

- (void)processSignals:(NSArray *)signals
{
    SQueue *queue = [[SQueue alloc] init];
    SSignal *combined = nil;
    for (SSignal *signal in signals)
        combined = combined == nil ? [signal startOn:queue] : [[combined then:signal] startOn:queue];

    int32_t replyToMessageId = _replyToMessageId;
    __weak TGMaterialChatAttachments *weakSelf = self;
    [_processDisposable setDisposable:[[[combined reduceLeft:[[NSMutableArray alloc] init] with:^NSMutableArray *(NSMutableArray *descriptions, id item)
    {
        if ([item isKindOfClass:[NSDictionary class]])
            [descriptions addObject:item];
        return descriptions;
    }] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *descriptions)
    {
        __strong TGMaterialChatAttachments *strongSelf = weakSelf;
        [strongSelf sendDescriptions:descriptions replyToMessageId:replyToMessageId];
    }]];
}

- (void)sendDescriptions:(NSArray *)descriptions replyToMessageId:(int32_t)replyToMessageId
{
    TGGenericModernConversationCompanion *companion = [self companion];
    if (companion == nil)
        return;

    NSMutableArray *media = [[NSMutableArray alloc] init];
    NSMutableArray *files = [[NSMutableArray alloc] init];
    for (NSDictionary *description in descriptions)
    {
        if (description[@"localImage"] || description[@"remoteImage"] || description[@"downloadImage"] || description[@"downloadDocument"] || description[@"downloadExternalGif"] || description[@"downloadExternalImage"] || description[@"remoteDocument"] || description[@"remoteCachedDocument"] || description[@"assetImage"] || description[@"assetVideo"] || description[@"cameraVideo"])
            [media addObject:description];
        else
            [files addObject:description];
    }
    if (media.count != 0)
        [companion controllerWantsToSendImagesWithDescriptions:media asReplyToMessageId:replyToMessageId botReplyMarkup:nil];
    if (files.count != 0)
        [companion controllerWantsToSendDocumentsWithDescriptions:files asReplyToMessageId:replyToMessageId];
    if ((media.count != 0 || files.count != 0) && _didSend != nil)
        _didSend();
}

- (void)presentCamera
{
    if (![[[LegacyComponentsGlobals provider] accessChecker] checkCameraAuthorizationStatusForIntent:TGCameraAccessIntentDefault alertDismissCompletion:nil])
        return;
    UIViewController *host = _hostController;
    if (host == nil)
        return;
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypeCamera;
    NSArray *available = [UIImagePickerController availableMediaTypesForSourceType:UIImagePickerControllerSourceTypeCamera];
    NSMutableArray *types = [[NSMutableArray alloc] init];
    for (NSString *type in @[(__bridge NSString *)kUTTypeImage, (__bridge NSString *)kUTTypeMovie])
    {
        if ([available containsObject:type])
            [types addObject:type];
    }
    if (types.count != 0)
        picker.mediaTypes = types;
    picker.delegate = self;
    [host presentViewController:picker animated:true completion:nil];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    [picker dismissViewControllerAnimated:true completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info
{
    [picker dismissViewControllerAnimated:true completion:nil];

    UIImage *image = info[UIImagePickerControllerOriginalImage];
    NSURL *videoUrl = info[UIImagePickerControllerMediaURL];
    TGGenericModernConversationCompanion *companion = [self companion];
    if (companion == nil)
        return;
    bool allowRemoteCache = [companion controllerShouldCacheServerAssets];

    SSignal *signal = [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        NSDictionary *description = nil;
        if (videoUrl != nil)
        {
            AVURLAsset *asset = [[AVURLAsset alloc] initWithURL:videoUrl options:nil];
            CGSize dimensions = CGSizeZero;
            NSArray *tracks = [asset tracksWithMediaType:AVMediaTypeVideo];
            if (tracks.count != 0)
            {
                AVAssetTrack *track = tracks[0];
                CGSize natural = CGSizeApplyAffineTransform(track.naturalSize, track.preferredTransform);
                dimensions = CGSizeMake((CGFloat)fabs(natural.width), (CGFloat)fabs(natural.height));
            }
            NSTimeInterval duration = CMTimeGetSeconds(asset.duration);
            AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:asset];
            generator.appliesPreferredTrackTransform = true;
            generator.maximumSize = CGSizeMake(320.0f, 320.0f);
            CGImageRef cgImage = [generator copyCGImageAtTime:kCMTimeZero actualTime:NULL error:NULL];
            UIImage *preview = cgImage != NULL ? [[UIImage alloc] initWithCGImage:cgImage] : nil;
            if (cgImage != NULL)
                CGImageRelease(cgImage);
            description = [companion videoDescriptionFromVideoURL:videoUrl previewImage:preview dimensions:dimensions duration:duration adjustments:nil stickers:nil caption:nil entities:nil roundMessage:false liveUploadData:nil timer:0];
        }
        else if (image != nil)
            description = [companion imageDescriptionFromImage:image stickers:nil caption:nil entities:nil optionalAssetUrl:nil allowRemoteCache:allowRemoteCache timer:0];
        if (description != nil)
            [subscriber putNext:description];
        [subscriber putCompletion];
        return nil;
    }];
    [self confirmAndProcessSignals:@[signal]];
}

@end
