#import "TGServerMenuController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomAlertView.h"
#import "TGHeaderCollectionItem.h"
#import "TGPresentation.h"
#import "TGTelegramNetworking.h"

static const CGFloat TGServerMenuFirstSectionInset = 32.0f;
static const CGFloat TGServerMenuSectionInset = 22.0f;

@interface TGServerMenuController ()
{
    SMetaDisposable *_contentDisposable;
    SMetaDisposable *_requestDisposable;
    TGActivityIndicatorView *_activityIndicator;
    bool _contentFailed;
    bool _contentRequested;
}

@end

@implementation TGServerMenuController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _contentDisposable = [[SMetaDisposable alloc] init];
        _requestDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_contentDisposable dispose];
    [_requestDisposable dispose];
}

- (SSignal *)contentSignal
{
    return nil;
}

- (void)applyContent:(id)__unused content
{
}

- (NSArray *)contentSections
{
    return @[];
}

- (void)loadView
{
    [super loadView];
    if (!_contentRequested)
        [self reloadContent];
    else
        [self rebuildSections];
}

- (void)reloadContent
{
    _contentRequested = true;
    _contentFailed = false;
    SSignal *signal = [self contentSignal];
    if (signal == nil)
    {
        _contentLoaded = true;
        [self rebuildSections];
        return;
    }
    __weak TGServerMenuController *weakSelf = self;
    [_contentDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(id content)
    {
        __strong TGServerMenuController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_contentLoaded = true;
        strongSelf->_contentFailed = false;
        [strongSelf applyContent:content];
        [strongSelf rebuildSections];
    } error:^(__unused id error)
    {
        __strong TGServerMenuController *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_contentLoaded)
            return;
        strongSelf->_contentFailed = true;
        [strongSelf rebuildSections];
    } completed:nil]];
    [self rebuildSections];
}

- (void)updateActivityIndicator
{
    bool visible = !_contentLoaded && !_contentFailed && [self isViewLoaded];
    if (!visible)
    {
        [_activityIndicator stopAnimating];
        [_activityIndicator removeFromSuperview];
        _activityIndicator = nil;
        return;
    }
    if (_activityIndicator != nil)
        return;
    _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.color = self.presentation.pallete.collectionMenuSpinnerColor;
    _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    CGSize size = _activityIndicator.frame.size;
    _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - size.width) / 2.0f), CGFloor((self.view.frame.size.height - size.height) / 2.0f), size.width, size.height);
    [_activityIndicator startAnimating];
    [self.view addSubview:_activityIndicator];
}

- (void)rebuildSections
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    NSArray *sections = nil;
    if (_contentLoaded)
        sections = [self contentSections];
    else if (_contentFailed)
    {
        TGButtonCollectionItem *retryItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"ServerMenu.Retry") action:@selector(retryPressed)];
        retryItem.deselectAutomatically = true;
        sections = @[[self sectionWithHeader:nil items:@[retryItem] comment:TGLocalized(@"ServerMenu.LoadFailed")]];
    }

    NSUInteger index = 0;
    for (TGCollectionMenuSection *section in sections)
    {
        section.insets = UIEdgeInsetsMake(index == 0 ? TGServerMenuFirstSectionInset : TGServerMenuSectionInset, 0.0f, index == sections.count - 1 ? TGServerMenuFirstSectionInset : 0.0f, 0.0f);
        [self.menuSections addSection:section];
        index++;
    }
    [self updateActivityIndicator];
    [self.collectionView reloadData];
}

- (void)retryPressed
{
    [self reloadContent];
}

- (TGCollectionMenuSection *)sectionWithHeader:(NSString *)header items:(NSArray *)items comment:(NSString *)comment
{
    NSMutableArray *sectionItems = [[NSMutableArray alloc] init];
    if (header.length != 0)
        [sectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:header]];
    [sectionItems addObjectsFromArray:items];
    if (comment.length != 0)
        [sectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:comment]];
    return [[TGCollectionMenuSection alloc] initWithItems:sectionItems];
}

- (void)performRequest:(SSignal *)signal completion:(void (^)(id result))completion
{
    [self performRequest:signal completion:completion failure:nil];
}

- (void)performRequest:(SSignal *)signal completion:(void (^)(id result))completion failure:(bool (^)(NSString *errorType))failure
{
    if (_requestInProgress || signal == nil)
        return;
    _requestInProgress = true;
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.15];
    __weak TGServerMenuController *weakSelf = self;
    __block id lastResult = nil;
    [_requestDisposable setDisposable:[[[signal deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(id result)
    {
        lastResult = result;
    } error:^(id error)
    {
        __strong TGServerMenuController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_requestInProgress = false;
        NSString *errorType = error == nil ? nil : [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        if (failure == nil || !failure(errorType))
            [strongSelf presentErrorType:errorType];
    } completed:^
    {
        __strong TGServerMenuController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_requestInProgress = false;
        if (completion != nil)
            completion(lastResult);
    }]];
}

- (NSString *)textForErrorType:(NSString *)errorType
{
    if ([errorType hasPrefix:@"FLOOD_WAIT"])
        return TGLocalized(@"ServerMenu.FloodError");
    if ([errorType isEqualToString:@"PREMIUM_ACCOUNT_REQUIRED"])
        return TGLocalized(@"CopyProtection.PremiumRequired");
    return TGLocalized(@"Login.UnknownError");
}

- (void)presentErrorType:(NSString *)errorType
{
    [TGCustomAlertView presentAlertWithTitle:nil message:[self textForErrorType:errorType] cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

@end
