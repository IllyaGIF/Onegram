#import "TGOnegramChannelFeedController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGDatabase.h"
#import "TGTLDynamic.h"
#import "TGStoriesSignals.h"
#import "TGInterfaceManager.h"
#import "TGCommentCollectionItem.h"

static const NSUInteger TGOnegramChannelFeedBatchSize = 8;
static const int32_t TGOnegramChannelFeedPageSize = 20;
static const NSUInteger TGOnegramChannelFeedPageStep = 50;
static const int32_t TGOnegramChannelFeedMaximumFloodWait = 60;

@interface TGOnegramChannelFeedPost : NSObject

@property (nonatomic) int64_t peerId;
@property (nonatomic) int32_t messageId;
@property (nonatomic) int32_t date;
@property (nonatomic, strong) NSString *text;
@property (nonatomic) bool hasMedia;

@end

@implementation TGOnegramChannelFeedPost

@end

@interface TGOnegramChannelFeedSource : NSObject

@property (nonatomic, strong) TGConversation *channel;
@property (nonatomic) int32_t bound;
@property (nonatomic) int32_t offsetId;
@property (nonatomic) bool exhausted;

@end

@implementation TGOnegramChannelFeedSource

@end

@interface TGOnegramChannelFeedPage : NSObject

@property (nonatomic, strong) TGOnegramChannelFeedSource *source;
@property (nonatomic, strong) NSArray *posts;
@property (nonatomic) NSUInteger returnedCount;
@property (nonatomic) int32_t minimumId;
@property (nonatomic) int32_t minimumDate;

@end

@implementation TGOnegramChannelFeedPage

@end

@interface TGOnegramChannelFeedController ()
{
    SMetaDisposable *_disposable;
    NSArray *_sources;
    NSMutableArray *_loadedPosts;
    NSArray *_posts;
    NSDictionary *_titles;
    NSUInteger _desiredCount;
    bool _loading;
    bool _failed;
    NSString *_errorText;
}

@end

@implementation TGOnegramChannelFeedController

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramFeed.Title")];
    if (self != nil)
    {
        _disposable = [[SMetaDisposable alloc] init];
        _loadedPosts = [[NSMutableArray alloc] init];
        _loading = true;
        [self reload];
    }
    return self;
}

- (void)dealloc
{
    [_disposable dispose];
}

+ (NSString *)errorTextForError:(id)error
{
    if ([error respondsToSelector:NSSelectorFromString(@"errorDescription")])
    {
        id description = [error valueForKey:@"errorDescription"];
        if ([description isKindOfClass:[NSString class]])
            return description;
    }
    if ([error isKindOfClass:[NSError class]])
        return [(NSError *)error localizedDescription];
    if ([error isKindOfClass:[NSString class]])
        return error;
    return nil;
}

+ (SSignal *)pageForSource:(TGOnegramChannelFeedSource *)source
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:source.channel.conversationId];
    if (inputPeer == nil)
    {
        TGOnegramChannelFeedPage *page = [[TGOnegramChannelFeedPage alloc] init];
        page.source = source;
        page.posts = @[];
        return [SSignal single:page];
    }
    NSDictionary *parameters = @{@"peer": inputPeer, @"offset_id": @(source.offsetId), @"offset_date": @0, @"add_offset": @0, @"limit": @(TGOnegramChannelFeedPageSize), @"max_id": @0, @"min_id": @0, @"hash": @0LL};
    int64_t peerId = source.channel.conversationId;
    SSignal *request = [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getHistory" parameters:parameters] map:^id(TGTLDynamicObject *result)
    {
        TGOnegramChannelFeedPage *page = [[TGOnegramChannelFeedPage alloc] init];
        page.source = source;
        NSMutableArray *posts = [[NSMutableArray alloc] init];
        int32_t minimumId = 0;
        int32_t minimumDate = 0;
        NSUInteger returnedCount = 0;
        if ([result isKindOfClass:[TGTLDynamicObject class]])
        {
            for (TGTLDynamicObject *message in [result arrayField:@"messages"])
            {
                if (![message isKindOfClass:[TGTLDynamicObject class]])
                    continue;
                int32_t messageId = [message int32Field:@"id"];
                int32_t date = [message int32Field:@"date"];
                if (messageId <= 0)
                    continue;
                returnedCount++;
                if (minimumId == 0 || messageId < minimumId)
                    minimumId = messageId;
                if (date > 0 && (minimumDate == 0 || date < minimumDate))
                    minimumDate = date;
                if (![message isConstructor:@"message"])
                    continue;
                TGOnegramChannelFeedPost *post = [[TGOnegramChannelFeedPost alloc] init];
                post.peerId = peerId;
                post.messageId = messageId;
                post.date = date;
                post.text = [message stringField:@"message"] ?: @"";
                post.hasMedia = [message field:@"media"] != nil && ![[message field:@"media"] isKindOfClass:[NSNull class]];
                [posts addObject:post];
            }
        }
        page.posts = posts;
        page.returnedCount = returnedCount;
        page.minimumId = minimumId;
        page.minimumDate = minimumDate;
        return page;
    }];
    return [request catch:^SSignal *(id error)
    {
        NSString *text = [self errorTextForError:error];
        if ([text hasPrefix:@"FLOOD_WAIT_"])
        {
            int32_t seconds = (int32_t)[[text substringFromIndex:11] intValue];
            if (seconds > 0 && seconds <= TGOnegramChannelFeedMaximumFloodWait)
                return [[[SSignal complete] delay:seconds onQueue:[SQueue concurrentDefaultQueue]] then:[self pageForSource:source]];
        }
        return [SSignal fail:error];
    }];
}

- (int32_t)frontier
{
    int32_t frontier = INT32_MIN;
    for (TGOnegramChannelFeedSource *source in _sources)
    {
        if (!source.exhausted && source.bound > frontier)
            frontier = source.bound;
    }
    return frontier;
}

- (void)updateVisiblePosts
{
    int32_t frontier = [self frontier];
    NSMutableArray *visible = [[NSMutableArray alloc] init];
    for (TGOnegramChannelFeedPost *post in _loadedPosts)
    {
        if (post.date > frontier)
            [visible addObject:post];
    }
    [visible sortUsingComparator:^NSComparisonResult(TGOnegramChannelFeedPost *first, TGOnegramChannelFeedPost *second)
    {
        if (first.date != second.date)
            return first.date > second.date ? NSOrderedAscending : NSOrderedDescending;
        if (first.peerId != second.peerId)
            return first.peerId < second.peerId ? NSOrderedAscending : NSOrderedDescending;
        return first.messageId > second.messageId ? NSOrderedAscending : NSOrderedDescending;
    }];
    _posts = visible;
}

- (bool)hasMoreToLoad
{
    for (TGOnegramChannelFeedSource *source in _sources)
    {
        if (!source.exhausted)
            return true;
    }
    return false;
}

- (void)applyPage:(TGOnegramChannelFeedPage *)page
{
    TGOnegramChannelFeedSource *source = page.source;
    [_loadedPosts addObjectsFromArray:page.posts];
    if (page.returnedCount == 0 || page.minimumId <= 1)
    {
        source.exhausted = true;
        return;
    }
    source.offsetId = page.minimumId;
    if (page.minimumDate > 0 && page.minimumDate < source.bound)
        source.bound = page.minimumDate;
    if (page.returnedCount < (NSUInteger)TGOnegramChannelFeedPageSize)
        source.exhausted = true;
}

- (void)continueLoading
{
    [self updateVisiblePosts];
    if (_posts.count >= _desiredCount || ![self hasMoreToLoad])
    {
        _loading = false;
        [self rebuild];
        return;
    }
    NSMutableArray *pending = [[NSMutableArray alloc] init];
    for (TGOnegramChannelFeedSource *source in _sources)
    {
        if (!source.exhausted)
            [pending addObject:source];
    }
    [pending sortUsingComparator:^NSComparisonResult(TGOnegramChannelFeedSource *first, TGOnegramChannelFeedSource *second)
    {
        if (first.bound == second.bound)
            return NSOrderedSame;
        return first.bound > second.bound ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < MIN(TGOnegramChannelFeedBatchSize, pending.count); index++)
        [signals addObject:[TGOnegramChannelFeedController pageForSource:pending[index]]];
    __weak TGOnegramChannelFeedController *weakSelf = self;
    [_disposable setDisposable:[[[SSignal combineSignals:signals] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *pages)
    {
        __strong TGOnegramChannelFeedController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        for (TGOnegramChannelFeedPage *page in pages)
            [strongSelf applyPage:page];
        [strongSelf continueLoading];
    } error:^(id error)
    {
        __strong TGOnegramChannelFeedController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loading = false;
        strongSelf->_failed = true;
        strongSelf->_errorText = [TGOnegramChannelFeedController errorTextForError:error];
        [strongSelf updateVisiblePosts];
        [strongSelf rebuild];
    } completed:nil]];
}

- (void)loadMore
{
    if (_loading)
        return;
    _loading = true;
    _failed = false;
    _errorText = nil;
    if (_posts.count >= _desiredCount)
        _desiredCount = _posts.count + TGOnegramChannelFeedPageStep;
    [self rebuild];
    [self continueLoading];
}

- (void)reload
{
    _loading = true;
    _failed = false;
    _errorText = nil;
    _sources = nil;
    _posts = nil;
    [_loadedPosts removeAllObjects];
    _desiredCount = TGOnegramChannelFeedPageStep;
    __weak TGOnegramChannelFeedController *weakSelf = self;
    [_disposable setDisposable:[[[[TGDatabaseInstance() channelList] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *channels)
    {
        __strong TGOnegramChannelFeedController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSMutableArray *sources = [[NSMutableArray alloc] init];
        NSMutableDictionary *titles = [[NSMutableDictionary alloc] init];
        for (TGConversation *channel in channels)
        {
            if (![channel isKindOfClass:[TGConversation class]] || !channel.isChannel || channel.isChannelGroup || channel.leftChat || channel.kickedFromChat)
                continue;
            TGOnegramChannelFeedSource *source = [[TGOnegramChannelFeedSource alloc] init];
            source.channel = channel;
            source.bound = channel.date > 0 ? channel.date : INT32_MAX;
            [sources addObject:source];
            titles[@(channel.conversationId)] = channel.chatTitle ?: @"";
        }
        strongSelf->_sources = sources;
        strongSelf->_titles = titles;
        [strongSelf continueLoading];
    } error:^(id error)
    {
        __strong TGOnegramChannelFeedController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loading = false;
        strongSelf->_failed = true;
        strongSelf->_errorText = [TGOnegramChannelFeedController errorTextForError:error];
        [strongSelf rebuild];
    } completed:nil]];
}

- (NSString *)snippetForPost:(TGOnegramChannelFeedPost *)post
{
    NSString *text = [post.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    text = [[text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
    if (text.length > 180)
        text = [[text substringToIndex:180] stringByAppendingString:@"…"];
    if (text.length == 0)
        return post.hasMedia ? TGLocalized(@"OnegramFeed.Media") : nil;
    return text;
}

- (NSArray *)buildSections
{
    __weak TGOnegramChannelFeedController *weakSelf = self;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    void (^refresh)(void) = ^
    {
        __strong TGOnegramChannelFeedController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf reload];
        [strongSelf rebuild];
    };
    if (_posts.count == 0)
    {
        NSString *status = _loading ? TGLocalized(@"OnegramFeed.Loading") : (_failed ? TGLocalized(@"OnegramFeed.Failed") : (_sources.count == 0 ? TGLocalized(@"OnegramFeed.Empty") : TGLocalized(@"OnegramFeed.NoPosts")));
        if (_failed && _errorText.length != 0)
            status = [NSString stringWithFormat:@"%@ (%@)", status, _errorText];
        [items addObject:[[TGCommentCollectionItem alloc] initWithText:status]];
        if (!_loading)
            [items addObject:[self actionWithTitle:TGLocalized(@"OnegramFeed.Refresh") variant:nil pressed:refresh]];
        return @[[self sectionWithHeader:nil items:items footer:nil]];
    }
    for (TGOnegramChannelFeedPost *post in _posts)
    {
        int64_t peerId = post.peerId;
        int32_t messageId = post.messageId;
        NSString *title = _titles[@(peerId)] ?: @"";
        [items addObject:[self actionWithTitle:title variant:[TGDateUtils stringForMessageListDate:post.date] description:[self snippetForPost:post] pressed:^
        {
            [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:nil performActions:nil atMessage:@{@"mid": @(messageId)} clearStack:true openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
        }]];
    }
    if (_loading)
        [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramFeed.Loading")]];
    else
    {
        if (_failed)
            [items addObject:[[TGCommentCollectionItem alloc] initWithText:_errorText.length != 0 ? [NSString stringWithFormat:@"%@ (%@)", TGLocalized(@"OnegramFeed.Failed"), _errorText] : TGLocalized(@"OnegramFeed.Failed")]];
        if ([self hasMoreToLoad])
        {
            [items addObject:[self actionWithTitle:TGLocalized(@"OnegramFeed.LoadMore") variant:nil pressed:^
            {
                __strong TGOnegramChannelFeedController *strongSelf = weakSelf;
                [strongSelf loadMore];
            }]];
        }
        [items addObject:[self actionWithTitle:TGLocalized(@"OnegramFeed.Refresh") variant:nil pressed:refresh]];
    }
    return @[[self sectionWithHeader:TGLocalized(@"OnegramFeed.Header") items:items footer:TGLocalized(@"OnegramFeed.Info")]];
}

@end
