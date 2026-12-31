#import "TGPrivacyExceptionsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocalization.h"
#import "TGPrivacyRule.h"
#import "TGPrivacyInterface.h"
#import "TGDialogFilterPeersController.h"
#import "TGDialogFilterCategoryCollectionItem.h"
#import "TGGroupInfoUserCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGHeaderCollectionItem.h"

@implementation TGPrivacyExceptionsConfiguration

- (instancetype)initWithTitle:(NSString *)title categories:(int32_t)categories
{
    self = [super init];
    if (self != nil)
    {
        _title = title;
        _categories = categories;
        _addTitle = TGLocalized(@"Privacy.AddNewPeer");
        _removeAllTitle = TGLocalized(@"Privacy.Exceptions.DeleteAllExceptions");
        _pickerTitle = TGLocalized(@"PrivacySettings.SearchUsersTitle");
        _pickerPlaceholder = TGLocalized(@"PrivacySettings.SearchUsersPlaceholder");
    }
    return self;
}

@end

@interface TGPrivacyExceptionsController ()
{
    TGPrivacyExceptionsConfiguration *_configuration;
    NSArray *_peerIds;
    int32_t _selectedCategories;
}

@end

@implementation TGPrivacyExceptionsController

+ (TGPrivacyPeersPickerController *)pickerWithConfiguration:(TGPrivacyExceptionsConfiguration *)configuration peerIds:(NSArray *)peerIds selectedCategories:(int32_t)selectedCategories completion:(void (^)(NSArray *peerIds, int32_t selectedCategories))completion
{
    TGPrivacyPeersPickerController *picker = [[TGPrivacyPeersPickerController alloc] initWithTitle:configuration.pickerTitle placeholder:configuration.pickerPlaceholder peerIds:peerIds categories:configuration.categories selectedCategories:selectedCategories];
    picker.showsOnlyPeople = configuration.showsOnlyPeople;
    picker.maximumPeerCount = configuration.maximumPeerCount;
    picker.completion = completion;
    return picker;
}

+ (void)openFromController:(UIViewController *)controller configuration:(TGPrivacyExceptionsConfiguration *)configuration peerIds:(NSArray *)peerIds selectedCategories:(int32_t)selectedCategories changed:(void (^)(NSArray *peerIds, int32_t selectedCategories))changed
{
    if (peerIds.count == 0 && selectedCategories == TGPrivacyPeersCategoryNone)
    {
        [controller.navigationController pushViewController:[self pickerWithConfiguration:configuration peerIds:peerIds selectedCategories:selectedCategories completion:changed] animated:true];
        return;
    }
    TGPrivacyExceptionsController *list = [[TGPrivacyExceptionsController alloc] initWithConfiguration:configuration peerIds:peerIds selectedCategories:selectedCategories];
    list.changed = changed;
    [controller.navigationController pushViewController:list animated:true];
}

+ (void)openFromController:(UIViewController *)controller title:(NSString *)title peerIds:(NSArray *)peerIds category:(TGPrivacyPeersCategory)category categorySelected:(bool)categorySelected changed:(void (^)(NSArray *peerIds, bool categorySelected))changed
{
    TGPrivacyExceptionsConfiguration *configuration = [[TGPrivacyExceptionsConfiguration alloc] initWithTitle:title categories:category];
    [self openFromController:controller configuration:configuration peerIds:peerIds selectedCategories:categorySelected ? category : TGPrivacyPeersCategoryNone changed:^(NSArray *updatedPeerIds, int32_t selectedCategories)
    {
        if (changed != nil)
            changed(updatedPeerIds, selectedCategories != TGPrivacyPeersCategoryNone);
    }];
}

- (instancetype)initWithConfiguration:(TGPrivacyExceptionsConfiguration *)configuration peerIds:(NSArray *)peerIds selectedCategories:(int32_t)selectedCategories
{
    self = [super init];
    if (self != nil)
    {
        self.title = configuration.title;
        _configuration = configuration;
        _peerIds = [peerIds copy] ?: @[];
        _selectedCategories = selectedCategories;
        [self setRightBarButtonItem:[self editButton] animated:false];
        [self rebuild];
    }
    return self;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if ([self isEmpty] && self.navigationController.topViewController == self)
        [self.navigationController popViewControllerAnimated:true];
}

- (bool)isEmpty
{
    return _peerIds.count == 0 && _selectedCategories == TGPrivacyPeersCategoryNone;
}

- (UIBarButtonItem *)editButton
{
    return [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Edit") style:UIBarButtonItemStylePlain target:self action:@selector(editPressed)];
}

- (void)rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    TGButtonCollectionItem *addItem = [[TGButtonCollectionItem alloc] initWithTitle:_configuration.addTitle action:@selector(addPressed)];
    addItem.deselectAutomatically = true;
    TGCollectionMenuSection *addSection = [[TGCollectionMenuSection alloc] initWithItems:@[addItem]];
    UIEdgeInsets insets = addSection.insets;
    insets.top = 32.0f;
    addSection.insets = insets;
    [self.menuSections addSection:addSection];

    __weak TGPrivacyExceptionsController *weakSelf = self;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSInteger count = [TGPrivacyRule userCountForPeerIds:_peerIds];
    NSString *header = _configuration.header;
    if (header == nil)
        header = count == 0 ? TGLocalized(@"Privacy.Exceptions") : [effectiveLocalization() getPluralized:@"Privacy.ExceptionsCount" count:(int32_t)count];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:header]];
    for (NSNumber *category in [TGPrivacyPeersPickerController categoryListFromMask:_selectedCategories])
    {
        TGDialogFilterCategoryCollectionItem *categoryItem = [TGPrivacyPeersPickerController itemForCategory:(TGPrivacyPeersCategory)category.intValue];
        categoryItem.selectable = false;
        categoryItem.highlightable = false;
        categoryItem.canDelete = true;
        categoryItem.deletePressed = ^
        {
            __strong TGPrivacyExceptionsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf applyPeerIds:strongSelf->_peerIds selectedCategories:strongSelf->_selectedCategories & ~category.intValue];
        };
        [items addObject:categoryItem];
    }
    NSDictionary *conversations = [TGDialogFilterPeersController conversationsById];
    for (NSNumber *peerId in _peerIds)
    {
        TGGroupInfoUserCollectionItem *item = [TGDialogFilterPeersController itemForPeerId:peerId.longLongValue conversations:conversations];
        if (item == nil)
            continue;
        item.selectable = false;
        item.canDelete = true;
        [item setCanEdit:true];
        item.requestDelete = ^
        {
            __strong TGPrivacyExceptionsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            NSMutableArray *peerIds = [[NSMutableArray alloc] initWithArray:strongSelf->_peerIds];
            [peerIds removeObject:peerId];
            [strongSelf applyPeerIds:peerIds selectedCategories:strongSelf->_selectedCategories];
        };
        [items addObject:item];
    }
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:items]];

    TGButtonCollectionItem *deleteItem = [[TGButtonCollectionItem alloc] initWithTitle:_configuration.removeAllTitle action:@selector(deleteAllPressed)];
    deleteItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
    deleteItem.deselectAutomatically = true;
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[deleteItem]]];

    [self.collectionView reloadData];
}

- (void)applyPeerIds:(NSArray *)peerIds selectedCategories:(int32_t)selectedCategories
{
    _peerIds = [peerIds copy];
    _selectedCategories = selectedCategories;
    if (_changed != nil)
        _changed(_peerIds, _selectedCategories);
    if ([self isEmpty])
    {
        [self leaveEditingMode:false];
        if (self.navigationController.topViewController == self)
            [self.navigationController popViewControllerAnimated:true];
        return;
    }
    [self rebuild];
}

- (void)editPressed
{
    [self enterEditingMode:true];
}

- (void)donePressed
{
    [self leaveEditingMode:true];
}

- (void)didEnterEditingMode:(bool)animated
{
    [super didEnterEditingMode:animated];
    [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)] animated:animated];
}

- (void)didLeaveEditingMode:(bool)animated
{
    [super didLeaveEditingMode:animated];
    [self setRightBarButtonItem:[self editButton] animated:animated];
}

- (void)addPressed
{
    __weak TGPrivacyExceptionsController *weakSelf = self;
    TGPrivacyPeersPickerController *picker = [TGPrivacyExceptionsController pickerWithConfiguration:_configuration peerIds:_peerIds selectedCategories:_selectedCategories completion:^(NSArray *peerIds, int32_t selectedCategories)
    {
        __strong TGPrivacyExceptionsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyPeerIds:peerIds selectedCategories:selectedCategories];
    }];
    [self.navigationController pushViewController:picker animated:true];
}

- (void)deleteAllPressed
{
    __weak TGPrivacyExceptionsController *weakSelf = self;
    [TGPrivacyInterface confirmWithTitle:nil text:TGLocalized(@"Privacy.Exceptions.DeleteAllConfirmation") action:TGLocalized(@"Privacy.Exceptions.DeleteAll") destructive:true completion:^
    {
        __strong TGPrivacyExceptionsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyPeerIds:@[] selectedCategories:TGPrivacyPeersCategoryNone];
    }];
}

@end
