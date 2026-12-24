#import "TGMessageReactionMenuBinding.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGPresentation.h"
#import "TGMessageContextMenu.h"
#import "TGMessageReactionsLayout.h"
#import "TGMessageReactionListSignals.h"
#import "TGMessageReactionListController.h"
#import "TGMessageReactionAvatarsView.h"

NSString *const TGMessageReactionMenuReactedAction = @"reactedList";
NSString *const TGMessageReactionMenuSeenAction = @"seenList";

static NSString *const TGMessageReactionMenuPendingTitle = @"…";

typedef enum {
    TGMessageReactionMenuContentGeneric = 0,
    TGMessageReactionMenuContentVoice = 1,
    TGMessageReactionMenuContentRound = 2
} TGMessageReactionMenuContent;

static TGMessageReactionMenuContent TGMessageReactionMenuContentForMessage(TGMessage *message)
{
    for (id media in message.mediaAttachments)
    {
        if ([media isKindOfClass:[TGDocumentMediaAttachment class]])
        {
            if ([(TGDocumentMediaAttachment *)media isVoice])
                return TGMessageReactionMenuContentVoice;
            if ([(TGDocumentMediaAttachment *)media isRoundVideo])
                return TGMessageReactionMenuContentRound;
        }
        else if ([media isKindOfClass:[TGAudioMediaAttachment class]])
            return TGMessageReactionMenuContentVoice;
        else if ([media isKindOfClass:[TGVideoMediaAttachment class]] && ((TGVideoMediaAttachment *)media).roundMessage)
            return TGMessageReactionMenuContentRound;
    }
    return TGMessageReactionMenuContentGeneric;
}

static NSString *TGMessageReactionMenuReactionTitle(NSInteger count)
{
    return [effectiveLocalization() getPluralized:@"MessageReactions.ReactionCount" count:(int32_t)count];
}

@interface TGMessageReactionMenuBinding ()
{
    __weak TGMessageContextMenu *_menu;
    __weak TGMessageReactionAvatarsView *_avatarsView;
    NSString *_action;
    int64_t _peerId;
    int32_t _messageId;
    TGMessageReactionMenuContent _content;

    bool _showsReactions;
    bool _showsRead;
    NSInteger _reactionCount;
    NSArray *_recentEntries;
    NSArray *_readEntries;
    bool _readFailed;

    SMetaDisposable *_detailsDisposable;
    SMetaDisposable *_readDisposable;
}

@end

@implementation TGMessageReactionMenuBinding

+ (NSDictionary *)menuActionForMessage:(TGMessage *)message peerId:(int64_t)peerId messageRead:(bool)messageRead
{
    if (TGPeerIdIsUser(peerId))
        return nil;
    if ([TGMessageReactionListController canViewReactionListForMessage:message peerId:peerId])
    {
        NSInteger count = [TGMessageReactionListSignals totalCountOfItems:[TGMessageReactionListSignals itemsForMessage:message]];
        return @{@"title": TGMessageReactionMenuReactionTitle(count), @"action": TGMessageReactionMenuReactedAction};
    }
    if ([TGMessageReactionListController canViewReadParticipantsForMessage:message peerId:peerId messageRead:messageRead])
        return @{@"title": TGMessageReactionMenuPendingTitle, @"action": TGMessageReactionMenuSeenAction};
    return nil;
}

+ (void)bindMenu:(TGMessageContextMenu *)menu message:(TGMessage *)message peerId:(int64_t)peerId messageRead:(bool)messageRead
{
    NSDictionary *action = [self menuActionForMessage:message peerId:peerId messageRead:messageRead];
    if (menu == nil || action == nil)
        return;

    TGMessageReactionMenuBinding *binding = [[TGMessageReactionMenuBinding alloc] init];
    binding->_menu = menu;
    binding->_action = action[@"action"];
    binding->_peerId = peerId;
    binding->_messageId = message.mid;
    binding->_content = TGMessageReactionMenuContentForMessage(message);
    binding->_showsReactions = [binding->_action isEqualToString:TGMessageReactionMenuReactedAction];
    binding->_showsRead = [TGMessageReactionListController canViewReadParticipantsForMessage:message peerId:peerId messageRead:messageRead];
    binding->_reactionCount = binding->_showsReactions ? [TGMessageReactionListSignals totalCountOfItems:[TGMessageReactionListSignals itemsForMessage:message]] : 0;
    binding->_detailsDisposable = [[SMetaDisposable alloc] init];
    binding->_readDisposable = [[SMetaDisposable alloc] init];

    TGPresentation *presentation = TGPresentation.current;
    TGMessageReactionAvatarsView *avatarsView = [[TGMessageReactionAvatarsView alloc] initWithFrame:CGRectZero];
    avatarsView.borderColor = presentation.pallete.menuBackgroundColor ?: presentation.pallete.collectionMenuCellBackgroundColor;
    avatarsView.lifetimeContext = binding;
    binding->_avatarsView = avatarsView;

    TGMessageReactionDetails *details = binding->_showsReactions ? [TGMessageReactionListSignals cachedDetailsForPeerId:peerId messageId:message.mid] : nil;
    if (details != nil && [details matchesSummary:[TGMessageReactionsModel summaryForMessage:message]])
        binding->_recentEntries = details.recentEntries;
    [binding updateAvatars];
    [menu setAccessoryView:avatarsView forAction:binding->_action];
    [binding load];
}

- (void)dealloc
{
    [_detailsDisposable dispose];
    [_readDisposable dispose];
}

- (void)load
{
    __weak TGMessageReactionMenuBinding *weakSelf = self;
    if (_showsReactions)
    {
        [_detailsDisposable setDisposable:[[[TGMessageReactionListSignals detailsForPeerId:_peerId messageId:_messageId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMessageReactionDetails *details)
        {
            __strong TGMessageReactionMenuBinding *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf applyDetails:details];
        } error:^(__unused id error)
        {
        } completed:nil]];
    }
    if (_showsRead)
    {
        [_readDisposable setDisposable:[[[TGMessageReactionListSignals readParticipantsForPeerId:_peerId messageId:_messageId] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *entries)
        {
            __strong TGMessageReactionMenuBinding *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_readEntries = entries;
            [strongSelf updateMenu];
        } error:^(__unused id error)
        {
            __strong TGMessageReactionMenuBinding *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_readFailed = true;
            [strongSelf updateMenu];
        } completed:nil]];
    }
}

- (void)applyDetails:(TGMessageReactionDetails *)details
{
    NSInteger count = [details totalCount];
    if (count == 0)
        return;
    if (details.canSeeList)
    {
        _reactionCount = count;
        _recentEntries = details.recentEntries;
    }
    else
    {
        _showsReactions = false;
        _reactionCount = 0;
        _recentEntries = nil;
    }
    [self updateMenu];
}

- (NSArray *)resolvedPeersForEntries:(NSArray *)entries
{
    NSMutableArray *peers = [[NSMutableArray alloc] init];
    NSMutableSet *peerIds = [[NSMutableSet alloc] init];
    for (TGMessageReactionEntry *entry in entries)
    {
        if ([peerIds containsObject:@(entry.peerId)])
            continue;
        id peer = [TGMessageReactionAvatarsView peerWithId:entry.peerId];
        if (peer == nil)
            continue;
        [peerIds addObject:@(entry.peerId)];
        [peers addObject:peer];
        if (peers.count == 3)
            break;
    }
    return peers;
}

- (void)updateAvatars
{
    NSArray *peers = _showsReactions ? [self resolvedPeersForEntries:_recentEntries] : @[];
    if (peers.count == 0 && _showsRead)
        peers = [self resolvedPeersForEntries:_readEntries];
    [_avatarsView setPeers:peers presentation:TGPresentation.current];
}

- (NSString *)title
{
    NSInteger readCount = (NSInteger)_readEntries.count;
    if (_showsReactions && _reactionCount > 0)
    {
        if (_showsRead && readCount > _reactionCount)
            return [[NSString alloc] initWithFormat:TGLocalized(@"MessageReactions.ReactedOfSeen"), [[NSString alloc] initWithFormat:@"%d", (int)_reactionCount], [[NSString alloc] initWithFormat:@"%d", (int)readCount]];
        return TGMessageReactionMenuReactionTitle(_reactionCount);
    }
    if (!_showsRead || _readFailed)
        return nil;
    if (_readEntries == nil)
        return TGMessageReactionMenuPendingTitle;
    if (readCount == 0)
    {
        if (_content == TGMessageReactionMenuContentVoice)
            return TGLocalized(@"MessageReactions.NobodyListened");
        if (_content == TGMessageReactionMenuContentRound)
            return TGLocalized(@"MessageReactions.NobodyWatched");
        return TGLocalized(@"MessageReactions.NobodyViewed");
    }
    NSString *key = @"MessageReactions.SeenCount";
    if (_content == TGMessageReactionMenuContentVoice)
        key = @"MessageReactions.ListenedCount";
    else if (_content == TGMessageReactionMenuContentRound)
        key = @"MessageReactions.WatchedCount";
    return [effectiveLocalization() getPluralized:key count:(int32_t)readCount];
}

- (void)updateMenu
{
    __strong TGMessageContextMenu *menu = _menu;
    __strong TGMessageReactionAvatarsView *avatarsView = _avatarsView;
    if (menu == nil || avatarsView == nil)
        return;
    [self updateAvatars];
    [menu setAccessoryView:avatarsView forAction:_action];
    [menu setInfoTitle:[self title] forAction:_action];
}

@end
