#import "TGPaidReactionSheet.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGTLDynamic.h"
#import "TGPaidMessagesConfirmation.h"
#import "TGPaidMessagesSignals.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGOnegramSettings.h"

static const int64_t TGPaidReactionMaximumCount = 10000;

@implementation TGPaidReactionSheet

+ (NSArray *)amounts
{
    return @[@1, @5, @10, @25, @50, @100, @250];
}

+ (SSignal *)sendCount:(int32_t)count messageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash anonymous:(bool)anonymous
{
    TLInputPeer *inputPeer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    uint32_t randomPart = 0;
    arc4random_buf(&randomPart, sizeof(randomPart));
    int64_t randomId = ((int64_t)[[NSDate date] timeIntervalSince1970] << 32) | (int64_t)randomPart;
    NSDictionary *parameters = @{
        @"peer": inputPeer,
        @"msg_id": @(messageId),
        @"count": @(count),
        @"random_id": @(randomId),
        @"private": [TGTLDynamicObject objectWithConstructor:anonymous ? @"paidReactionPrivacyAnonymous" : @"paidReactionPrivacyDefault" fields:@{}]
    };
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.sendPaidReaction" parameters:parameters dynamicTypes:[NSSet set]] map:^id(id updates)
    {
        if (updates != nil)
            [[TGTelegramNetworking instance] addUpdates:updates];
        return @(count);
    }];
}

+ (NSString *)errorTextForError:(id)error
{
    NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
    if ([errorType hasPrefix:@"PAID_REACTION"] || [errorType isEqualToString:@"REACTION_INVALID"] || [errorType isEqualToString:@"CHAT_WRITE_FORBIDDEN"])
        return TGLocalized(@"PaidReaction.ErrorUnavailable");
    if ([errorType hasPrefix:@"FLOOD_WAIT"])
        return TGLocalized(@"PaidReaction.ErrorFlood");
    return errorType.length != 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"PaidReaction.ErrorGeneric"), errorType] : TGLocalized(@"PaidReaction.ErrorUnavailable");
}

+ (void)commitCount:(int64_t)count messageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash anonymous:(bool)anonymous
{
    if (count <= 0 || count > TGPaidReactionMaximumCount)
        return;
    [[[self sendCount:(int32_t)count messageId:messageId peerId:peerId accessHash:accessHash anonymous:anonymous] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error)
    {
        if ([[[TGTelegramNetworking instance] extractNetworkErrorType:error] isEqualToString:@"BALANCE_TOO_LOW"])
        {
            [TGPaidMessagesConfirmation presentTopUpFromController:nil title:TGLocalized(@"PaidReaction.ErrorBalance") requiredStars:0 completion:^(bool toppedUp)
            {
                if (toppedUp)
                    [self commitCount:count messageId:messageId peerId:peerId accessHash:accessHash anonymous:anonymous];
            }];
            return;
        }
        [TGCustomAlertView presentAlertWithTitle:nil message:[self errorTextForError:error] cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

+ (void)showWithBalance:(NSNumber *)balance messageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash inView:(UIView *)view
{
    if (view.window == nil)
        return;
    bool anonymous = [TGOnegramSettings boolForKey:TGOnegramSettingMessagesPaidReactionAnonymous];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSNumber *amount in [self amounts])
    {
        if (balance != nil && [amount longLongValue] > [balance longLongValue] && [amount longLongValue] != 1)
            continue;
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[TGPaidMessagesSignals starsString:[amount longLongValue]] action:[amount stringValue]]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:anonymous ? TGLocalized(@"PaidReaction.ShowMe") : TGLocalized(@"PaidReaction.Anonymous") action:@"privacy"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    NSString *privacyLine = anonymous ? TGLocalized(@"PaidReaction.TitleAnonymous") : TGLocalized(@"PaidReaction.TitleVisible");
    NSString *title = balance != nil ? [[NSString alloc] initWithFormat:@"%@\n%@\n%@", TGLocalized(@"PaidReaction.Title"), [[NSString alloc] initWithFormat:TGLocalized(@"PaidReaction.Balance"), [TGPaidMessagesSignals starsString:[balance longLongValue]]], privacyLine] : [[NSString alloc] initWithFormat:@"%@\n%@", TGLocalized(@"PaidReaction.Title"), privacyLine];
    __weak UIView *weakView = view;
    [[[TGCustomActionSheet alloc] initWithTitle:title actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"privacy"])
        {
            [TGOnegramSettings setBool:!anonymous forKey:TGOnegramSettingMessagesPaidReactionAnonymous];
            __strong UIView *strongView = weakView;
            if (strongView != nil)
                [self showWithBalance:balance messageId:messageId peerId:peerId accessHash:accessHash inView:strongView];
        }
        else if (![action isEqualToString:@"cancel"])
            [self commitCount:[action longLongValue] messageId:messageId peerId:peerId accessHash:accessHash anonymous:anonymous];
    } target:self] showInView:view];
}

+ (void)presentForMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash inView:(UIView *)view
{
    __weak UIView *weakView = view;
    [[[[TGPaidMessagesSignals starsBalance] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *balance)
    {
        __strong UIView *strongView = weakView;
        if (strongView != nil)
            [self showWithBalance:[balance isKindOfClass:[NSNumber class]] ? balance : nil messageId:messageId peerId:peerId accessHash:accessHash inView:strongView];
    } error:^(__unused id error)
    {
        __strong UIView *strongView = weakView;
        if (strongView != nil)
            [self showWithBalance:nil messageId:messageId peerId:peerId accessHash:accessHash inView:strongView];
    } completed:nil];
}

@end
