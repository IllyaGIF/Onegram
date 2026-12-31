#import "TGSettingsSearchController.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGSearchBar.h"

#import "TGPresentation.h"
#import "TGSettingsSearchIndex.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialFormRows.h"
#import "TGMaterialListView.h"
#endif

static const CGFloat TGSettingsSearchRowHeight = 44.0f;
static const CGFloat TGSettingsSearchSubtitledRowHeight = 58.0f;
static const CGFloat TGSettingsSearchHeaderHeight = 28.0f;

@interface TGSettingsSearchController () <UITableViewDataSource, UITableViewDelegate, TGSearchBarDelegate>
{
    TGSettingsSearchIndex *_index;
    NSArray *_entries;
    NSString *_query;
    UITableView *_tableView;
    TGSearchBar *_searchBar;
    UILabel *_emptyLabel;
    bool _activatedSearch;
#if ONEGRAM_MATERIAL
    TGMaterialListView *_materialView;
#endif
}

@end

@implementation TGSettingsSearchController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _presentation = [TGPresentation current];
        _query = @"";
        self.title = TGLocalized(@"Common.Search");
        _index = [[TGSettingsSearchIndex alloc] init];
        __weak TGSettingsSearchController *weakSelf = self;
        _index.updated = ^
        {
            __strong TGSettingsSearchController *strongSelf = weakSelf;
            [strongSelf reloadEntries];
        };
    }
    return self;
}

- (void)dealloc
{
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
    _searchBar.delegate = nil;
}

- (void)loadView
{
    [super loadView];

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    if (iosMajorVersion() >= 11)
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.tableFooterView = [[UIView alloc] init];
    [self.view addSubview:_tableView];

    _searchBar = [[TGSearchBar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.frame.size.width, [TGSearchBar searchBarBaseHeight]) style:TGSearchBarStyleLightPlain];
    _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _searchBar.hidesCancelButton = true;
    _searchBar.placeholder = TGLocalized(@"Common.Search");
    _searchBar.delegate = self;
    _tableView.tableHeaderView = _searchBar;

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.backgroundColor = [UIColor clearColor];
    _emptyLabel.font = TGSystemFontOfSize(15.0f);
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.hidden = true;
    [self.view addSubview:_emptyLabel];

    [self applyPresentation];
#if ONEGRAM_MATERIAL
    if ([TGMaterialListView available])
        [self createMaterialView];
#endif

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
    [_index startLoading];
    [self reloadEntries];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    NSIndexPath *selectedIndexPath = [_tableView indexPathForSelectedRow];
    if (selectedIndexPath != nil)
        [_tableView deselectRowAtIndexPath:selectedIndexPath animated:animated];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_activatedSearch)
        return;
    _activatedSearch = true;
#if ONEGRAM_MATERIAL
    if (_materialView != nil)
    {
        [_materialView focusSearch];
        return;
    }
#endif
    [_searchBar becomeFirstResponder];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _searchBar.safeAreaInset = self.controllerSafeAreaInset;
#if ONEGRAM_MATERIAL
    _materialView.contentInset = self.controllerInset;
#endif
    [self layoutEmptyLabel];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutEmptyLabel];
}

- (void)layoutEmptyLabel
{
    CGSize size = self.view.bounds.size;
    CGFloat top = self.controllerInset.top + _searchBar.frame.size.height;
    CGFloat labelHeight = CGCeil([_emptyLabel sizeThatFits:CGSizeMake(MAX(1.0f, size.width - 48.0f), CGFLOAT_MAX)].height);
    CGFloat availableHeight = size.height - top - self.controllerInset.bottom;
    _emptyLabel.frame = CGRectMake(24.0f, top + MAX(16.0f, CGFloor((availableHeight - labelHeight) / 2.0f)), size.width - 48.0f, labelHeight);
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    if ([self isViewLoaded])
        [self applyPresentation];
}

- (void)applyPresentation
{
    TGPresentationPallete *pallete = _presentation.pallete;
    self.view.backgroundColor = pallete.backgroundColor;
    _tableView.backgroundColor = pallete.backgroundColor;
    _tableView.separatorColor = pallete.separatorColor;
    _emptyLabel.textColor = pallete.secondaryTextColor;
    _searchBar.pallete = _presentation.searchBarPallete;
    [_tableView reloadData];
#if ONEGRAM_MATERIAL
    [_materialView updatePresentation];
#endif
}

- (bool)displaysRecentEntries
{
    return _query.length == 0;
}

- (void)reloadEntries
{
    _entries = [self displaysRecentEntries] ? [_index recentEntries] : [_index entriesMatchingQuery:_query];
    if (![self isViewLoaded])
        return;
    [_tableView reloadData];
    bool displaysEmptyResult = ![self displaysRecentEntries] && _entries.count == 0 && _index.isComplete;
    _emptyLabel.text = displaysEmptyResult ? [[NSString alloc] initWithFormat:TGLocalized(@"ChatList.Search.NoResultsQueryDescription"), _query] : nil;
    _emptyLabel.hidden = !displaysEmptyResult;
    [self layoutEmptyLabel];
#if ONEGRAM_MATERIAL
    [self updateMaterialRows];
#endif
}

- (void)applyQuery:(NSString *)query
{
    _query = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    [self reloadEntries];
}

- (void)openEntry:(TGSettingsSearchEntry *)entry
{
    [self.view endEditing:true];
    [_index addRecentEntry:entry];
    [entry openFromController:self];
    if ([self displaysRecentEntries])
        [self reloadEntries];
}

- (void)clearRecentPressed
{
    [_index clearRecentEntries];
    [self reloadEntries];
}

#if ONEGRAM_MATERIAL
- (void)createMaterialView
{
    _tableView.hidden = true;
    _materialView = [[TGMaterialListView alloc] initWithController:self];
    _materialView.searchPlaceholder = TGLocalized(@"Common.Search");
    __weak TGSettingsSearchController *weakSelf = self;
    _materialView.queryChanged = ^(NSString *query)
    {
        __strong TGSettingsSearchController *strongSelf = weakSelf;
        [strongSelf applyQuery:query];
    };
    _materialView.actionHandler = ^(__unused NSString *action, NSString *key, __unused NSDictionary *payload)
    {
        __strong TGSettingsSearchController *strongSelf = weakSelf;
        for (TGSettingsSearchEntry *entry in strongSelf->_entries)
        {
            if ([entry.identifier isEqualToString:key])
            {
                [strongSelf openEntry:entry];
                break;
            }
        }
    };
    _materialView.bottomActionPressed = ^
    {
        __strong TGSettingsSearchController *strongSelf = weakSelf;
        [strongSelf clearRecentPressed];
    };
}

- (void)updateMaterialRows
{
    if (_materialView == nil)
        return;
    _emptyLabel.hidden = true;
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    for (TGSettingsSearchEntry *entry in _entries)
    {
        NSMutableDictionary *row = [[NSMutableDictionary alloc] initWithDictionary:@{TGMaterialFormRowKey: entry.identifier, @"title": entry.title}];
        if (entry.path.length != 0)
            row[@"subtitle"] = entry.path;
        [rows addObject:row];
    }
    bool displaysRecent = [self displaysRecentEntries];
    _materialView.emptyText = displaysRecent ? @"" : TGLocalized(@"ChatList.Search.NoResults");
    _materialView.bottomAction = displaysRecent && rows.count != 0 ? TGLocalized(@"WebSearch.RecentSectionClear") : @"";
    _materialView.rows = rows;
}
#endif

- (void)searchBar:(UISearchBar *)__unused searchBar textDidChange:(NSString *)searchText
{
    [self applyQuery:searchText];
}

- (void)searchBar:(TGSearchBar *)__unused searchBar willChangeHeight:(CGFloat)__unused newHeight
{
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView
{
    [self.view endEditing:true];
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return _entries.count;
}

- (CGFloat)tableView:(UITableView *)__unused tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    return ((TGSettingsSearchEntry *)_entries[indexPath.row]).path.length == 0 ? TGSettingsSearchRowHeight : TGSettingsSearchSubtitledRowHeight;
}

- (CGFloat)tableView:(UITableView *)__unused tableView heightForHeaderInSection:(NSInteger)__unused section
{
    return [self displaysRecentEntries] && _entries.count != 0 ? TGSettingsSearchHeaderHeight : 0.0f;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)__unused section
{
    if (![self displaysRecentEntries] || _entries.count == 0)
        return nil;
    TGPresentationPallete *pallete = _presentation.pallete;
    CGFloat width = tableView.bounds.size.width;
    UIEdgeInsets safeAreaInset = self.controllerSafeAreaInset;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, width, TGSettingsSearchHeaderHeight)];
    header.backgroundColor = pallete.sectionHeaderBackgroundColor;

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(15.0f + safeAreaInset.left, 0.0f, width / 2.0f, TGSettingsSearchHeaderHeight)];
    titleLabel.autoresizingMask = UIViewAutoresizingFlexibleRightMargin;
    titleLabel.backgroundColor = [UIColor clearColor];
    titleLabel.font = TGSemiboldSystemFontOfSize(14.0f);
    titleLabel.textColor = pallete.sectionHeaderTextColor;
    titleLabel.text = TGLocalized(@"DialogList.SearchSectionRecent");
    [header addSubview:titleLabel];

    UIButton *clearButton = [UIButton buttonWithType:UIButtonTypeCustom];
    clearButton.titleLabel.font = TGSystemFontOfSize(14.0f);
    [clearButton setTitle:TGLocalized(@"WebSearch.RecentSectionClear") forState:UIControlStateNormal];
    [clearButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
    [clearButton addTarget:self action:@selector(clearRecentPressed) forControlEvents:UIControlEventTouchUpInside];
    [clearButton sizeToFit];
    CGFloat buttonWidth = clearButton.frame.size.width + 30.0f;
    clearButton.frame = CGRectMake(width - buttonWidth - safeAreaInset.right, 0.0f, buttonWidth, TGSettingsSearchHeaderHeight);
    clearButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [header addSubview:clearButton];
    return header;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *reuseIdentifier = @"TGSettingsSearchCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuseIdentifier];
    if (cell == nil)
    {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseIdentifier];
        cell.selectedBackgroundView = [[UIView alloc] init];
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.font = TGSystemFontOfSize(17.0f);
        cell.detailTextLabel.font = TGSystemFontOfSize(13.0f);
    }
    TGPresentationPallete *pallete = _presentation.pallete;
    TGSettingsSearchEntry *entry = _entries[indexPath.row];
    cell.backgroundColor = pallete.backgroundColor;
    cell.selectedBackgroundView.backgroundColor = pallete.selectionColor;
    cell.textLabel.textColor = pallete.textColor;
    cell.textLabel.highlightedTextColor = pallete.textColor;
    cell.detailTextLabel.textColor = pallete.secondaryTextColor;
    cell.detailTextLabel.highlightedTextColor = pallete.secondaryTextColor;
    cell.textLabel.text = entry.title;
    cell.detailTextLabel.text = entry.path;
    return cell;
}

- (void)tableView:(UITableView *)__unused tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [self openEntry:_entries[indexPath.row]];
}

@end
