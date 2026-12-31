#import "TGBusinessTimezoneController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGBusinessTimezones.h"
#import "TGCheckCollectionItem.h"

@interface TGBusinessTimezoneController ()
{
    NSString *_timezoneId;
    TGCollectionMenuSection *_timezonesSection;
    NSUInteger _selectedIndex;
    bool _didScrollToSelection;
}

@end

@implementation TGBusinessTimezoneController

- (instancetype)initWithTimezoneId:(NSString *)timezoneId
{
    self = [super init];
    if (self != nil)
    {
        _timezoneId = timezoneId;
        _selectedIndex = NSNotFound;
        [self setTitleText:TGLocalized(@"BusinessHoursSetup.TimeZone")];
        
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (NSString *listedId in [TGBusinessTimezones sortedTimezoneIds])
        {
            NSString *title = [[NSString alloc] initWithFormat:@"%@, %@", [TGBusinessTimezones titleForTimezoneId:listedId], [TGBusinessTimezones offsetTitleForTimezoneId:listedId]];
            TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:title action:@selector(timezonePressed:)];
            item.userInfo = listedId;
            item.isChecked = [listedId isEqualToString:timezoneId];
            if (item.isChecked)
                _selectedIndex = items.count;
            [items addObject:item];
        }
        _timezonesSection = [[TGCollectionMenuSection alloc] initWithItems:items];
        UIEdgeInsets insets = _timezonesSection.insets;
        insets.top = 32.0f;
        _timezonesSection.insets = insets;
        [self.menuSections addSection:_timezonesSection];
    }
    return self;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    if (_didScrollToSelection || _selectedIndex == NSNotFound)
        return;
    _didScrollToSelection = true;
    [self.collectionView layoutIfNeeded];
    [self.collectionView scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:(NSInteger)_selectedIndex inSection:0] atScrollPosition:PSTCollectionViewScrollPositionCenteredVertically animated:false];
}

- (void)timezonePressed:(TGCheckCollectionItem *)selectedItem
{
    for (TGCheckCollectionItem *item in _timezonesSection.items)
        item.isChecked = item == selectedItem;
    if (_timezoneSelected != nil)
        _timezoneSelected(selectedItem.userInfo);
    [self.navigationController popViewControllerAnimated:true];
}

@end
