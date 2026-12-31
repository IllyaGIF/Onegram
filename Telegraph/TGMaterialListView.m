#import "TGMaterialListView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialBundle.h"
#import "TGMaterialTheme.h"
#import "TGMaterialFormRows.h"
#import "TGMaterialFormView.h"
#import "TGMaterialImageSource.h"
#import "TGPresentation.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

@interface TGMaterialListView () <OGMaterialShellDelegate>
{
    UIView<OGMaterialShell> *_pageView;
    NSUInteger _revision;
}

@end

@implementation TGMaterialListView

+ (bool)available
{
    return [TGMaterialFormView available];
}

- (instancetype)initWithController:(UIViewController *)controller
{
    return [self initWithContainer:controller.view];
}

- (instancetype)initWithContainer:(UIView *)container
{
    self = [super initWithFrame:container.bounds];
    if (self != nil)
    {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [[TGMaterialBundle runtime] setImageSource:[TGMaterialImageSource sharedSource]];
        NSDictionary *lists = @{OGMaterialListRows: [[TGMaterialFormRows defaults] allKeys]};
        _pageView = [[TGMaterialBundle runtime] pageViewWithFrame:self.bounds component:OGMaterialPageForm lists:lists];
        _pageView.autoresizingMask = self.autoresizingMask;
        _pageView.delegate = self;
        [self addSubview:_pageView];
        [self updatePresentation];
        [container addSubview:self];
    }
    return self;
}

- (void)dealloc
{
    _pageView.delegate = nil;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    UIEdgeInsets safeAreaInset = OGPlatformSafeAreaInsets(self);
    [_pageView setStateValue:@(safeAreaInset.left) forKey:OGMaterialStateInsetLeft];
    [_pageView setStateValue:@(safeAreaInset.right) forKey:OGMaterialStateInsetRight];
}

- (void)updatePresentation
{
    TGPresentationPallete *pallete = [TGPresentation current].pallete;
    [_pageView setStateValue:[TGMaterialTheme themeForPallete:pallete] forKey:OGMaterialStateTheme];
}

- (void)setRows:(NSArray *)rows
{
    NSMutableArray *completeRows = [[NSMutableArray alloc] initWithCapacity:rows.count];
    for (NSDictionary *row in rows)
    {
        NSMutableDictionary *completeRow = [[NSMutableDictionary alloc] initWithDictionary:[TGMaterialFormRows defaults]];
        [completeRow addEntriesFromDictionary:row];
        [completeRows addObject:completeRow];
    }
    [TGMaterialFormRows groupRows:completeRows];
    _rows = completeRows;
    [_pageView setRows:completeRows forList:OGMaterialListRows];
}

- (void)setSearchPlaceholder:(NSString *)searchPlaceholder
{
    _searchPlaceholder = [searchPlaceholder copy];
    [_pageView setStateValue:_searchPlaceholder ?: @"" forKey:OGMaterialStateSearchHint];
}

- (void)setEmptyText:(NSString *)emptyText
{
    _emptyText = [emptyText copy];
    [_pageView setStateValue:_emptyText ?: @"" forKey:OGMaterialStateEmptyText];
}

- (void)setEmptyIcon:(NSString *)emptyIcon
{
    _emptyIcon = [emptyIcon copy];
    [_pageView setStateValue:_emptyIcon ?: @"" forKey:OGMaterialStateEmptyIcon];
}

- (void)setEmptyComment:(NSString *)emptyComment
{
    _emptyComment = [emptyComment copy];
    [_pageView setStateValue:_emptyComment ?: @"" forKey:OGMaterialStateEmptyComment];
}

- (void)setChips:(NSArray *)chips
{
    _chips = [chips copy];
    [_pageView setStateValue:_chips ?: @[] forKey:OGMaterialStateChips];
}

- (void)setBottomAction:(NSString *)bottomAction
{
    _bottomAction = [bottomAction copy];
    [_pageView setStateValue:_bottomAction ?: @"" forKey:OGMaterialStateBottomAction];
}

- (void)setFastScroll:(bool)fastScroll
{
    _fastScroll = fastScroll;
    [_pageView setStateValue:@(fastScroll) forKey:OGMaterialStateFastScroll];
}

- (void)setTabs:(NSArray *)tabs
{
    _tabs = [tabs copy];
    [_pageView setStateValue:_tabs ?: @[] forKey:OGMaterialStateTabs];
}

- (void)setSelectedTab:(NSInteger)selectedTab
{
    _selectedTab = selectedTab;
    [_pageView setStateValue:@(selectedTab) forKey:OGMaterialStateSelectedTab];
}

- (void)setLoading:(bool)loading
{
    _loading = loading;
    [_pageView setStateValue:@(loading) forKey:OGMaterialStateLoading];
}

- (void)setEditing:(bool)editing
{
    _editing = editing;
    [_pageView setStateValue:@(editing) forKey:OGMaterialStateEditing];
}

- (void)setContentInset:(UIEdgeInsets)contentInset
{
    _contentInset = contentInset;
    [_pageView setStateValue:@(MAX(0.0f, contentInset.top)) forKey:OGMaterialStateInsetTop];
    [_pageView setStateValue:@(MAX(0.0f, contentInset.bottom)) forKey:OGMaterialStateInsetBottom];
}

- (void)scrollToTop
{
    [_pageView setStateValue:@{TGMaterialFormRowKey: @"", @"top": @true, @"revision": @(++_revision)} forKey:OGMaterialStateReveal];
}

- (void)applyRowChanges:(NSDictionary *)changesByKey
{
    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:_rows.count];
    bool changed = false;
    for (NSDictionary *row in _rows)
    {
        NSDictionary *changes = changesByKey[row[TGMaterialFormRowKey]];
        if (changes == nil)
        {
            [rows addObject:row];
            continue;
        }
        NSMutableDictionary *changedRow = [row mutableCopy];
        [changedRow addEntriesFromDictionary:changes];
        [rows addObject:changedRow];
        changed = true;
    }
    if (!changed)
        return;
    _rows = rows;
    [_pageView setRows:rows forList:OGMaterialListRows];
}

- (void)clearSearch
{
    [_pageView setStateValue:@{@"clear": @true, @"revision": @(++_revision)} forKey:OGMaterialStateSearchCommand];
}

- (void)focusSearch
{
    [_pageView setStateValue:@{@"focus": @true, @"revision": @(++_revision)} forKey:OGMaterialStateSearchCommand];
}

- (void)materialShell:(UIView<OGMaterialShell> *)__unused shell performAction:(NSString *)action payload:(NSDictionary *)payload
{
    __weak TGMaterialListView *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [weakSelf performAction:action payload:payload];
    });
}

- (void)performAction:(NSString *)action payload:(NSDictionary *)payload
{
    if ([action isEqualToString:@"loadMore"])
    {
        if (_loadMore != nil)
            _loadMore();
    }
    else if ([action isEqualToString:@"query"])
    {
        if (_queryChanged != nil)
            _queryChanged(payload[@"text"] ?: @"");
    }
    else if ([action isEqualToString:@"chip"])
    {
        if (_chipRemoved != nil)
            _chipRemoved(payload[TGMaterialFormRowKey]);
    }
    else if ([action isEqualToString:@"bottomAction"])
    {
        if (_bottomActionPressed != nil)
            _bottomActionPressed();
    }
    else if ([action isEqualToString:@"tab"])
    {
        if (_tabSelected != nil)
            _tabSelected([payload[@"index"] integerValue]);
    }
    else if (payload[TGMaterialFormRowKey] != nil && _actionHandler != nil)
        _actionHandler(action, payload[TGMaterialFormRowKey], payload);
}

@end
