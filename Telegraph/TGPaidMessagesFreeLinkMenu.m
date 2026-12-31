#import "TGPaidMessagesFreeLinkMenu.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGPaidMessagesSignals.h"
#import "TGCustomAlertView.h"
#import "TGCustomActionSheet.h"
#import "TGShareMenu.h"
#import "TGSendMessageSignals.h"

@interface TGPaidMessagesFreeLinkMenu ()
{
    __weak UIViewController *_parentController;
    CGRect (^_sourceRect)(void);
    SMetaDisposable *_linkDisposable;
}

@end

@implementation TGPaidMessagesFreeLinkMenu

- (instancetype)initWithParentController:(UIViewController *)parentController sourceRect:(CGRect (^)(void))sourceRect
{
    self = [super init];
    if (self != nil)
    {
        _parentController = parentController;
        _sourceRect = [sourceRect copy];
        _linkDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_linkDisposable dispose];
}

- (void)present
{
    [self requestFreeLinkRevoke:false];
}

- (void)requestFreeLinkRevoke:(bool)revoke
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    __weak TGPaidMessagesFreeLinkMenu *weakSelf = self;
    [_linkDisposable setDisposable:[[[TGPaidMessagesSignals exportFreeLinkTemporary:false revoke:revoke] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPaidMessagesFreeLink *link)
    {
        [progressWindow dismiss:true];
        __strong TGPaidMessagesFreeLinkMenu *strongSelf = weakSelf;
        if (strongSelf != nil && link.url.length != 0)
            [strongSelf presentFreeLink:link];
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"PaidMessages.Settings.SaveFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)presentFreeLink:(TGPaidMessagesFreeLink *)link
{
    NSString *url = link.url;
    __weak TGPaidMessagesFreeLinkMenu *weakSelf = self;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"PaidMessages.Settings.FreeLinkCopy") action:@"copy"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"PaidMessages.Settings.FreeLinkShare") action:@"share"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"PaidMessages.Settings.FreeLinkRevoke") action:@"revoke" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:url actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGPaidMessagesFreeLinkMenu *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"copy"])
            [[UIPasteboard generalPasteboard] setString:url];
        else if ([action isEqualToString:@"share"])
            [strongSelf shareFreeLink:url];
        else if ([action isEqualToString:@"revoke"])
            [strongSelf requestFreeLinkRevoke:true];
    } target:self];
    [actionSheet showInView:_parentController.view];
}

- (void)shareFreeLink:(NSString *)url
{
    UIViewController *parentController = _parentController;
    if (parentController == nil)
        return;
    [TGShareMenu presentInParentController:(TGViewController *)parentController menuController:nil buttonTitle:TGLocalized(@"ShareMenu.CopyShareLink") buttonAction:^
    {
        [[UIPasteboard generalPasteboard] setString:url];
    } shareAction:^(NSArray *peerIds, NSString *caption)
    {
        [[TGShareSignals shareText:url toPeerIds:peerIds caption:caption] startWithNext:nil];
    } externalShareItemSignal:[SSignal single:[NSURL URLWithString:url]] sourceView:parentController.view sourceRect:_sourceRect barButtonItem:nil];
}

@end
