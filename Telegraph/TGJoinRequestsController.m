#import "TGJoinRequestsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGChatInviteLink.h"
#import "TGChatInviteLinkSignals.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGUsernameCollectionItem.h"
#import "TGUserSubtitleCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGCustomActionSheet.h"
#import "TGPresentation.h"

static const int32_t TGJoinRequestsPageSize = 50;

@interface TGJoinRequestsController () {
    int64_t _peerId;
    int64_t _accessHash;
    bool _isBroadcast;
    
    NSString *_query;
    NSArray *_requesters;
    int32_t _requestersCount;
    bool _loaded;
    
    TGUsernameCollectionItem *_searchItem;
    
    SMetaDisposable *_loadDisposable;
    SMetaDisposable *_actionDisposable;
    STimer *_searchTimer;
}

@end

@implementation TGJoinRequestsController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    self = [super init];
    if (self != nil) {
        _peerId = peerId;
        _accessHash = accessHash;
        
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        _isBroadcast = TGPeerIdIsChannel(peerId) && !conversation.isChannelGroup;
        
        self.title = TGLocalized(@"JoinRequests.Title");
        
        _loadDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        __weak TGJoinRequestsController *weakSelf = self;
        _searchItem = [[TGUsernameCollectionItem alloc] init];
        _searchItem.placeholder = TGLocalized(@"Common.Search");
        _searchItem.usernameValid = true;
        _searchItem.clearable = true;
        _searchItem.usernameChanged = ^(NSString *text) {
            __strong TGJoinRequestsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _queryChanged:text];
        };
        
        [self _rebuild];
        [self _loadAppending:false];
    }
    return self;
}

- (void)dealloc {
    [_loadDisposable dispose];
    [_actionDisposable dispose];
    [_searchTimer invalidate];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"JoinRequests.Actions") style:UIBarButtonItemStylePlain target:self action:@selector(actionsPressed)]];
}

- (void)_queryChanged:(NSString *)query {
    _query = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [_searchTimer invalidate];
    __weak TGJoinRequestsController *weakSelf = self;
    _searchTimer = [[STimer alloc] initWithTimeout:0.4 repeat:false completion:^{
        __strong TGJoinRequestsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _loadAppending:false];
    } queue:[SQueue mainQueue]];
    [_searchTimer start];
}

- (void)_loadAppending:(bool)append {
    TGChatInviteImporter *offset = append ? _requesters.lastObject : nil;
    __weak TGJoinRequestsController *weakSelf = self;
    [_loadDisposable setDisposable:[[[TGChatInviteLinkSignals importersForPeerId:_peerId accessHash:_accessHash link:nil requested:true query:_query offset:offset limit:TGJoinRequestsPageSize] deliverOn:[SQueue mainQueue]] startWithNext:^(TGChatInviteImporterList *list) {
        __strong TGJoinRequestsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSMutableArray *requesters = append ? [[NSMutableArray alloc] initWithArray:strongSelf->_requesters] : [[NSMutableArray alloc] init];
        [requesters addObjectsFromArray:list.importers];
        strongSelf->_requesters = requesters;
        strongSelf->_requestersCount = list.count;
        strongSelf->_loaded = true;
        [strongSelf _rebuild];
    } error:^(__unused id error) {
        __strong TGJoinRequestsController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_loaded = true;
            [strongSelf _rebuild];
        }
    } completed:nil]];
}

- (void)_rebuild {
    bool initial = self.menuSections.sections.count == 0;
    if (initial) {
        TGCollectionMenuSection *searchSection = [[TGCollectionMenuSection alloc] initWithItems:@[_searchItem]];
        searchSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:searchSection];
    }
    
    __weak TGJoinRequestsController *weakSelf = self;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if (_requesters.count != 0)
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[effectiveLocalization() getPluralized:@"InviteLink.RequestedHeader" count:MAX(_requestersCount, (int32_t)_requesters.count)]]];
    for (TGChatInviteImporter *importer in _requesters) {
        TGUser *user = [TGDatabaseInstance() loadUser:importer.userId];
        if (user == nil)
            continue;
        int64_t userId = importer.userId;
        TGUserSubtitleCollectionItem *item = [[TGUserSubtitleCollectionItem alloc] initWithUser:user subtitle:[NSString stringWithFormat:TGLocalized(@"InviteLink.RequestedAt"), [TGDateUtils stringForMessageListDate:importer.date]] selected:^(__unused TGUserSubtitleCollectionItem *item) {
            __strong TGJoinRequestsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _requesterSelected:userId];
        }];
        item.comment = importer.about;
        [items addObject:item];
    }
    if ((int32_t)_requesters.count < _requestersCount) {
        TGButtonCollectionItem *moreItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.ShowMore") action:@selector(loadMorePressed)];
        moreItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
        moreItem.deselectAutomatically = true;
        [items addObject:moreItem];
    }
    if (_loaded && _requesters.count == 0)
        [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_query.length != 0 ? @"JoinRequests.NoResults" : (_isBroadcast ? @"JoinRequests.EmptyChannel" : @"JoinRequests.EmptyGroup"))]];
    else if (_requesters.count != 0)
        [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"JoinRequests.InfoChannel" : @"JoinRequests.InfoGroup")]];
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    section.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
    if (initial) {
        [self.menuSections addSection:section];
        [self.collectionView reloadData];
    } else {
        [self.menuSections replaceSection:1 withSection:section];
        [self.collectionView reloadSections:[NSIndexSet indexSetWithIndex:1]];
    }
}

- (void)loadMorePressed {
    [self _loadAppending:true];
}

- (void)actionsPressed {
    if (_requesters.count == 0)
        return;
    __weak TGJoinRequestsController *weakSelf = self;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(_isBroadcast ? @"JoinRequests.ApproveAllChannel" : @"JoinRequests.ApproveAllGroup") action:@"approve"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"JoinRequests.DismissAll") action:@"dismiss" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action) {
        __strong TGJoinRequestsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"approve"])
            [strongSelf _process:[TGChatInviteLinkSignals processAllJoinRequestsForPeerId:strongSelf->_peerId accessHash:strongSelf->_accessHash link:nil approve:true]];
        else if ([action isEqualToString:@"dismiss"])
            [strongSelf _process:[TGChatInviteLinkSignals processAllJoinRequestsForPeerId:strongSelf->_peerId accessHash:strongSelf->_accessHash link:nil approve:false]];
    } target:self] showInView:self.view];
}

- (void)_requesterSelected:(int64_t)userId {
    __weak TGJoinRequestsController *weakSelf = self;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(_isBroadcast ? @"JoinRequests.ApproveChannel" : @"JoinRequests.ApproveGroup") action:@"approve"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"JoinRequests.Dismiss") action:@"dismiss" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"JoinRequests.OpenProfile") action:@"profile"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action) {
        __strong TGJoinRequestsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"approve"])
            [strongSelf _process:[TGChatInviteLinkSignals processJoinRequestForPeerId:strongSelf->_peerId accessHash:strongSelf->_accessHash userId:userId approve:true]];
        else if ([action isEqualToString:@"dismiss"])
            [strongSelf _process:[TGChatInviteLinkSignals processJoinRequestForPeerId:strongSelf->_peerId accessHash:strongSelf->_accessHash userId:userId approve:false]];
        else if ([action isEqualToString:@"profile"])
            [[TGInterfaceManager instance] navigateToProfileOfUser:userId];
    } target:self] showInView:self.view];
}

- (void)_process:(SSignal *)signal {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGJoinRequestsController *weakSelf = self;
    [_actionDisposable setDisposable:[[[signal deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^{
        __strong TGJoinRequestsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _loadAppending:false];
    }]];
}

@end
