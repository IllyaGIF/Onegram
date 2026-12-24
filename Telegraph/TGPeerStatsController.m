#import "TGPeerStatsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGStatsSignals.h"
#import "TGStatsGraph.h"
#import "TGMessageStatsController.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGBlockVariantCollectionItem.h"
#import "TGStatsGraphCollectionItem.h"
#import "TGUserSubtitleCollectionItem.h"

#import "TGPresentation.h"

@interface TGPeerStatsController () {
    TGConversation *_conversation;
    bool _isBroadcast;
    int32_t _datacenterId;
    bool _loaded;
    NSString *_errorText;
    
    id _stats;
    SMetaDisposable *_loadDisposable;
    SDisposableSet *_graphDisposables;
    TGActivityIndicatorView *_activityIndicator;
}

@end

@implementation TGPeerStatsController

- (instancetype)initWithConversation:(TGConversation *)conversation {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _isBroadcast = !conversation.isChannelGroup;
        _loadDisposable = [[SMetaDisposable alloc] init];
        _graphDisposables = [[SDisposableSet alloc] init];
        
        self.title = TGLocalized(@"PeerStats.Title");
        
        int64_t peerId = conversation.conversationId;
        int64_t accessHash = conversation.accessHash;
        bool isBroadcast = _isBroadcast;
        bool dark = TGPresentation.current.pallete.isDark;
        SSignal *signal = [[TGStatsSignals datacenterIdForPeerId:peerId] mapToSignal:^SSignal *(NSNumber *datacenterId) {
            SSignal *statsSignal = isBroadcast ? [TGStatsSignals broadcastStatsForPeerId:peerId accessHash:accessHash datacenterId:[datacenterId intValue] dark:dark] : [TGStatsSignals megagroupStatsForPeerId:peerId accessHash:accessHash datacenterId:[datacenterId intValue] dark:dark];
            return [statsSignal mapToSignal:^SSignal *(id stats) {
                return [[TGStatsSignals datacenterIdForPeerId:peerId] map:^id(NSNumber *resolvedDatacenterId) {
                    return @[stats, resolvedDatacenterId];
                }];
            }];
        }];
        __weak TGPeerStatsController *weakSelf = self;
        [_loadDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *result) {
            __strong TGPeerStatsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_stats = result[0];
            strongSelf->_datacenterId = [result[1] intValue];
            strongSelf->_loaded = true;
            [strongSelf _rebuild];
        } error:^(__unused id error) {
            __strong TGPeerStatsController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                strongSelf->_loaded = true;
                strongSelf->_errorText = TGLocalized(@"PeerStats.Unavailable");
                [strongSelf _rebuild];
            }
        } completed:nil]];
    }
    return self;
}

- (void)dealloc {
    [_loadDisposable dispose];
    [_graphDisposables dispose];
}

- (void)loadView {
    [super loadView];
    
    if (!_loaded) {
        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityIndicator.color = self.presentation.pallete.collectionMenuSpinnerColor;
        _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - _activityIndicator.frame.size.width) / 2.0f), CGFloor((self.view.frame.size.height - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
        [_activityIndicator startAnimating];
        [self.view addSubview:_activityIndicator];
    }
}

- (TGVariantCollectionItem *)_valueItem:(NSString *)title value:(NSString *)value {
    TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:title variant:value action:NULL];
    item.selectable = false;
    item.hideArrow = true;
    return item;
}

- (void)_addAbsValue:(TLStatsAbsValueAndPrev *)value title:(NSString *)title items:(NSMutableArray *)items {
    if (value == nil)
        return;
    [items addObject:[self _valueItem:title value:[TGStatsGraph valueString:value.current previous:value.previous]]];
}

- (void)_addGraph:(TLStatsGraph *)graph title:(NSString *)title {
    if (graph == nil || [graph isKindOfClass:[TLStatsGraph$statsGraphError class]])
        return;
    TGStatsGraphCollectionItem *item = [[TGStatsGraphCollectionItem alloc] init];
    item.placeholderText = TGLocalized(@"PeerStats.Loading");
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:title], item]];
    section.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:section];
    
    __weak TGPeerStatsController *weakSelf = self;
    __weak TGStatsGraphCollectionItem *weakItem = item;
    [_graphDisposables add:[[[TGStatsSignals graph:graph peerId:_conversation.conversationId datacenterId:_datacenterId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStatsGraph *loaded) {
        __strong TGPeerStatsController *strongSelf = weakSelf;
        __strong TGStatsGraphCollectionItem *strongItem = weakItem;
        if (strongSelf == nil || strongItem == nil)
            return;
        strongItem.graph = loaded;
        [strongSelf.collectionLayout invalidateLayout];
        [strongSelf.collectionView layoutSubviews];
    } error:^(__unused id error) {
        __strong TGStatsGraphCollectionItem *strongItem = weakItem;
        strongItem.placeholderText = TGLocalized(@"PeerStats.GraphUnavailable");
    } completed:nil]];
}

- (void)_rebuild {
    if (_activityIndicator != nil) {
        [_activityIndicator stopAnimating];
        [_activityIndicator removeFromSuperview];
        _activityIndicator = nil;
    }
    
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    if (_errorText != nil) {
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithFormattedText:_errorText]]];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
        [self.collectionView reloadData];
        return;
    }
    
    NSMutableArray *overviewItems = [[NSMutableArray alloc] init];
    TLStatsDateRangeDays *period = nil;
    if ([_stats isKindOfClass:[TLstats_BroadcastStats class]]) {
        TLstats_BroadcastStats *stats = _stats;
        period = stats.period;
        [self _addAbsValue:stats.followers title:TGLocalized(@"PeerStats.Followers") items:overviewItems];
        if ([stats.enabled_notifications isKindOfClass:[TLStatsPercentValue class]] && stats.enabled_notifications.total > 0.0)
            [overviewItems addObject:[self _valueItem:TGLocalized(@"PeerStats.EnabledNotifications") value:[NSString stringWithFormat:@"%.1f%%", stats.enabled_notifications.part / stats.enabled_notifications.total * 100.0]]];
        [self _addAbsValue:stats.views_per_post title:TGLocalized(@"PeerStats.ViewsPerPost") items:overviewItems];
        [self _addAbsValue:stats.shares_per_post title:TGLocalized(@"PeerStats.SharesPerPost") items:overviewItems];
        [self _addAbsValue:stats.reactions_per_post title:TGLocalized(@"PeerStats.ReactionsPerPost") items:overviewItems];
        [self _addAbsValue:stats.views_per_story title:TGLocalized(@"PeerStats.ViewsPerStory") items:overviewItems];
        [self _addAbsValue:stats.shares_per_story title:TGLocalized(@"PeerStats.SharesPerStory") items:overviewItems];
        [self _addAbsValue:stats.reactions_per_story title:TGLocalized(@"PeerStats.ReactionsPerStory") items:overviewItems];
    } else if ([_stats isKindOfClass:[TLstats_MegagroupStats class]]) {
        TLstats_MegagroupStats *stats = _stats;
        period = stats.period;
        [self _addAbsValue:stats.members title:TGLocalized(@"PeerStats.Members") items:overviewItems];
        [self _addAbsValue:stats.messages title:TGLocalized(@"PeerStats.Messages") items:overviewItems];
        [self _addAbsValue:stats.viewers title:TGLocalized(@"PeerStats.Viewers") items:overviewItems];
        [self _addAbsValue:stats.posters title:TGLocalized(@"PeerStats.Posters") items:overviewItems];
    }
    
    if (overviewItems.count != 0) {
        [overviewItems insertObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerStats.Overview")] atIndex:0];
        if (period != nil)
            [overviewItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:[NSString stringWithFormat:TGLocalized(@"PeerStats.Period"), [TGDateUtils stringForPreciseDate:period.min_date], [TGDateUtils stringForPreciseDate:period.max_date]]]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:overviewItems];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    [_graphDisposables dispose];
    _graphDisposables = [[SDisposableSet alloc] init];
    
    if ([_stats isKindOfClass:[TLstats_BroadcastStats class]]) {
        TLstats_BroadcastStats *stats = _stats;
        [self _addGraph:stats.growth_graph title:TGLocalized(@"PeerStats.GrowthGraph")];
        [self _addGraph:stats.followers_graph title:TGLocalized(@"PeerStats.FollowersGraph")];
        [self _addGraph:stats.mute_graph title:TGLocalized(@"PeerStats.NotificationsGraph")];
        [self _addGraph:stats.top_hours_graph title:TGLocalized(@"PeerStats.TopHoursGraph")];
        [self _addGraph:stats.views_by_source_graph title:TGLocalized(@"PeerStats.ViewsBySourceGraph")];
        [self _addGraph:stats.n_new_followers_by_source_graph title:TGLocalized(@"PeerStats.FollowersBySourceGraph")];
        [self _addGraph:stats.languages_graph title:TGLocalized(@"PeerStats.LanguagesGraph")];
        [self _addGraph:stats.interactions_graph title:TGLocalized(@"PeerStats.InteractionsGraph")];
        [self _addGraph:stats.iv_interactions_graph title:TGLocalized(@"PeerStats.IVInteractionsGraph")];
        [self _addGraph:stats.reactions_by_emotion_graph title:TGLocalized(@"PeerStats.ReactionsGraph")];
        [self _addGraph:stats.story_interactions_graph title:TGLocalized(@"PeerStats.StoryInteractionsGraph")];
        [self _addGraph:stats.story_reactions_by_emotion_graph title:TGLocalized(@"PeerStats.StoryReactionsGraph")];
        [self _addRecentPosts:stats.recent_posts_interactions];
    } else if ([_stats isKindOfClass:[TLstats_MegagroupStats class]]) {
        TLstats_MegagroupStats *stats = _stats;
        [self _addGraph:stats.growth_graph title:TGLocalized(@"PeerStats.GrowthGraph")];
        [self _addGraph:stats.members_graph title:TGLocalized(@"PeerStats.MembersGraph")];
        [self _addGraph:stats.n_new_members_by_source_graph title:TGLocalized(@"PeerStats.MembersBySourceGraph")];
        [self _addGraph:stats.languages_graph title:TGLocalized(@"PeerStats.LanguagesGraph")];
        [self _addGraph:stats.messages_graph title:TGLocalized(@"PeerStats.MessagesGraph")];
        [self _addGraph:stats.actions_graph title:TGLocalized(@"PeerStats.ActionsGraph")];
        [self _addGraph:stats.top_hours_graph title:TGLocalized(@"PeerStats.TopHoursGraph")];
        [self _addGraph:stats.weekdays_graph title:TGLocalized(@"PeerStats.WeekdaysGraph")];
        [self _addTopUsers:stats];
    }
    
    [self.collectionView reloadData];
}

- (void)_addRecentPosts:(NSArray *)interactions {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    __weak TGPeerStatsController *weakSelf = self;
    for (TLPostInteractionCounters *counters in interactions) {
        if (![counters isKindOfClass:[TLPostInteractionCounters$postInteractionCountersMessage class]])
            continue;
        TLPostInteractionCounters$postInteractionCountersMessage *messageCounters = (TLPostInteractionCounters$postInteractionCountersMessage *)counters;
        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageCounters.msg_id peerId:_conversation.conversationId];
        NSString *text = [message.text stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        if (text.length == 0)
            text = [NSString stringWithFormat:TGLocalized(@"PeerStats.MessageNumber"), messageCounters.msg_id];
        NSString *variant = [NSString stringWithFormat:TGLocalized(@"PeerStats.PostCounters"), [TGStatsGraph valueString:messageCounters.views], [TGStatsGraph valueString:messageCounters.forwards]];
        int32_t messageId = messageCounters.msg_id;
        TGBlockVariantCollectionItem *item = [[TGBlockVariantCollectionItem alloc] initWithTitle:text variant:variant selected:^{
            __strong TGPeerStatsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf.navigationController pushViewController:[[TGMessageStatsController alloc] initWithConversation:strongSelf->_conversation messageId:messageId datacenterId:strongSelf->_datacenterId] animated:true];
        }];
        item.flexibleLayout = true;
        [items addObject:item];
    }
    if (items.count == 0)
        return;
    [items insertObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerStats.RecentPosts")] atIndex:0];
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    section.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
    [self.menuSections addSection:section];
}

- (void)_addUsersSection:(NSString *)title entries:(NSArray *)entries subtitle:(NSString *(^)(id entry))subtitle userId:(int64_t (^)(id entry))userId {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (id entry in entries) {
        TGUser *user = [TGDatabaseInstance() loadUser:userId(entry)];
        if (user == nil)
            continue;
        int64_t uid = user.uid;
        [items addObject:[[TGUserSubtitleCollectionItem alloc] initWithUser:user subtitle:subtitle(entry) selected:^(__unused TGUserSubtitleCollectionItem *item) {
            [[TGInterfaceManager instance] navigateToProfileOfUser:uid];
        }]];
    }
    if (items.count == 0)
        return;
    [items insertObject:[[TGHeaderCollectionItem alloc] initWithTitle:title] atIndex:0];
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    section.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:section];
}

- (void)_addTopUsers:(TLstats_MegagroupStats *)stats {
    [self _addUsersSection:TGLocalized(@"PeerStats.TopPosters") entries:stats.top_posters subtitle:^NSString *(TLStatsGroupTopPoster *entry) {
        NSString *messages = [effectiveLocalization() getPluralized:@"PeerStats.MessagesCount" count:entry.messages];
        if (entry.avg_chars > 0)
            return [NSString stringWithFormat:@"%@, %@", messages, [effectiveLocalization() getPluralized:@"PeerStats.AverageChars" count:entry.avg_chars]];
        return messages;
    } userId:^int64_t(TLStatsGroupTopPoster *entry) {
        return entry.user_id;
    }];
    [self _addUsersSection:TGLocalized(@"PeerStats.TopAdmins") entries:stats.top_admins subtitle:^NSString *(TLStatsGroupTopAdmin *entry) {
        return [NSString stringWithFormat:TGLocalized(@"PeerStats.AdminActions"), entry.deleted, entry.kicked, entry.banned];
    } userId:^int64_t(TLStatsGroupTopAdmin *entry) {
        return entry.user_id;
    }];
    [self _addUsersSection:TGLocalized(@"PeerStats.TopInviters") entries:stats.top_inviters subtitle:^NSString *(TLStatsGroupTopInviter *entry) {
        return [effectiveLocalization() getPluralized:@"PeerStats.InvitationsCount" count:entry.invitations];
    } userId:^int64_t(TLStatsGroupTopInviter *entry) {
        return entry.user_id;
    }];
}

@end
