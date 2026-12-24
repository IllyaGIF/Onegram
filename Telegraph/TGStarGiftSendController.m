#import "TGStarGiftSendController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGCollectionMenuSection.h"
#import "TGCollectionMultilineInputItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGStarGiftHeaderCollectionItem.h"
#import "TGStarGift.h"
#import "TGStarGiftTileView.h"
#import "TGStarGiftsSignals.h"
#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGPaidMessagesConfirmation.h"
#import "TGPresentation.h"
#import "TGTelegramNetworking.h"
#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginUI.h"
#endif

@interface TGStarGiftSendController ()
{
    TGStarGift *_gift;
    int64_t _peerId;
    NSNumber *_balance;
    TGCollectionMultilineInputItem *_messageItem;
    TGSwitchCollectionItem *_hideNameItem;
    SMetaDisposable *_sendDisposable;
}

@end

@implementation TGStarGiftSendController

- (instancetype)initWithGift:(TGStarGift *)gift peerId:(int64_t)peerId balance:(NSNumber *)balance
{
    self = [super init];
    if (self != nil)
    {
        _gift = gift;
        _peerId = peerId;
        _balance = balance;
        _sendDisposable = [[SMetaDisposable alloc] init];
        [self setTitleText:TGLocalized(@"OnegramGifts.SendTitle")];

        NSString *recipient = TGPeerIdIsUser(peerId) ? [TGDatabaseInstance() loadUser:peerId].displayName : [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle;
        TGStarGiftHeaderCollectionItem *headerItem = [[TGStarGiftHeaderCollectionItem alloc] init];
        headerItem.gift = gift;
        headerItem.title = TGStarGiftStarsString(gift.stars);
        headerItem.subtitle = recipient.length == 0 ? nil : [[NSString alloc] initWithFormat:TGLocalized(@"OnegramGifts.SendTo"), recipient];
        TGCollectionMenuSection *headerSection = [[TGCollectionMenuSection alloc] initWithItems:@[headerItem]];
        headerSection.insets = UIEdgeInsetsZero;
        [self.menuSections addSection:headerSection];

        _messageItem = [[TGCollectionMultilineInputItem alloc] init];
        _messageItem.placeholder = TGLocalized(@"OnegramGifts.MessagePlaceholder");
        _messageItem.maxLength = 255;
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_messageItem]]];

        _hideNameItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramGifts.HideName") isOn:false];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
            _hideNameItem,
            [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"OnegramGifts.HideNameInfo")]
        ]]];

        TGButtonCollectionItem *sendItem = [[TGButtonCollectionItem alloc] initWithTitle:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramGifts.SendFor"), TGStarGiftStarsString(gift.stars)] action:@selector(sendPressed)];
        sendItem.alignment = NSTextAlignmentCenter;
        sendItem.deselectAutomatically = true;
        sendItem.titleColor = [TGPresentation current].pallete.collectionMenuAccentColor;
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[sendItem]]];
#if OG_PLUGINS_AVAILABLE
        [self requestPluginRows];
#endif
    }
    return self;
}

#if OG_PLUGINS_AVAILABLE
- (void)requestPluginRows
{
    NSDictionary *payload = @{
        @"sending": @true,
        @"giftId": @(_gift.giftId),
        @"title": _gift.title ?: @"",
        @"stars": @(_gift.stars),
        @"convertStars": @(_gift.convertStars),
        @"availabilityRemains": @(_gift.availabilityRemains),
        @"availabilityTotal": @(_gift.availabilityTotal),
        @"ownerPeerId": @(_peerId)
    };
    __weak TGStarGiftSendController *weakSelf = self;
    OGPluginUIGiftRowsAsync(payload, ^(NSArray *rows)
    {
        __strong TGStarGiftSendController *strongSelf = weakSelf;
        if (strongSelf != nil && rows.count != 0)
            [strongSelf addPluginRows:rows];
    });
}

- (void)addPluginRows:(NSArray *)rows
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (NSDictionary *row in rows)
    {
        NSString *title = [row[@"title"] isKindOfClass:[NSString class]] ? row[@"title"] : @"";
        NSString *text = title.length == 0 ? row[@"text"] : [[NSString alloc] initWithFormat:@"%@: %@", title, row[@"text"]];
        TGButtonCollectionItem *item = [[TGButtonCollectionItem alloc] initWithTitle:text action:@selector(pluginRowPressed:)];
        item.tag = [row[@"id"] integerValue];
        item.deselectAutomatically = true;
        [items addObject:item];
    }
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:items]];
    [self.collectionView reloadData];
}

- (void)pluginRowPressed:(TGButtonCollectionItem *)item
{
    OGPluginUIGiftRowPressed((int32_t)item.tag);
}
#endif

- (void)dealloc
{
    [_sendDisposable dispose];
}

- (void)sendPressed
{
    [self.view endEditing:true];
    if (_balance != nil && [_balance longLongValue] < _gift.stars)
    {
        [self presentTopUpWithRequiredStars:_gift.stars - [_balance longLongValue]];
        return;
    }
    __weak TGStarGiftSendController *weakSelf = self;
    NSString *message = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramGifts.SendConfirm"), TGStarGiftStarsString(_gift.stars)];
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramGifts.Send") completionBlock:^(bool okButtonPressed)
    {
        __strong TGStarGiftSendController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf commitSend];
    }];
}

- (void)presentTopUpWithRequiredStars:(int64_t)requiredStars
{
    __weak TGStarGiftSendController *weakSelf = self;
    [TGPaidMessagesConfirmation presentTopUpFromController:self title:TGLocalized(@"OnegramGifts.NotEnoughStars") requiredStars:requiredStars completion:^(bool toppedUp)
    {
        __strong TGStarGiftSendController *strongSelf = weakSelf;
        if (strongSelf == nil || !toppedUp)
            return;
        strongSelf->_balance = nil;
        [strongSelf sendPressed];
    }];
}

- (void)commitSend
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    __weak TGStarGiftSendController *weakSelf = self;
    [_sendDisposable setDisposable:[[[TGStarGiftsSignals sendGiftWithId:_gift.giftId toPeerId:_peerId message:_messageItem.text hideName:_hideNameItem.isOn] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error)
    {
        [progressWindow dismiss:true];
        if (error != nil && [[[TGTelegramNetworking instance] extractNetworkErrorType:error] isEqualToString:@"BALANCE_TOO_LOW"])
        {
            __strong TGStarGiftSendController *strongSelf = weakSelf;
            [strongSelf presentTopUpWithRequiredStars:0];
            return;
        }
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramGifts.SendFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        [progressWindow dismissWithSuccess];
        __strong TGStarGiftSendController *strongSelf = weakSelf;
        [strongSelf.navigationController.presentingViewController dismissViewControllerAnimated:true completion:nil];
    }]];
}

@end
