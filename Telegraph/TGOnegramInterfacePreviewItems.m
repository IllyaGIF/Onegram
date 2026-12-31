#import "TGOnegramInterfacePreviewItems.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGNavigationBar.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAppDelegate.h"
#import "TGRootController.h"
#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGCrashReportCenter.h"
#import "TGOnegramSettings.h"
#import "TGUser+Telegraph.h"
#import "../legacy/TelegraphKit/TGDatabase.h"
#import "../legacy/TelegraphKit/TGDialogListController.h"

static const CGFloat TGOnegramPreviewNavigationBarHeight = 44.0f;
static const CGFloat TGOnegramPreviewClassicCornerRadius = 8.0f;
static NSString *const TGOnegramPreviewDeveloperName = @"IllyaGIF";

static TGDialogListController *TGOnegramPreviewDialogListController(void)
{
    return TGAppDelegateInstance.rootController.dialogListController;
}

@interface TGOnegramInterfacePreviewCollectionItem ()

- (UIView *)contentViewWithWidth:(CGFloat)width;
- (CGFloat)contentHeight;

@end

@interface TGOnegramInterfacePreviewCollectionItemView : TGCollectionItemView
{
    UIView *_containerView;
    UIView *_interfaceView;
}

- (void)reloadInterface;

@end

@implementation TGOnegramInterfacePreviewCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _containerView = [[UIView alloc] init];
        _containerView.clipsToBounds = true;
        _containerView.userInteractionEnabled = false;
        [self addSubview:_containerView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self reloadInterface];
}

- (void)reloadInterface
{
    [_interfaceView removeFromSuperview];
    _interfaceView = nil;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _containerView.frame = [self classicIOS6GroupedFrame];
    _containerView.layer.cornerRadius = [TGPresentation classicThemeStyle] ? TGOnegramPreviewClassicCornerRadius : 0.0f;
    CGFloat width = _containerView.bounds.size.width;
    if (width < FLT_EPSILON || (_interfaceView != nil && ABS(_interfaceView.frame.size.width - width) < FLT_EPSILON))
        return;
    [_interfaceView removeFromSuperview];
    _interfaceView = [(TGOnegramInterfacePreviewCollectionItem *)self.boundItem contentViewWithWidth:width];
    if (_interfaceView != nil)
        [_containerView addSubview:_interfaceView];
}

@end

@implementation TGOnegramInterfacePreviewCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGOnegramInterfacePreviewCollectionItemView class];
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    [(TGOnegramInterfacePreviewCollectionItemView *)view reloadInterface];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, [self contentHeight]);
}

- (UIView *)contentViewWithWidth:(CGFloat)__unused width
{
    return nil;
}

- (CGFloat)contentHeight
{
    return 0.0f;
}

- (void)refresh
{
    __weak TGOnegramInterfacePreviewCollectionItem *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGOnegramInterfacePreviewCollectionItem *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [(TGOnegramInterfacePreviewCollectionItemView *)strongSelf.boundView reloadInterface];
        [strongSelf contentChanged];
        if (strongSelf.heightChanged != nil)
            strongSelf.heightChanged();
    });
}

@end

@interface TGOnegramChatListPreviewView : UIView <UITableViewDataSource>
{
    TGDialogListController *_dialogListController;
    NSArray *_conversations;
}

- (instancetype)initWithDialogListController:(TGDialogListController *)dialogListController conversations:(NSArray *)conversations width:(CGFloat)width;

@end

@implementation TGOnegramChatListPreviewView

- (instancetype)initWithDialogListController:(TGDialogListController *)dialogListController conversations:(NSArray *)conversations width:(CGFloat)width
{
    CGFloat tableHeight = [dialogListController settingsPreviewSearchBarHeight] + [dialogListController dialogListConversationRowHeight] * conversations.count;
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, width, TGOnegramPreviewNavigationBarHeight + tableHeight)];
    if (self != nil)
    {
        _dialogListController = dialogListController;
        _conversations = conversations;

        UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectMake(0.0f, TGOnegramPreviewNavigationBarHeight, width, tableHeight) style:UITableViewStylePlain];
        tableView.scrollEnabled = false;
        tableView.scrollsToTop = false;
        [dialogListController configureSettingsPreviewTableView:tableView];
        tableView.tableHeaderView = [dialogListController settingsPreviewSearchBarWithWidth:width];
        tableView.dataSource = self;
        [self addSubview:tableView];

        UINavigationItem *navigationItem = [[UINavigationItem alloc] init];
        navigationItem.titleView = [dialogListController settingsPreviewTitleLabel];
        TGNavigationBar *navigationBar = [[TGNavigationBar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, width, TGOnegramPreviewNavigationBarHeight) barStyle:UIBarStyleDefault];
        [navigationBar setPallete:dialogListController.presentation.navigationBarPallete];
        [navigationBar setItems:@[navigationItem]];
        [self addSubview:navigationBar];

        UIView *snowflakesView = [dialogListController settingsPreviewSnowflakesViewWithFrame:navigationBar.frame];
        if (snowflakesView != nil)
            [self addSubview:snowflakesView];
    }
    return self;
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return (NSInteger)_conversations.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    TGConversation *conversation = _conversations[(NSUInteger)indexPath.row];
    return [_dialogListController settingsPreviewTableView:tableView cellForConversation:conversation demonstratesIndicators:conversation.conversationId == [TGCrashReportCenter developerUserId]];
}

@end

@interface TGOnegramChatListPreviewCollectionItem ()
{
    SMetaDisposable *_developerDisposable;
    int32_t _developerMessageDate;
}

@end

@implementation TGOnegramChatListPreviewCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _developerDisposable = [[SMetaDisposable alloc] init];
        _developerMessageDate = (int32_t)[[NSDate date] timeIntervalSince1970];
        [self loadDeveloperIfNeeded];
    }
    return self;
}

- (void)dealloc
{
    [_developerDisposable dispose];
}

- (void)loadDeveloperIfNeeded
{
    TGUser *user = [TGDatabaseInstance() loadUser:[TGCrashReportCenter developerUserId]];
    if (user.firstName.length != 0 && user.photoUrlSmall.length != 0)
        return;
    __weak TGOnegramChatListPreviewCollectionItem *weakSelf = self;
    [_developerDisposable setDisposable:[[[TGCrashReportCenter developerUser] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        __strong TGOnegramChatListPreviewCollectionItem *strongSelf = weakSelf;
        [strongSelf refresh];
    }]];
}

- (TGConversation *)developerConversation
{
    int64_t developerId = [TGCrashReportCenter developerUserId];
    TGUser *user = [TGDatabaseInstance() loadUser:developerId];
    NSMutableArray *titleLetters = [[NSMutableArray alloc] init];
    if (user.firstName.length != 0)
        [titleLetters addObject:user.firstName];
    if (user.lastName.length != 0)
        [titleLetters addObject:user.lastName];
    bool hasName = titleLetters.count != 0;
    if (!hasName)
        [titleLetters addObject:TGOnegramPreviewDeveloperName];

    NSMutableDictionary *data = [[NSMutableDictionary alloc] init];
    data[@"title"] = hasName ? user.displayName : TGOnegramPreviewDeveloperName;
    data[@"titleLetters"] = titleLetters;
    data[@"isChat"] = @false;
    data[@"isVerified"] = @(user.isVerified);
    data[@"hasPremium"] = @(user.hasPremium);
    data[@"emojiStatusId"] = @(user.emojiStatusId);
    if (user.photoUrlSmall.length != 0)
        data[@"avatarUrl"] = user.photoUrlSmall;

    TGConversation *conversation = [[TGConversation alloc] initWithConversationId:developerId unreadCount:0 serviceUnreadCount:0];
    conversation.fromUid = developerId;
    conversation.messageDate = _developerMessageDate;
    conversation.text = TGLocalized(@"OnegramSettings.ChatListDeveloperMessage");
    conversation.dialogListData = data;
    return conversation;
}

- (NSArray *)conversations
{
    NSMutableArray *conversations = [[NSMutableArray alloc] init];
    TGConversation *conversation = [TGOnegramPreviewDialogListController() settingsPreviewConversationExcludingPeerId:[TGCrashReportCenter developerUserId]];
    if (conversation != nil)
        [conversations addObject:conversation];
    [conversations addObject:[self developerConversation]];
    return conversations;
}

- (UIView *)contentViewWithWidth:(CGFloat)width
{
    return [[TGOnegramChatListPreviewView alloc] initWithDialogListController:TGOnegramPreviewDialogListController() conversations:[self conversations] width:width];
}

- (CGFloat)contentHeight
{
    TGDialogListController *dialogListController = TGOnegramPreviewDialogListController();
    return TGOnegramPreviewNavigationBarHeight + [dialogListController settingsPreviewSearchBarHeight] + [dialogListController dialogListConversationRowHeight] * [self conversations].count;
}

@end

@implementation TGOnegramFolderTabsPreviewCollectionItem

+ (bool)hasContent
{
    return [TGOnegramPreviewDialogListController() settingsPreviewFolderTabsHeight] > FLT_EPSILON;
}

- (UIView *)contentViewWithWidth:(CGFloat)width
{
    return [TGOnegramPreviewDialogListController() settingsPreviewFolderTabsWithWidth:width];
}

- (CGFloat)contentHeight
{
    return [TGOnegramPreviewDialogListController() settingsPreviewFolderTabsHeight];
}

@end
