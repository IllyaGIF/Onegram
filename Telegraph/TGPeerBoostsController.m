#import "TGPeerBoostsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGBoostSignals.h"
#import "TGStatsGraph.h"
#import "TGInviteLinkActions.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGGroupInfoShareLinkLinkItem.h"
#import "TGUserSubtitleCollectionItem.h"

#import "TGPresentation.h"

static const int32_t TGPeerBoostsPageSize = 25;

@interface TGPeerBoostsController () {
    TGConversation *_conversation;
    bool _isBroadcast;
    
    TLpremium_BoostsStatus *_status;
    bool _statusLoaded;
    
    NSMutableArray *_boosts;
    int32_t _boostsCount;
    NSString *_nextOffset;
    bool _loadingBoosts;
    
    SMetaDisposable *_statusDisposable;
    SMetaDisposable *_boostsDisposable;
    TGActivityIndicatorView *_activityIndicator;
    TGButtonCollectionItem *_shareItem;
    TGButtonCollectionItem *_loadMoreItem;
}

@end

@implementation TGPeerBoostsController

- (instancetype)initWithConversation:(TGConversation *)conversation {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _isBroadcast = !conversation.isChannelGroup;
        _boosts = [[NSMutableArray alloc] init];
        _statusDisposable = [[SMetaDisposable alloc] init];
        _boostsDisposable = [[SMetaDisposable alloc] init];
        
        self.title = TGLocalized(@"PeerBoosts.Title");
        
        _shareItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.ShareLink") action:@selector(sharePressed)];
        _shareItem.deselectAutomatically = true;
        _loadMoreItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"PeerBoosts.ShowMore") action:@selector(loadMorePressed)];
        _loadMoreItem.deselectAutomatically = true;
        
        __weak TGPeerBoostsController *weakSelf = self;
        [_statusDisposable setDisposable:[[[TGBoostSignals boostsStatusForPeerId:conversation.conversationId accessHash:conversation.accessHash] deliverOn:[SQueue mainQueue]] startWithNext:^(TLpremium_BoostsStatus *status) {
            __strong TGPeerBoostsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_status = status;
            strongSelf->_statusLoaded = true;
            [strongSelf _rebuild];
        } error:^(__unused id error) {
            __strong TGPeerBoostsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_statusLoaded = true;
            [strongSelf _rebuild];
        } completed:nil]];
        
        [self _loadBoosts];
    }
    return self;
}

- (void)dealloc {
    [_statusDisposable dispose];
    [_boostsDisposable dispose];
}

- (void)loadView {
    [super loadView];
    
    if (!_statusLoaded) {
        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityIndicator.color = self.presentation.pallete.collectionMenuSpinnerColor;
        _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - _activityIndicator.frame.size.width) / 2.0f), CGFloor((self.view.frame.size.height - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
        [_activityIndicator startAnimating];
        [self.view addSubview:_activityIndicator];
    }
}

- (void)_loadBoosts {
    if (_loadingBoosts)
        return;
    _loadingBoosts = true;
    
    __weak TGPeerBoostsController *weakSelf = self;
    [_boostsDisposable setDisposable:[[[TGBoostSignals boostsListForPeerId:_conversation.conversationId accessHash:_conversation.accessHash offset:_nextOffset limit:TGPeerBoostsPageSize] deliverOn:[SQueue mainQueue]] startWithNext:^(TLpremium_BoostsList *list) {
        __strong TGPeerBoostsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loadingBoosts = false;
        for (TLBoost *boost in list.boosts) {
            if ([boost isKindOfClass:[TLBoost$boost class]])
                [strongSelf->_boosts addObject:boost];
        }
        strongSelf->_boostsCount = MAX(list.count, (int32_t)strongSelf->_boosts.count);
        strongSelf->_nextOffset = list.next_offset.length != 0 && list.boosts.count != 0 ? list.next_offset : nil;
        if (strongSelf->_statusLoaded)
            [strongSelf _rebuild];
    } error:^(__unused id error) {
        __strong TGPeerBoostsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loadingBoosts = false;
        strongSelf->_nextOffset = nil;
        if (strongSelf->_statusLoaded)
            [strongSelf _rebuild];
    } completed:nil]];
}

- (void)loadMorePressed {
    if (_nextOffset != nil)
        [self _loadBoosts];
}

- (void)copyPressed {
    if (_status.boost_url.length != 0)
        [TGInviteLinkActions copyLink:_status.boost_url];
}

- (void)sharePressed {
    if (_status.boost_url.length != 0)
        [TGInviteLinkActions shareLink:_status.boost_url fromController:self sourceView:_shareItem.view];
}

- (TGVariantCollectionItem *)_valueItem:(NSString *)title value:(NSString *)value {
    TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:title variant:value action:NULL];
    item.selectable = false;
    item.hideArrow = true;
    return item;
}

- (NSString *)_commentForBoost:(TLBoost *)boost {
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    if (boost.multiplier > 1)
        [parts addObject:[NSString stringWithFormat:@"×%d", boost.multiplier]];
    if (boost.flags & (1 << 2))
        [parts addObject:TGLocalized(@"PeerBoosts.Giveaway")];
    else if (boost.flags & (1 << 1))
        [parts addObject:TGLocalized(@"PeerBoosts.Gift")];
    return parts.count == 0 ? nil : [parts componentsJoinedByString:@" · "];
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
    
    if (_status == nil) {
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"PeerBoosts.Unavailable")]]];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
        [self.collectionView reloadData];
        return;
    }
    
    NSMutableArray *overviewItems = [[NSMutableArray alloc] init];
    [overviewItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerStats.Overview")]];
    [overviewItems addObject:[self _valueItem:TGLocalized(@"PeerBoosts.Level") value:[NSString stringWithFormat:@"%d", _status.level]]];
    [overviewItems addObject:[self _valueItem:TGLocalized(@"PeerBoosts.Boosts") value:[TGStatsGraph valueString:_status.boosts]]];
    if (_status.gift_boosts > 0)
        [overviewItems addObject:[self _valueItem:TGLocalized(@"PeerBoosts.GiftBoosts") value:[TGStatsGraph valueString:_status.gift_boosts]]];
    if (_status.next_level_boosts > _status.boosts)
        [overviewItems addObject:[self _valueItem:TGLocalized(@"PeerBoosts.BoostsToNextLevel") value:[TGStatsGraph valueString:_status.next_level_boosts - _status.boosts]]];
    if ([_status.premium_audience isKindOfClass:[TLStatsPercentValue class]] && _status.premium_audience.total > 0.0) {
        TLStatsPercentValue *audience = _status.premium_audience;
        [overviewItems addObject:[self _valueItem:TGLocalized(_isBroadcast ? @"PeerBoosts.PremiumSubscribers" : @"PeerBoosts.PremiumMembers") value:[NSString stringWithFormat:@"≈%@ (%.1f%%)", [TGStatsGraph valueString:audience.part], audience.part / audience.total * 100.0]]];
    }
    NSString *levelComment = _status.next_level_boosts > _status.boosts ? [NSString stringWithFormat:TGLocalized(@"PeerBoosts.NextLevelHelp"), [effectiveLocalization() getPluralized:@"PeerBoosts.BoostsCount" count:_status.next_level_boosts - _status.boosts], _status.level + 1] : TGLocalized(@"PeerBoosts.MaxLevelHelp");
    [overviewItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:levelComment]];
    TGCollectionMenuSection *overviewSection = [[TGCollectionMenuSection alloc] initWithItems:overviewItems];
    overviewSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:overviewSection];
    
    NSMutableArray *boostItems = [[NSMutableArray alloc] init];
    [boostItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[effectiveLocalization() getPluralized:@"PeerBoosts.BoostsHeader" count:_boostsCount]]];
    for (TLBoost *boost in _boosts) {
        NSString *subtitle = [NSString stringWithFormat:TGLocalized(@"PeerBoosts.Expires"), [TGDateUtils stringForPreciseDate:boost.expires]];
        TGUser *user = boost.user_id != 0 ? [TGDatabaseInstance() loadUser:boost.user_id] : nil;
        if (user != nil) {
            int64_t uid = user.uid;
            TGUserSubtitleCollectionItem *item = [[TGUserSubtitleCollectionItem alloc] initWithUser:user subtitle:subtitle selected:^(__unused TGUserSubtitleCollectionItem *item) {
                [[TGInterfaceManager instance] navigateToProfileOfUser:uid];
            }];
            item.comment = [self _commentForBoost:boost];
            [boostItems addObject:item];
        } else {
            NSString *title = (boost.flags & (1 << 3)) ? TGLocalized(@"PeerBoosts.Unclaimed") : TGLocalized(@"PeerBoosts.Giveaway");
            TGVariantCollectionItem *item = [self _valueItem:title value:subtitle];
            [boostItems addObject:item];
        }
    }
    if (_boosts.count == 0)
        [boostItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"PeerBoosts.EmptyChannel" : @"PeerBoosts.EmptyGroup")]];
    else if (_nextOffset != nil)
        [boostItems addObject:_loadMoreItem];
    TGCollectionMenuSection *boostsSection = [[TGCollectionMenuSection alloc] initWithItems:boostItems];
    boostsSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:boostsSection];
    
    NSMutableArray *giveawayItems = [[NSMutableArray alloc] init];
    for (TLPrepaidGiveaway *giveaway in _status.prepaid_giveaways) {
        if ([giveaway isKindOfClass:[TLPrepaidGiveaway$prepaidGiveaway class]]) {
            TLPrepaidGiveaway$prepaidGiveaway *premiumGiveaway = (TLPrepaidGiveaway$prepaidGiveaway *)giveaway;
            [giveawayItems addObject:[self _valueItem:[effectiveLocalization() getPluralized:@"PeerBoosts.PrepaidPremium" count:premiumGiveaway.quantity] value:[effectiveLocalization() getPluralized:@"PeerBoosts.Months" count:premiumGiveaway.months]]];
        } else if ([giveaway isKindOfClass:[TLPrepaidGiveaway$prepaidStarsGiveaway class]]) {
            TLPrepaidGiveaway$prepaidStarsGiveaway *starsGiveaway = (TLPrepaidGiveaway$prepaidStarsGiveaway *)giveaway;
            [giveawayItems addObject:[self _valueItem:[effectiveLocalization() getPluralized:@"PeerBoosts.PrepaidStars" count:(int32_t)starsGiveaway.stars] value:[effectiveLocalization() getPluralized:@"PeerBoosts.Winners" count:starsGiveaway.quantity]]];
        }
    }
    if (giveawayItems.count != 0) {
        [giveawayItems insertObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerBoosts.PrepaidGiveaways")] atIndex:0];
        TGCollectionMenuSection *giveawaysSection = [[TGCollectionMenuSection alloc] initWithItems:giveawayItems];
        giveawaysSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:giveawaysSection];
    }
    
    if (_status.boost_url.length != 0) {
        TGGroupInfoShareLinkLinkItem *linkItem = [[TGGroupInfoShareLinkLinkItem alloc] init];
        linkItem.text = _status.boost_url;
        TGButtonCollectionItem *copyItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.CopyLink") action:@selector(copyPressed)];
        copyItem.deselectAutomatically = true;
        TGCollectionMenuSection *linkSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerBoosts.LinkHeader")], linkItem, copyItem, _shareItem, [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"PeerBoosts.LinkHelpChannel" : @"PeerBoosts.LinkHelpGroup")]]];
        linkSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:linkSection];
    } else {
        TGCollectionMenuSection *lastSection = self.menuSections.sections.lastObject;
        lastSection.insets = UIEdgeInsetsMake(lastSection.insets.top, 0.0f, 32.0f, 0.0f);
    }
    
    [self.collectionView reloadData];
}

@end
