#import "TGMessageStatsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGStatsSignals.h"
#import "TGStatsGraph.h"
#import "TGMessage+Telegraph.h"
#import "TGConversation+Telegraph.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGStatsGraphCollectionItem.h"
#import "TGConversationCollectionItem.h"

#import "TGPresentation.h"

@interface TGMessageStatsController () {
    TGConversation *_conversation;
    int32_t _messageId;
    int32_t _datacenterId;
    
    TLstats_MessageStats *_stats;
    bool _statsLoaded;
    
    NSMutableArray *_forwards;
    int32_t _forwardsCount;
    NSString *_nextOffset;
    bool _loadingForwards;
    
    SMetaDisposable *_statsDisposable;
    SMetaDisposable *_forwardsDisposable;
    SDisposableSet *_graphDisposables;
    TGActivityIndicatorView *_activityIndicator;
    TGButtonCollectionItem *_loadMoreItem;
}

@end

@implementation TGMessageStatsController

- (instancetype)initWithConversation:(TGConversation *)conversation messageId:(int32_t)messageId datacenterId:(int32_t)datacenterId {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _messageId = messageId;
        _datacenterId = datacenterId;
        _forwards = [[NSMutableArray alloc] init];
        _statsDisposable = [[SMetaDisposable alloc] init];
        _forwardsDisposable = [[SMetaDisposable alloc] init];
        _graphDisposables = [[SDisposableSet alloc] init];
        
        self.title = TGLocalized(@"MessageStats.Title");
        
        _loadMoreItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"MessageStats.LoadMore") action:@selector(loadMorePressed)];
        _loadMoreItem.deselectAutomatically = true;
        
        __weak TGMessageStatsController *weakSelf = self;
        [_statsDisposable setDisposable:[[[TGStatsSignals messageStatsForPeerId:conversation.conversationId accessHash:conversation.accessHash messageId:messageId datacenterId:datacenterId dark:TGPresentation.current.pallete.isDark] deliverOn:[SQueue mainQueue]] startWithNext:^(TLstats_MessageStats *stats) {
            __strong TGMessageStatsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_stats = stats;
            strongSelf->_statsLoaded = true;
            [strongSelf _rebuild];
        } error:^(__unused id error) {
            __strong TGMessageStatsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_statsLoaded = true;
            [strongSelf _rebuild];
        } completed:nil]];
        
        [self _loadForwards];
    }
    return self;
}

- (void)dealloc {
    [_statsDisposable dispose];
    [_forwardsDisposable dispose];
    [_graphDisposables dispose];
}

- (void)loadView {
    [super loadView];
    
    if (!_statsLoaded) {
        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityIndicator.color = self.presentation.pallete.collectionMenuSpinnerColor;
        _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - _activityIndicator.frame.size.width) / 2.0f), CGFloor((self.view.frame.size.height - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
        [_activityIndicator startAnimating];
        [self.view addSubview:_activityIndicator];
    }
}

- (void)_loadForwards {
    if (_loadingForwards)
        return;
    _loadingForwards = true;
    
    __weak TGMessageStatsController *weakSelf = self;
    [_forwardsDisposable setDisposable:[[[TGStatsSignals publicForwardsForPeerId:_conversation.conversationId accessHash:_conversation.accessHash messageId:_messageId offset:_nextOffset datacenterId:_datacenterId] deliverOn:[SQueue mainQueue]] startWithNext:^(TLstats_PublicForwards *result) {
        __strong TGMessageStatsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loadingForwards = false;
        [strongSelf _appendForwards:result];
    } error:^(__unused id error) {
        __strong TGMessageStatsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loadingForwards = false;
        strongSelf->_nextOffset = nil;
        if (strongSelf->_statsLoaded)
            [strongSelf _rebuild];
    } completed:nil]];
}

- (void)_appendForwards:(TLstats_PublicForwards *)result {
    NSMutableDictionary *conversations = [[NSMutableDictionary alloc] init];
    for (TLChat *chat in result.chats) {
        TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chat];
        if (conversation.conversationId != 0)
            conversations[@(conversation.conversationId)] = conversation;
    }
    
    for (TLPublicForward *forward in result.forwards) {
        if (![forward isKindOfClass:[TLPublicForward$publicForwardMessage class]])
            continue;
        TLMessage *messageDesc = ((TLPublicForward$publicForwardMessage *)forward).message;
        TGMessage *message = [[TGMessage alloc] initWithTelegraphMessageDesc:messageDesc];
        TGConversation *conversation = conversations[@(message.cid)];
        if (message.mid == 0 || conversation == nil)
            continue;
        [_forwards addObject:@{@"conversation": conversation, @"mid": @(message.mid), @"views": @(message.viewCount.viewCount)}];
    }
    
    _forwardsCount = MAX(result.count, (int32_t)_forwards.count);
    _nextOffset = result.next_offset.length != 0 && result.forwards.count != 0 ? result.next_offset : nil;
    
    if (_statsLoaded)
        [self _rebuild];
}

- (void)loadMorePressed {
    if (_nextOffset != nil)
        [self _loadForwards];
}

- (TGVariantCollectionItem *)_valueItem:(NSString *)title value:(NSString *)value {
    TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:title variant:value action:NULL];
    item.selectable = false;
    item.hideArrow = true;
    return item;
}

- (void)_addGraph:(TLStatsGraph *)graph title:(NSString *)title {
    if (graph == nil || [graph isKindOfClass:[TLStatsGraph$statsGraphError class]])
        return;
    TGStatsGraphCollectionItem *item = [[TGStatsGraphCollectionItem alloc] init];
    item.placeholderText = TGLocalized(@"PeerStats.Loading");
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:title], item]];
    section.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:section];
    
    __weak TGMessageStatsController *weakSelf = self;
    __weak TGStatsGraphCollectionItem *weakItem = item;
    [_graphDisposables add:[[[TGStatsSignals graph:graph peerId:_conversation.conversationId datacenterId:_datacenterId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStatsGraph *loaded) {
        __strong TGMessageStatsController *strongSelf = weakSelf;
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
    
    NSMutableArray *overviewItems = [[NSMutableArray alloc] init];
    [overviewItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerStats.Overview")]];
    TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:_messageId peerId:_conversation.conversationId];
    TGMessageViewCountContentProperty *viewCount = message.viewCount;
    if (viewCount != nil)
        [overviewItems addObject:[self _valueItem:TGLocalized(@"MessageStats.Views") value:[TGStatsGraph valueString:viewCount.viewCount]]];
    [overviewItems addObject:[self _valueItem:TGLocalized(@"MessageStats.PublicShares") value:[TGStatsGraph valueString:_forwardsCount]]];
    TGCollectionMenuSection *overviewSection = [[TGCollectionMenuSection alloc] initWithItems:overviewItems];
    overviewSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:overviewSection];
    
    [_graphDisposables dispose];
    _graphDisposables = [[SDisposableSet alloc] init];
    
    [self _addGraph:_stats.views_graph title:TGLocalized(@"MessageStats.ViewsGraph")];
    [self _addGraph:_stats.reactions_by_emotion_graph title:TGLocalized(@"PeerStats.ReactionsGraph")];
    
    if (_forwards.count != 0) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"MessageStats.PublicSharesHeader")]];
        __weak TGMessageStatsController *weakSelf = self;
        for (NSDictionary *forward in _forwards) {
            TGConversation *conversation = forward[@"conversation"];
            int32_t mid = [forward[@"mid"] intValue];
            TGConversationCollectionItem *item = [[TGConversationCollectionItem alloc] initWithConversation:conversation];
            item.status = [effectiveLocalization() getPluralized:@"MessageStats.ViewsCount" count:[forward[@"views"] intValue]];
            item.selected = ^(TGConversation *selectedConversation) {
                __strong TGMessageStatsController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [[TGInterfaceManager instance] navigateToConversationWithId:selectedConversation.conversationId conversation:selectedConversation performActions:nil atMessage:@{@"mid": @(mid)} clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false navigationController:(TGNavigationController *)strongSelf.navigationController animated:true];
            };
            [items addObject:item];
        }
        if (_nextOffset != nil)
            [items addObject:_loadMoreItem];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    } else {
        TGCollectionMenuSection *lastSection = self.menuSections.sections.lastObject;
        lastSection.insets = UIEdgeInsetsMake(lastSection.insets.top, 0.0f, 32.0f, 0.0f);
    }
    
    [self.collectionView reloadData];
}

@end
