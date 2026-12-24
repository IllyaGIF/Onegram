#import "TGLoginCountriesController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGLoginCountryCell.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGSearchBar.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGSearchDisplayMixin.h"

#import <QuartzCore/QuartzCore.h>

#import "TGInterfaceAssets.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGListsTableView.h"

#import "TGPresentation.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialListView.h"
#import "TGMaterialFormRows.h"
#endif
#import "../OnegramPlatform/OGPlatformUIKit.h"

static NSDictionary *countryCodes()
{
    static NSDictionary *result = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSString *filePath = [[NSBundle mainBundle] pathForResource:@"PhoneCountries" ofType:@"txt"];
        NSData *stringData = [NSData dataWithContentsOfFile:filePath];
        NSString *data = nil;
        if (stringData != nil)
            data = [[NSString alloc] initWithData:stringData encoding:NSUTF8StringEncoding];
        
        if (data == nil)
            return;
        
        NSString *delimiter = @";";
        NSString *endOfLine = @"\n";
        
        NSMutableArray *array = [[NSMutableArray alloc] init];
        NSMutableDictionary *map = [[NSMutableDictionary alloc] init];
        
        int currentLocation = 0;
        while (true)
        {
            NSRange codeRange = [data rangeOfString:delimiter options:0 range:NSMakeRange(currentLocation, data.length - currentLocation)];
            if (codeRange.location == NSNotFound)
                break;
            
            int countryCode = [[data substringWithRange:NSMakeRange(currentLocation, codeRange.location - currentLocation)] intValue];
            
            NSRange idRange = [data rangeOfString:delimiter options:0 range:NSMakeRange(codeRange.location + 1, data.length - (codeRange.location + 1))];
            if (idRange.location == NSNotFound)
                break;
            
            NSString *countryId = [[data substringWithRange:NSMakeRange(codeRange.location + 1, idRange.location - (codeRange.location + 1))] lowercaseString];
            
            NSRange nameRange = [data rangeOfString:delimiter options:0 range:NSMakeRange(idRange.location + 1, data.length - (idRange.location + 1))];
            if (nameRange.location == NSNotFound)
                nameRange = NSMakeRange(data.length, INT_MAX);
            
            NSString *countryName = [data substringWithRange:NSMakeRange(idRange.location + 1, nameRange.location - (idRange.location + 1))];
            if ([countryName hasSuffix:@"\r"])
                countryName = [countryName substringToIndex:countryName.length - 1];
            
            NSRange mrzRange = [data rangeOfString:endOfLine options:0 range:NSMakeRange(nameRange.location + 1, data.length - (nameRange.location + 1))];
            if (mrzRange.location == NSNotFound)
                mrzRange = NSMakeRange(data.length, INT_MAX);
            
            NSString *mrzCodes = [data substringWithRange:NSMakeRange(nameRange.location + 1, mrzRange.location - (nameRange.location + 1))];
            if ([mrzCodes hasSuffix:@"\r"])
                mrzCodes = [mrzCodes substringToIndex:mrzCodes.length - 1];
            
            NSArray *mrzCodesList = [mrzCodes componentsSeparatedByString:@","];
            for (NSString *mrzCode in mrzCodesList)
            {
                map[mrzCode] = countryId;
            }
            
            [array addObject:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithInt:countryCode], countryId, countryName, nil]];
            
            currentLocation = (int)(mrzRange.location + mrzRange.length);
            if (mrzRange.length > 1)
                break;
        }
        
        result = @{ @"countries": array, @"codeMap": map };
    });
    return result;
}

@interface TGCountrySection : NSObject

@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSMutableArray *items;

@end

@implementation TGCountrySection

@synthesize headerView = _titleView;
@synthesize title = _title;
@synthesize items = _items;

@end

@interface TGLoginCountriesController () <UITableViewDataSource, UITableViewDelegate, TGSearchDisplayMixinDelegate>
{
    CGFloat _draggingStartOffset;
    bool _displayCodes;
#if ONEGRAM_MATERIAL
    TGMaterialListView *_materialView;
    NSDictionary *_materialItems;
#endif
}

@property (nonatomic, strong) TGListsTableView *tableView;
@property (nonatomic, strong) TGSearchBar *searchBar;

@property (nonatomic, strong) NSMutableArray *sections;
@property (nonatomic, strong) NSMutableArray *sectionIndexTitles;

@property (nonatomic, strong) NSMutableArray *searchResults;

@property (nonatomic, strong) TGSearchDisplayMixin *searchMixin;

@end

@implementation TGLoginCountriesController

+ (NSString *)countryCodeByMRZCode:(NSString *)code
{
    if (code.length == 0)
        return nil;
    
    return [countryCodes()[@"codeMap"] objectForKey:code];
}

+ (NSString *)countryNameByCode:(int)code
{
    for (NSArray *array in countryCodes()[@"countries"])
    {
        NSNumber *countryCode = [array objectAtIndex:0];
        if ([countryCode intValue] == code)
            return [array objectAtIndex:2];
    }
    
    return nil;
}

+ (NSString *)localizedCountryNameByCode:(int)code
{
    for (NSArray *array in countryCodes()[@"countries"])
    {
        NSNumber *countryCode = [array objectAtIndex:0];
        if ([countryCode intValue] == code)
        {
            if (iosMajorVersion() >= 10)
                return [self localizedCountryNameByCountryId:[array objectAtIndex:1]];
            else
                return [array objectAtIndex:2];
        }
    }
    
    return nil;
}

+ (NSString *)countryIdByCode:(int)code
{
    for (NSArray *array in countryCodes()[@"countries"])
    {
        NSNumber *countryCode = [array objectAtIndex:0];
        if ([countryCode intValue] == code)
            return [array objectAtIndex:1];
    }
    
    return nil;
}

+ (NSString *)sharedCodeCountryIdForDigits:(NSString *)digits code:(int)code
{
    if (code == 7 && digits.length >= 2)
    {
        unichar zone = [digits characterAtIndex:1];
        return zone == '6' || zone == '7' ? @"kz" : @"ru";
    }
    if (code == 1 && digits.length >= 4)
    {
        static NSDictionary *areaCodes = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
        {
            NSMutableDictionary *map = [[NSMutableDictionary alloc] init];
            for (NSString *area in @[@"787", @"939"])
                map[area] = @"pr";
            for (NSString *area in @[@"809", @"829", @"849"])
                map[area] = @"do";
            for (NSString *area in @[@"204", @"226", @"236", @"249", @"250", @"257", @"263", @"289", @"306", @"343", @"354", @"365", @"367", @"368", @"382", @"387", @"403", @"416", @"418", @"428", @"431", @"437", @"438", @"450", @"460", @"468", @"474", @"506", @"514", @"519", @"548", @"579", @"581", @"584", @"587", @"604", @"613", @"639", @"647", @"672", @"683", @"705", @"709", @"742", @"753", @"778", @"780", @"782", @"807", @"819", @"825", @"867", @"873", @"879", @"902", @"905", @"942"])
                map[area] = @"ca";
            areaCodes = map;
        });
        return areaCodes[[digits substringWithRange:NSMakeRange(1, 3)]] ?: @"us";
    }
    return nil;
}

+ (NSString *)countryIdByPhoneNumber:(NSString *)phoneNumber
{
    NSMutableString *digits = [[NSMutableString alloc] init];
    for (NSUInteger index = 0; index < phoneNumber.length; index++)
    {
        unichar character = [phoneNumber characterAtIndex:index];
        if (character >= '0' && character <= '9')
            [digits appendFormat:@"%C", character];
    }
    if (digits.length == 0)
        return nil;

    NSString *countryId = nil;
    NSUInteger matchedLength = 0;
    int matchedCode = 0;
    for (NSArray *array in countryCodes()[@"countries"])
    {
        int code = [[array objectAtIndex:0] intValue];
        NSString *prefix = [[NSString alloc] initWithFormat:@"%d", code];
        if (code > 0 && prefix.length > matchedLength && [digits hasPrefix:prefix])
        {
            countryId = [array objectAtIndex:1];
            matchedLength = prefix.length;
            matchedCode = code;
        }
    }
    return [self sharedCodeCountryIdForDigits:digits code:matchedCode] ?: countryId;
}

+ (NSString *)countryNameByCountryId:(NSString *)countryId code:(int *)code
{
    NSString *normalizedCountryId = [countryId lowercaseString];
    for (NSArray *array in countryCodes()[@"countries"])
    {
        NSString *itemCountryId = [array objectAtIndex:1];
        if ([itemCountryId isEqualToString:normalizedCountryId])
        {
            NSNumber *countryCode = [array objectAtIndex:0];
            if (code != nil)
               *code = [countryCode intValue];
            return [array objectAtIndex:2];
        }
    }
    return nil;
}

+ (NSString *)emojiFlagByCountryId:(NSString *)countryId
{
    if (countryId.length != 2)
        return nil;
    
    NSString *countryCode = [countryId uppercaseString];
    const uint32_t regionalIndicatorOffset = 127462 - 'A';
    uint32_t symbols[2] = {
        regionalIndicatorOffset + [countryCode characterAtIndex:0],
        regionalIndicatorOffset + [countryCode characterAtIndex:1]
    };
    
    return [[NSString alloc] initWithBytes:symbols length:sizeof(symbols) encoding:NSUTF32LittleEndianStringEncoding];
}

+ (NSString *)localizedCountryNameByCountryId:(NSString *)countryId
{
    return [self localizedCountryNameByCountryId:countryId code:NULL];
}

+ (NSString *)localizedCountryNameByCountryId:(NSString *)countryId code:(int *)code
{
    if (iosMajorVersion() < 10)
        return [self countryNameByCountryId:countryId code:code];
        
    NSLocale *locale = [effectiveLocalization() locale];
    NSString *name = [locale displayNameForKey:NSLocaleCountryCode value:countryId];
    if (name.length == 0 || code != NULL)
    {
        NSString *enName = [self countryNameByCountryId:countryId code:code];
        if (name.length == 0)
            name = enName;
    }
    return name;
}

- (id)init {
    return [self initWithCodes:true];
}

- (id)initWithCodes:(bool)displayCodes
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        _displayCodes = displayCodes;
        _presentation = TGPresentation.current;
        self.ignoreKeyboardWhenAdjustingScrollViewInsets = true;
        
        _searchResults = [[NSMutableArray alloc] init];
        
        self.titleText = TGLocalized(@"Login.SelectCountry.Title");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelButtonPressed)]];
    }
    return self;
}

- (void)dealloc
{
    _tableView.delegate = nil;
    
    _searchMixin.delegate = nil;
    [_searchMixin unload];
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation
{
    return TGIsPad() ? true : (interfaceOrientation == UIInterfaceOrientationPortrait);
}

- (BOOL)shouldAutorotate
{
    return TGIsPad();
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskPortrait;
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    if (_searchMixin != nil)
        [_searchMixin controllerInsetUpdated:self.controllerInset];
#if ONEGRAM_MATERIAL
    _materialView.contentInset = self.controllerInset;
#endif
    
    for (TGCountrySection *section in _sections)
    {
        UIView *sectionLabel = [section.headerView viewWithTag:100];
        sectionLabel.frame = CGRectMake(14 + self.controllerSafeAreaInset.left, sectionLabel.frame.origin.y, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
    }
    
    CGFloat indexOffset = self.controllerSafeAreaInset.right > FLT_EPSILON ? (self.interfaceOrientation == UIInterfaceOrientationLandscapeLeft ? self.controllerSafeAreaInset.right - 10.0f : 0.0f) : 0.0f;
    ((TGListsTableView *)_tableView).indexOffset = indexOffset;
    
    [super controllerInsetUpdated:previousInset];
}

- (NSArray *)localizedCountries:(NSArray *)countries
{
    NSLocale *locale = [effectiveLocalization() locale];
    NSMutableArray *newCountries = [[NSMutableArray alloc] init];
    for (NSArray *array in countries)
    {
        NSNumber *countryId = [array objectAtIndex:0];
        NSString *code = [array objectAtIndex:1];
        NSString *name = [array objectAtIndex:2];
        
        NSString *localizedName = nil;
        if (iosMajorVersion() >= 10 && ![[locale objectForKey:NSLocaleLanguageCode] isEqualToString:@"en"])
            localizedName = [locale displayNameForKey:NSLocaleCountryCode value:code];
            
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
        dict[@"id"] = countryId;
        dict[@"code"] = code;
        dict[@"name"] = name;
        if (localizedName != nil)
            dict[@"localizedName"] = localizedName;
        
        [newCountries addObject:dict];
    }
    return newCountries;
}

- (void)loadView
{
    [super loadView];
    
    if (_sections == nil)
    {
        _sections = [[NSMutableArray alloc] init];
        
        NSMutableDictionary *sectionsDict = [[NSMutableDictionary alloc] init];
        
        NSArray *localizedCountries = [self localizedCountries:countryCodes()[@"countries"]];

        for (NSDictionary *dict in localizedCountries)
        {
            NSString *countryName = dict[@"localizedName"] ?: dict[@"name"];
            NSNumber *countryKey = [[NSNumber alloc] initWithInt:[countryName characterAtIndex:0]];
            TGCountrySection *section = [sectionsDict objectForKey:countryKey];
            if (section == nil)
            {
                section = [[TGCountrySection alloc] init];
                section.items = [[NSMutableArray alloc] init];
                section.title = [countryName substringToIndex:1];
                [sectionsDict setObject:section forKey:countryKey];
                
                [_sections addObject:section];
            }
            [section.items addObject:dict];
        }
        
        [_sections sortUsingComparator:^NSComparisonResult(TGCountrySection *section1, TGCountrySection *section2)
        {
            return [section1.title compare:section2.title options:NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch | NSForcedOrderingSearch];
        }];
        
        _sectionIndexTitles = [[NSMutableArray alloc] init];
        
        [_sectionIndexTitles addObject:UITableViewIndexSearch];
        
        int index = -1;
        for (TGCountrySection *section in _sections)
        {
            index++;
            
            section.headerView = [self generateSectionHeader:section.title first:index == 0];
            
            [_sectionIndexTitles addObject:section.title];
            [section.items sortUsingComparator:^NSComparisonResult(NSDictionary *item1, NSDictionary *item2)
            {
                NSString *name1 = item1[@"localizedName"] ?: item1[@"name"];
                NSString *name2 = item2[@"localizedName"] ?: item2[@"name"];
                return [name1 compare:name2 options:NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch | NSForcedOrderingSearch];
            }];
        }
    }
    
    self.view.backgroundColor = _presentation != nil ? _presentation.pallete.backgroundColor : [UIColor whiteColor];
    
    _tableView = [[TGListsTableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    ((TGListsTableView *)_tableView).mayHaveIndex = true;
    if (iosMajorVersion() >= 11)
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.rowHeight = OGInterfaceMetric(44.0f);
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    
    if (iosMajorVersion() >= 7) {
        _tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    }
    
    _searchBar = [[TGSearchBar alloc] initWithFrame:CGRectMake(0, 0, _tableView.frame.size.width, 44)];
    if (self.presentation != nil)
    {
        _tableView.backgroundColor = self.view.backgroundColor;
        OGPlatformSetTableViewSectionIndexColor(_tableView, self.presentation.pallete.accentColor);
        [_searchBar setPallete:self.presentation.searchBarPallete];
        _tableView.separatorColor = self.presentation.pallete.separatorColor;
    }
    
    _tableView.tableHeaderView = _searchBar;
    
    [self.view addSubview:_tableView];
    
    _searchMixin = [[TGSearchDisplayMixin alloc] init];
    _searchMixin.searchBar = _searchBar;
    _searchMixin.delegate = self;
    
#if ONEGRAM_MATERIAL
    if ([TGMaterialListView available])
        [self createMaterialView];
#endif
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

#if ONEGRAM_MATERIAL
- (void)createMaterialView
{
    _tableView.hidden = true;
    _materialView = [[TGMaterialListView alloc] initWithController:self];
    _materialView.searchPlaceholder = TGLocalized(@"Common.Search");
    __weak TGLoginCountriesController *weakSelf = self;
    _materialView.queryChanged = ^(NSString *query)
    {
        __strong TGLoginCountriesController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            [strongSelf updateSearchResults:query];
            [strongSelf updateMaterialRowsForQuery:query];
        }
    };
    _materialView.actionHandler = ^(__unused NSString *action, NSString *key, __unused NSDictionary *payload)
    {
        __strong TGLoginCountriesController *strongSelf = weakSelf;
        NSDictionary *item = strongSelf == nil ? nil : strongSelf->_materialItems[key];
        if (item != nil)
            [strongSelf selectCountry:item];
    };
    [self updateMaterialRowsForQuery:nil];
}

- (void)appendMaterialRowForItem:(NSDictionary *)item rows:(NSMutableArray *)rows items:(NSMutableDictionary *)items
{
    NSString *key = [[NSString alloc] initWithFormat:@"%@:%@:%@", item[@"code"], item[@"id"], item[@"name"]];
    if (items[key] != nil)
        return;
    items[key] = item;
    NSString *localizedName = item[@"localizedName"];
    [rows addObject:@{
        TGMaterialFormRowKey: key,
        @"title": localizedName ?: (item[@"name"] ?: @""),
        @"subtitle": localizedName == nil ? @"" : (item[@"name"] ?: @""),
        @"value": _displayCodes ? [[NSString alloc] initWithFormat:@"+%d", [item[@"id"] intValue]] : @""
    }];
}

- (void)updateMaterialRowsForQuery:(NSString *)query
{
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    NSMutableDictionary *items = [[NSMutableDictionary alloc] init];
    if (query.length != 0)
    {
        for (NSDictionary *item in _searchResults)
            [self appendMaterialRowForItem:item rows:rows items:items];
    }
    else
    {
        for (TGCountrySection *section in _sections)
        {
            [rows addObject:@{
                TGMaterialFormRowKey: [@"section:" stringByAppendingString:section.title],
                TGMaterialFormRowKind: TGMaterialFormKindHeader,
                TGMaterialFormRowCard: @false,
                TGMaterialFormRowGap: rows.count == 0 ? @0 : @8,
                @"title": section.title
            }];
            for (NSDictionary *item in section.items)
                [self appendMaterialRowForItem:item rows:rows items:items];
        }
    }
    _materialItems = items;
    _materialView.rows = rows;
}
#endif

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    
    [self.view endEditing:true];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    if (self.isViewLoaded)
        self.view.backgroundColor = presentation.pallete.backgroundColor;
    _tableView.backgroundColor = self.view.backgroundColor;
    OGPlatformSetTableViewSectionIndexColor(_tableView, presentation.pallete.accentColor);
    [_searchBar setPallete:presentation.searchBarPallete];
#if ONEGRAM_MATERIAL
    [_materialView updatePresentation];
#endif
    
    _tableView.separatorColor = presentation.pallete.separatorColor;
}

- (UIView *)generateSectionHeader:(NSString *)title first:(bool)first
{
    UIView *sectionContainer = nil;
    
    if (sectionContainer == nil)
    {
        sectionContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
        
        sectionContainer.clipsToBounds = false;
        sectionContainer.opaque = false;
        
        UIView *sectionView = [[UIView alloc] initWithFrame:CGRectMake(0, first ? 0 : -1, 10, first ? 10 : 11)];
        sectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        sectionView.backgroundColor = self.presentation != nil ? self.presentation.pallete.sectionHeaderBackgroundColor : UIColorRGB(0xf7f7f7);
        [sectionContainer addSubview:sectionView];
        
        UILabel *sectionLabel = [[UILabel alloc] init];
        sectionLabel.tag = 100;
        sectionLabel.font = TGBoldSystemFontOfSize(12.0f);
        sectionLabel.backgroundColor = sectionView.backgroundColor;
        sectionLabel.textColor = self.presentation != nil ? self.presentation.pallete.sectionHeaderTextColor : [UIColor blackColor];
        sectionLabel.numberOfLines = 1;
        
        sectionLabel.text = title;
        [sectionLabel sizeToFit];
        sectionLabel.frame = CGRectMake(14.0f + self.controllerSafeAreaInset.left, 6.0f, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
        
        [sectionContainer addSubview:sectionLabel];
    }
    else
    {
        UILabel *sectionLabel = (UILabel *)[sectionContainer viewWithTag:100];
        sectionLabel.text = title;
        [sectionLabel sizeToFit];
        sectionLabel.frame = CGRectMake(14.0f + self.controllerSafeAreaInset.left, 6.0f, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
    }
    
    return sectionContainer;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    if (tableView == _tableView)
        return _sections.count;
    else
        return 1;
    
    return 0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    if (tableView == _tableView)
        return ((TGCountrySection *)[_sections objectAtIndex:section]).items.count;
    else
        return _searchResults.count;
    
    return 0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section
{
    if (tableView == _tableView)
        return ((TGCountrySection *)[_sections objectAtIndex:section]).headerView;
    
    return nil;
}

-(CGFloat)tableView:(UITableView*)tableView heightForHeaderInSection:(NSInteger)section
{
    if (tableView == _tableView)
        return ((TGCountrySection *)[_sections objectAtIndex:section]).headerView != nil ? 25 : 0;
    
    return 0;
}

- (NSArray *)sectionIndexTitlesForTableView:(UITableView *)tableView
{
    if (tableView == _tableView)
        return _sectionIndexTitles;
    
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView sectionForSectionIndexTitle:(NSString *)__unused title atIndex:(NSInteger)index
{
    if (tableView == _tableView)
    {
        if (index == 0)
        {
            [tableView scrollRectToVisible:tableView.tableHeaderView.frame animated:false];
            
            return -1;
        }
        else
            return index - 1;
    }
    
    return 0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    NSDictionary *item = nil;
    if (tableView == _tableView)
        item = [((TGCountrySection *)[_sections objectAtIndex:indexPath.section]).items objectAtIndex:indexPath.row];
    else
        item = [_searchResults objectAtIndex:indexPath.row];
    
    bool requiresSubtitle = item[@"localizedName"] != nil;
    
    static NSString *CountryCellIdentifier = @"CC";
    TGLoginCountryCell *cell = (TGLoginCountryCell *)[tableView dequeueReusableCellWithIdentifier:CountryCellIdentifier];
    if (cell == nil)
    {
        cell = [[TGLoginCountryCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:CountryCellIdentifier];
        if (tableView == _tableView)
            [cell setUseIndex:true];
    }
    
    if (self.presentation != nil)
        [cell setPresentation:self.presentation];
    
    if (item != nil)
    {
        if (requiresSubtitle)
        {
            [cell setTitle:item[@"localizedName"]];
            [cell setSubtitle:item[@"name"]];
        }
        else
        {
            [cell setTitle:item[@"name"]];
        }
        
        if (_displayCodes) {
            [cell setCode:[[NSString alloc] initWithFormat:@"+%d", [((NSNumber *)item[@"id"]) intValue]]];
        }
    }
    
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    NSDictionary *item = nil;
    
    if (tableView == _tableView)
        item = [((TGCountrySection *)[_sections objectAtIndex:indexPath.section]).items objectAtIndex:indexPath.row];
    else
        item = [_searchResults objectAtIndex:indexPath.row];
    
    [self selectCountry:item];
}

- (void)selectCountry:(NSDictionary *)item
{
    if (item != nil)
    {
        NSString *name = item[@"localizedName"] ?: item[@"name"];
        
        if (_countrySelected)
            _countrySelected([item[@"id"] intValue], name, item[@"code"]);
        
        id<ASWatcher> watcher = _watcherHandle.delegate;
        if (watcher != nil && [watcher respondsToSelector:@selector(actionStageActionRequested:options:)])
        {
            [watcher actionStageActionRequested:@"countryCodeSelected" options:[NSDictionary dictionaryWithObjectsAndKeys:item[@"id"], @"code", name, @"name", nil]];
        }
        
        if (watcher == nil)
            [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
    }
}


- (UITableView *)createTableViewForSearchMixin:(TGSearchDisplayMixin *)__unused searchMixin
{
    UITableView *tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tableView.rowHeight = OGInterfaceMetric(44.0f);
    tableView.dataSource = self;
    tableView.delegate = self;
    tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    
    if (self.presentation != nil)
    {
        tableView.backgroundColor = self.presentation.pallete.backgroundColor;
        tableView.separatorColor = self.presentation.pallete.separatorColor;
    }
    
    return tableView;
}

- (UIView *)referenceViewForSearchResults
{
    return _tableView;
}

- (void)updateSearchResults:(NSString *)searchQuery
{
    [_searchResults removeAllObjects];
    
    NSString *string = [searchQuery lowercaseString];
    
    NSMutableString *mutableQuery = [[NSMutableString alloc] initWithString:string];
    CFStringTransform((__bridge CFMutableStringRef)mutableQuery, NULL, kCFStringTransformToLatin, false);
    CFStringTransform((__bridge CFMutableStringRef)mutableQuery, NULL, kCFStringTransformStripCombiningMarks, false);
    
    for (TGCountrySection *section in _sections)
    {
        for (NSDictionary *item in section.items)
        {
            NSString *countryName = [item[@"name"] lowercaseString];
            NSString *localizedCountryName = [item[@"localizedName"] lowercaseString];
            if ([countryName hasPrefix:string] || [countryName hasPrefix:mutableQuery] || [localizedCountryName hasPrefix:string])
            {
                [_searchResults addObject:item];
            }
            else
            {
                for (NSString *substring in [countryName componentsSeparatedByString:@" "])
                {
                    if ([substring hasPrefix:string] || [substring hasPrefix:mutableQuery])
                    {
                        [_searchResults addObject:item];
                    }
                }
            }
        }
    }
}

- (void)searchMixin:(TGSearchDisplayMixin *)searchMixin hasChangedSearchQuery:(NSString *)searchQuery withScope:(int)__unused scope
{
    [self updateSearchResults:searchQuery];
    
    [searchMixin reloadSearchResults];
    [searchMixin setSearchResultsTableViewHidden:searchQuery.length == 0];
}

- (void)searchMixinWillActivate:(bool)animated
{
    _tableView.scrollEnabled = false;
    
    UIView *indexView = [_tableView valueForKey:TGEncodeText(@"`joefy", -1)];
    
    [UIView animateWithDuration:0.15f animations:^
    {
        indexView.alpha = 0.0f;
    }];
    
    [self setNavigationBarHidden:true animated:animated];
}

- (void)searchMixinWillDeactivate:(bool)animated
{
    _tableView.scrollEnabled = true;
    
    UIView *indexView = [_tableView valueForKey:TGEncodeText(@"`joefy", -1)];
    
    [UIView animateWithDuration:0.15f animations:^
    {
        indexView.alpha = 1.0f;
    }];
    
    [self setNavigationBarHidden:false animated:animated];
}

- (void)cancelButtonPressed
{
    id<ASWatcher> watcher = _watcherHandle.delegate;
    if (watcher != nil && [watcher respondsToSelector:@selector(actionStageActionRequested:options:)])
    {
        [watcher actionStageActionRequested:@"countryCodeSelected" options:[NSDictionary dictionary]];
    }
    
    if (watcher == nil)
        [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView
{
    if (scrollView == _tableView)
    {
        _draggingStartOffset = scrollView.contentOffset.y;
    }
    else
        [self.view endEditing:true];
}

- (void)scrollViewWillEndDragging:(UIScrollView *)scrollView withVelocity:(CGPoint)__unused velocity targetContentOffset:(inout CGPoint *)targetContentOffset
{
    if (scrollView == _tableView)
    {
        if (targetContentOffset != NULL)
        {
            if (targetContentOffset->y > -_tableView.contentInset.top - FLT_EPSILON && targetContentOffset->y < -_tableView.contentInset.top + 44.0f + FLT_EPSILON)
            {
                if (_draggingStartOffset < -_tableView.contentInset.top + 22.0f)
                {
                    if (targetContentOffset->y < -_tableView.contentInset.top + 44.0f * 0.2)
                        targetContentOffset->y = -_tableView.contentInset.top;
                    else
                        targetContentOffset->y = -_tableView.contentInset.top + 44.0f;
                }
                else
                {
                    if (targetContentOffset->y < -_tableView.contentInset.top + 44.0f * 0.8)
                        targetContentOffset->y = -_tableView.contentInset.top;
                    else
                        targetContentOffset->y = -_tableView.contentInset.top + 44.0f;
                }
            }
        }
    }
}

@end
