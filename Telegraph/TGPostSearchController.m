#import "TGPostSearchController.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGSearchBar.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"

#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGDialogFilterSignals.h"
#import "TGDialogListCell.h"
#import "TGDownloadHistoryForNavigatingToMessageSignal.h"
#import "TGHashtagSearchController.h"
#import "TGInterfaceAssets.h"
#import "TGInterfaceManager.h"
#import "TGNoticeToast.h"
#import "TGPaidMessagesSignals.h"
#import "TGPostSearchPlaceholderView.h"
#import "TGPostSearchSignals.h"
#import "TGPresentation.h"
#import "TGPrivacyInterface.h"
#import "TGRecentHashtagsSignal.h"
#import "TGStarsSpending.h"
#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"

static const int32_t TGPostSearchPageLimit = 50;
static const NSTimeInterval TGPostSearchHashtagDelay = 0.3;

static NSString *TGPostSearchTrimmedQuery(NSString *query)
{
    return [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

@interface TGPostSearchController () <UITableViewDataSource, UITableViewDelegate, TGSearchBarDelegate>
{
    bool _hashtagMode;
    NSString *_query;
    NSString *_submittedQuery;
    TGPostSearchLimits *_limits;
    bool _limitsFailed;
    bool _submitting;

    NSArray *_posts;
    int32_t _nextRate;
    bool _completed;
    bool _loadingPage;
    bool _searchFinished;

    SMetaDisposable *_limitsDisposable;
    SMetaDisposable *_submitDisposable;
    SMetaDisposable *_searchDisposable;
    SMetaDisposable *_navigationDisposable;
    NSTimer *_unlockTimer;

    UITableView *_tableView;
    TGSearchBar *_searchBar;
    TGPostSearchPlaceholderView *_placeholderView;
    TGActivityIndicatorView *_activityIndicator;
}

@end

@implementation TGPostSearchController

- (instancetype)initWithQuery:(NSString *)query
{
    return [self initWithQuery:query hashtagMode:false];
}

- (instancetype)initWithHashtag:(NSString *)hashtag
{
    return [self initWithQuery:hashtag hashtagMode:true];
}

- (instancetype)initWithQuery:(NSString *)query hashtagMode:(bool)hashtagMode
{
    self = [super init];
    if (self != nil)
    {
        _hashtagMode = hashtagMode;
        _query = TGPostSearchTrimmedQuery(query);
        _presentation = [TGPresentation current];
        _limitsDisposable = [[SMetaDisposable alloc] init];
        _submitDisposable = [[SMetaDisposable alloc] init];
        _searchDisposable = [[SMetaDisposable alloc] init];
        _navigationDisposable = [[SMetaDisposable alloc] init];
        self.title = TGLocalized(@"HashtagSearch.PublicPosts");
    }
    return self;
}

- (void)dealloc
{
    [_unlockTimer invalidate];
    [_limitsDisposable dispose];
    [_submitDisposable dispose];
    [_searchDisposable dispose];
    [_navigationDisposable dispose];
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
    _searchBar.delegate = nil;
}

- (void)loadView
{
    [super loadView];

    TGPresentationPallete *pallete = _presentation.pallete;
    self.view.backgroundColor = pallete.backgroundColor;

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    if (iosMajorVersion() >= 11)
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.backgroundColor = pallete.backgroundColor;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = [TGDialogListCell conversationRowHeight];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.tableFooterView = [[UIView alloc] init];
    if (iosMajorVersion() >= 7)
    {
        _tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
        _tableView.separatorColor = pallete.separatorColor;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        _tableView.separatorInset = UIEdgeInsetsMake(0.0f, [TGDialogListCell separatorLeadingInset], 0.0f, 0.0f);
#endif
    }
    [self.view addSubview:_tableView];

    _searchBar = [[TGSearchBar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.frame.size.width, [TGSearchBar searchBarBaseHeight]) style:TGSearchBarStyleLightPlain];
    _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _searchBar.pallete = _presentation.searchBarPallete;
    _searchBar.hidesCancelButton = true;
    _searchBar.placeholder = TGLocalized(_hashtagMode ? @"HashtagSearch.SearchPlaceholder" : @"Common.Search");
    _searchBar.text = _query;
    _searchBar.delegate = self;
    _tableView.tableHeaderView = _searchBar;

    _placeholderView = [[TGPostSearchPlaceholderView alloc] init];
    _placeholderView.presentation = _presentation;
    __weak TGPostSearchController *weakSelf = self;
    _placeholderView.buttonPressed = ^
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        [strongSelf submitPressed];
    };
    [self.view addSubview:_placeholderView];

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];

    if (_hashtagMode)
        [self beginHashtagSearchWithDelay:0.0];
    else
        [self reloadLimits];
    [self updateState];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    NSIndexPath *selectedIndexPath = [_tableView indexPathForSelectedRow];
    if (selectedIndexPath != nil)
        [_tableView deselectRowAtIndexPath:selectedIndexPath animated:animated];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _searchBar.safeAreaInset = self.controllerSafeAreaInset;
    [self layoutPlaceholder];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutPlaceholder];
}

- (void)layoutPlaceholder
{
    CGSize size = self.view.bounds.size;
    CGFloat top = self.controllerInset.top + _searchBar.frame.size.height;
    CGFloat height = MAX(0.0f, size.height - top - self.controllerInset.bottom);
    _placeholderView.frame = CGRectMake(0.0f, top, size.width, height);
    _activityIndicator.center = CGPointMake(CGFloor(size.width / 2.0f), top + CGFloor(height / 2.0f));
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    if (![self isViewLoaded])
        return;
    self.view.backgroundColor = presentation.pallete.backgroundColor;
    _tableView.backgroundColor = presentation.pallete.backgroundColor;
    _tableView.separatorColor = presentation.pallete.separatorColor;
    _searchBar.pallete = presentation.searchBarPallete;
    _placeholderView.presentation = presentation;
    for (TGDialogListCell *cell in _tableView.visibleCells)
        cell.presentation = presentation;
}

- (void)reloadLimits
{
    _limitsFailed = false;
    __weak TGPostSearchController *weakSelf = self;
    [_limitsDisposable setDisposable:[[[TGPostSearchSignals limitsForQuery:nil] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPostSearchLimits *limits)
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_limits = limits;
        [strongSelf updateState];
    } error:^(__unused id error)
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_limitsFailed = true;
        [strongSelf updateState];
    } completed:nil]];
}

- (NSString *)unlockText
{
    if (_limits.unlockDate == 0)
        return nil;
    int32_t currentTime = (int32_t)[[TGTelegramNetworking instance] approximateRemoteTime];
    int32_t remaining = MAX(0, _limits.unlockDate - currentTime);
    int32_t hours = remaining / 3600;
    int32_t minutes = remaining / 60 % 60;
    NSString *duration = hours > 0 ? [[NSString alloc] initWithFormat:@"%d:%02d", hours, minutes] : [[NSString alloc] initWithFormat:@"%02d:%02d", minutes, remaining % 60];
    return [[NSString alloc] initWithFormat:TGLocalized(@"ChatList.GlobalSearch.SearchButtonPaidSubtitle"), duration];
}

- (void)unlockTimerFired
{
    if (_limits.unlockDate != 0 && (int32_t)[[TGTelegramNetworking instance] approximateRemoteTime] >= _limits.unlockDate)
    {
        [_unlockTimer invalidate];
        _unlockTimer = nil;
        [self reloadLimits];
        return;
    }
    [_placeholderView setButtonSubtitle:[self unlockText]];
}

- (void)updateUnlockTimer:(bool)active
{
    if (active == (_unlockTimer != nil))
        return;
    if (active)
        _unlockTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(unlockTimerFired) interval:0.5 repeat:true];
    else
    {
        [_unlockTimer invalidate];
        _unlockTimer = nil;
    }
}

- (void)updateState
{
    if (![self isViewLoaded])
        return;
    bool premium = [TGDialogFilterSignals hasPremium];
    bool loading = _posts.count == 0 && _loadingPage;
    if (!_hashtagMode && premium && _limits == nil && !_limitsFailed)
        loading = true;
    [self setActivityVisible:loading];
    _searchBar.showActivity = _loadingPage && _posts.count != 0;

    bool placeholderVisible = _posts.count == 0 && !loading;
    bool timerActive = false;
    if (placeholderVisible)
    {
        if (_hashtagMode)
            [self showHashtagPlaceholder];
        else if (!premium)
            [_placeholderView setTitle:TGLocalized(@"ChatList.GlobalSearch.StartPlaceholder.Title") text:TGLocalized(@"ChatList.GlobalSearch.StartPlaceholder.Text") buttonTitle:TGLocalized(@"ChatList.GlobalSearch.SearchButtonPremium") buttonSubtitle:nil buttonEnabled:true footer:TGLocalized(@"ChatList.GlobalSearch.StartPlaceholder.Subtitle")];
        else if (_searchFinished && [_submittedQuery isEqualToString:_query])
            [self showEmptyResultsPlaceholder];
        else if (_limits == nil)
            [_placeholderView setTitle:nil text:TGLocalized(@"ServerMenu.LoadFailed") buttonTitle:TGLocalized(@"ServerMenu.Retry") buttonSubtitle:nil buttonEnabled:true footer:nil];
        else if (_limits.remainingFreeSearches > 0)
        {
            NSString *buttonTitle = _query.length == 0 ? TGLocalized(@"ChatList.GlobalSearch.SearchButton") : [TGLocalized(@"ChatList.GlobalSearch.SearchButtonQuery") stringByReplacingOccurrencesOfString:@"{}" withString:_query];
            [_placeholderView setTitle:TGLocalized(@"ChatList.GlobalSearch.StartPlaceholder.Title") text:TGLocalized(@"ChatList.GlobalSearch.StartPlaceholder.Text") buttonTitle:buttonTitle buttonSubtitle:nil buttonEnabled:!_submitting footer:[effectiveLocalization() getPluralized:@"ChatList.GlobalSearch.StartPlaceholder.RemainingSubtitle" count:_limits.remainingFreeSearches]];
        }
        else
        {
            timerActive = _limits.unlockDate != 0;
            NSString *price = [[NSString alloc] initWithFormat:TGLocalized(@"ChatList.GlobalSearch.SearchButtonPaidTitle"), [[NSString alloc] initWithFormat:@"%lld", _limits.starsPrice]];
            price = [price stringByReplacingOccurrencesOfString:@"*" withString:@"★"];
            [_placeholderView setTitle:TGLocalized(@"ChatList.GlobalSearch.LimitPlaceholder.Title") text:[effectiveLocalization() getPluralized:@"ChatList.GlobalSearch.LimitPlaceholder.Text" count:_limits.dailyFreeSearches] buttonTitle:price buttonSubtitle:[self unlockText] buttonEnabled:!_submitting footer:nil];
        }
    }
    _placeholderView.hidden = !placeholderVisible;
    [self updateUnlockTimer:timerActive];
}

- (void)showHashtagPlaceholder
{
    if ([self normalizedHashtag].length < 2)
        [_placeholderView setTitle:nil text:TGLocalized(@"HashtagSearch.NoRecentQueries") buttonTitle:nil buttonSubtitle:nil buttonEnabled:false footer:nil];
    else if (_searchFinished)
        [_placeholderView setTitle:TGLocalized(@"HashtagSearch.NoResults") text:[[NSString alloc] initWithFormat:TGLocalized([_query hasPrefix:@"$"] ? @"HashtagSearch.NoResultsQueryCashtagDescription" : @"HashtagSearch.NoResultsQueryDescription"), [self normalizedHashtag]] buttonTitle:nil buttonSubtitle:nil buttonEnabled:false footer:nil];
    else
        [_placeholderView setTitle:nil text:nil buttonTitle:nil buttonSubtitle:nil buttonEnabled:false footer:nil];
}

- (void)showEmptyResultsPlaceholder
{
    [_placeholderView setTitle:TGLocalized(@"ChatList.Search.NoResults") text:[[NSString alloc] initWithFormat:TGLocalized(@"ChatList.Search.NoResultsQueryDescription"), _query] buttonTitle:nil buttonSubtitle:nil buttonEnabled:false footer:nil];
}

- (void)setActivityVisible:(bool)visible
{
    if (visible == (_activityIndicator != nil))
        return;
    if (!visible)
    {
        [_activityIndicator stopAnimating];
        [_activityIndicator removeFromSuperview];
        _activityIndicator = nil;
        return;
    }
    _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.color = _presentation.pallete.secondaryTextColor;
    [_activityIndicator startAnimating];
    [self.view addSubview:_activityIndicator];
    [self layoutPlaceholder];
}

- (NSString *)normalizedHashtag
{
    if (_query.length == 0 || [_query hasPrefix:@"#"] || [_query hasPrefix:@"$"])
        return _query;
    return [@"#" stringByAppendingString:_query];
}

- (void)resetResults
{
    [_searchDisposable setDisposable:nil];
    _posts = nil;
    _nextRate = 0;
    _completed = false;
    _loadingPage = false;
    _searchFinished = false;
    _submittedQuery = nil;
    [_tableView reloadData];
}

- (void)searchBar:(UISearchBar *)__unused searchBar textDidChange:(NSString *)searchText
{
    NSString *query = TGPostSearchTrimmedQuery(searchText);
    if ([query isEqualToString:_query])
        return;
    _query = query;
    [_submitDisposable setDisposable:nil];
    _submitting = false;
    [self resetResults];
    if (_hashtagMode)
        [self beginHashtagSearchWithDelay:TGPostSearchHashtagDelay];
    [self updateState];
}

- (void)searchBar:(TGSearchBar *)__unused searchBar willChangeHeight:(CGFloat)__unused newHeight
{
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)__unused searchBar
{
    [self.view endEditing:true];
    if (!_hashtagMode && !_placeholderView.hidden)
        [self submitPressed];
}

- (void)submitPressed
{
    if (_hashtagMode || _submitting)
        return;
    if (![TGDialogFilterSignals hasPremium])
    {
        [TGPrivacyInterface openPremiumInformation];
        return;
    }
    if (_limits == nil)
    {
        [self reloadLimits];
        [self updateState];
        return;
    }
    if (_query.length == 0)
    {
        [_searchBar becomeFirstResponder];
        return;
    }
    [self.view endEditing:true];
    if (_limits.remainingFreeSearches > 0)
    {
        [self beginSearchAllowingStars:0];
        return;
    }
    [self checkPaidQuery];
}

- (void)checkPaidQuery
{
    _submitting = true;
    [self updateState];
    NSString *query = _query;
    __weak TGPostSearchController *weakSelf = self;
    [_submitDisposable setDisposable:[[[TGPostSearchSignals limitsForQuery:query] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPostSearchLimits *limits)
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        if (strongSelf == nil || ![strongSelf->_query isEqualToString:query])
            return;
        strongSelf->_limits = limits;
        if (limits.queryIsFree || limits.remainingFreeSearches > 0)
        {
            strongSelf->_submitting = false;
            [strongSelf beginSearchAllowingStars:0];
        }
        else
            [strongSelf confirmPaidQuery:query stars:limits.starsPrice];
    } error:^(__unused id error)
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_submitting = false;
        [strongSelf updateState];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

- (void)confirmPaidQuery:(NSString *)query stars:(int64_t)stars
{
    __weak TGPostSearchController *weakSelf = self;
    NSString *text = [[NSString alloc] initWithFormat:TGLocalized(@"PostSearch.ConfirmText"), query, [TGPaidMessagesSignals starsCountString:stars]];
    [TGStarsSpending confirmStars:stars title:TGLocalized(@"ChatList.GlobalSearch.StartPlaceholder.Title") text:text action:TGLocalized(@"ChatList.GlobalSearch.SearchButton") controller:self completion:^(bool confirmed)
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_submitting = false;
        if (confirmed && [strongSelf->_query isEqualToString:query])
            [strongSelf beginSearchAllowingStars:stars];
        else
            [strongSelf updateState];
    }];
}

- (void)beginSearchAllowingStars:(int64_t)stars
{
    [self resetResults];
    _submittedQuery = _query;
    [self loadPageWithSignal:[TGPostSearchSignals postsWithQuery:_query allowedStars:stars nextRate:0 lastPost:nil limit:TGPostSearchPageLimit] spentStars:stars];
}

- (void)beginHashtagSearchWithDelay:(NSTimeInterval)delay
{
    NSString *hashtag = [self normalizedHashtag];
    if (hashtag.length < 2)
        return;
    _submittedQuery = _query;
    [TGRecentHashtagsSignal addRecentHashtagsFromText:hashtag space:TGHashtagSpaceSearchedBy];
    SSignal *signal = [TGPostSearchSignals postsWithHashtag:hashtag nextRate:0 lastPost:nil limit:TGPostSearchPageLimit];
    [self loadPageWithSignal:delay > 0.0 ? [signal delay:delay onQueue:[SQueue concurrentDefaultQueue]] : signal spentStars:0];
}

- (void)loadPageWithSignal:(SSignal *)signal spentStars:(int64_t)spentStars
{
    _loadingPage = true;
    [self updateState];
    TGUser *selfUser = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
    SSignal *preparedSignal = [signal map:^id(TGPostSearchPage *page)
    {
        for (TGConversation *post in page.posts)
            [TGHashtagSearchController initializeDialogListData:post customUser:nil selfUser:selfUser];
        return page;
    }];
    __weak TGPostSearchController *weakSelf = self;
    [_searchDisposable setDisposable:[[preparedSignal deliverOn:[SQueue mainQueue]] startWithNext:^(TGPostSearchPage *page)
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        [strongSelf applyPage:page spentStars:spentStars];
    } error:^(id error)
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        [strongSelf handleSearchError:error spentStars:spentStars];
    } completed:nil]];
}

- (void)applyPage:(TGPostSearchPage *)page spentStars:(int64_t)spentStars
{
    _loadingPage = false;
    _searchFinished = true;
    if (page.limits != nil)
        _limits = page.limits;

    NSMutableSet *knownKeys = [[NSMutableSet alloc] init];
    NSMutableArray *posts = [[NSMutableArray alloc] init];
    for (NSArray *source in @[_posts ?: @[], page.posts])
    {
        for (TGConversation *post in source)
        {
            NSString *key = [[NSString alloc] initWithFormat:@"%lld:%d", post.conversationId, [post.additionalProperties[@"searchMessageId"] intValue]];
            if ([knownKeys containsObject:key])
                continue;
            [knownKeys addObject:key];
            [posts addObject:post];
        }
    }
    _completed = page.completed || posts.count == _posts.count;
    _nextRate = page.nextRate;
    _posts = posts;
    [_tableView reloadData];
    [self updateState];
    if (spentStars > 0)
        [TGNoticeToast presentTitle:nil text:[effectiveLocalization() getPluralized:@"ChatList.PaidSearchToast.Text" count:(int32_t)spentStars] icon:TGImageNamed(@"PaidMessageStar") controller:self];
}

- (void)handleSearchError:(id)error spentStars:(int64_t)spentStars
{
    _loadingPage = false;
    if (_posts.count != 0)
    {
        _completed = true;
        [self updateState];
        return;
    }
    NSString *errorType = error == nil ? nil : [[TGTelegramNetworking instance] extractNetworkErrorType:error];
    if (_hashtagMode)
        _searchFinished = true;
    else
        _submittedQuery = nil;
    [self updateState];
    if (_hashtagMode)
        return;
    [self reloadLimits];
    if ([TGStarsSpending presentTopUpForError:errorType requiredStars:spentStars controller:self])
        return;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized([errorType hasPrefix:@"FLOOD_WAIT"] ? @"ServerMenu.FloodError" : @"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)loadNextPage
{
    if (_loadingPage || _completed || _posts.count == 0)
        return;
    TGConversation *lastPost = _posts.lastObject;
    SSignal *signal = _hashtagMode ? [TGPostSearchSignals postsWithHashtag:[self normalizedHashtag] nextRate:_nextRate lastPost:lastPost limit:TGPostSearchPageLimit] : [TGPostSearchSignals postsWithQuery:_submittedQuery allowedStars:0 nextRate:_nextRate lastPost:lastPost limit:TGPostSearchPageLimit];
    [self loadPageWithSignal:signal spentStars:0];
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return _posts.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *reuseIdentifier = @"TGPostSearchCell";
    TGDialogListCell *cell = (TGDialogListCell *)[tableView dequeueReusableCellWithIdentifier:reuseIdentifier];
    if (cell == nil)
        cell = [[TGDialogListCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier assetsSource:[TGInterfaceAssets instance]];
    cell.presentation = _presentation;
    [TGHashtagSearchController prepareCell:cell forConversation:_posts[indexPath.row] animated:false];
    return cell;
}

- (void)tableView:(UITableView *)__unused tableView willDisplayCell:(UITableViewCell *)__unused cell forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.row + 10 < (NSInteger)_posts.count)
        return;
    __weak TGPostSearchController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        [strongSelf loadNextPage];
    });
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView
{
    [self.view endEditing:true];
}

- (void)tableView:(UITableView *)__unused tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    TGConversation *post = _posts[indexPath.row];
    int32_t messageId = [post.additionalProperties[@"searchMessageId"] intValue];
    if ([TGDatabaseInstance() loadMessageWithMid:messageId peerId:post.conversationId] != nil)
    {
        [self openPost:post messageId:messageId];
        return;
    }
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak TGPostSearchController *weakSelf = self;
    [_navigationDisposable setDisposable:[[[[TGDownloadHistoryForNavigatingToMessageSignal signalForPeerId:post.conversationId messageId:messageId] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(__unused id error)
    {
        [TGPrivacyInterface presentSaveError];
    } completed:^
    {
        __strong TGPostSearchController *strongSelf = weakSelf;
        [strongSelf openPost:post messageId:messageId];
    }]];
}

- (void)openPost:(TGConversation *)post messageId:(int32_t)messageId
{
    [[TGInterfaceManager instance] navigateToConversationWithId:post.conversationId conversation:post performActions:nil atMessage:@{@"mid": @(messageId)} clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false navigationController:self.navigationController animated:true];
}

@end
