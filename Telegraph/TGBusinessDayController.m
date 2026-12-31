#import "TGBusinessDayController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"

#import "TGBusinessDayDraft.h"
#import "TGBusinessInfo.h"
#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGLegacyComponentsContext.h"
#import "TGPresentation.h"
#import "TGSwitchCollectionItem.h"
#import "TGTimePickerItemView.h"
#import "TGVariantCollectionItem.h"

static const NSTimeInterval TGBusinessDaySwitchAnimationDuration = 0.3;

@interface TGBusinessTimeCollectionItem : TGVariantCollectionItem

@property (nonatomic, strong) TGBusinessIntervalDraft *interval;
@property (nonatomic) bool isEnd;

@end

@implementation TGBusinessTimeCollectionItem

- (void)itemSelected:(id)actionTarget
{
    if (self.action != NULL && [actionTarget respondsToSelector:self.action])
        ((void (*)(id, SEL, id))[actionTarget methodForSelector:self.action])(actionTarget, self.action, self);
}

@end

@interface TGBusinessIntervalRemoveCollectionItem : TGButtonCollectionItem

@property (nonatomic, strong) TGBusinessIntervalDraft *interval;

@end

@implementation TGBusinessIntervalRemoveCollectionItem

- (void)itemSelected:(id)actionTarget
{
    if (self.action != NULL && [actionTarget respondsToSelector:self.action])
        ((void (*)(id, SEL, id))[actionTarget methodForSelector:self.action])(actionTarget, self.action, self);
}

@end

@interface TGBusinessDayController ()
{
    TGBusinessDayDraft *_draft;
}

@end

@implementation TGBusinessDayController

- (instancetype)initWithTitle:(NSString *)title draft:(TGBusinessDayDraft *)draft
{
    self = [super init];
    if (self != nil)
    {
        _draft = [draft copy];
        [self setTitleText:title];
        [self rebuildSections];
    }
    return self;
}

- (void)draftUpdated
{
    [_draft sortIntervals];
    if (_draftChanged != nil)
        _draftChanged([_draft copy]);
}

- (void)reloadSections
{
    [self rebuildSections];
    [self.collectionView reloadData];
}

- (void)rebuildSections
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];
    
    __weak TGBusinessDayController *weakSelf = self;
    TGSwitchCollectionItem *openItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessHoursSetup.DaySwitch") isOn:_draft.isOpen];
    openItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
    {
        __strong TGBusinessDayController *strongSelf = weakSelf;
        [strongSelf setOpen:value];
    };
    TGCollectionMenuSection *openSection = [[TGCollectionMenuSection alloc] initWithItems:@[openItem]];
    UIEdgeInsets insets = openSection.insets;
    insets.top = 32.0f;
    openSection.insets = insets;
    [self.menuSections addSection:openSection];
    if (!_draft.isOpen)
        return;
    
    NSIndexSet *overlappingIndexes = [_draft overlappingIntervalIndexes];
    [_draft.intervals enumerateObjectsUsingBlock:^(TGBusinessIntervalDraft *interval, NSUInteger index, __unused BOOL *stop)
    {
        [self.menuSections addSection:[self sectionForInterval:interval overlapping:[overlappingIndexes containsIndex:index]]];
    }];
    
    TGButtonCollectionItem *addItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessHoursSetup.AddAction") action:@selector(addPressed)];
    addItem.deselectAutomatically = true;
    addItem.enabled = [_draft canAppendInterval];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[addItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"BusinessHoursSetup.AddSectionFooter")]]]];
}

- (TGCollectionMenuSection *)sectionForInterval:(TGBusinessIntervalDraft *)interval overlapping:(bool)overlapping
{
    TGBusinessIntervalRemoveCollectionItem *removeItem = [[TGBusinessIntervalRemoveCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessHoursSetup.DayIntervalRemove") action:@selector(removePressed:)];
    removeItem.titleColor = (self.presentation ?: TGPresentation.current).pallete.collectionMenuDestructiveColor;
    removeItem.deselectAutomatically = true;
    removeItem.interval = interval;
    return [[TGCollectionMenuSection alloc] initWithItems:@[
        [self timeItemForInterval:interval isEnd:false overlapping:overlapping],
        [self timeItemForInterval:interval isEnd:true overlapping:overlapping],
        removeItem
    ]];
}

- (TGBusinessTimeCollectionItem *)timeItemForInterval:(TGBusinessIntervalDraft *)interval isEnd:(bool)isEnd overlapping:(bool)overlapping
{
    TGBusinessTimeCollectionItem *item = [[TGBusinessTimeCollectionItem alloc] initWithTitle:TGLocalized(isEnd ? @"BusinessHoursSetup.DayIntervalEnd" : @"BusinessHoursSetup.DayIntervalStart") variant:isEnd ? [interval endTitle] : [interval startTitle] action:@selector(timePressed:)];
    item.interval = interval;
    item.isEnd = isEnd;
    item.hideArrow = true;
    item.deselectAutomatically = true;
    if (overlapping)
        item.variantColor = (self.presentation ?: TGPresentation.current).pallete.collectionMenuDestructiveColor;
    return item;
}

- (void)setOpen:(bool)open
{
    _draft.isOpen = open;
    _draft.intervals = @[];
    [self draftUpdated];
    __weak TGBusinessDayController *weakSelf = self;
    TGDispatchAfter(TGBusinessDaySwitchAnimationDuration, dispatch_get_main_queue(), ^
    {
        __strong TGBusinessDayController *strongSelf = weakSelf;
        [strongSelf reloadSections];
    });
}

- (void)addPressed
{
    [_draft appendInterval];
    [self draftUpdated];
    [self reloadSections];
}

- (void)removePressed:(TGBusinessIntervalRemoveCollectionItem *)item
{
    NSMutableArray *intervals = [[NSMutableArray alloc] initWithArray:_draft.intervals];
    [intervals removeObjectIdenticalTo:item.interval];
    _draft.intervals = intervals;
    [self draftUpdated];
    [self reloadSections];
}

- (void)timePressed:(TGBusinessTimeCollectionItem *)item
{
    TGMenuSheetController *sheet = [[TGMenuSheetController alloc] initWithContext:[TGLegacyComponentsContext shared] dark:false];
    sheet.dismissesByOutsideTap = true;
    sheet.hasSwipeGesture = true;
    sheet.narrowInLandscape = true;
    sheet.permittedArrowDirections = UIPopoverArrowDirectionUp | UIPopoverArrowDirectionDown;
    UIView *itemView = item.view;
    sheet.sourceRect = ^CGRect
    {
        return itemView.bounds;
    };
    
    NSInteger minute = (item.isEnd ? item.interval.endMinute : item.interval.startMinute) % TGBusinessMinutesPerDay;
    TGTimePickerItemView *pickerView = [[TGTimePickerItemView alloc] initWithValue:(int)minute * 60];
    __weak TGBusinessDayController *weakSelf = self;
    __weak TGMenuSheetController *weakSheet = sheet;
    __weak TGTimePickerItemView *weakPickerView = pickerView;
    TGBusinessIntervalDraft *interval = item.interval;
    bool isEnd = item.isEnd;
    TGMenuSheetButtonItemView *doneView = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Done") type:TGMenuSheetButtonTypeSend action:^
    {
        __strong TGBusinessDayController *strongSelf = weakSelf;
        __strong TGTimePickerItemView *strongPickerView = weakPickerView;
        if (strongPickerView != nil)
            [strongSelf setMinute:(NSInteger)[strongPickerView.dateValue timeIntervalSince1970] / 60 % TGBusinessMinutesPerDay ofInterval:interval isEnd:isEnd];
        __strong TGMenuSheetController *strongSheet = weakSheet;
        [strongSheet dismissAnimated:true];
    }];
    [sheet setItemViews:@[[[TGMenuSheetTitleItemView alloc] initWithTitle:item.title subtitle:nil], pickerView, doneView] animated:false];
    [sheet presentInViewController:self sourceView:itemView ?: self.view animated:true];
}

- (void)setMinute:(NSInteger)minute ofInterval:(TGBusinessIntervalDraft *)interval isEnd:(bool)isEnd
{
    if (isEnd)
        interval.endMinute = minute;
    else
        interval.startMinute = minute;
    interval.startMinute %= TGBusinessMinutesPerDay;
    interval.endMinute %= TGBusinessMinutesPerDay;
    if (interval.endMinute <= interval.startMinute)
        interval.endMinute += TGBusinessMinutesPerDay;
    [self draftUpdated];
    [self reloadSections];
}

@end
