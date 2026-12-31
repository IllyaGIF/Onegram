#import "TGContactPhotoMenu.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGLegacyComponentsContext.h"
#import "TGPresentation.h"
#import "TGProfileSignals.h"
#import "TGWebSearchController.h"

static const NSTimeInterval TGContactPhotoPickerDismissDuration = 0.35;

@interface TGContactPhotoMenu ()
{
    __weak TGViewController *_parentController;
    TGUser *_user;
    TGMediaAvatarMenuMixin *_avatarMixin;
    SMetaDisposable *_updateDisposable;
}

@end

@implementation TGContactPhotoMenu

- (instancetype)initWithParentController:(TGViewController *)parentController user:(TGUser *)user
{
    self = [super init];
    if (self != nil)
    {
        _parentController = parentController;
        _user = user;
        _updateDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)presentForSuggestion:(bool)suggestion sourceRect:(CGRect (^)(void))sourceRect
{
    TGViewController *parentController = _parentController;
    if (parentController == nil)
        return;
    _avatarMixin = [[TGMediaAvatarMenuMixin alloc] initWithContext:[TGLegacyComponentsContext shared] parentController:parentController hasDeleteButton:false hasViewButton:false personalPhoto:true saveEditedPhotos:TGAppDelegateInstance.saveEditedPhotos saveCapturedMedia:TGAppDelegateInstance.saveCapturedMedia];
    _avatarMixin.sourceRect = sourceRect;
    
    __weak TGContactPhotoMenu *weakSelf = self;
    _avatarMixin.didFinishWithImage = ^(UIImage *image)
    {
        __strong TGContactPhotoMenu *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_avatarMixin = nil;
        if (image == nil)
            return;
        TGDispatchAfter(TGContactPhotoPickerDismissDuration, dispatch_get_main_queue(), ^
        {
            [strongSelf confirmPhoto:image suggestion:suggestion];
        });
    };
    _avatarMixin.videoCoverPrompt = TGLocalized(suggestion ? @"PhotoEditor.SelectCoverFrameSuggestion" : @"PhotoEditor.SelectCoverFrame");
    _avatarMixin.didFinishWithVideo = ^(UIImage *coverImage, AVAsset *videoAsset, TGVideoEditAdjustments *adjustments, NSTimeInterval coverPosition)
    {
        __strong TGContactPhotoMenu *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_avatarMixin = nil;
        TGDispatchAfter(TGContactPhotoPickerDismissDuration, dispatch_get_main_queue(), ^
        {
            [strongSelf confirmVideo:videoAsset coverImage:coverImage adjustments:adjustments coverPosition:coverPosition suggestion:suggestion];
        });
    };
    _avatarMixin.didDismiss = ^
    {
        __strong TGContactPhotoMenu *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_avatarMixin = nil;
    };
    _avatarMixin.requestSearchController = ^TGViewController *(TGMediaAssetsController *assetsController)
    {
        __strong TGContactPhotoMenu *strongSelf = weakSelf;
        return [strongSelf searchControllerForAssetsController:assetsController];
    };
    [_avatarMixin present];
}

- (TGViewController *)searchControllerForAssetsController:(TGMediaAssetsController *)assetsController
{
    TGWebSearchController *searchController = [[TGWebSearchController alloc] initWithContext:[TGLegacyComponentsContext shared] forAvatarSelection:true embedded:true allowGrouping:false];
    searchController.presentation = TGPresentation.current;
    
    __weak TGMediaAssetsController *weakAssetsController = assetsController;
    __weak TGWebSearchController *weakSearchController = searchController;
    searchController.avatarCompletionBlock = ^(UIImage *image)
    {
        __strong TGMediaAssetsController *strongAssetsController = weakAssetsController;
        if (strongAssetsController.avatarCompletionBlock != nil)
            strongAssetsController.avatarCompletionBlock(image);
    };
    searchController.dismiss = ^
    {
        __strong TGWebSearchController *strongSearchController = weakSearchController;
        [strongSearchController dismissEmbeddedAnimated:true];
    };
    searchController.parentNavigationController = assetsController;
    [searchController presentEmbeddedInController:assetsController animated:true];
    return searchController;
}

- (void)confirmPhoto:(UIImage *)image suggestion:(bool)suggestion
{
    NSString *name = _user.displayFirstName ?: @"";
    NSString *text = suggestion ? [[NSString alloc] initWithFormat:TGLocalized(@"UserInfo.SuggestPhoto.AlertPhotoText"), name] : [[NSString alloc] initWithFormat:TGLocalized(@"UserInfo.SetCustomPhoto.AlertPhotoText"), name, name];
    NSString *buttonTitle = TGLocalized(suggestion ? @"UserInfo.SuggestPhoto.AlertSuggest" : @"UserInfo.SetCustomPhoto.AlertSet");
    [TGCustomAlertView presentAlertWithTitle:nil message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:buttonTitle completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [self performUpdate:suggestion ? [TGProfileSignals suggestPhoto:image toUserId:_user.uid] : [TGProfileSignals setPhoto:image forUserId:_user.uid]];
    }];
}

- (void)confirmVideo:(AVAsset *)videoAsset coverImage:(UIImage *)coverImage adjustments:(TGVideoEditAdjustments *)adjustments coverPosition:(NSTimeInterval)coverPosition suggestion:(bool)suggestion
{
    NSString *name = _user.displayFirstName ?: @"";
    NSString *text = suggestion ? [[NSString alloc] initWithFormat:TGLocalized(@"UserInfo.SuggestPhoto.AlertVideoText"), name] : [[NSString alloc] initWithFormat:TGLocalized(@"UserInfo.SetCustomPhoto.AlertVideoText"), name, name];
    NSString *buttonTitle = TGLocalized(suggestion ? @"UserInfo.SuggestPhoto.AlertSuggest" : @"UserInfo.SetCustomPhoto.AlertSet");
    [TGCustomAlertView presentAlertWithTitle:nil message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:buttonTitle completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [self performUpdate:[TGProfileSignals updateContactPhoto:coverImage videoAsset:videoAsset adjustments:adjustments coverPosition:coverPosition suggestion:suggestion userId:_user.uid]];
    }];
}

- (void)presentResetConfirmation
{
    [TGCustomAlertView presentAlertWithTitle:nil message:[[NSString alloc] initWithFormat:TGLocalized(@"UserInfo.ResetToOriginalAlertText"), _user.displayFirstName ?: @""] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"UserInfo.ResetToOriginalAlertReset") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [self performUpdate:[TGProfileSignals resetPhotoForUserId:_user.uid]];
    }];
}

- (void)performUpdate:(SSignal *)signal
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    [_updateDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        [progressWindow dismissWithSuccess];
    }]];
}

@end
