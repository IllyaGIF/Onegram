#import "OGShareViewController.h"
#import "OGShareItem.h"
#import "OGShareMessageView.h"
#import "OGSharePasscodeView.h"
#import "OGSharePickerView.h"
#import "OGShareSender.h"
#import "TGProgressAlert.h"

#import "../OnegramExtensions/OGExtensionAccount.h"
#import "../OnegramExtensions/OGExtensionPeer.h"
#import "../OnegramExtensions/OGExtensionSession.h"

@implementation OGShareViewController
{
    OGExtensionAuthorization *_authorization;
    OGExtensionAccount *_account;
    NSArray *_items;
    OGShareSheetView *_sheetView;
    OGShareSender *_sender;
    TGProgressAlert *_progressAlert;
    CGFloat _keyboardHeight;
    bool _isFinished;
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor clearColor];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChangeFrame:) name:UIKeyboardWillChangeFrameNotification object:nil];

    [OGShareItem removeTemporaryFiles];
    [OGShareItem loadItemsFromExtensionItems:self.extensionContext.inputItems completion:^(NSArray *items)
    {
        [self itemsLoaded:items];
    }];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)itemsLoaded:(NSArray *)items
{
    if (_isFinished)
        return;
    _items = items;
    _authorization = [OGExtensionAuthorization storedAuthorization];
    if (items.count == 0)
        [self showMessage:NSLocalizedString(@"OnegramShare.NothingToShare", nil)];
    else if (_authorization == nil)
        [self showMessage:NSLocalizedString(@"OnegramShare.LoginRequired", nil)];
    else if (_authorization.isProtected)
        [self showPasscode];
    else
        [self openAccount:[_authorization accountWithPasscode:nil]];
}

- (void)openAccount:(OGExtensionAccount *)account
{
    if (account == nil)
        [self showMessage:NSLocalizedString(@"OnegramShare.LoginRequired", nil)];
    else if (account.requiresTunnel)
        [self showMessage:NSLocalizedString(@"OnegramShare.TunnelRequired", nil)];
    else
    {
        _account = account;
        [self showPicker];
    }
}

- (void)showSheet:(OGShareSheetView *)sheetView
{
    __weak OGShareViewController *weakSelf = self;
    sheetView.cancelled = ^
    {
        [weakSelf cancel];
    };
    [_sheetView removeFromSuperview];
    _sheetView = sheetView;
    sheetView.frame = self.view.bounds;
    sheetView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self updateSheetInsets];
    [self.view addSubview:sheetView];
    [sheetView presentAnimated];
}

- (void)showMessage:(NSString *)text
{
    [self showSheet:[[OGShareMessageView alloc] initWithText:text]];
}

- (void)showPasscode
{
    OGSharePasscodeView *passcodeView = [[OGSharePasscodeView alloc] initWithSimplePasscode:_authorization.usesSimplePasscode];
    __weak OGShareViewController *weakSelf = self;
    passcodeView.passcodeEntered = ^(NSString *passcode)
    {
        [weakSelf unlockWithPasscode:passcode];
    };
    [self showSheet:passcodeView];
    [passcodeView beginEditing];
}

- (void)unlockWithPasscode:(NSString *)passcode
{
    OGExtensionAuthorization *authorization = _authorization;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        OGExtensionAccount *account = [authorization accountWithPasscode:passcode];
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [self passcodeCheckedWithAccount:account];
        });
    });
}

- (void)passcodeCheckedWithAccount:(OGExtensionAccount *)account
{
    if (_isFinished || ![_sheetView isKindOfClass:[OGSharePasscodeView class]])
        return;
    if (account == nil)
    {
        [(OGSharePasscodeView *)_sheetView rejectPasscode];
        return;
    }
    [_sheetView endEditing:true];
    [self openAccount:account];
}

- (void)showPicker
{
    OGExtensionPeer *savedMessages = [OGExtensionPeer selfPeerWithUserId:_account.userId title:NSLocalizedString(@"DialogList.SavedMessages", nil)];
    OGSharePickerView *pickerView = [[OGSharePickerView alloc] initWithDialogs:[@[savedMessages] arrayByAddingObjectsFromArray:_account.dialogs] contacts:_account.contacts];
    __weak OGShareViewController *weakSelf = self;
    pickerView.send = ^(NSArray *peers, NSString *comment)
    {
        [weakSelf sendToPeers:peers comment:comment];
    };
    [self showSheet:pickerView];
}

- (void)sendToPeers:(NSArray *)peers comment:(NSString *)comment
{
    if (_sender != nil)
        return;
    [_sheetView endEditing:true];

    __weak OGShareViewController *weakSelf = self;
    _progressAlert = [[TGProgressAlert alloc] initWithFrame:self.view.bounds];
    _progressAlert.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _progressAlert.text = NSLocalizedString(@"StoryReply.Sending", nil);
    _progressAlert.cancel = ^
    {
        [weakSelf cancel];
    };
    [self.view addSubview:_progressAlert];

    _sender = [[OGShareSender alloc] initWithAccount:_account items:_items comment:comment peers:peers];
    _sender.progress = ^(float progress)
    {
        [weakSelf sendingProgressed:progress];
    };
    _sender.completion = ^(NSError *error)
    {
        [weakSelf sendingFinishedWithError:error];
    };
    [_sender start];
}

- (void)sendingProgressed:(float)progress
{
    [_progressAlert setProgress:progress animated:true];
}

- (void)sendingFinishedWithError:(NSError *)error
{
    _sender = nil;
    [_progressAlert removeFromSuperview];
    _progressAlert = nil;
    if (error == nil)
        [self finishWithError:nil];
    else
        [self showSendingError:error];
}

- (NSString *)textForError:(NSError *)error
{
    switch (error.code)
    {
        case OGExtensionErrorFileUnreadable:
            return NSLocalizedString(@"OnegramShare.FileUnreadable", nil);
        case OGExtensionErrorFileTooLarge:
            return NSLocalizedString(@"OnegramShare.FileTooLarge", nil);
        default:
            return NSLocalizedString(@"OnegramShare.SendFailed", nil);
    }
}

- (void)showSendingError:(NSError *)error
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil message:[self textForError:error] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Common.OK", nil) style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:true completion:nil];
}

- (void)cancel
{
    [_sender cancel];
    _sender = nil;
    [self finishWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil]];
}

- (void)finishWithError:(NSError *)error
{
    if (_isFinished)
        return;
    _isFinished = true;
    [_progressAlert removeFromSuperview];
    NSExtensionContext *context = self.extensionContext;
    void (^completion)(void) = ^
    {
        [OGShareItem removeTemporaryFiles];
        if (error == nil)
            [context completeRequestReturningItems:@[] completionHandler:nil];
        else
            [context cancelRequestWithError:error];
    };
    if (_sheetView == nil)
        completion();
    else
        [_sheetView dismissWithCompletion:completion];
}

- (void)keyboardWillChangeFrame:(NSNotification *)notification
{
    CGRect keyboardFrame = [self.view convertRect:[notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    _keyboardHeight = MAX(0.0f, CGRectGetMaxY(self.view.bounds) - keyboardFrame.origin.y);
    [UIView animateWithDuration:[notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue] delay:0.0 options:(UIViewAnimationOptions)[notification.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16 animations:^
    {
        [self updateSheetInsets];
        [self->_sheetView layoutIfNeeded];
    } completion:nil];
}

- (UIEdgeInsets)currentSheetInsets
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
    return self.view.safeAreaInsets;
#else
    return UIEdgeInsetsMake(self.topLayoutGuide.length, 0.0f, 0.0f, 0.0f);
#endif
}

- (void)updateSheetInsets
{
    UIEdgeInsets insets = [self currentSheetInsets];
    insets.bottom = MAX(insets.bottom, _keyboardHeight);
    _sheetView.contentInsets = insets;
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    [self updateSheetInsets];
}

@end
