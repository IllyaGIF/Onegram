#import "TGDialogFilterLinkController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDialogFilterSignals.h"
#import "TGDialogFiltersController.h"
#import "TGDialogFilterPeersController.h"
#import "TGGroupInfoUserCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomAlertView.h"

@interface TGDialogFilterLinkController ()
{
    TGDialogFilterInviteInfo *_info;
    NSArray *_peerIds;
    NSMutableArray *_selectedPeerIds;
    TGCollectionMenuSection *_peersSection;
    NSMutableDictionary *_peerItems;
    SMetaDisposable *_joinDisposable;
}

@end

@implementation TGDialogFilterLinkController

- (instancetype)initWithInfo:(TGDialogFilterInviteInfo *)info
{
    self = [super init];
    if (self != nil)
    {
        _info = info;
        _peerItems = [[NSMutableDictionary alloc] init];
        _joinDisposable = [[SMetaDisposable alloc] init];

        NSMutableArray *peerIds = [[NSMutableArray alloc] init];
        for (NSNumber *peerId in [info.peerIds arrayByAddingObjectsFromArray:info.memberPeerIds])
        {
            if (![peerIds containsObject:peerId] && [self itemForPeerId:peerId] != nil)
                [peerIds addObject:peerId];
        }
        _peerIds = peerIds;
        _selectedPeerIds = [[NSMutableArray alloc] init];
        for (NSNumber *peerId in info.peerIds)
        {
            if ([_peerIds containsObject:peerId])
                [_selectedPeerIds addObject:peerId];
        }

        bool existing = info.filterId != 0;
        self.title = existing ? TGLocalized(@"DialogFilters.ImportChatsTitle") : TGLocalized(@"DialogFilters.ImportTitle");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:false];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"DialogFilters.ImportAdd") style:UIBarButtonItemStyleDone target:self action:@selector(addPressed)] animated:false];

        NSString *text = existing ? TGLocalized(@"DialogFilters.ImportChatsInfo") : [[NSString alloc] initWithFormat:TGLocalized(@"DialogFilters.ImportInfo"), info.title];
        TGCollectionMenuSection *infoSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithText:text]]];
        infoSection.insets = UIEdgeInsetsMake(16.0f, 0.0f, 8.0f, 0.0f);
        [self.menuSections addSection:infoSection];

        _peersSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        _peersSection.insets = UIEdgeInsetsMake(8.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:_peersSection];

        [self rebuildPeers];
    }
    return self;
}

- (void)dealloc
{
    [_joinDisposable dispose];
}

- (TGGroupInfoUserCollectionItem *)itemForPeerId:(NSNumber *)peerId
{
    TGGroupInfoUserCollectionItem *item = _peerItems[peerId];
    if (item != nil)
        return item;
    item = [TGDialogFilterPeersController itemForPeerId:peerId.longLongValue conversations:_info.conversations];
    if (item == nil)
        return nil;
    item.displayCheck = true;
    if ([_info.memberPeerIds containsObject:peerId])
        item.customStatus = TGLocalized(@"DialogFilters.ImportAlreadyMember");
    else
    {
        __weak TGDialogFilterLinkController *weakSelf = self;
        int64_t value = peerId.longLongValue;
        item.pressed = ^
        {
            __strong TGDialogFilterLinkController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf togglePeerId:value];
        };
    }
    _peerItems[peerId] = item;
    return item;
}

- (void)rebuildPeers
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"DialogFilters.Chats")]];
    for (NSNumber *peerId in _peerIds)
    {
        TGGroupInfoUserCollectionItem *item = [self itemForPeerId:peerId];
        if (item == nil)
            continue;
        item.checkIsOn = [_selectedPeerIds containsObject:peerId] || [_info.memberPeerIds containsObject:peerId];
        [items addObject:item];
    }
    if (items.count == 1)
        [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"DialogFilters.NoChatsFound")]];
    [_peersSection replaceItems:items];
    [self.collectionView reloadData];
}

- (void)togglePeerId:(int64_t)peerId
{
    NSNumber *key = @(peerId);
    if ([_selectedPeerIds containsObject:key])
        [_selectedPeerIds removeObject:key];
    else
        [_selectedPeerIds addObject:key];
    ((TGGroupInfoUserCollectionItem *)_peerItems[key]).checkIsOn = [_selectedPeerIds containsObject:key];
}

- (void)cancelPressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)addPressed
{
    NSMutableArray *peerIds = [[NSMutableArray alloc] initWithArray:_selectedPeerIds];
    if (_info.filterId == 0)
    {
        for (NSNumber *peerId in _info.memberPeerIds)
        {
            if ([_peerIds containsObject:peerId] && ![peerIds containsObject:peerId])
                [peerIds addObject:peerId];
        }
    }
    if (peerIds.count == 0)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"DialogFilters.ImportSelectChats") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        return;
    }

    __weak TGDialogFilterLinkController *weakSelf = self;
    [_joinDisposable setDisposable:[[TGDialogFiltersController signalWithProgress:[TGDialogFilterSignals joinInvite:_info peerIds:peerIds]] startWithNext:nil error:^(id error)
    {
        [TGDialogFiltersController presentError:error];
    } completed:^
    {
        __strong TGDialogFilterLinkController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf.presentingViewController dismissViewControllerAnimated:true completion:nil];
    }]];
}

@end
