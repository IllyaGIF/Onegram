#import "TGContactsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "TGDatabase.h"

#import "TGAppDelegate.h"

#import "TGInterfaceManager.h"
#import "TGInterfaceAssets.h"

#import "TGSynchronizeContactsActor.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGSearchDisplayMixin.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernBarButton.h"

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphNode.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphListNode.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"

#import "TGMainTabsController.h"

#import "TGContactListRequestBuilder.h"

#import "TGContactCell.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGSearchBar.h"
#import "TGButtonGroupView.h"
#import "TGActionTableView.h"

#import "TGTimer.h"

#import "TGAppDelegate.h"

#import <AddressBook/AddressBook.h>
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "../OnegramRuntime/OGRuntime.h"

#import <QuartzCore/QuartzCore.h>

#import "TGFlatActionCell.h"

#import "TGTokenFieldView.h"
#import "TGHighlightableButton.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGListsTableView.h"

#import "TGCreateContactController.h"
#import "TGPhonebookUserInfoController.h"
#import "TGCreateEncryptedChatController.h"
#import "TGSelectContactController.h"

#import "TGCustomAlertView.h"

#include <vector>
#include <map>
#include <algorithm>
#include <tr1/memory>
#include <set>

#import <objc/message.h>

#import "TGApplicationFeatures.h"

#import "TGCreateGroupController.h"
#import "TGChannelIntroController.h"

#import "TGMeContactsCell.h"

#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "../OnegramUI/Core/OGContactListAppearance.h"
#import "../OnegramUI/Core/OGSearchBarAppearance.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Chrome/OGNavigationTitleView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#if ONEGRAM_MATERIAL
#import "TGMaterialListView.h"
#import "TGMaterialFormRows.h"
#endif

#pragma mark -

static const int64_t TGContactListActionItemUid = TGPeerIdReservedBase + 101;
static const int64_t TGContactListEncryptionItemUid = TGPeerIdReservedBase + 102;
static const int64_t TGContactListChannelsItemUid = TGPeerIdReservedBase + 103;
static const int64_t TGContactListChannelGroupItemUid = TGPeerIdReservedBase + 104;
static const int64_t TGContactListSavedMessagesItemUid = TGPeerIdReservedBase + 110;

static bool TGContactListItemSortByLastNameFunction(const TGUser *item1, const TGUser *item2)
{
    NSString *lastName1 = item1.lastName;
    if (lastName1 == nil || lastName1.length == 0)
        lastName1 = item1.firstName;
    
    NSString *lastName2 = item2.lastName;
    if (lastName2 == nil || lastName2.length == 0)
        lastName2 = item2.firstName;
    
    NSComparisonResult result = [lastName1 caseInsensitiveCompare:lastName2];
    if (result == NSOrderedSame)
    {
        NSString *firstName1 = item1.firstName;
        if (firstName1 == nil || firstName1.length == 0)
            return false;
        
        NSString *firstName2 = item2.firstName;
        if (firstName2 == nil || firstName2.length == 0)
            return false;
        
        result = [firstName1 caseInsensitiveCompare:firstName2];
    }
    
    return result == NSOrderedAscending;
}

static bool TGContactListItemSortByFirstNameFunction(const TGUser *item1, const TGUser *item2)
{
    NSString *firstName1 = item1.firstName;
    if (firstName1 == nil || firstName1.length == 0)
        firstName1 = item1.lastName;
    
    NSString *firstName2 = item2.firstName;
    if (firstName2 == nil || firstName2.length == 0)
        firstName2 = item2.lastName;
    
    NSComparisonResult result = [firstName1 caseInsensitiveCompare:firstName2];
    if (result == NSOrderedSame)
    {
        NSString *lastName1 = item1.lastName;
        if (lastName1 == nil || lastName1.length == 0)
            return false;
        
        NSString *lastName2 = item2.lastName;
        if (lastName2 == nil || lastName2.length == 0)
            return false;
        
        result = [lastName1 caseInsensitiveCompare:lastName2];
    }
    
    return result == NSOrderedAscending;
}

static bool TGContactListItemSortByLastSeenFunction(const TGUser *item1, const TGUser *item2)
{
    TGUserPresence presence1 = item1.presence;
    TGUserPresence presence2 = item2.presence;
    
    if (presence1.online != presence2.online)
        return presence1.online;
    else if (presence2.lastSeen < presence1.lastSeen)
        return true;
    return false;
}

static bool TGContactListItemSortByImportersFunction(const TGUser *item1, const TGUser *item2)
{
    NSString *lastName1 = item1.lastName;
    if (lastName1 == nil || lastName1.length == 0)
        lastName1 = item1.firstName;
    
    NSString *lastName2 = item2.lastName;
    if (lastName2 == nil || lastName2.length == 0)
        lastName2 = item2.firstName;
    
    int importers1 = [item1.customProperties[@"importers"] intValue];
    int importers2 = [item2.customProperties[@"importers"] intValue];
    
    if (importers1 != importers2)
    {
        return importers1 > importers2;
    }
    else
    {
        NSComparisonResult result = [lastName1 caseInsensitiveCompare:lastName2];
        if (result == NSOrderedSame)
        {
            NSString *firstName1 = item1.firstName;
            if (firstName1 == nil || firstName1.length == 0)
                return false;
            
            NSString *firstName2 = item2.firstName;
            if (firstName2 == nil || firstName2.length == 0)
                return false;
            
            result = [firstName1 caseInsensitiveCompare:firstName2];
        }
        
        return result == NSOrderedAscending;
    }
}

class TGContactListSection
{
public:
    NSString *letter;
    unichar sortLetter;
    
    std::vector<TGUser *> items;
    
public:
    TGContactListSection()
    {
        sortLetter = '#';
        letter = [[NSString alloc] initWithCharacters:&sortLetter length:1];
    }
    
    TGContactListSection & operator= (const TGContactListSection &other)
    {
        if (this != &other)
        {
            letter = other.letter;
            sortLetter = other.sortLetter;
            items = other.items;
        }
        return *this;
    }
    
    virtual ~TGContactListSection()
    {
        letter = nil;
    }
    
    void addItem(TGUser *user)
    {   
        items.push_back(user);
    }
    
    void setSortLetter(unichar _sortLetter)
    {
        if (_sortLetter != sortLetter)
        {
            sortLetter = _sortLetter;
            
            if (sortLetter == ' ')
                letter = @"#";
            else
                letter = [[[NSString alloc] initWithCharacters:&sortLetter length:1] capitalizedString];
            
            sortLetter = [letter characterAtIndex:0];
        }
    }
    
    void sortByFirstName()
    {
        std::sort(items.begin(), items.end(), TGContactListItemSortByFirstNameFunction);
    }
    
    void sortByLastName()
    {
        std::sort(items.begin(), items.end(), TGContactListItemSortByLastNameFunction);
    }
    
    void sortByLastSeen()
    {
        std::sort(items.begin(), items.end(), TGContactListItemSortByLastSeenFunction);
    }
    
    void sortByImporters()
    {
        std::sort(items.begin(), items.end(), TGContactListItemSortByImportersFunction);
    }
};

@interface TGContactListSectionListHolder : NSObject

@property (nonatomic) std::vector<std::tr1::shared_ptr<TGContactListSection> > sectionList;

@end

@implementation TGContactListSectionListHolder

@synthesize sectionList = _sectionList;

@end

static bool TGContactListSectionComparator(std::tr1::shared_ptr<TGContactListSection> section1, std::tr1::shared_ptr<TGContactListSection> section2)
{
    unichar letter1 = section1->sortLetter;
    unichar letter2 = section2->sortLetter;
    
    if ((letter1 >= '0' && letter1 <= '9') && !(letter2 >= '0' && letter2 <= '9'))
        return false;
    if (!(letter1 >= '0' && letter1 <= '9') && (letter2 >= '0' && letter2 <= '9'))
        return true;
    if (letter1 == '#' && letter2 != '#')
        return false;
    if (letter1 != '#' && letter2 == '#')
        return true;
    
    return letter1 < letter2;
}

#pragma mark -

#pragma mark -

@interface TGContactsController () <UITableViewDelegate, UITableViewDataSource, UISearchDisplayDelegate, TGTokenFieldViewDelegate, TGSearchDisplayMixinDelegate, TGCreateContactControllerDelegate, TGKeyCommandResponder, TGSearchBarAppearanceProvider>
{
    std::vector<std::tr1::shared_ptr<TGContactListSection> > _sectionList;
    
    std::map<int64_t, TGUser *> _selectedUsers;
    
    UIColor *_brandedSectionHeaderBackgroundColor;
    OGNavigationTitleView *_brandedTitleView;
    bool _editingContacts;
    
    std::set<int64_t> _disabledUserIds;
    
    UIView *_headerBackgroundView;
    UIView *_navigationBarBackgroundView;
    
    bool _updateContactListOnShow;
    bool _updateContactListAfterScrolling;
    bool _requestedRemoteContactsFallback;
    bool _onegramObserversInstalled;
    
    TGUser *_selfUser;
    
    TGMaterialListView *_materialView;
    NSMutableArray *_materialSelectionOrder;
    NSMutableDictionary *_materialSelectedUsers;
    NSDictionary *_materialUsers;
    NSString *_materialQuery;
    bool _materialSearching;
    bool _materialListReady;
    bool _materialUpdateScheduled;
}

@property (nonatomic, strong) TGToolbarButton *doneButton;
@property (nonatomic, strong) UIBarButtonItem *doneButtonItem;
@property (nonatomic, strong) UIBarButtonItem *addButtonItem;
@property (nonatomic, strong) UIBarButtonItem *inviteButtonItem;

@property (nonatomic, strong) id messageComposer;

@property (nonatomic, strong) TGSearchBar *searchBar;
@property (nonatomic, strong) TGSearchDisplayMixin *searchMixin;

@property (nonatomic, strong) TGTokenFieldView *tokenFieldView;

@property (nonatomic, strong) NSString *searchString;
@property (nonatomic, strong) NSString *uiSearchString;

@property (nonatomic, strong) NSArray *localSearchResults;
@property (nonatomic, strong) NSArray *globalSearchResults;

@property (nonatomic, strong) UIView *searchTableViewBackground;
@property (nonatomic, strong) UITableView *searchTableView;

@property (nonatomic, strong) NSArray *reusableSectionHeaders;

@property (nonatomic, strong) NSArray *sectionIndices;

@property (nonatomic) bool reloadingList;

@property (nonatomic) bool onceLoaded;

@property (nonatomic) bool multipleSelectionEnabled;

@property (nonatomic) bool searchControllerWasActivated;

@property (nonatomic) int currentSortOrder;

@property (nonatomic, strong) NSArray *currentContactList;
@property (nonatomic, strong) NSArray *currentAddressBook;
@property (nonatomic, strong) NSDictionary *currentInviteesList;

@property (nonatomic) bool updateContactListSheduled;

@property (nonatomic, strong) NSString *currentSearchPath;

@property (nonatomic) bool appearAnimation;
@property (nonatomic) bool disappearAnimation;

@property (nonatomic, strong) UIView *phonebookAccessOverlay;

@property (nonatomic, strong) UIView *inviteContainer;

@property (nonatomic) CGFloat draggingStartOffset;

- (void)onegramEnsureObserversInstalled;
- (void)updateMaterialContent;
- (void)materialSearchCompleted;
- (void)scheduleMaterialContentUpdate;
- (bool)createMaterialViewIfAvailable;

@end

@implementation TGContactsController

@synthesize materialView = _materialView;

- (id)initWithContactsMode:(int)contactsMode
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        self.ignoreKeyboardWhenAdjustingScrollViewInsets = true;
        
        _contactListVersion = -1;
        _phonebookVersion = -1;
        
        _contactsMode = contactsMode;
        
        _reusableSectionHeaders = [[NSArray alloc] initWithObjects:[[NSMutableArray alloc] init], [[NSMutableArray alloc] init], nil];
        
        if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
            _multipleSelectionEnabled = true;

        [self onegramEnsureObserversInstalled];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    if (_onegramObserversInstalled)
        [ActionStageInstance() removeWatcher:self];
    
    _tokenFieldView.delegate = nil;
    
    [self doUnloadView];
}

- (void)onegramEnsureObserversInstalled
{
    if (_onegramObserversInstalled)
        return;

    _onegramObserversInstalled = true;
    _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
    [ActionStageInstance() watchForPath:@"/tg/phonebookAccessStatus" watcher:self];
    [ActionStageInstance() watchForPath:@"/as/updateRelativeTimestamps" watcher:self];
    [ActionStageInstance() watchForPath:@"/tg/userdatachanges" watcher:self];
    [ActionStageInstance() watchForPath:@"/tg/userpresencechanges" watcher:self];
    if (_contactsMode & TGContactsModeRegistered)
        [ActionStageInstance() watchForPath:@"/tg/contactlist" watcher:self];
    if (_contactsMode & TGContactsModePhonebook)
        [ActionStageInstance() watchForPath:@"/tg/phonebook" watcher:self];
}

- (void)setLoginStyle:(bool)loginStyle
{
    _loginStyle = loginStyle;
    self.style = loginStyle ? TGViewControllerStyleBlack : TGViewControllerStyleDefault;
}

- (OGContactListAppearance *)brandedContactListAppearance
{
    if (![TGPresentation brandedIOS6Style] || (_contactsMode & TGContactsModeMainContacts) != TGContactsModeMainContacts)
        return nil;
    return [TGPresentation brandedIOS6ContactListAppearance];
}

- (UIColor *)brandedSectionHeaderBackgroundColor
{
    if (_brandedSectionHeaderBackgroundColor == nil)
    {
        OGContactListAppearance *appearance = [self brandedContactListAppearance];
        UIImage *image = appearance.sectionHeaderSurfaceStyle != nil ? self.presentation.images.contactBrandedSectionHeaderImage : nil;
        _brandedSectionHeaderBackgroundColor = image != nil ? [UIColor colorWithPatternImage:image] : self.presentation.pallete.sectionHeaderBackgroundColor;
    }
    return _brandedSectionHeaderBackgroundColor;
}

- (UIImage *)brandedIOS6SearchBarBackgroundImageForSize:(CGSize)size
{
    return [TGPresentation brandedIOS6ContactSearchBarBackgroundImageForSize:size];
}

- (UIImage *)brandedIOS6SearchBarFieldImageForSize:(CGSize)size
{
    return [TGPresentation brandedIOS6ContactSearchBarFieldImageForSize:size];
}

- (UIImage *)brandedIOS6SearchBarIconImage
{
    return [TGPresentation brandedIOS6ContactSearchBarIconImage];
}

- (UIOffset)brandedIOS6SearchBarIconOffset
{
    return [self brandedContactListAppearance].searchBarAppearance.iconOffset;
}

- (UIOffset)brandedIOS6SearchBarPlaceholderOffset
{
    return [self brandedContactListAppearance].searchBarAppearance.placeholderOffset;
}

- (void)updateBrandedTitleView
{
    if (_brandedTitleView == nil)
        return;
    _brandedTitleView.theme = [OGTheme brandedTheme];
    [_brandedTitleView sizeToFit];
}

- (void)updateSectionIndexAppearance
{
    OGContactListAppearance *appearance = [self brandedContactListAppearance];
    OGPlatformSetTableViewSectionIndexColor(_tableView, appearance.indexColor ?: self.presentation.pallete.accentColor);
    if (appearance != nil)
    {
        OGPlatformSetTableViewSectionIndexBackgroundColor(_tableView, [UIColor clearColor]);
        OGPlatformSetTableViewSectionIndexTrackingBackgroundColor(_tableView, appearance.indexTrackingBackgroundColor);
    }
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    _brandedSectionHeaderBackgroundColor = nil;

    if (![self isViewLoaded])
        return;

#if ONEGRAM_MATERIAL
    [_materialView updatePresentation];
#endif
    [self updateBrandedTitleView];
    [self updateSectionHeadersAppearance];

    UIColor *listBackgroundColor = [self brandedContactListAppearance].rowBackgroundColor ?: self.presentation.pallete.backgroundColor;
    self.view.backgroundColor = listBackgroundColor;
    _tableView.backgroundColor = listBackgroundColor;
    [self updateSectionIndexAppearance];
    
    _headerBackgroundView.backgroundColor = listBackgroundColor;
    _searchBar.appearanceProvider = [self brandedContactListAppearance] != nil ? self : nil;
    [_searchBar setPallete:[self brandedContactListAppearance] != nil ? presentation.contactSearchBarPallete : presentation.searchBarPallete];
    
    _searchTableView.layer.backgroundColor = self.presentation.pallete.backgroundColor.CGColor;
    _searchTableViewBackground.backgroundColor = self.presentation.pallete.backgroundColor;
    
    [self setRightBarButtonItem:[self controllerRightBarButtonItem] animated:false];
    
    for (UITableViewCell *cell in _tableView.visibleCells)
    {
        if ([cell isKindOfClass:[TGContactCell class]])
        {
            TGContactCell *contactCell = (TGContactCell *)cell;
            contactCell.contactListAppearance = [self brandedContactListAppearance];
            contactCell.presentation = presentation;
        }
        else if ([cell isKindOfClass:[TGFlatActionCell class]])
            [(TGFlatActionCell *)cell setPresentation:presentation];
    }
    
    for (UITableViewCell *cell in _searchMixin.searchResultsTableView.visibleCells)
    {
        if ([cell isKindOfClass:[TGContactCell class]])
        {
            TGContactCell *contactCell = (TGContactCell *)cell;
            contactCell.contactListAppearance = [self brandedContactListAppearance];
            contactCell.presentation = presentation;
        }
        else if ([cell isKindOfClass:[TGFlatActionCell class]])
            [(TGFlatActionCell *)cell setPresentation:presentation];
    }
    
    if (_phonebookAccessOverlay != nil)
    {
        [_phonebookAccessOverlay removeFromSuperview];
        _phonebookAccessOverlay = nil;
        
        [self updatePhonebookAccess];
    }
}

- (UIBarButtonItem *)controllerRightBarButtonItem
{
    if ((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts)
    {
        if (_phonebookAccessOverlay != nil)
            return nil;
        
        if ([self brandedContactListAppearance] != nil)
        {
            if (!_editingContacts && [self brandedContactListAppearance].navigationSurfaceStyle != nil)
                return nil;
            return [TGPresentation brandedIOS6BarButtonItemWithTitle:(_editingContacts ? TGLocalized(@"Common.Done") : TGLocalized(@"Common.Edit")) target:self action:@selector(editContactsButtonPressed)];
        }
        
        if (_addButtonItem == nil)
        {
            if ([TGPresentation classicTelegramStyle])
            {
                _addButtonItem = [TGPresentation navigationBarButtonItemWithImage:[TGPresentation classicIOS6ResourceImage:@"AddIcon"] target:self action:@selector(addButtonPressed)];
            }
            else if (iosMajorVersion() < 7)
            {
                TGModernBarButton *addButton = [[TGModernBarButton alloc] initWithImage:TGTintedImage([UIImage imageNamed:@"ModernNavigationAddButtonIcon.png"], self.presentation.navigationBarPallete.tintColor)];
                addButton.portraitAdjustment = CGPointMake(-7, -5);
                addButton.landscapeAdjustment = CGPointMake(-7, -4);
                [addButton addTarget:self action:@selector(addButtonPressed) forControlEvents:UIControlEventTouchUpInside];
                _addButtonItem = [[UIBarButtonItem alloc] initWithCustomView:addButton];
            }
            else
            {
                _addButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addButtonPressed)];
            }
        }
        
        return _addButtonItem;
    }
    
    if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
    {
        if (_inviteButtonItem  == nil)
        {
            _inviteButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Contacts.SelectAll") style:UIBarButtonItemStylePlain target:self action:@selector(selectAllButtonPressed)];
        }
        
        return _inviteButtonItem;
    }

    return nil;
}

- (UIBarButtonItem *)controllerLeftBarButtonItem
{
    if ((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts)
        return nil;
    
    if (((_contactsMode & TGContactsModeInvite) != TGContactsModeInvite && (_contactsMode & TGContactsModeSelectModal) != TGContactsModeSelectModal) || (_contactsMode & TGContactsModeModalInviteWithBack) == TGContactsModeModalInviteWithBack)
        return nil;

    return _doneButtonItem;
}

- (UIBarStyle)requiredNavigationBarStyle
{
    return UIBarStyleDefault;
}

- (TGNavigationBarBackgroundVariant)navigationBarBackgroundVariant
{
    return [self brandedContactListAppearance] != nil ? TGNavigationBarBackgroundVariantContacts : TGNavigationBarBackgroundVariantDefault;
}

- (void)contactsTitleLongPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan && !_searchMixin.isActive)
        [self setContactsEditing:!_editingContacts animated:true];
}

- (void)scrollToTopRequested
{
#if ONEGRAM_MATERIAL
    [_materialView scrollToTop];
#endif
    [(TGListsTableView *)_tableView scrollToTop];
}

- (void)loadView
{
    [super loadView];
    
    NSString *navigationTitle = _customTitle != nil ? _customTitle : TGLocalized(@"Contacts.Title");
    self.titleText = navigationTitle;
    if ([self brandedContactListAppearance] != nil)
    {
        _brandedTitleView = [[OGNavigationTitleView alloc] initWithFrame:CGRectZero];
        _brandedTitleView.title = navigationTitle;
        [self updateBrandedTitleView];
        _brandedTitleView.userInteractionEnabled = true;
        _brandedTitleView.isAccessibilityElement = true;
        _brandedTitleView.accessibilityLabel = navigationTitle;
        _brandedTitleView.accessibilityHint = TGLocalized(@"Common.Edit");
        _brandedTitleView.accessibilityTraits = UIAccessibilityTraitButton;
        __weak TGContactsController *weakSelf = self;
        _brandedTitleView.accessibilityActivation = ^BOOL
        {
            TGContactsController *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf.searchMixin.isActive)
                return NO;
            [strongSelf editContactsButtonPressed];
            return YES;
        };
        [_brandedTitleView addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(contactsTitleLongPressed:)]];
        [self setTitleView:_brandedTitleView];
    }
    
    CGSize viewSize = self.view.frame.size;
    
    [self setRightBarButtonItem:[self controllerRightBarButtonItem] animated:false];
    
    UIColor *listBackgroundColor = [self brandedContactListAppearance].rowBackgroundColor ?: self.presentation.pallete.backgroundColor;
    self.view.backgroundColor = listBackgroundColor;
    
    _headerBackgroundView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.frame.size.width, self.controllerInset.top)];
    _headerBackgroundView.backgroundColor = listBackgroundColor;
    [self.view addSubview:_headerBackgroundView];
    
    if ([self createMaterialViewIfAvailable])
        return;
    
    _tableView = [[TGListsTableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _tableView.backgroundColor = listBackgroundColor;
    ((TGListsTableView *)_tableView).mayHaveIndex = [self displaysIndices];
    if (iosMajorVersion() >= 11)
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    
    [(TGActionTableView *)_tableView hackHeaderSize];
    
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self updateSectionIndexAppearance];
    _tableView.delegate = self;
    _tableView.dataSource = self;
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.opaque = false;
    _tableView.backgroundColor = nil;
    
    _tableView.showsVerticalScrollIndicator = true;
    
    if (!(_contactsMode & TGContactsModeSearchDisabled))
    {
        _searchBar = [[TGSearchBar alloc] initWithFrame:CGRectMake(0, 0, viewSize.width, [TGSearchBar searchBarBaseHeight]) style:((_contactsMode & TGContactsModeMainContacts) && TGIsPad()) ? TGSearchBarStyleLightPlain : TGSearchBarStyleLightPlain];
        _searchBar.appearanceProvider = [self brandedContactListAppearance] != nil ? self : nil;
        [_searchBar setPallete:[self brandedContactListAppearance] != nil ? self.presentation.contactSearchBarPallete : self.presentation.searchBarPallete];
        _searchBar.textFieldInsets = [self brandedContactListAppearance].searchFieldInsets;
        
        [(TGListsTableView *)_tableView adjustBehaviour];
        
        _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        NSString *placeholder = [TGPresentation brandedIOS6Style] && (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts ? TGLocalized(@"Common.Search") : TGLocalized(@"Contacts.SearchLabel");
        if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
            placeholder = TGLocalized(@"Contacts.InviteSearchLabel");
        
        _searchBar.placeholder = placeholder;
        
        for (UIView *subview in [_searchBar subviews])
        {
            if ([subview conformsToProtocol:@protocol(UITextInputTraits)])
            {
                @try
                {
                    [(id<UITextInputTraits>)subview setReturnKeyType:UIReturnKeyDone];
                    [(id<UITextInputTraits>)subview setEnablesReturnKeyAutomatically:true];
                }
                @catch (__unused NSException *e)
                {
                }
            }
        }
        
        _searchMixin = [[TGSearchDisplayMixin alloc] init];
        _searchMixin.delegate = self;
        _searchMixin.searchBar = _searchBar;
        
        if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
        {
            _tableView.tableHeaderView = _searchBar;
            
            if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite) {
                [self updateSelectionInterface];
            }
            [self updateSelectionControls:false];
        }
        else
        {   
            if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
                [self updateSelectionControls:false];
            else
                _tableView.tableHeaderView = _searchBar;
        }
    }
    
    _tableView.tableFooterView = [[UIView alloc] init];
    
    [self.view addSubview:_tableView];
    
    if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
    {
        _tokenFieldView = [[TGTokenFieldView alloc] initWithFrame:CGRectMake(0, 0, self.view.frame.size.width, 44)];
        _tokenFieldView.presentation = self.presentation;
        _tokenFieldView.safeAreaInset = self.controllerSafeAreaInset;
        _tokenFieldView.placeholder = _composePlaceholder;
        _tokenFieldView.frame = CGRectMake(0, [self tokenFieldOffset], self.view.frame.size.width, [_tokenFieldView preferredHeight]);
        _tokenFieldView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _tokenFieldView.delegate = self;
        [self.view addSubview:_tokenFieldView];
        
        _searchTableView = [[UITableView alloc] initWithFrame:_tableView.frame style:UITableViewStylePlain];
        _searchTableView.backgroundColor = self.presentation.pallete.backgroundColor;
        if (iosMajorVersion() >= 11)
            _searchTableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _searchTableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _searchTableView.delegate = self;
        _searchTableView.dataSource = self;
        _searchTableView.rowHeight = OGInterfaceMetric(51.0f);
        _searchTableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        _searchTableView.opaque = true;
        _searchTableView.layer.backgroundColor = self.presentation.pallete.backgroundColor.CGColor;
        
        _searchTableViewBackground = [[UIView alloc] initWithFrame:_searchTableView.frame];
        _searchTableViewBackground.backgroundColor = self.presentation.pallete.backgroundColor;
        _searchTableViewBackground.autoresizingMask = _searchTableView.autoresizingMask;
        
        self.scrollViewsForAutomaticInsetsAdjustment = @[_tableView, _searchTableView];
        
        [self updateTableFrame:false collapseSearch:false];
    }
    
    [self updatePhonebookAccess];
    
    if (_drawFakeNavigationBar)
    {
        CGSize screenSize = [TGViewController screenSizeForInterfaceOrientation:self.interfaceOrientation];
        
        _navigationBarBackgroundView = [TGBackdropView viewWithLightNavigationBarStyle];
        _navigationBarBackgroundView.backgroundColor = self.presentation.pallete.navigationPanelBackgroundColor;
        _navigationBarBackgroundView.frame = CGRectMake(0.0f, 0.0f, screenSize.width, 20 + 44);
        [self.view addSubview:_navigationBarBackgroundView];
        
        UIView *stripeView = [[UIView alloc] init];
        stripeView.frame = CGRectMake(0.0f, _navigationBarBackgroundView.frame.size.height - TGScreenPixel, screenSize.width, TGScreenPixel);
        stripeView.backgroundColor = self.presentation.pallete.barSeparatorColor;
        stripeView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [_navigationBarBackgroundView addSubview:stripeView];
    }
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    if (!self.isViewLoaded)
        return;
    
    if (_tokenFieldView != nil)
    {
        CGRect tokenViewFrame = _tokenFieldView.frame;
        tokenViewFrame.origin.y = [self tokenFieldOffset];
        _tokenFieldView.frame = tokenViewFrame;
    }
    
    if (self.navigationBarShouldBeHidden)
    {
        [_tableView setContentOffset:CGPointMake(0, -_tableView.contentInset.top) animated:false];
    }
    
    if (_searchMixin != nil)
        [_searchMixin controllerInsetUpdated:self.controllerInset];
    
    _tokenFieldView.safeAreaInset = self.controllerSafeAreaInset;
    UIEdgeInsets searchBarSafeAreaInset = self.controllerSafeAreaInset;
    searchBarSafeAreaInset.right += [self brandedContactListAppearance].searchIndexInset;
    _searchBar.safeAreaInset = searchBarSafeAreaInset;
    [self updateSafeAreaInset];
#if ONEGRAM_MATERIAL
    _materialView.contentInset = self.controllerInset;
#endif
    
    CGFloat indexOffset = self.controllerSafeAreaInset.right > FLT_EPSILON ? (self.interfaceOrientation == UIInterfaceOrientationLandscapeLeft ? self.controllerSafeAreaInset.right - 10.0f : 0.0f) : 0.0f;
    ((TGListsTableView *)_tableView).indexOffset = indexOffset;
    
    _headerBackgroundView.frame = CGRectMake(0.0f, 0.0f, self.view.frame.size.width, self.controllerInset.top);
    
    if (_navigationBarBackgroundView != nil)
    {
        _navigationBarBackgroundView.frame = CGRectMake(0.0f, self.controllerInset.top - (20 + 44), self.view.frame.size.width, 20 + 44);
    }
    
    [super controllerInsetUpdated:previousInset];
    
    if (_tableView.contentOffset.y > -_tableView.contentInset.top && _tableView.contentOffset.y < 20.0f)
        [_tableView setContentOffset:CGPointZero animated:false];
}

- (void)updatePhonebookAccess
{
    if (_materialView != nil)
    {
        [self updateMaterialContent];
        return;
    }
    
    if ([TGSynchronizeContactsManager instance].phonebookAccessStatus == TGPhonebookAccessStatusDisabled)
    {
        _phonebookAccessOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
        _phonebookAccessOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _phonebookAccessOverlay.backgroundColor = _presentation.pallete.collectionMenuBackgroundColor;
        
        UIView *container = [[UIView alloc] initWithFrame:CGRectMake(floorf((float)((_phonebookAccessOverlay.frame.size.width - 40) / 2)), floorf((float)((_phonebookAccessOverlay.frame.size.height - 4) / 2)), 40, 4)];
        container.tag = 100;
        container.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        container.clipsToBounds = false;
        [_phonebookAccessOverlay addSubview:container];
        
        UILabel *titleLabelView = [[UILabel alloc] init];
        titleLabelView.tag = 300;
        titleLabelView.backgroundColor = [UIColor clearColor];
        titleLabelView.font = TGSystemFontOfSize(17);
        titleLabelView.textColor = _presentation.pallete.secondaryTextColor;
        titleLabelView.numberOfLines = 0;
        titleLabelView.text = TGLocalized(@"Contacts.AccessDeniedError");
        titleLabelView.textAlignment = NSTextAlignmentCenter;
        [container addSubview:titleLabelView];
        
        UILabel *subtitleLabelView = [[UILabel alloc] init];
        subtitleLabelView.tag = 400;
        subtitleLabelView.backgroundColor = [UIColor clearColor];
        subtitleLabelView.font = TGSystemFontOfSize(TGIsRetina() ? 14.5f : 15.0f);
        subtitleLabelView.textColor = _presentation.pallete.secondaryTextColor;
        subtitleLabelView.numberOfLines = 0;
        
        subtitleLabelView.textAlignment = NSTextAlignmentCenter;
        [container addSubview:subtitleLabelView];
        
        [self.view addSubview:_phonebookAccessOverlay];
        
        [self updatePhonebookAccessLayout:self.interfaceOrientation];
    }
}

- (void)updatePhonebookAccessLayout:(UIInterfaceOrientation)orientation
{
    if (_phonebookAccessOverlay != nil)
    {
        UIView *container = [_phonebookAccessOverlay viewWithTag:100];
        UIView *titleLabelView = [_phonebookAccessOverlay viewWithTag:300];
        UILabel *subtitleLabelView = (UILabel *)[_phonebookAccessOverlay viewWithTag:400];
        
        bool isPortrait = UIInterfaceOrientationIsPortrait(orientation);
        
        float additionalOffset = isPortrait ? ([TGViewController isWidescreen] ? -20 : -15) : 12;
        
        CGSize labelSize = [titleLabelView sizeThatFits:CGSizeMake(265, 1000)];
        titleLabelView.frame = CGRectMake(CGFloor((container.frame.size.width - labelSize.width) / 2), -36 + additionalOffset, labelSize.width, labelSize.height);
        
        NSString *model = @"iPhone";
        NSString *rawModel = [[[UIDevice currentDevice] model] lowercaseString];
        if ([rawModel rangeOfString:@"ipod"].location != NSNotFound)
            model = @"iPod";
        else if ([rawModel rangeOfString:@"ipad"].location != NSNotFound)
            model = @"iPad";
        
        NSString *rawText = UIInterfaceOrientationIsLandscape(orientation) ? [[NSString alloc] initWithFormat:TGLocalized(@"Contacts.AccessDeniedHelpLandscape"), model] : [[NSString alloc] initWithFormat:TGLocalized(@"Contacts.AccessDeniedHelpPortrait"), model];
        
        if ([UILabel instancesRespondToSelector:@selector(setAttributedText:)])
        {
            UIColor *foregroundColor = UIColorRGB(0x999999);
            
            NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:TGSystemFontOfSize(TGIsRetina() ? 14.5f : 15.0f), NSFontAttributeName, foregroundColor, NSForegroundColorAttributeName, nil];
            NSDictionary *subAttrs = [NSDictionary dictionaryWithObjectsAndKeys:TGBoldSystemFontOfSize(TGIsRetina() ? 14.5f : 15.0f), NSFontAttributeName, nil];
            const NSRange range = [rawText rangeOfString:TGLocalized(@"Contacts.AccessDeniedHelpON")];
            
            NSMutableAttributedString *attributedText = [[NSMutableAttributedString alloc] initWithString:rawText attributes:attrs];
            [attributedText setAttributes:subAttrs range:range];
            
            [subtitleLabelView setAttributedText:attributedText];
        }
        else
            subtitleLabelView.text = rawText;
        
        CGSize subtitleLabelSize = [subtitleLabelView sizeThatFits:CGSizeMake(isPortrait ? 210 : 480, 1000)];
        subtitleLabelView.frame = CGRectMake(CGFloor((container.frame.size.width - subtitleLabelSize.width) / 2), 41 + additionalOffset, subtitleLabelSize.width, subtitleLabelSize.height);
    }
}

- (void)updateTableFrame:(bool)animated collapseSearch:(bool)collapseSearch
{
    if (_materialView != nil)
        return;
    
    float tableY = 0;
    UIEdgeInsets tableInset = UIEdgeInsetsZero;

    tableY = 0;
    tableInset = UIEdgeInsetsMake(_tokenFieldView.frame.size.height, 0, (_inviteContainer == nil || _inviteContainer.frame.origin.y >= self.view.frame.size.height - FLT_EPSILON) ? 0 : _inviteContainer.frame.size.height, 0);
    
    CGRect tableFrame = CGRectMake(0, tableY, self.view.frame.size.width, self.view.frame.size.height);
    
    CGRect searchTableFrame = tableFrame;
    
    if (collapseSearch)
    {
        searchTableFrame.size.height = tableInset.top;
    }
    
    dispatch_block_t block = ^
    {
        UIEdgeInsets controllerCleanInset = self.controllerCleanInset;
        
        UIEdgeInsets compareTableInset = UIEdgeInsetsMake(tableInset.top + controllerCleanInset.top, tableInset.left + controllerCleanInset.left, tableInset.bottom + controllerCleanInset.bottom, tableInset.right + controllerCleanInset.right);
        
        if (!UIEdgeInsetsEqualToEdgeInsets(compareTableInset, _tableView.contentInset))
        {
            [self setExplicitTableInset:tableInset scrollIndicatorInset:tableInset];
        }
        
        if (!CGRectEqualToRect(tableFrame, _tableView.frame))
        {
            _tableView.frame = tableFrame;
        }
        
        if (!CGRectEqualToRect(searchTableFrame, _searchTableView.frame))
        {
            _searchTableView.frame = searchTableFrame;
            _searchTableViewBackground.frame = searchTableFrame;
        }
    };
    
    if (animated)
    {
        [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
        {
            block();
        } completion:nil];
    }
    else
    {
        block();
    }
}

- (void)doUnloadView
{
    _tableView.dataSource = nil;
    _tableView.delegate = nil;
    _tableView = nil;
#if ONEGRAM_MATERIAL
    [_materialView removeFromSuperview];
    _materialView = nil;
#endif
    
    _searchMixin.delegate = nil;
    [_searchMixin unload];
    _searchMixin = nil;
    
    _inviteButtonItem = nil;
    _doneButtonItem = nil;
    _doneButton = nil;
}

- (void)clearData
{
    [TGContactListRequestBuilder clearCache];
    
    _sectionList.clear();
    [_tableView reloadData];
    [self updateMaterialContent];
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        _contactListVersion = -1;
    }];
}

- (void)hideStripe:(UIView *)view
{
    if ([view isKindOfClass:[UIImageView class]] && view.frame.size.height == 1)
        view.hidden = true;
    for (UIView *child in view.subviews)
        [self hideStripe:child];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    
    if (_shouldOpenSearch)
    {
        [_searchBar becomeFirstResponder];
#if ONEGRAM_MATERIAL
        [_materialView focusSearch];
#endif
    }
}

- (void)viewDidUnload
{
    [self doUnloadView];
    
    [super viewDidUnload];
}

- (void)viewWillAppear:(BOOL)animated
{
    OGRuntimeCompleteStartupPhase(@"contacts");
    [self onegramEnsureObserversInstalled];
    _appearAnimation = true;
    
    [super viewWillAppear:animated];
    
    if (!_onceLoaded)
    {
        NSDictionary *cachedContacts = nil;
        NSDictionary *cachedPhonebook = nil;

        if (_contactsMode & TGContactsModeRegistered)
        {
            cachedContacts = [TGContactListRequestBuilder cachedContactList];
            if (cachedContacts == nil && !OGPlatformUsesConstrainedBackgroundExecution())
                cachedContacts = [TGContactListRequestBuilder synchronousContactList];
            cachedPhonebook = [TGContactListRequestBuilder cachedPhonebook];
        }
        else if (_contactsMode & TGContactsModePhonebook)
            cachedPhonebook = [TGContactListRequestBuilder cachedPhonebook];

        if (((_contactsMode & TGContactsModeRegistered) || (_contactsMode & TGContactsModePhonebook)) && cachedContacts != nil && cachedPhonebook != nil)
        {   
            _contactListVersion = [[cachedContacts objectForKey:@"version"] intValue];
            _currentContactList = [cachedContacts objectForKey:@"contacts"];
            
            _phonebookVersion = [[cachedPhonebook objectForKey:@"version"] intValue];
            _currentAddressBook = [cachedPhonebook objectForKey:@"phonebook"];
            
            [self updateContactList];
        }
        else if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite && cachedPhonebook != nil)
        {
            _phonebookVersion = [[cachedPhonebook objectForKey:@"version"] intValue];
            _currentAddressBook = [cachedPhonebook objectForKey:@"phonebook"];
            _currentInviteesList = [TGContactListRequestBuilder cachedInvitees];
            
            [self updateContactList];
        }
        else
        {
            if (_contactsMode & TGContactsModeRegistered)
            {
                if (cachedContacts == nil)
                    [ActionStageInstance() requestActor:@"/tg/contactlist/(contacts)" options:nil watcher:self];
                else
                    [self actorCompleted:ASStatusSuccess path:@"/tg/contactlist/(contacts)" result:[[SGraphObjectNode alloc] initWithObject:cachedContacts]];
            }
            
            if (_contactsMode & TGContactsModePhonebook)
                [ActionStageInstance() requestActor:@"/tg/contactlist/(phonebook)" options:@{@"force": @([self forceLoadPhonebook])} watcher:self];
        }
        
        _onceLoaded = true;
    }

    if (OGPlatformUsesConstrainedBackgroundExecution() &&
        (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts &&
        (_contactsMode & TGContactsModeRegistered) != 0 &&
        _currentContactList.count == 0 &&
        !_requestedRemoteContactsFallback)
    {
        _requestedRemoteContactsFallback = true;
        [TGContactListRequestBuilder dispatchNewContactList];
        [ActionStageInstance() requestActor:@"/tg/synchronizeContacts/(loadRemote)" options:@{@"forceFull": @true} watcher:self];
    }
    
    if ([_tableView indexPathForSelectedRow] != nil)
        [_tableView deselectRowAtIndexPath:[_tableView indexPathForSelectedRow] animated:animated];
    
    if (_searchMixin.isActive)
    {
        UITableView *searchTableView = _searchMixin.searchResultsTableView;
        
        if ([searchTableView indexPathForSelectedRow] != nil)
            [searchTableView deselectRowAtIndexPath:[searchTableView indexPathForSelectedRow] animated:animated];
    }
    
    if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
    {   
    }
    
    [self updatePhonebookAccessLayout:self.interfaceOrientation];
    
    if (_updateContactListOnShow)
    {
        _updateContactListOnShow = false;
        [self updateContactList];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    _disappearAnimation = true;
    
    [super viewWillDisappear:animated];
}

- (void)viewDidDisappear:(BOOL)animated
{
    _disappearAnimation = false;
    
    [super viewDidDisappear:animated];
}

- (void)viewDidAppear:(BOOL)animated
{
    _appearAnimation = false;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        TGDispatchAfter(0.5, dispatch_get_main_queue(), ^
        {
            [TGDatabaseInstance() buildTransliterationCache];
        });
    });
    
    [super viewDidAppear:animated];
}

- (void)tokenFieldView:(TGTokenFieldView *)tokenFieldView didChangeHeight:(float)height
{
    if (tokenFieldView == _tokenFieldView)
    {
        bool animated = true;
        
        CGRect tokenFieldFrame = CGRectMake(0, [self tokenFieldOffset], _tokenFieldView.frame.size.width, height);
        
        if (animated)
        {
            [UIView animateWithDuration:0.2 animations:^
            {
                _tokenFieldView.frame = tokenFieldFrame;
                [_tokenFieldView scrollToTextField:false];
            }];
        }
        else
        {
            _tokenFieldView.frame = tokenFieldFrame;
            [_tokenFieldView scrollToTextField:false];
        }
        
        [self updateTableFrame:animated collapseSearch:false];
    }
}

- (void)tokenFieldView:(TGTokenFieldView *)tokenFieldView didChangeText:(NSString *)text
{
    if (tokenFieldView == _tokenFieldView)
    {
        [self beginSearch:text];
    }
}

- (void)tokenFieldView:(TGTokenFieldView *)tokenFieldView didChangeSearchStatus:(bool)searchIsActive byClearingTextField:(bool)byClearingTextField
{
    if (tokenFieldView == _tokenFieldView)
    {
        CGRect tokenFieldFrame = _tokenFieldView.frame;
        
        bool animated = true;
        
        bool collapseSearchTable = false;
        
        if (!searchIsActive)
        {
            if (!byClearingTextField)
            {
                [UIView animateWithDuration:0.1 animations:^
                {
                    _searchTableView.alpha = 0.0f;
                } completion:^(BOOL finished)
                {
                    if (finished)
                    {
                        [UIView animateWithDuration:0.1 animations:^
                        {
                            _searchTableViewBackground.alpha = 0.0f;
                        } completion:^(BOOL finished)
                        {
                            if (finished)
                            {
                                [_searchTableView removeFromSuperview];
                                [_searchTableViewBackground removeFromSuperview];
                                _localSearchResults = nil;
                                [_searchTableView reloadData];
                            }
                        }];
                    }
                }];
            }
            else
            {
                _searchTableView.alpha = 0.0f;
                _searchTableViewBackground.alpha = 0.0f;
                [_searchTableView removeFromSuperview];
                [_searchTableViewBackground removeFromSuperview];
            }
            
            _tokenFieldView.scrollView.scrollEnabled = true;
            tokenFieldFrame.origin.y = [self tokenFieldOffset];
        }
        else
        {
            if (_searchTableView.superview == nil)
                [self.view insertSubview:_searchTableView aboveSubview:_tableView];
            if (_searchTableViewBackground.superview == nil)
                [self.view insertSubview:_searchTableViewBackground belowSubview:_searchTableView];
            
            _searchTableView.frame = _tableView.frame;
            _searchTableViewBackground.frame = _tableView.frame;
            
            _searchTableView.alpha = 1.0f;
            _searchTableViewBackground.alpha = 1.0f;
            
            _tokenFieldView.scrollView.scrollEnabled = false;
            tokenFieldFrame.origin.y = [self tokenFieldOffset];
        }
        
        if (!CGRectEqualToRect(tokenFieldFrame, _tokenFieldView.frame))
        {
            if (animated)
            {
                [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
                {
                    _tokenFieldView.frame = tokenFieldFrame;
                } completion:nil];
            }
            else
                _tokenFieldView.frame = tokenFieldFrame;
        }
        
        [self updateTableFrame:animated collapseSearch:collapseSearchTable];
    }
}

- (void)tokenFieldView:(TGTokenFieldView *)tokenFieldView didDeleteTokenWithId:(id)tokenId
{
    if (tokenFieldView == _tokenFieldView)
    {
        if ([tokenId isKindOfClass:[NSNumber class]])
        {
            std::map<int64_t, TGUser *>::iterator it = _selectedUsers.find([tokenId longLongValue]);
            if (it != _selectedUsers.end())
            {
                [self setUsersSelected:[[NSArray alloc] initWithObjects:it->second, nil] selected:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithBool:false], nil] callback:true];
            }
        }
    }
}

- (CGFloat)tokenFieldOffset
{
    CGFloat tokenFieldY = 0;
    tokenFieldY = self.controllerCleanInset.top;
    
    return tokenFieldY;
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration
{
    [super willAnimateRotationToInterfaceOrientation:toInterfaceOrientation duration:duration];
    
    
    if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
    {    
        [_tokenFieldView beginTransition:duration];
        
        _tokenFieldView.frame = CGRectMake(0, [self tokenFieldOffset], self.view.frame.size.width, [_tokenFieldView preferredHeight]);
        [UIView setAnimationsEnabled:false];
        [_tokenFieldView layoutSubviews];
        [UIView setAnimationsEnabled:true];
        _tokenFieldView.frame = CGRectMake(0, [self tokenFieldOffset], self.view.frame.size.width, [_tokenFieldView preferredHeight]);
        [self updateTableFrame:false collapseSearch:false];
    }
    
    [self updatePhonebookAccessLayout:toInterfaceOrientation];
}

- (void)updateSelectionInterface
{
    int count = [self selectedContactsCount];
#if ONEGRAM_MATERIAL
    if (_materialView != nil)
    {
        _materialView.bottomAction = count == 0 ? nil : [[NSString alloc] initWithFormat:@"%@ (%@)", TGLocalized(@"Contacts.InviteToTelegram"), [TGStringUtils stringWithLocalizedNumber:count]];
        return;
    }
#endif
    if (count != 0)
    {
        if (_inviteContainer == nil)
        {
            UIEdgeInsets safeAreaInset = self.calculatedSafeAreaInset;
            _inviteContainer = [[TGHighlightableButton alloc] initWithFrame:CGRectMake(0, self.view.frame.size.height, self.view.frame.size.width, 46 + safeAreaInset.bottom)];
            ((TGHighlightableButton *)_inviteContainer).normalBackgroundColor = self.presentation.pallete.barBackgroundColor;
            
            UIView *separatorView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, _inviteContainer.frame.size.width, TGScreenPixel)];
            separatorView.backgroundColor = self.presentation.pallete.barSeparatorColor;
            [_inviteContainer addSubview:separatorView];
            
            [((TGHighlightableButton *)_inviteContainer) addTarget:self action:@selector(inviteButtonPressed) forControlEvents:UIControlEventTouchUpInside];
            _inviteContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
            _inviteContainer.backgroundColor = self.presentation.pallete.barBackgroundColor;
            _inviteContainer.hidden = true;
            [self.view insertSubview:_inviteContainer aboveSubview:_tableView];
            
            UIView *alignmentContainer = [[UIView alloc] initWithFrame:CGRectMake(floorf((float)(_inviteContainer.frame.size.width - 320) / 2), 0, 320, 46)];
            alignmentContainer.userInteractionEnabled = false;
            alignmentContainer.tag = 99;
            alignmentContainer.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
            [_inviteContainer addSubview:alignmentContainer];
            
            UILabel *inviteLabel = [[UILabel alloc] init];
            inviteLabel.backgroundColor = [UIColor clearColor];
            inviteLabel.textColor = self.presentation.pallete.accentColor;
            inviteLabel.font = TGMediumSystemFontOfSize(17);
            inviteLabel.text = TGLocalized(@"Contacts.InviteToTelegram");
            [inviteLabel sizeToFit];
            inviteLabel.tag = 100;
            [alignmentContainer addSubview:inviteLabel];
            
            UIImage *badgeImage = [TGPresentationAssets badgeWithDiameter:24.0f color:self.presentation.pallete.accentColor border:0 borderColor:nil];
            UIImageView *bubbleView = [[UIImageView alloc] initWithImage:[badgeImage stretchableImageWithLeftCapWidth:(int)(badgeImage.size.width / 2) topCapHeight:0]];
            bubbleView.tag = 101;
            [alignmentContainer addSubview:bubbleView];
            
            UILabel *countLabel = [[UILabel alloc] init];
            countLabel.backgroundColor = [UIColor clearColor];
            countLabel.textColor = self.presentation.pallete.accentContrastColor;
            countLabel.font = TGSystemFontOfSize(15);
            countLabel.text = @"1";
            [countLabel sizeToFit];
            countLabel.tag = 102;
            [alignmentContainer addSubview:countLabel];
        }
        
        UIView *container = [_inviteContainer viewWithTag:99];
        
        UIView *inviteLabel = [container viewWithTag:100];
        UIView *bubbleView = [container viewWithTag:101];
        UILabel *countLabel = (UILabel *)[container viewWithTag:102];
        
        CGRect inviteLabelFrame = inviteLabel.frame;
        inviteLabelFrame.origin = CGPointMake(floorf((float)(container.frame.size.width - inviteLabelFrame.size.width) / 2) + 7.0f, 12);
        inviteLabel.frame = inviteLabelFrame;
        
        countLabel.text = [TGStringUtils stringWithLocalizedNumber:count];
        [countLabel sizeToFit];
        
        CGFloat bubbleWidth = MAX(24.0f, countLabel.frame.size.width + 14);
        
        bubbleView.frame = CGRectMake(inviteLabelFrame.origin.x - bubbleWidth - 8, 11, bubbleWidth, bubbleView.frame.size.height);
        
        CGRect countLabelFrame = countLabel.frame;
        countLabelFrame.origin = CGPointMake(bubbleView.frame.origin.x + floorf((float)(bubbleView.frame.size.width - countLabelFrame.size.width) / 2) + (TGIsRetina() ? 0.5f : 0.0f), 14);
        countLabel.frame = countLabelFrame;
        
        _inviteContainer.hidden = false;
        
        if (ABS(_inviteContainer.frame.origin.y - self.view.frame.size.height + _inviteContainer.frame.size.height) > FLT_EPSILON)
        {
            [UIView animateWithDuration:0.2 animations:^
            {
                _inviteContainer.frame = CGRectMake(0, self.view.frame.size.height - _inviteContainer.frame.size.height, self.view.frame.size.width, _inviteContainer.frame.size.height);

                [self updateTableFrame:false collapseSearch:false];
            }];
        }
    }
    else
    {
        if (_inviteContainer != nil)
        {
            if (ABS(_inviteContainer.frame.origin.y - self.view.frame.size.height) > FLT_EPSILON)
            {
                [UIView animateWithDuration:0.2 animations:^
                {
                    _inviteContainer.frame = CGRectMake(0, self.view.frame.size.height, self.view.frame.size.width, _inviteContainer.frame.size.height);
                    
                    [self updateTableFrame:false collapseSearch:false];
                } completion:^(BOOL finished)
                {
                    if (finished)
                        _inviteContainer.hidden = true;
                }];
            }
        }
    }
}

- (void)updateSelectionControls:(bool)animated
{
    for (UITableViewCell *cell in _tableView.visibleCells)
    {
        if ([cell isKindOfClass:[TGContactCell class]])
        {
            adjustCellForSelectionEnabled((TGContactCell *)cell, _multipleSelectionEnabled, animated);
        }
    }
    
    if ([_tableView indexPathForSelectedRow] != nil)
        [_tableView deselectRowAtIndexPath:[_tableView indexPathForSelectedRow] animated:false];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    if (tableView == _tableView)
    {
        return _sectionList.size();
    }
    else
        return 3;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section
{
    if (tableView == _tableView)
    {
        if ((_contactsMode & TGContactsModeManualFirstSection) && section == 0)
            return nil;
        
        if (section >= 0 && section < (int)_sectionList.size() && _sectionList[section]->letter != nil)
        {
            UIView *header = [self generateSectionHeader:_sectionList[section]->letter first:[self sectionHeaderFollowsSearchBar:section] wide:false];
            header.tag = 1000 + section;
            return header;
        }
    }
    else if (section == 0)
    {
        UIView *header = _localSearchResults.count == 0 ? nil : [self generateSectionHeader:TGLocalized(@"Contacts.Title") first:false wide:true];
        header.tag = 1000 + section;
        return header;
    }
    else if (section == 1)
    {
        UIView *header = _globalSearchResults.count == 0 ? nil : [self generateSectionHeader:TGLocalized(@"Contacts.GlobalSearch") first:false wide:true];
        header.tag = 1000 + section;
        return header;
    }
    else if (section == 2)
    {
        UIView *header = ((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts) && [self searchQueryIsPhoneNumber] ? [self generateSectionHeader:TGLocalized(@"Contacts.PhoneNumber") first:false wide:true] : nil;
        header.tag = 1000 + section;
        return header;
    }
    
    return nil;
}

- (bool)sectionHeaderFollowsSearchBar:(NSInteger)section
{
    return section == 0 && (!(_contactsMode & TGContactsModeSearchDisabled) || (_contactsMode & TGContactsModeCompose) == TGContactsModeCompose);
}

static const CGFloat TGContactsTelegramSectionHeight = 25.0f;
static const CGFloat TGContactsTelegramSectionTitleInset = 10.0f;

- (void)updateSafeAreaInset
{
    UIEdgeInsets safeAreaInset = self.controllerSafeAreaInset;
    
    for (UIView *view in _tableView.subviews)
    {
        if (view.tag >= 1000)
        {
            UIView *sectionLabel = [view viewWithTag:100];
            OGContactListAppearance *brandedAppearance = [self brandedContactListAppearance];
            CGFloat titleLeftInset = brandedAppearance != nil ? brandedAppearance.sectionTitleLeftInset : ([TGPresentation classicTelegramStyle] ? TGContactsTelegramSectionTitleInset : 12.0f);
            sectionLabel.frame = CGRectMake(titleLeftInset + safeAreaInset.left, sectionLabel.frame.origin.y, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
        }
    }
}

- (UIView *)generateSectionHeader:(NSString *)title first:(bool)first wide:(bool)__unused wide
{
    UIView *sectionContainer = nil;
    
    NSMutableArray *reusableList = [_reusableSectionHeaders objectAtIndex:first ? 0 : 1];
    
    for (UIView *view in reusableList)
    {
        if (view.superview == nil)
        {
            sectionContainer = view;
            break;
        }
    }
    
    if (sectionContainer == nil)
    {
        sectionContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
        
        sectionContainer.clipsToBounds = false;
        sectionContainer.opaque = false;
        
        UIView *sectionView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
        sectionView.tag = 10;
        sectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [sectionContainer addSubview:sectionView];
        
        UILabel *sectionLabel = [[UILabel alloc] init];
        sectionLabel.tag = 100;
        sectionLabel.numberOfLines = 1;
        
        [sectionContainer addSubview:sectionLabel];
        
        [reusableList addObject:sectionContainer];
    }
    
    [self configureSectionHeader:sectionContainer title:title first:first];
    
    return sectionContainer;
}

- (void)configureTelegramSectionHeader:(UIView *)sectionContainer title:(NSString *)title first:(bool)first
{
    bool artworkStyle = [TGPresentation classicTelegramArtworkStyle];
    sectionContainer.frame = CGRectMake(sectionContainer.frame.origin.x, sectionContainer.frame.origin.y, sectionContainer.frame.size.width, TGContactsTelegramSectionHeight);
    sectionContainer.clipsToBounds = false;
    UIView *sectionView = [sectionContainer viewWithTag:10];
    sectionView.frame = CGRectMake(0.0f, -1.0f, sectionContainer.frame.size.width, TGContactsTelegramSectionHeight + 1.0f);
    sectionView.backgroundColor = artworkStyle ? [UIColor clearColor] : self.presentation.pallete.sectionHeaderBackgroundColor;
    sectionView.layer.contents = artworkStyle ? (__bridge id)[TGPresentation classicIOS6ResourceImage:first ? @"CategoryDividerFirst" : @"CategoryDivider"].CGImage : nil;
    
    UILabel *sectionLabel = (UILabel *)[sectionContainer viewWithTag:100];
    sectionLabel.font = TGBoldSystemFontOfSize(15.0f);
    sectionLabel.text = title;
    sectionLabel.textColor = artworkStyle ? [UIColor whiteColor] : self.presentation.pallete.sectionHeaderTextColor;
    sectionLabel.shadowColor = artworkStyle ? UIColorRGB(0x88929c) : nil;
    sectionLabel.shadowOffset = artworkStyle ? CGSizeMake(0.0f, -1.0f) : CGSizeZero;
    sectionLabel.backgroundColor = [UIColor clearColor];
    [sectionLabel sizeToFit];
    sectionLabel.frame = CGRectMake(TGContactsTelegramSectionTitleInset + self.controllerSafeAreaInset.left, 1.0f, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
}

- (void)configureSectionHeader:(UIView *)sectionContainer title:(NSString *)title first:(bool)first
{
    if ([TGPresentation classicTelegramStyle])
    {
        [self configureTelegramSectionHeader:sectionContainer title:title first:first];
        return;
    }
    
    OGContactListAppearance *brandedAppearance = [self brandedContactListAppearance];
    bool brandedMainContacts = brandedAppearance != nil;
    CGFloat headerHeight = brandedMainContacts ? brandedAppearance.sectionHeaderHeight : 27.0f;
    CGFloat searchBarOverlap = brandedMainContacts && first ? brandedAppearance.searchBarOverlap : 0.0f;
    CGFloat sectionViewOriginY = brandedMainContacts ? -searchBarOverlap : (first ? 0.0f : -1.0f);
    CGFloat sectionViewHeight = brandedMainContacts ? headerHeight : (first ? 10.0f : 11.0f);
    UIColor *sectionBackgroundColor = brandedMainContacts ? [self brandedSectionHeaderBackgroundColor] : self.presentation.pallete.sectionHeaderBackgroundColor;
    UIColor *sectionTitleColor = brandedAppearance.sectionTitleColor ?: self.presentation.pallete.sectionHeaderTextColor;
    
    sectionContainer.frame = CGRectMake(sectionContainer.frame.origin.x, sectionContainer.frame.origin.y, sectionContainer.frame.size.width, headerHeight - searchBarOverlap);
    sectionContainer.clipsToBounds = searchBarOverlap > FLT_EPSILON;
    UIView *sectionView = [sectionContainer viewWithTag:10];
    sectionView.frame = CGRectMake(0, sectionViewOriginY, sectionContainer.frame.size.width, sectionViewHeight);
    sectionView.layer.contents = nil;
    sectionView.backgroundColor = brandedMainContacts || !self.presentation.pallete.isDark ? sectionBackgroundColor : [UIColor clearColor];
    
    UILabel *sectionLabel = (UILabel *)[sectionContainer viewWithTag:100];
    sectionLabel.font = brandedMainContacts ? brandedAppearance.sectionTitleFont : TGBoldSystemFontOfSize(12.0f);
    sectionLabel.text = brandedMainContacts ? title : [title uppercaseString];
    sectionLabel.textColor = sectionTitleColor;
    sectionLabel.shadowColor = brandedAppearance.sectionTitleShadowColor;
    sectionLabel.shadowOffset = brandedAppearance.sectionTitleShadowColor != nil ? brandedAppearance.sectionTitleShadowOffset : CGSizeZero;
    sectionLabel.backgroundColor = [UIColor clearColor];
    [sectionLabel sizeToFit];
    
    CGFloat titleLeftInset = brandedMainContacts ? brandedAppearance.sectionTitleLeftInset : 14.0f;
    CGFloat titleOriginY = brandedMainContacts ? (headerHeight - searchBarOverlap - brandedAppearance.sectionTitleBottomInset - sectionLabel.frame.size.height) : 6.0f;
    sectionLabel.frame = CGRectMake(titleLeftInset + self.controllerSafeAreaInset.left, titleOriginY, sectionLabel.frame.size.width, sectionLabel.frame.size.height);
}

- (void)updateSectionHeadersAppearance
{
    [_reusableSectionHeaders enumerateObjectsUsingBlock:^(NSArray *reusableList, NSUInteger index, __unused BOOL *stop)
    {
        for (UIView *sectionContainer in reusableList)
        {
            UILabel *sectionLabel = (UILabel *)[sectionContainer viewWithTag:100];
            [self configureSectionHeader:sectionContainer title:sectionLabel.text first:index == 0];
        }
    }];
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section
{
    if (tableView == _tableView)
    {
        OGContactListAppearance *brandedAppearance = [self brandedContactListAppearance];
        if (brandedAppearance != nil && section >= 0 && section < (int)_sectionList.size() && _sectionList[section]->letter != nil)
            return brandedAppearance.sectionHeaderHeight - ([self sectionHeaderFollowsSearchBar:section] ? brandedAppearance.searchBarOverlap : 0.0f);
        if (((_contactsMode & TGContactsModeManualFirstSection) || ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)) && section == 0)
            return 0.0f;
        
        if (section >= 0 && section < (int)_sectionList.size() && _sectionList[section]->letter != nil)
        {
            return [TGPresentation classicTelegramStyle] ? TGContactsTelegramSectionHeight : 27.0f;
        }
    }
    else if (section == 0)
    {
        if (_localSearchResults.count != 0)
            return [TGPresentation classicTelegramStyle] ? TGContactsTelegramSectionHeight : 28.0f;
    }
    else if (section == 1)
    {
        if (_globalSearchResults.count != 0)
            return [TGPresentation classicTelegramStyle] ? TGContactsTelegramSectionHeight : 28.0f;
    }
    else if (section == 2)
    {
        if (((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts) && [self searchQueryIsPhoneNumber])
            return [TGPresentation classicTelegramStyle] ? TGContactsTelegramSectionHeight : 28.0f;
    }
    
    return 0;
}

- (CGFloat)itemHeightForFirstSection
{
    return 0.0f;
}

- (NSDictionary *)materialRowInFirstSection:(NSInteger)__unused row
{
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (tableView == _tableView)
    {
        if ((_contactsMode & TGContactsModeManualFirstSection) && indexPath.section == 0)
            return [self itemHeightForFirstSection];
        
        
        if ([TGPresentation classicTelegramStyle])
        {
            TGUser *user = indexPath.section < (NSInteger)_sectionList.size() && indexPath.row < (NSInteger)_sectionList[indexPath.section]->items.size() ? _sectionList[indexPath.section]->items[indexPath.row] : nil;
            return OGInterfaceMetric((user.uid > 0 && user.uid < TGPeerIdReservedBase) || (_contactsMode & TGContactsModeInvite) == TGContactsModeInvite ? 51.0f : 44.0f);
        }
        
        OGContactListAppearance *brandedAppearance = [self brandedContactListAppearance];
        CGFloat rowHeight = brandedAppearance != nil ? brandedAppearance.rowHeight : OGInterfaceMetric(48.0f);
        if ((((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts) || ((_contactsMode & TGContactsModeCreateGroupOption) == TGContactsModeCreateGroupOption)) && indexPath.section == 0)
            return TGIsPad() ? 55 : rowHeight;
        
        if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite)
            return 51;
        
        return TGIsPad() ? 55.0f : rowHeight;
    }
    
    return [TGPresentation classicTelegramStyle] ? OGInterfaceMetric(51.0f) : 48.0f;
}

- (NSInteger)numberOfRowsInFirstSection
{
    return 0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    if (tableView == _tableView)
    {
        if ((_contactsMode & TGContactsModeManualFirstSection) && section == 0)
            return [self numberOfRowsInFirstSection];
        
        if (section >= 0 && section < (int)_sectionList.size())
            return (int)(_sectionList[section]->items.size());
    }
    else if (section == 0)
    {
        return _localSearchResults.count;
    }
    else if (section == 1)
    {
        return _globalSearchResults.count;
    }
    else if (section == 2)
    {
        return ((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts) && [self searchQueryIsPhoneNumber] ? 1 : 0;
    }
    
    return 0;
}

- (NSArray *)sectionIndexTitlesForTableView:(UITableView *)tableView
{
    if (![self shouldDisplaySectionIndices])
        return nil;
    
    if (_sectionIndices != nil && _sectionIndices.count != 0)
    {   
        if (tableView == _tableView)
            return _sectionIndices;
    }
    
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView sectionForSectionIndexTitle:(NSString *)title atIndex:(NSInteger)index
{
    if (tableView == _tableView)
    {
        bool brandedMainContacts = [TGPresentation brandedIOS6Style] && (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts;
        bool hasSearchIndex = ((_contactsMode & TGContactsModeSearchDisabled) != TGContactsModeSearchDisabled) && !brandedMainContacts;
        if (hasSearchIndex && index == 0)
        {
            [_tableView setContentOffset:CGPointMake(0, -_tableView.contentInset.top) animated:false];
            return -1;
        }
        else
        {
            NSUInteger sectionIndex = [_sectionIndices indexOfObject:title];
            if (sectionIndex != NSNotFound)
            {
                return MAX((NSInteger)sectionIndex - (hasSearchIndex ? 1 : 0), 0);
            }
        }
    }
 
    return -1;
}

static void adjustCellForSelectionEnabled(TGContactCell *contactCell, bool selectionEnabled, bool animated)
{
    UITableViewCellSelectionStyle selectionStyle = selectionEnabled ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleBlue;
    if (contactCell.isDisabled)
        selectionStyle = UITableViewCellSelectionStyleNone;
    
    if (contactCell.selectionStyle != selectionStyle)
        contactCell.selectionStyle = selectionStyle;
    
    [contactCell setSelectionEnabled:selectionEnabled animated:animated];
}

static void adjustCellForUser(TGContactCell *contactCell, TGUser *user, int currentSortOrder, bool animated, std::map<int64_t, TGUser *> const &selectedUsers, bool showMessageBadge, bool isDisabled, bool isSearch, bool isGlobalSearch, NSString *searchString, TGPresentation *presentation)
{
    bool brandedMainContacts = showMessageBadge && [TGPresentation brandedIOS6Style];
    contactCell.contactListAppearance = brandedMainContacts ? [TGPresentation brandedIOS6ContactListAppearance] : nil;
    contactCell.hideAvatar = brandedMainContacts || user.uid <= 0;
    contactCell.itemId = user.uid;
    contactCell.user = user;
    
    contactCell.avatarUrl = user.photoFullUrlSmall;
    if (currentSortOrder & TGContactListSortOrderDisplayFirstFirst)
    {
        if (user.firstName.length == 0)
        {
            contactCell.titleTextFirst = user.lastName;
            contactCell.titleTextSecond = nil;
        }
        else
        {
            contactCell.titleTextFirst = user.firstName;
            contactCell.titleTextSecond = user.lastName;
        }
        
        if (currentSortOrder & TGContactListSortOrderFirst)
            [contactCell setBoldMode:1];
        else
            [contactCell setBoldMode:2];
    }
    else
    {
        if (user.lastName.length == 0)
        {
            contactCell.titleTextFirst = user.firstName;
            contactCell.titleTextSecond = nil;
        }
        else
        {
            contactCell.titleTextFirst = user.lastName;
            contactCell.titleTextSecond = user.firstName;
        }
        
        if (currentSortOrder & TGContactListSortOrderFirst)
            [contactCell setBoldMode:2];
        else
            [contactCell setBoldMode:1];
    }
    
    if (brandedMainContacts && contactCell.contactListAppearance.rowTitleColor != nil)
        [contactCell setBoldMode:(currentSortOrder & TGContactListSortOrderDisplayFirstFirst) ? 2 : 1];

    bool subtitleActive = false;
    
    if (isGlobalSearch || (searchString.length != 0 && isSearch && [user.userName.lowercaseString hasPrefix:[searchString lowercaseString]]))
    {
        NSString *string = [[NSString alloc] initWithFormat:@"@%@", user.userName];
        NSMutableAttributedString *attributedString = [[NSMutableAttributedString alloc] initWithString:string attributes:@{NSFontAttributeName: TGSystemFontOfSize(14.0f)}];
        [attributedString addAttribute:NSForegroundColorAttributeName value:presentation.pallete.secondaryTextColor range:NSMakeRange(0, string.length)];
        if (searchString.length != 0)
        {
            NSRange range = [[string lowercaseString] rangeOfString:[searchString lowercaseString]];
            if (range.location != NSNotFound)
            {
                if (range.location == 1)
                {
                    range.location = 0;
                    range.length++;
                }
                [attributedString addAttribute:NSForegroundColorAttributeName value:presentation.pallete.accentColor range:range];
            }
        }
        contactCell.subtitleAttributedText = attributedString;
    }
    else
    {
        int importers = [user.customProperties[@"importers"] intValue];
        if (brandedMainContacts)
        {
            contactCell.subtitleText = nil;
        }
        else if (importers > 0)
        {
            NSString *formatPrefix = [TGStringUtils integerValueFormat:@"Contacts.ImportersCount_" value:importers];
            NSString *plus = @"";
            if (importers >= 1000)
                plus = @"+";
            contactCell.subtitleText = [[NSString alloc] initWithFormat:TGLocalized(formatPrefix), [[NSString alloc] initWithFormat:@"%d%@", importers, plus]];
            subtitleActive = false;
        }
        else
        {
            contactCell.subtitleText = subtitleStringForUser(user, subtitleActive);
        }
    }
    contactCell.subtitleActive = subtitleActive;
    
    [contactCell updateFlags:selectedUsers.find(contactCell.itemId) != selectedUsers.end() animated:false force:true];
    contactCell.isDisabled = isDisabled;
    [contactCell resetView:animated];
}

static inline NSString *subtitleStringForUser(TGUser *user, bool &subtitleActive)
{
    NSString *subtitleText = @"";
    bool localSubtitleActive = false;
    
    if (user.uid > 0)
    {
        int lastSeen = user.presence.lastSeen;
        if (user.presence.online)
        {
            localSubtitleActive = true;
            subtitleText = TGLocalized(@"Presence.online");
        }
        else
            subtitleText = [TGDateUtils stringForRelativeLastSeen:lastSeen];
    }
    else
    {
        subtitleText = [user.customProperties objectForKey:@"label"];
    }
    
    subtitleActive = localSubtitleActive;
    
    return subtitleText;
}

- (void)updateRelativeTimestamps
{
    if ((_contactsMode & TGContactsModeModalInvite) || [self brandedContactListAppearance] != nil)
        return;
    
    [self updateMaterialContent];

    for (id cell in _tableView.visibleCells)
    {
        if ([cell isKindOfClass:[TGContactCell class]])
        {
            TGContactCell *contactCell = cell;
            
            bool subtitleActive = false;
            NSString *subtitleText = subtitleStringForUser(contactCell.user, subtitleActive);
            if (subtitleActive != contactCell.subtitleActive || ![contactCell.subtitleText isEqualToString:subtitleText])
            {
                contactCell.subtitleText = subtitleText;
                contactCell.subtitleActive = subtitleActive;
                
                [contactCell resetView:true];
            }
        }
    }
}

- (UITableViewCell *)cellForRowInFirstSection:(NSInteger)__unused row
{
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    
    TGUser *user = nil;
    bool isGlobalSearch = false;
    bool isSearch = false;
    
    if (tableView == _tableView)
    {
        if ((_contactsMode & TGContactsModeManualFirstSection) && indexPath.section == 0)
        {
            return [self cellForRowInFirstSection:indexPath.row];
        }
        
        if (indexPath.section >= 0 && indexPath.section < (int)_sectionList.size())
        {
            if (indexPath.row >= 0 && indexPath.row < (int)(_sectionList[indexPath.section]->items.size()))
            {
                user = _sectionList[indexPath.section]->items.at(indexPath.row);
            }
        }
    }
    else if (indexPath.section == 0)
    {
        isSearch = true;
        if (indexPath.row < (int)_localSearchResults.count)
            user = [_localSearchResults objectAtIndex:indexPath.row];
    }
    else if (indexPath.section == 1)
    {
        isGlobalSearch = true;
        if (indexPath.row < (int)_globalSearchResults.count)
            user = [_globalSearchResults objectAtIndex:indexPath.row];
    }
    else if (indexPath.section == 2)
    {
        static NSString *actionCellIdentifier = @"APC";
        TGFlatActionCell *actionCell = (TGFlatActionCell *)[_tableView dequeueReusableCellWithIdentifier:actionCellIdentifier];
        if (actionCell == nil)
        {
            actionCell = [[TGFlatActionCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:actionCellIdentifier];
        }
        
        actionCell.presentation = self.presentation;
        [actionCell setPhoneNumber:[TGPhoneUtils cleanPhone:_uiSearchString]];
        
        return actionCell;
    }
    
    if (user != nil && (user.uid == TGContactListActionItemUid || user.uid == TGContactListEncryptionItemUid || user.uid == TGContactListChannelsItemUid || user.uid == TGContactListChannelGroupItemUid))
    {
        static NSString *actionCellIdentifier = @"AC";
        TGFlatActionCell *actionCell = (TGFlatActionCell *)[_tableView dequeueReusableCellWithIdentifier:actionCellIdentifier];
        if (actionCell == nil)
        {
            actionCell = [[TGFlatActionCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:actionCellIdentifier];
        }
        actionCell.presentation = self.presentation;
        
        TGFlatActionCellMode mode;
        
        if (user.uid == TGContactListActionItemUid)
        {
            if ((_contactsMode & TGContactsModeCreateGroupOption) == TGContactsModeCreateGroupOption)
                mode = TGFlatActionCellModeCreateGroup;
            else if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
                mode = TGFlatActionCellModeShareApp;
            else
                mode = TGFlatActionCellModeInvite;
        }
        else if (user.uid == TGContactListEncryptionItemUid)
            mode = TGFlatActionCellModeCreateEncrypted;
        else if (user.uid == TGContactListChannelsItemUid)
        {
            if (_contactsMode & TGContactsModeCreateGroupOption)
                mode = TGFlatActionCellModeCreateChannel;
            else
                mode = TGFlatActionCellModeChannels;
        }
        else if (user.uid == TGContactListChannelGroupItemUid)
        {
            mode = TGFlatActionCellModeCreateChannelGroup;
        }
        else
            mode = TGFlatActionCellModeCreateGroup;

        [actionCell setMode:mode];
        
        return actionCell;
    }
    else if (user != nil)
    {
        static NSString *contactCellIdentifier = @"ContactCell";
        TGContactCell *contactCell = [tableView dequeueReusableCellWithIdentifier:contactCellIdentifier];
        if (contactCell == nil)
        {
            contactCell = [[TGContactCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:contactCellIdentifier selectionControls:((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose) || ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite) editingControls:false];
            
            contactCell.actionHandle = _actionHandle;
        }
        contactCell.presentation = self.presentation;
        
        bool cellSelectionEnabled = _multipleSelectionEnabled;
        if (((_contactsMode & TGContactsModePhonebook) && user.uid < 0) || ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose))
        {
            if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite)
                cellSelectionEnabled = true;
            
            std::map<int64_t, TGUser *>::iterator it = _selectedUsers.find(user.uid);
            if (it != _selectedUsers.end())
                contactCell.contactSelected = true;
            else
                contactCell.contactSelected = false;
        }
        else
            contactCell.contactSelected = false;
        
        adjustCellForSelectionEnabled(contactCell, cellSelectionEnabled, false);
        
        contactCell.separatorHidden = tableView == _tableView && [self separatorHiddenForRowAtIndexPath:indexPath];
        
        adjustCellForUser(contactCell, user, _currentSortOrder, false, _selectedUsers, (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts, _disabledUserIds.find(user.uid) != _disabledUserIds.end(), isSearch, isGlobalSearch, _uiSearchString, self.presentation);
        
        return contactCell;
    }
    
    static NSString *LoadingCellIdentifier = @"LoadingCell";
    UITableViewCell *loadingCell = [tableView dequeueReusableCellWithIdentifier:LoadingCellIdentifier];
    if (loadingCell == nil)
    {
        loadingCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:LoadingCellIdentifier];
        loadingCell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return loadingCell;
}

- (bool)separatorHiddenForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (![self brandedContactListAppearance].hidesSeparatorAboveSectionHeader)
        return false;
    NSInteger section = indexPath.section;
    if (section < 0 || section + 1 >= (NSInteger)_sectionList.size())
        return false;
    if (indexPath.row != (NSInteger)_sectionList[section]->items.size() - 1)
        return false;
    return _sectionList[section + 1]->letter != nil;
}

- (void)didSelectRowInFirstSection:(NSInteger)__unused row
{
}

- (bool)shouldDisplaySectionIndices
{
    return true;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (TGIsPad() || _deselectAutomatically)
        [tableView deselectRowAtIndexPath:indexPath animated:true];
    
    if (tableView == _tableView && (_contactsMode & TGContactsModeManualFirstSection) && indexPath.section == 0)
    {
        [self didSelectRowInFirstSection:indexPath.row];
        return;
    }
    
    if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose && _multipleSelectionEnabled)
        return;
    
    TGUser *user = nil;

    if (tableView == _tableView)
    {
        if (indexPath.section >= 0 && indexPath.section < (int)_sectionList.size())
        {
            if (indexPath.row >= 0 && indexPath.row < (int)(_sectionList[indexPath.section]->items.size()))
            {
                user = _sectionList[indexPath.section]->items.at(indexPath.row);
            }
        }
    }
    else if (indexPath.section == 0)
    {
        if (indexPath.row < (int)_localSearchResults.count)
            user = [_localSearchResults objectAtIndex:indexPath.row];
        
        if (TGIsPad())
            [_searchMixin.searchBar endEditing:true];
    }
    else if (indexPath.section == 1)
    {
        if (indexPath.row < (int)_globalSearchResults.count)
            user = [_globalSearchResults objectAtIndex:indexPath.row];
        
        if (TGIsPad())
            [_searchMixin.searchBar endEditing:true];
    }
    else if (indexPath.section == 2)
    {
        [self presentCreateContactForSearchQuery];
    }
    
    if (user != nil)
        [self openUser:user];
    
    if (user == nil || ([self isContactUser:user] && (_contactsMode & TGContactsModeClearSelectionImmediately) == TGContactsModeClearSelectionImmediately))
        [tableView deselectRowAtIndexPath:indexPath animated:true];
}

- (bool)isContactUser:(TGUser *)user
{
    int64_t uid = user.uid;
    return uid != TGContactListSavedMessagesItemUid && uid != TGContactListActionItemUid && uid != TGContactListEncryptionItemUid && uid != TGContactListChannelsItemUid && uid != TGContactListChannelGroupItemUid;
}

- (void)openUser:(TGUser *)user
{
    int64_t uid = user.uid;
    if (uid == TGContactListSavedMessagesItemUid)
        [[TGInterfaceManager instance] navigateToConversationWithId:TGTelegraphInstance.clientUserId conversation:nil];
    else if (uid == TGContactListEncryptionItemUid)
        [self encryptionItemSelected];
    else if (uid == TGContactListChannelsItemUid)
        [self channelsItemSelected];
    else if (uid == TGContactListChannelGroupItemUid)
        [self channelGroupItemSelected];
    else if (uid == TGContactListActionItemUid)
        [self actionItemSelected];
    else if (_disabledUserIds.find(uid) == _disabledUserIds.end())
    {
        if (uid > 0 || (_contactsMode & TGContactsModeSelectModal) == TGContactsModeSelectModal || (_contactsMode & TGContactsModePhonebook) == TGContactsModePhonebook)
            [self singleUserSelected:user];
    }
}

- (void)presentCreateContactForSearchQuery
{
    TGCreateContactController *createContactController = [[TGCreateContactController alloc] initWithFirstName:@" " lastName:nil phoneNumber:[TGPhoneUtils formatPhone:[TGPhoneUtils cleanPhone:_uiSearchString] forceInternational:true] attachment:nil];
    createContactController.delegate = self;
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[createContactController]];
    
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    
    [self presentViewController:navigationController animated:true completion:^{
        _searchBar.text = @"";
        [_searchMixin setIsActive:false animated:false];
#if ONEGRAM_MATERIAL
        [_materialView clearSearch];
#endif
    }];
}

- (void)actionItemSelected
{
    [self inviteInlineButtonPressed];
}

- (void)encryptionItemSelected
{
    TGCreateEncryptedChatController *createEncryptedChatController = [[TGCreateEncryptedChatController alloc] init];
    [TGAppDelegateInstance.rootController pushContentController:createEncryptedChatController];
}

- (void)channelsItemSelected
{
    bool didShowIntro = [[[NSUserDefaults standardUserDefaults] objectForKey:@"didShowChannelIntro_v1"] boolValue];
#ifdef INTERNAL_RELEASE
    didShowIntro = false;
#endif
    
    TGViewController *controller = nil;
    if (didShowIntro || TGIsPad())
    {
        controller = [[TGCreateGroupController alloc] initWithCreateChannel:true createChannelGroup:false];
    }
    else
    {
        controller = [[TGChannelIntroController alloc] init];
        ((TGChannelIntroController *)controller).presentation = self.presentation;
    }
    [TGAppDelegateInstance.rootController pushContentController:controller];
}

- (void)channelGroupItemSelected
{
    TGViewController *controller = [[TGCreateGroupController alloc] initWithCreateChannel:false createChannelGroup:true];
    [TGAppDelegateInstance.rootController pushContentController:controller];
}

- (void)singleUserSelected:(TGUser *)user
{
    if ((_contactsMode & TGContactsModeInvite) != TGContactsModeInvite)
    {
        if (user.uid > 0)
        {
            [[TGInterfaceManager instance] navigateToConversationWithId:user.uid conversation:nil performActions:nil atMessage:nil clearStack:true openKeyboard:(_contactsMode & TGContactsModeCreateGroupOption) canOpenKeyboardWhileInTransition:false animated:true];
        }
        else
        {
            TGPhonebookUserInfoController *userInfoController = [[TGPhonebookUserInfoController alloc] initWithNativeContactId:(int)(-user.uid)];
            [self.navigationController pushViewController:userInfoController animated:true];
        }
    }
}

- (void)contactActionButtonPressed:(TGUser *)__unused user
{
}

- (void)deleteUserFromList:(int64_t)uid
{
    int sectionIndex = -1;
    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator section = _sectionList.begin(); section != _sectionList.end(); section++)
    {
        sectionIndex++;
        
        int itemIndex = -1;
        for (std::vector<TGUser *>::iterator item = (*section)->items.begin(); item != (*section)->items.end(); item++)
        {
            itemIndex++;
            
            if ((*item).uid == uid)
            {
                (*section)->items.erase(item);
                bool deleteSection = (*section)->items.empty();
                if (deleteSection)
                    _sectionList.erase(section);
                
                [self updateMaterialContent];
                
                [_tableView beginUpdates];
                if (deleteSection)
                    [_tableView deleteSections:[NSIndexSet indexSetWithIndex:sectionIndex] withRowAnimation:UITableViewRowAnimationFade];
                else
                    [_tableView deleteRowsAtIndexPaths:[NSArray arrayWithObject:[NSIndexPath indexPathForRow:itemIndex inSection:sectionIndex]] withRowAnimation:UITableViewRowAnimationFade];
                [_tableView endUpdates];
                
                return;
            }
        }
    }
}

#pragma mark -

- (UITableView *)createTableViewForSearchMixin:(TGSearchDisplayMixin *)__unused searchMixin
{
    UITableView *tableView = [[UITableView alloc] init];
    
    tableView.backgroundColor = self.presentation.pallete.backgroundColor;
    tableView.dataSource = self;
    tableView.delegate = self;

    tableView.tableFooterView = [[UIView alloc] init];
    
    tableView.rowHeight = OGInterfaceMetric(51.0f);
    tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    
    return tableView;
}

- (UIView *)referenceViewForSearchResults
{
    return _tableView;
}

- (void)_setIndexViewHidden:(bool)hidden animated:(bool)animated
{
    UIView *indexView = [_tableView valueForKey:TGEncodeText(@"`joefy", -1)];
    
    void (^changeBlock)(void) = ^
    {
        indexView.alpha = hidden ? 0.0f : 1.0f;
    };
    
    if (animated)
        [UIView animateWithDuration:0.15f animations:changeBlock];
    else
        changeBlock();
}

- (void)searchMixinWillActivate:(bool)animated
{
    [self setContactsEditing:false animated:animated];
    _tableView.scrollEnabled = false;
    [self _setIndexViewHidden:true animated:animated];
    [self setNavigationBarHidden:true animated:animated];
}

- (void)searchMixinWillDeactivate:(bool)animated
{
    _tableView.scrollEnabled = true;
    [self _setIndexViewHidden:false animated:animated];
    [self setNavigationBarHidden:false animated:animated];
}

- (void)searchMixin:(TGSearchDisplayMixin *)__unused searchMixin hasChangedSearchQuery:(NSString *)searchQuery withScope:(int)__unused scope
{
    [self beginSearch:searchQuery];
}

- (void)beginSearch:(NSString *)queryString
{
    TGSearchDisplayMixin *searchMixin = _searchMixin;
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite)
        {
            self.searchString = [[[NSRegularExpression regularExpressionWithPattern:@" +" options:0 error:NULL] stringByReplacingMatchesInString:queryString options:0 range:NSMakeRange(0, queryString.length) withTemplate:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (self.searchString.length == 0)
            {
                dispatch_async(dispatch_get_main_queue(), ^
                {
                    [searchMixin reloadSearchResults];
                    [searchMixin setSearchResultsTableViewHidden:true];
                });
            }
            else
            {
                NSArray *contactResults = [TGDatabaseInstance() searchPhonebookContacts:_searchString contacts:_currentAddressBook];
                
                std::set<int> remoteContactIds;
                
                for (TGUser *user in [TGDatabaseInstance() loadContactUsers])
                {
                    if (user.contactId)
                        remoteContactIds.insert(user.contactId);
                }
                
                NSMutableArray *searchResults = [[NSMutableArray alloc] initWithCapacity:contactResults.count];
                for (TGPhonebookContact *phonebookContact in contactResults)
                {
                    NSUInteger phonesCount = phonebookContact.phoneNumbers.count;
                    for (TGPhoneNumber *phoneNumber in phonebookContact.phoneNumbers)
                    {
                        if (remoteContactIds.find(phoneNumber.phoneId) != remoteContactIds.end())
                            continue;
                        
                        TGUser *phonebookUser = [[TGUser alloc] init];
                        phonebookUser.firstName = phonebookContact.firstName;
                        phonebookUser.lastName = phonebookContact.lastName;
                        phonebookUser.uid = -ABS(phoneNumber.phoneId);
                        phonebookUser.phoneNumber = phoneNumber.number;
                        if (phonesCount != 0)
                        {
                            phonebookUser.customProperties = [[NSDictionary alloc] initWithObjectsAndKeys:[[NSString alloc] initWithFormat:@"%@  %@", phoneNumber.label, [TGStringUtils stringWithLocalizedNumberCharacters:phoneNumber.number]], @"label", nil];
                        }
                        [searchResults addObject:phonebookUser];
                    }
                }
                
                dispatch_async(dispatch_get_main_queue(), ^
                {
                    self.localSearchResults = searchResults;
                    self.globalSearchResults = nil;
                    [searchMixin reloadSearchResults];
                    [searchMixin setSearchResultsTableViewHidden:false];
                    [self materialSearchCompleted];
                });
            }
        }
        else
        {
            if (self.currentSearchPath != nil)
            {
                [ActionStageInstance() removeWatcher:self fromPath:self.currentSearchPath];
                self.currentSearchPath = nil;
                TGDispatchOnMainThread(^
                {
                    _searchBar.showActivity = false;
                });
            }
            
            NSString *searchString = [[[NSRegularExpression regularExpressionWithPattern:@" +" options:0 error:NULL] stringByReplacingMatchesInString:queryString options:0 range:NSMakeRange(0, queryString.length) withTemplate:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            self.searchString = searchString;
            if (self.searchString.length == 0)
            {
                dispatch_async(dispatch_get_main_queue(), ^
                {
                    _uiSearchString = searchString;
                    self.localSearchResults = nil;
                    self.globalSearchResults = nil;
                    if ((self.contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
                        [self.searchTableView reloadData];
                    else
                    {
                        [searchMixin reloadSearchResults];
                        [searchMixin setSearchResultsTableViewHidden:true];
                    }
                    [self updateMaterialContent];
                });
            }
            else
            {
                self.currentSearchPath = [NSString stringWithFormat:@"/tg/contacts/search/(%ld)", (long)[self.searchString hash]];
                TGDispatchOnMainThread(^
                {
                    _uiSearchString = searchString;
                    _searchBar.showActivity = true;
                    
                    if (_globalSearchResults.count != 0)
                    {
                        NSString *normalizedSearchString = [[searchString lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                        NSMutableArray *filteredGlobalSearchResults = [[NSMutableArray alloc] init];
                        for (TGUser *user in _globalSearchResults)
                        {
                            bool match = true;
                            if ([[user.userName lowercaseString] rangeOfString:normalizedSearchString].location == NSNotFound)
                            {
                                match = false;
                            }
                            
                            if (match && (_contactsMode & TGContactsModeIgnorePrivateBots))
                            {
                                match = user.botKind != TGBotKindPrivate;
                            }
                            
                            if (match && _ignoreBots) {
                                match = user.kind == TGUserKindGeneric;
                            }
                            
                            if (match)
                                [filteredGlobalSearchResults addObject:user];
                        }
                        _globalSearchResults = filteredGlobalSearchResults;
                        [searchMixin reloadSearchResults];
                    }
                    [self updateMaterialContent];
                });
                [ActionStageInstance() requestActor:self.currentSearchPath options:[NSDictionary dictionaryWithObjectsAndKeys:queryString, @"query", @((_contactsMode & TGContactsModeShowSelf) ? 0 : TGTelegraphInstance.clientUserId), @"ignoreUid", @((self.contactsMode & TGContactsModePhonebook) == TGContactsModePhonebook), @"searchPhonebook", @((self.contactsMode & TGContactsModeShare) == TGContactsModeShare), @"onlyMy", @true, @"ignoreMy", nil] watcher:self];
            }
        }
    }];
}

- (void)searchDisplayController:(UISearchDisplayController *)__unused controller didShowSearchResultsTableView:(UITableView *)tableView
{
    for (UIView *view in tableView.subviews)
    {
        if ((int)view.frame.size.height == 3 && view.tag != ((int)0x80D11F4B))
        {
            view.alpha = 0.5f;
            view.frame = CGRectMake(0, 0, tableView.frame.size.width, 2);
            break;
        }
    }
}

- (TGUser *)findUser:(int64_t)uid
{
    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator sectionIt = _sectionList.begin(); sectionIt != _sectionList.end(); sectionIt++)
    {
        std::vector<TGUser *>::iterator itemsEnd = sectionIt->get()->items.end();
        for (std::vector<TGUser *>::iterator itemIt = sectionIt->get()->items.begin(); itemIt != itemsEnd; itemIt++)
        {
            if((*itemIt).uid == uid)
            {
                return *itemIt;
            }
        }
    }
    
    for (TGUser *user in _globalSearchResults) {
        if (user.uid == uid) {
            return user;
        }
    }
    
    TGUser *materialUser = [_materialUsers objectForKey:@(uid)];
    return materialUser != nil ? materialUser : [_materialSelectedUsers objectForKey:@(uid)];
}

- (void)clearUsersSelection
{
    std::vector<TGUser *> deselectList;
    for (std::map<int64_t, TGUser *>::iterator it = _selectedUsers.begin(); it != _selectedUsers.end(); it++)
    {
        deselectList.push_back(it->second);
    }
    
    if (!deselectList.empty())
    {
        NSArray *deselectedArray = [NSArray arrayWithObject:[NSNumber numberWithBool:false]];
        for (std::vector<TGUser *>::iterator it = deselectList.begin(); it != deselectList.end(); it++)
        {
            [self setUsersSelected:[NSArray arrayWithObject:*it] selected:deselectedArray callback:false];
        }
        
        [self contactDeselected:nil];
    }
}

- (void)setDisabledUsers:(NSArray *)disabledUsers
{
    _disabledUsers = disabledUsers;
    
    _disabledUserIds.clear();
    for (NSNumber *nUid in disabledUsers)
    {
        _disabledUserIds.insert([nUid longLongValue]);
    }
    
    [self updateMaterialContent];
    
    for (id cell in _tableView.visibleCells)
    {
        if ([cell isKindOfClass:[TGContactCell class]])
        {
            TGContactCell *contactCell = cell;
            bool isDisabled = (_disabledUserIds.find(contactCell.user.uid) != _disabledUserIds.end());
            if (contactCell.isDisabled != isDisabled)
                contactCell.isDisabled = isDisabled;
        }
    }
    
    for (id cell in _searchTableView.visibleCells)
    {
        if ([cell isKindOfClass:[TGContactCell class]])
        {
            TGContactCell *contactCell = cell;
            bool isDisabled = (_disabledUserIds.find(contactCell.user.uid) != _disabledUserIds.end());
            if (contactCell.isDisabled != isDisabled)
                contactCell.isDisabled = isDisabled;
        }
    }
}

- (void)setUsersSelected:(NSArray *)users selected:(NSArray *)selected callback:(bool)callback
{
    [self setUsersSelected:users selected:selected callback:callback updateSearchTable:true];
}

- (void)setUsersSelected:(NSArray *)users selected:(NSArray *)selected callback:(bool)callback updateSearchTable:(bool)updateSearchTable
{
    bool updateView = self.isViewLoaded;
    std::map<int64_t, bool> updateViewItems;
    std::vector<int64_t> deselectedUids;
    std::vector<int64_t> selectedUids;
    
    int index = -1;
    for (TGUser *user in users)
    {
        index++;
        int64_t uid = user.uid;
        
        bool wasSelected = false;
        bool becameSelected = selected == nil ? false : [[selected objectAtIndex:index] boolValue];
        
        std::map<int64_t, TGUser *>::iterator it = _selectedUsers.find(uid);
        if (it == _selectedUsers.end())
        {
            if (becameSelected && selected != nil)
                _selectedUsers.insert(std::pair<int64_t, TGUser *>(uid, user));
        }
        else
        {
            wasSelected = true;
            
            if (!becameSelected)
                _selectedUsers.erase(it);
        }
        
        if (selected != nil)
        {
            if (wasSelected && !becameSelected)
                deselectedUids.push_back(uid);
            else if (!wasSelected && becameSelected)
                selectedUids.push_back(uid);
        }
        
        if (wasSelected != becameSelected && updateView)
            updateViewItems.insert(std::pair<int64_t, bool>(uid, true));
    }
    
#if ONEGRAM_MATERIAL
    if (_materialView != nil)
        [self updateMaterialSelection];
#endif
    
    if (updateView)
    {
        Class contactCellClass = [TGContactCell class];
        
        std::map<int64_t, bool> *pUpdateViewItems = &updateViewItems;
        
        void (^updateBlock)(id, NSUInteger, BOOL *) = ^(UITableViewCell *cell, __unused NSUInteger idx, __unused BOOL *stop)
        {
            if ([cell isKindOfClass:contactCellClass])
            {
                TGContactCell *contactCell = (TGContactCell *)cell;
                std::map<int64_t, bool>::iterator it = pUpdateViewItems->find(contactCell.itemId);
                if (it != updateViewItems.end())
                {
                    std::map<int64_t, TGUser *>::iterator itemIt = _selectedUsers.find(contactCell.itemId);
                    if (itemIt == _selectedUsers.end())
                        [contactCell updateFlags:false];
                    else
                        [contactCell updateFlags:true];
                }
            }
        };
        
        [[_tableView visibleCells] enumerateObjectsUsingBlock:updateBlock];
        
        if (updateSearchTable)
        {
            if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
                [[_searchTableView visibleCells] enumerateObjectsUsingBlock:updateBlock];
            else
            {
                if (_searchMixin.isActive)
                    [_searchMixin.searchResultsTableView.visibleCells enumerateObjectsUsingBlock:updateBlock];
            }
        }
    }
    
    if (callback)
    {
        for (std::vector<int64_t>::iterator it = deselectedUids.begin(); it != deselectedUids.end(); it++)
        {
            TGUser *user = [self findUser:*it];
            if (user != nil)
                [self contactDeselected:user];
        }
        
        for (std::vector<int64_t>::iterator it = selectedUids.begin(); it != selectedUids.end(); it++)
        {
            TGUser *user = [self findUser:*it];
            if (user != nil)
                [self contactSelected:user];
        }
    }

    if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
    {
        [self updateTokenField];
        [self updateTableFrame:true collapseSearch:false];
    }
}

- (void)updateTokenField
{
    if (_materialView != nil)
        return;
    
    std::set<int64_t> existingUids;
    
    NSMutableIndexSet *removeIndexes = [[NSMutableIndexSet alloc] init];
    
    int index = -1;
    for (id tokenId in [_tokenFieldView tokenIds])
    {
        index++;
        
        if ([tokenId isKindOfClass:[NSNumber class]])
        {
            int64_t uid = [tokenId longLongValue];
            if (_selectedUsers.find(uid) == _selectedUsers.end())
                [removeIndexes addIndex:index];
            else
                existingUids.insert(uid);
        }
    }
    
    [_tokenFieldView removeTokensAtIndexes:removeIndexes];
    
    for (std::map<int64_t, TGUser *>::iterator it = _selectedUsers.begin(); it != _selectedUsers.end(); it++)
    {
        if (existingUids.find(it->first) != existingUids.end())
            continue;
        
        [_tokenFieldView addToken:it->second.displayName tokenId:[[NSNumber alloc] initWithLongLong:it->second.uid] animated:true];
    }
}

- (void)deselectRow
{
    if ([_tableView indexPathForSelectedRow] != nil)
        [_tableView deselectRowAtIndexPath:[_tableView indexPathForSelectedRow] animated:true];
    
    if ([_searchMixin.searchResultsTableView indexPathForSelectedRow] != nil)
        [_searchMixin.searchResultsTableView deselectRowAtIndexPath:[_searchMixin.searchResultsTableView indexPathForSelectedRow] animated:true];
}

- (int)selectedContactsCount
{
    return (int)_selectedUsers.size();
}
             
- (int)contactsCount
{
    int count = 0;
    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator sectionIt = _sectionList.begin(); sectionIt != _sectionList.end(); sectionIt++)
    {
        count += (*sectionIt)->items.size();
    }
    
    return count;
}

- (NSArray *)selectedComposeUsers
{
    NSMutableArray *users = [[NSMutableArray alloc] init];
    
    NSArray *tokenIds = _materialView != nil ? _materialSelectionOrder : [_tokenFieldView tokenIds];
    for (id tokenId in tokenIds)
    {
        if ([tokenId isKindOfClass:[NSNumber class]])
        {
            TGUser *user = [TGDatabaseInstance() loadUser:[tokenId longLongValue]];
            if (user != nil)
                [users addObject:user];
        }
    }
    
    return users;
}

- (NSArray *)selectedContactsList
{
    NSMutableArray *array = [[NSMutableArray alloc] init];
    
    for (std::map<int64_t, TGUser *>::iterator it = _selectedUsers.begin(); it != _selectedUsers.end(); it++)
    {
        bool found = false;
        
        int64_t uid = it->first;
        for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator sectionIt = _sectionList.begin(); sectionIt != _sectionList.end(); sectionIt++)
        {
            std::vector<TGUser *>::iterator itemsEnd = sectionIt->get()->items.end();
            for (std::vector<TGUser *>::iterator itemIt = sectionIt->get()->items.begin(); itemIt != itemsEnd; itemIt++)
            {
                if((*itemIt).uid == uid)
                {
                    [array addObject:(*itemIt)];
                    
                    found = true;
                    break;
                }
            }
            
            if (found)
                break;
        }
        
        if (!found)
            [array addObject:it->second];
    }
    
    return array;
}

- (void)updateSelectedContacts:(int)count incremented:(bool)__unused incremented
{
    if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite)
    {
        if (count == 0)
        {
        }
        else
        {
        }
    }
    
    if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
        [self updateSelectionInterface];
}

- (void)contactSelected:(TGUser *)__unused user
{
    if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite || (_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
    {
        int selectedCount = [self selectedContactsCount];
        [self updateSelectedContacts:selectedCount incremented:true];
    }
}

- (void)contactDeselected:(TGUser *)__unused user
{
    if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite || (_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
    {
        int selectedCount = [self selectedContactsCount];
        [self updateSelectedContacts:selectedCount incremented:false];
    }
}

- (void)selectAllButtonPressed
{
    int selectedCount = [self selectedContactsCount];
    if (selectedCount == [self contactsCount] || selectedCount == 200)
    {
        NSMutableArray *users = [[NSMutableArray alloc] init];
        NSMutableArray *selectedArray = [[NSMutableArray alloc] init];
        
        for (TGUser *user in [self selectedContactsList])
        {
            [users addObject:user];
            [selectedArray addObject:[[NSNumber alloc] initWithBool:false]];
        }
        
        [self setUsersSelected:users selected:selectedArray callback:true];
    }
    else
    {
        NSMutableArray *users = [[NSMutableArray alloc] init];
        NSMutableArray *selectedArray = [[NSMutableArray alloc] init];
        
        int i = 0;
        for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator sectionIt = _sectionList.begin(); sectionIt != _sectionList.end(); sectionIt++)
        {
            for (std::vector<TGUser *>::iterator it = (*sectionIt)->items.begin(); it != (*sectionIt)->items.end(); it++)
            {
                [users addObject:(*it)];
                [selectedArray addObject:[[NSNumber alloc] initWithBool:true]];
                
                i++;
                if (i == 200)
                    break;
            }
        }
        
        [self setUsersSelected:users selected:selectedArray callback:true];
    }
}

- (void)editContactsButtonPressed
{
    [self setContactsEditing:!_editingContacts animated:true];
}

- (void)setContactsEditing:(bool)editing animated:(bool)animated
{
    if (_editingContacts == editing)
        return;
    
    _editingContacts = editing;
    [_tableView setEditing:editing animated:animated];
    [self setRightBarButtonItem:[self controllerRightBarButtonItem] animated:false];
}

- (TGUser *)deletableContactAtIndexPath:(NSIndexPath *)indexPath
{
    if ([self brandedContactListAppearance] == nil)
        return nil;
    if (indexPath.section < 0 || indexPath.section >= (NSInteger)_sectionList.size())
        return nil;
    
    std::vector<TGUser *> const &items = _sectionList[indexPath.section]->items;
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)items.size())
        return nil;
    
    TGUser *user = items[indexPath.row];
    if (user.uid <= 0 || user.uid == TGTelegraphInstance.clientUserId || user.phoneNumber.length == 0)
        return nil;
    return user;
}

- (void)deleteContact:(TGUser *)user
{
    int64_t uid = user.uid;
    NSString *phoneNumber = user.phoneNumber;
    __weak TGContactsController *weakSelf = self;
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        if ([TGSynchronizeContactsManager instance].phonebookAccessStatus != TGPhonebookAccessStatusEnabled)
        {
            TGDispatchOnMainThread(^
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Contacts.AccessDeniedError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            });
            return;
        }
        
        static int actionId = 0;
        int nativeId = [TGDatabaseInstance() phonebookContactByPhoneId:phoneMatchHash(phoneNumber)].nativeId;
        if (nativeId != 0)
            [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/synchronizeContacts/(break%lld,%d,breakLinkLocal)", uid, actionId++] options:@{@"uid": @(uid), @"nativeId": @(nativeId)} watcher:TGTelegraphInstance];
        else
            [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/synchronizeContacts/(break%lld,%d,breakLink)", uid, actionId++] options:@{@"uid": @(uid)} watcher:TGTelegraphInstance];
        
        TGDispatchOnMainThread(^
        {
            [weakSelf removeContactRowWithUid:uid];
        });
    }];
}

- (void)removeContactRowWithUid:(int64_t)uid
{
    for (NSInteger section = 0; section < (NSInteger)_sectionList.size(); section++)
    {
        std::vector<TGUser *> &items = _sectionList[section]->items;
        for (NSInteger row = 0; row < (NSInteger)items.size(); row++)
        {
            if (items[row].uid != uid)
                continue;
            
            items.erase(items.begin() + row);
            if (items.empty())
            {
                _sectionList.erase(_sectionList.begin() + section);
                [_tableView beginUpdates];
                [_tableView deleteSections:[NSIndexSet indexSetWithIndex:section] withRowAnimation:UITableViewRowAnimationFade];
                if ([self sectionHeaderFollowsSearchBar:section] && section < (NSInteger)_sectionList.size())
                    [_tableView reloadSections:[NSIndexSet indexSetWithIndex:section + 1] withRowAnimation:UITableViewRowAnimationNone];
                [_tableView endUpdates];
            }
            else
            {
                [_tableView deleteRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:section]] withRowAnimation:UITableViewRowAnimationFade];
            }
            [self updateVisibleContactSeparators];
            return;
        }
    }
}

- (void)updateVisibleContactSeparators
{
    for (UITableViewCell *cell in _tableView.visibleCells)
    {
        if (![cell isKindOfClass:[TGContactCell class]])
            continue;
        NSIndexPath *indexPath = [_tableView indexPathForCell:cell];
        if (indexPath != nil)
            ((TGContactCell *)cell).separatorHidden = [self separatorHiddenForRowAtIndexPath:indexPath];
    }
}

- (void)addButtonPressed
{
    TGCreateContactController *createContactController = [[TGCreateContactController alloc] init];
    createContactController.delegate = self;

    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[createContactController]];
    
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)createContactControllerDidFinish:(TGCreateContactController *)__unused createContactController
{
    [self dismissViewControllerAnimated:true completion:nil];
}

+ (NSString *)downloadLink
{
    NSString *inviteText = [[NSUserDefaults standardUserDefaults] objectForKey:@"TG_inviteText"];
    if (inviteText.length > 0)
    {
        NSDataDetector *detector = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:nil];
        NSArray *matches = [detector matchesInString:inviteText options:0 range:NSMakeRange(0, inviteText.length)];
        if (matches.count > 0)
        {
            NSTextCheckingResult *result = matches.firstObject;
            return [inviteText substringWithRange:result.range];
        }
    }
    
    return TGLocalized(@"InviteText.URL");;
}

- (void)inviteInlineButtonPressed
{
    if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
    {
        NSString *body = [NSString stringWithFormat:TGLocalized(@"InviteText.SingleContact"), [TGContactsController downloadLink]];

        if (!TGShareItemsViaLegacyPasteboard(@[body]))
        {
            UIView *sourceView = nil;
            CGRect sourceRect = CGRectZero;
            if (iosMajorVersion() >= 8 && [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad)
            {
                sourceView = self.view;
                sourceRect = self.view.bounds;
                for (UITableViewCell *cell in _tableView.visibleCells)
                {
                    if ([cell isKindOfClass:[TGFlatActionCell class]] && ((TGFlatActionCell *)cell).mode == TGFlatActionCellModeShareApp)
                    {
                        sourceRect = [_tableView convertRect:cell.frame toView:self.view];
                        break;
                    }
                }
            }
            OGPlatformPresentActivityItems(self, @[body], sourceView, sourceRect, nil, UIPopoverArrowDirectionAny, nil);
        }
        
        [_tableView deselectRowAtIndexPath:[_tableView indexPathForSelectedRow] animated:true];
    }
    else
    {
        TGContactsController *contactsController = [[TGContactsController alloc] initWithContactsMode:TGContactsModeInvite | TGContactsModeModalInvite | TGContactsModeModalInviteWithBack | TGContactsModeSortByImporters];
        contactsController.presentation = self.presentation;
        contactsController.loginStyle = false;
        contactsController.customTitle = TGLocalized(@"Contacts.InviteFriends");
        contactsController.watcherHandle = _actionHandle;
        [self.navigationController pushViewController:contactsController animated:true];
    }
}

- (void)mainInviteButtonPressed
{
    TGContactsController *contactsController = [[TGContactsController alloc] initWithContactsMode:TGContactsModeInvite | TGContactsModeModalInvite];
    contactsController.presentation = self.presentation;
    contactsController.customTitle = TGLocalized(@"Contacts.InviteFriends");
    contactsController.watcherHandle = _actionHandle;
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:contactsController];
    
    if (iosMajorVersion() <= 5)
    {
        [TGViewController disableAutorotationFor:0.45];
        [contactsController view];
        [contactsController viewWillAppear:false];
        
        CGSize screenSize = [TGViewController screenSizeForInterfaceOrientation:self.interfaceOrientation];
        navigationController.view.frame = CGRectMake(0, screenSize.height, screenSize.width, screenSize.height);
        [self.navigationController.view addSubview:navigationController.view];
        
        [UIView animateWithDuration:0.45 animations:^
        {
            navigationController.view.frame = CGRectMake(0, 0, screenSize.width, screenSize.height);
        } completion:^(BOOL finished)
        {
            [navigationController.view removeFromSuperview];
            if (finished)
            {
                [contactsController viewWillDisappear:false];
                [contactsController viewDidDisappear:false];
                [self presentViewController:navigationController animated:false completion:nil];
            }
        }];
    }
    else
    {
        [self presentViewController:navigationController animated:true completion:nil];
    }
}

- (void)inviteButtonPressed
{
    if ((_contactsMode & TGContactsModeInvite) == TGContactsModeInvite)
    {
        NSMutableArray *recipients = [[NSMutableArray alloc] init];
        NSArray *selectedUsers = [self selectedContactsList];
        for (TGUser *user in selectedUsers)
        {
            if (user.phoneNumber != nil)
                [recipients addObject:[TGPhoneUtils formatPhoneUrl:user.phoneNumber]];
        }
        
        if (recipients.count == 0)
            return;
        
        if (OGPlatformCanSendTextMessage())
        {
            void (^block)(void) = ^
            {
                NSString *url = [TGContactsController downloadLink];
                NSString *body = [NSString stringWithFormat:TGLocalized(@"InviteText.SingleContact"), url];
                if (selectedUsers.count == 1)
                {
                    TGUser *user = selectedUsers.firstObject;
                    int importers = [user.customProperties[@"importers"] intValue];
                    
                    if (importers > 1)
                    {
                        NSString *formatPrefix = [TGStringUtils integerValueFormat:@"InviteText.ContactsCount_" value:importers];
                        NSString *plus = @"";
                        if (importers >= 1000)
                            plus = @"+";
                        
                        body = [[NSString alloc] initWithFormat:TGLocalized(formatPrefix), [[NSString alloc] initWithFormat:@"%d%@", importers, plus], url];
                    }
                    else
                    {
                        body = [NSString stringWithFormat:TGLocalized(@"InviteText.SingleContact"), url];
                    }
                }

                _messageComposer = OGPlatformCreateTextMessageComposer(self, recipients, body);
                if (_messageComposer != nil)
                {
                    [self presentViewController:_messageComposer animated:true completion:nil];
                    [[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleBlackOpaque];
                }
                else
                {
                    OGPlatformOpenTextMessage(recipients);
                }
            };
            
            if (recipients.count <= 100)
            {
                block();
            }
            else
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Invite.LargeRecipientsCountWarning") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:^(__unused bool okButtonPressed)
                {
                    block();
                }];
            }
        }
    }
}

- (void)messageComposeViewController:(id)__unused controller didFinishWithResult:(NSInteger)result
{
    _messageComposer = nil;
    
    bool dismiss = result == OGPlatformMessageComposeResultSent && (_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite && (_contactsMode & TGContactsModeModalInviteWithBack) != TGContactsModeModalInviteWithBack;
    
    if (!dismiss)
        [self dismissViewControllerAnimated:true completion:nil];
    
    if (result == OGPlatformMessageComposeResultFailed)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Contacts.FailedToSendInvitesMessage") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    }
    else if (result == OGPlatformMessageComposeResultSent)
    {
        if ((_contactsMode & TGContactsModeModalInviteWithBack) == TGContactsModeModalInviteWithBack)
        {
            [self.navigationController popViewControllerAnimated:false];
        }
        else if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
        {
            [self doneButtonPressed];
        }
        else
        {
            [self clearUsersSelection];       
        }
    }
}

- (void)doneButtonPressed
{
    if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite || (_contactsMode & TGContactsModeSelectModal) == TGContactsModeSelectModal)
    {
        id<ASWatcher> watcher = _watcherHandle.delegate;
        if (watcher != nil && [watcher respondsToSelector:@selector(actionStageActionRequested:options:)])
            [watcher actionStageActionRequested:@"dismissModalContacts" options:nil];
    }
    else
    {
        [UIView setAnimationsEnabled:false];
        [self clearUsersSelection];
        [UIView setAnimationsEnabled:true];
    }
}

- (void)modalInviteBackButtonPressed
{
    [self.navigationController popViewControllerAnimated:true];
}

#pragma mark - Data logic

- (NSArray *)generateIndices:(const std::vector<std::tr1::shared_ptr<TGContactListSection> > &)sections
{
    NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity:sections.size()];
    
    bool brandedMainContacts = [TGPresentation brandedIOS6Style] && (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts;
    if ((_contactsMode & TGContactsModeSearchDisabled) != TGContactsModeSearchDisabled && !brandedMainContacts)
        [result addObject:UITableViewIndexSearch];
    
    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::const_iterator it = sections.begin(); it != sections.end(); it++)
    {
        if (it->get()->letter != nil)
            [result addObject:it->get()->letter];
    }
    
    return [NSArray arrayWithArray:result];
}

- (void)actionStageActionRequested:(NSString *)action options:(NSDictionary *)options
{
    if ([action isEqualToString:@"/contactlist/toggleItem"])
    {
        int64_t itemId = [[options objectForKey:@"itemId"] longLongValue];
        bool selected = [[options objectForKey:@"selected"] boolValue];
        
        if ([_disabledUsers containsObject:@(itemId)]) {
            return;
        }
        
        if (_usersSelectedLimit > 0 && !selected && [self selectedContactsCount] >= _usersSelectedLimit)
        {
            [(TGContactCell *)options[@"cell"] updateFlags:selected force:true];
            
            if (self.usersSelectedLimitAlert != nil) {
                [TGCustomAlertView presentAlertWithTitle:nil message:self.usersSelectedLimitAlert cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            }
            
            return;
        }
        
        TGUser *user = [self findUser:itemId];
        if (user != nil)
        {
            [self setUsersSelected:[NSArray arrayWithObject:user] selected:[NSArray arrayWithObject:[NSNumber numberWithBool:!selected]] callback:true updateSearchTable:true];
            
            if (!selected && (_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
            {
                [_tokenFieldView clearText];
            }
#if ONEGRAM_MATERIAL
            if (!selected && _materialQuery.length != 0)
                [_materialView clearSearch];
#endif
        }
        
        if (!selected && _searchMixin != nil && _searchMixin.isActive)
            [_searchMixin setIsActive:false animated:true];
    }
    else if ([action isEqualToString:@"contactCellAction"])
    {
        int64_t itemId = [[options objectForKey:@"itemId"] longLongValue];
        
        for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator section = _sectionList.begin(); section != _sectionList.end(); section++)
        {
            for (std::vector<TGUser *>::iterator item = (*section)->items.begin(); item != (*section)->items.end(); item++)
            {
                if ((*item).uid == itemId)
                {
                    [self contactActionButtonPressed:(*item)];
                    break;
                }
            }
        }
    }
    else if ([action isEqualToString:@"dismissModalContacts"])
    {
        [self dismissViewControllerAnimated:true completion:nil];
    }
    else if ([action isEqualToString:@"createContactCompleted"])
    {
        [self dismissViewControllerAnimated:true completion:nil];
    }
}

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)resource arguments:(id)__unused arguments
{
    if ([path isEqualToString:@"/tg/phonebookAccessStatus"])
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [self updatePhonebookAccess];
        });
    }
    else if ([path isEqualToString:@"/tg/contactlist"])
    {
        [self actorCompleted:ASStatusSuccess path:@"/tg/contactlist/(contacts)" result:resource];
    }
    else if ([path isEqualToString:@"/tg/phonebook"])
    {
        [self actorCompleted:ASStatusSuccess path:@"/tg/contactlist/(phonebook)" result:resource];
    }
    else if ([path isEqualToString:@"/as/updateRelativeTimestamps"])
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [self updateRelativeTimestamps];
        });
    }
    else if ([path isEqualToString:@"/tg/userdatachanges"] || [path isEqualToString:@"/tg/userpresencechanges"])
    {
        NSArray *users = ((SGraphObjectNode *)resource).object;
        std::tr1::shared_ptr<std::map<int64_t, int> > changedUidToIndex(new std::map<int64_t, int>());
        int index = -1;
        for (TGUser *user in users)
        {
            index++;
            changedUidToIndex->insert(std::pair<int64_t, int>(user.uid, index));
        }
        
        bool sortedByLastSeen = (_contactsMode & TGContactsModeSortByLastSeen) != 0;
        bool changedContactOrder = false;
        
        NSMutableArray *newContactList = nil;
        index = -1;
        for (TGUser *user in _currentContactList)
        {
            index++;
            
            std::map<int64_t, int>::iterator it = changedUidToIndex->find(user.uid);
            if (it != changedUidToIndex->end())
            {
                if (newContactList == nil)
                    newContactList = [[NSMutableArray alloc] initWithArray:_currentContactList];
                
                [newContactList replaceObjectAtIndex:index withObject:[users objectAtIndex:it->second]];
                
                TGUser *changedUser = users[it->second];
                if (sortedByLastSeen && (user.presence.lastSeen != changedUser.presence.lastSeen || user.presence.online != changedUser.presence.online))
                    changedContactOrder = true;
                else if (!TGStringCompare(user.firstName, changedUser.firstName) || !TGStringCompare(user.lastName, changedUser.lastName))
                    changedContactOrder = true;
            }
        }
        if (newContactList != nil)
            _currentContactList = newContactList;
        
        dispatch_async(dispatch_get_main_queue(), ^
        {
            bool updateVisibleContacts = !changedContactOrder;
            if (changedContactOrder)
            {
                if (!self.isViewLoaded || self.view.window == nil)
                    _updateContactListOnShow = true;
                else if (_tableView.isDragging || _tableView.isDecelerating)
                {
                    _updateContactListAfterScrolling = true;
                    updateVisibleContacts = true;
                }
                else
                    [self scheduleContactListUpdate];
            }
            
            if (updateVisibleContacts)
            {
                int sectionIndex = -1;
                for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator section = _sectionList.begin(); section != _sectionList.end(); section++)
                {
                    sectionIndex++;
                    
                    int itemIndex = -1;
                    for (std::vector<TGUser *>::iterator item = (*section)->items.begin(); item != (*section)->items.end(); item++)
                    {
                        itemIndex++;
                        
                        std::map<int64_t, int>::iterator it = changedUidToIndex->find((*item).uid);
                        if (it != changedUidToIndex->end())
                        {
                            TGUser *user = [users objectAtIndex:it->second];
                           *item = user;
                            
                            UITableViewCell *cell = [_tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:itemIndex inSection:sectionIndex]];
                            if (cell != nil && [cell isKindOfClass:[TGContactCell class]])
                            {
                                TGContactCell *contactCell = (TGContactCell *)cell;
                                
                                adjustCellForUser(contactCell, user, _currentSortOrder, true, _selectedUsers, (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts, _disabledUserIds.find(user.uid) != _disabledUserIds.end(), false, false, nil, self.presentation);
                            }
                        }
                    }
                }
            }
            
            if (_localSearchResults.count != 0)
            {
                NSMutableArray *newSearchResults = nil;
                
                int count = (int)_localSearchResults.count;
                for (int i = 0; i < count; i++)
                {
                    TGUser *user = [_localSearchResults objectAtIndex:i];
                    if (user.uid < 0)
                        continue;
                    
                    std::map<int64_t, int>::iterator it = changedUidToIndex->find(user.uid);
                    if (it != changedUidToIndex->end())
                    {
                        if (newSearchResults == nil)
                            newSearchResults = [[NSMutableArray alloc] initWithArray:_localSearchResults];
                        
                        TGUser *newUser = [users objectAtIndex:it->second];
                        [newSearchResults replaceObjectAtIndex:i withObject:newUser];
                        id cell = [_searchMixin.searchResultsTableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]];
                        if ([cell isKindOfClass:[TGContactCell class]])
                        {
                            adjustCellForUser(cell, newUser, _currentSortOrder, true, _selectedUsers, false, _disabledUserIds.find(user.uid) != _disabledUserIds.end(), false, false, nil, self.presentation);
                        }
                    }
                }
                
                if (newSearchResults != nil)
                   _localSearchResults = newSearchResults;
            }
            
            [self scheduleMaterialContentUpdate];
        });
    }
}

- (void)scheduleContactListUpdate
{
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        if (_updateContactListSheduled)
            return;
        
        _updateContactListSheduled = true;
        dispatch_async([ActionStageInstance() globalStageDispatchQueue], ^
        {
            _updateContactListSheduled = false;
            
            [self updateContactList];
        });
    }];
}

- (void)updateContactListAfterScrollingIfNeeded
{
    if (!_updateContactListAfterScrolling)
        return;
    
    _updateContactListAfterScrolling = false;
    [self scheduleContactListUpdate];
}

- (void)actorCompleted:(int)resultCode path:(NSString *)path result:(id)result
{
    if ([path isEqualToString:@"/tg/contactlist/(contacts)"])
    {
        if (resultCode == 0)
        {
            NSDictionary *resultDict = ((SGraphObjectNode *)result).object;
            int version = [[resultDict objectForKey:@"version"] intValue];
            if (version <= _contactListVersion)
                return;
            
            _contactListVersion = version;
            _currentContactList = [resultDict objectForKey:@"contacts"];
            _currentInviteesList = [resultDict objectForKey:@"invitees"];

            if (OGPlatformUsesConstrainedBackgroundExecution() && (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts && _currentContactList.count == 0 && !_requestedRemoteContactsFallback)
            {
                _requestedRemoteContactsFallback = true;
                [ActionStageInstance() requestActor:@"/tg/synchronizeContacts/(loadRemote)" options:@{@"forceFull": @true} watcher:self];
            }
            
            [self scheduleContactListUpdate];
        }
    }
    else if ([path isEqualToString:@"/tg/contactlist/(phonebook)"])
    {
        if (resultCode == 0)
        {
            NSDictionary *resultDict = ((SGraphObjectNode *)result).object;
            int version = [[resultDict objectForKey:@"version"] intValue];
            if (version <= _phonebookVersion)
                return;
            
            _phonebookVersion = version;
            _currentAddressBook = [resultDict objectForKey:@"phonebook"];
            
            [self scheduleContactListUpdate];
        }
    }
    else if ([path isEqualToString:@"/tg/synchronizeContacts/(loadRemote)"])
    {
        _requestedRemoteContactsFallback = false;
    }
    else if ([path isEqualToString:_currentSearchPath])
    {
        _currentSearchPath = nil;
        
        TGDispatchOnMainThread(^
        {
            _searchBar.showActivity = false;
            [self materialSearchCompleted];
        });
    }
}

- (void)actorMessageReceived:(NSString *)path messageType:(NSString *)messageType message:(id)message
{
    if ([path isEqualToString:_currentSearchPath])
    {
        if ([messageType isEqualToString:@"localResults"])
        {
            NSArray *users = [message objectForKey:@"users"];
            
            dispatch_async(dispatch_get_main_queue(), ^
            {
                _localSearchResults = users;
                
                if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
                {
                    [_searchTableView reloadData];
                }
                else
                {
                    [_searchMixin reloadSearchResults];
                    [_searchMixin setSearchResultsTableViewHidden:false];
                }
                [self updateMaterialContent];
            });
        }
        else if ([messageType isEqualToString:@"globalResults"])
        {
            NSArray *users = [message objectForKey:@"users"];
            if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose) {
                if ((_contactsMode & TGContactsModeSearchGlobal) != TGContactsModeSearchGlobal) {
                    users = @[];
                }
            }
            
            if ((_contactsMode & TGContactsModeShare) == TGContactsModeShare) {
                users = @[];
            }
            
            dispatch_async(dispatch_get_main_queue(), ^
            {
                NSMutableArray *filteredGlobalSearchResults = [[NSMutableArray alloc] init];
                for (TGUser *user in users)
                {
                    bool match = true;
                    
                    if (match && (_contactsMode & TGContactsModeIgnorePrivateBots))
                    {
                        match = user.botKind != TGBotKindPrivate;
                    }
                    
                    if (match && _ignoreBots) {
                        match = user.kind == TGUserKindGeneric;
                    }
                    
                    if (match)
                        [filteredGlobalSearchResults addObject:user];
                }
                
                _globalSearchResults = filteredGlobalSearchResults;
                
                if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
                {
                    [_searchTableView reloadData];
                }
                else
                {
                    [_searchMixin reloadSearchResults];
                    [_searchMixin setSearchResultsTableViewHidden:false];
                }
                [self updateMaterialContent];
            });
        }
    }
}

- (bool)forceLoadPhonebook
{
    return (_contactsMode & TGContactsModePhonebook) != 0 && (_contactsMode & TGContactsModeRegistered) == 0;
}

- (bool)displaysIndices
{
    return ((_contactsMode & TGContactsModeCalls) == TGContactsModeCalls) || ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose) || ((_contactsMode & TGContactsModeCreateGroupOption) == TGContactsModeCreateGroupOption) || (_contactsMode & TGContactsModeCombineSections) || [self brandedContactListAppearance].showsSectionIndex;
}

- (void)updateContactList
{
    
    bool brandedMainContacts = [TGPresentation brandedIOS6Style] && (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts;
    int sortOrder = [[TGSynchronizeContactsManager instance] sortOrder];
    
    NSCharacterSet *characterSet = [NSCharacterSet alphanumericCharacterSet];
    NSCharacterSet *symbolCharacterSet = [NSCharacterSet symbolCharacterSet];
    
    NSArray *contactList = _currentContactList;
    NSArray *addressBook = _currentAddressBook;
    
    if (addressBook == nil)
        addressBook = [TGDatabaseInstance() loadPhonebookContacts:[self forceLoadPhonebook]];
    
    std::map<int, NSString *> phoneIdToLabel;
    
    for (TGPhonebookContact *phonebookContact in addressBook)
    {
        if (phonebookContact.phoneNumbers.count > 1)
        {
            for (TGPhoneNumber *phoneNumber in phonebookContact.phoneNumbers)
            {
                phoneIdToLabel.insert(std::pair<int, NSString *>(phoneNumber.phoneId, phoneNumber.label));
            }
        }
    }
    
    std::map<unichar, unichar> uppercaseMap;
    
    std::vector<std::tr1::shared_ptr<TGContactListSection> > newSectionListAll;
    std::vector<std::tr1::shared_ptr<TGContactListSection> > newSectionListTelegraph;
    
    int64_t clientUserId = TGTelegraphInstance.clientUserId;
    
    std::set<int> remoteContactIds;
    
    if ((_contactsMode & TGContactsModeModalInvite) != TGContactsModeModalInvite)
    {
        for (TGUser *rawUser in contactList)
        {
            TGUser *user = nil;
            std::map<int, NSString *>::iterator it = phoneIdToLabel.find(rawUser.contactId);
            if (it != phoneIdToLabel.end())
            {
                user = [rawUser copy];
                NSString *label = it->second;
                NSString *key = @"label";
                if (label != nil)
                    user.customProperties = [[NSDictionary alloc] initWithObjects:&label forKeys:&key count:1];
            }
            else
                user = rawUser;
            
            int64_t uid = user.uid;
            
            if (user.contactId)
                remoteContactIds.insert(user.contactId);
            
            if (uid == clientUserId && !(_contactsMode & TGContactsModeShowSelf))
                continue;
            
            if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite && uid > 0)
                continue;
            
            unichar sectionLetter = '#';
            if (sortOrder & TGContactListSortOrderFirst)
            {
                if (user.firstName.length != 0)
                    sectionLetter = [user.firstName characterAtIndex:0];
                else if (user.lastName.length != 0)
                    sectionLetter = [user.lastName characterAtIndex:0];
                else
                    sectionLetter = '#';
            }
            else
            {
                if (user.lastName.length != 0)
                    sectionLetter = [user.lastName characterAtIndex:0];
                else if (user.firstName.length != 0)
                    sectionLetter = [user.firstName characterAtIndex:0];
                else
                    sectionLetter = '#';
            }
            
            if (sectionLetter != '#' && ((sectionLetter >= '0' && sectionLetter <= '9') || [symbolCharacterSet characterIsMember:sectionLetter] || ![characterSet characterIsMember:sectionLetter]))
                sectionLetter = '#';
            
            std::map<unichar, unichar>::iterator uppercaseIt = uppercaseMap.find(sectionLetter);
            if (uppercaseIt == uppercaseMap.end())
            {
                unichar uppercaseLetter = [[[[NSString alloc] initWithCharacters:&sectionLetter length:1] uppercaseString] characterAtIndex:0];
                uppercaseMap.insert(std::pair<unichar, unichar>(sectionLetter, uppercaseLetter));
                sectionLetter = uppercaseLetter;
            }
            else
                sectionLetter = uppercaseIt->second;
            
            bool found = false;
            for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = newSectionListTelegraph.begin(); it != newSectionListTelegraph.end(); it++)
            {
                if (!(_contactsMode & TGContactsModePhonebook) || (_contactsMode & TGContactsModeCombineSections) || brandedMainContacts)
                {
                    if (it->get()->sortLetter == sectionLetter)
                    {
                        it->get()->addItem(user);
                        
                        found = true;
                        break;
                    }
                }
                else
                {
                    it->get()->addItem(user);
                    
                    found = true;
                    break;
                }
            }
            
            if (!found)
            {
                std::tr1::shared_ptr<TGContactListSection> newSection(new TGContactListSection());
                newSection->addItem(user);
                newSection->setSortLetter(sectionLetter);
                newSectionListTelegraph.push_back(newSection);
            }
        }
    }

    if (_contactsMode & TGContactsModePhonebook)
    {
        bool modalInvite = false;
        
        if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
        {
            modalInvite = true;
            for (TGUser *user in [TGDatabaseInstance() loadContactUsers])
            {
                int contactId = user.contactId;
                if (contactId != 0)
                    remoteContactIds.insert(contactId);
            }
        }
        
        if (modalInvite)
        {
            for (TGPhonebookContact *phonebookContact in addressBook)
            {
                int phonesCount = (int)phonebookContact.phoneNumbers.count;
                bool foundInRemoteContacts = false;
                for (TGPhoneNumber *phoneNumber in phonebookContact.phoneNumbers)
                {
                    if (remoteContactIds.find(phoneNumber.phoneId) != remoteContactIds.end())
                    {
                        foundInRemoteContacts = true;
                        break;
                    }
                    
                    TGUser *phonebookUser = [[TGUser alloc] init];
                    phonebookUser.firstName = phonebookContact.firstName;
                    phonebookUser.lastName = phonebookContact.lastName;
                    phonebookUser.uid = -ABS(phoneNumber.phoneId);
                    remoteContactIds.insert(phoneNumber.phoneId);
                    phonebookUser.phoneNumber = phoneNumber.number;
                    phonebookUser.phoneNumberHash = phoneNumber.phoneId;
                    NSString *label = phoneNumber.label;
                    if (phonesCount != 0)
                    {
                        if (label == nil)
                            label = TGLocalized(@"UserInfo.GenericPhoneLabel");
                        
                        NSString *localizedNumber = [phoneNumber.number stringByReplacingOccurrencesOfString:@"+" withString:@""];
                        bool hasPlus = localizedNumber.length != phoneNumber.number.length;
                        
                        int importers = [_currentInviteesList[@(phonebookUser.phoneNumberHash)] intValue];
                        
                        phonebookUser.customProperties = [[NSDictionary alloc] initWithObjectsAndKeys:[[NSString alloc] initWithFormat:@"%@  %s%@%s", label, hasPlus && !TGIsArabic() ? "+" : "", [TGStringUtils stringWithLocalizedNumberCharacters:localizedNumber], hasPlus && TGIsArabic() ? "+" : ""], @"label", @(importers), @"importers", nil];
                    }
                    
                    unichar sectionLetter = '#';
                    if (sortOrder & TGContactListSortOrderFirst)
                    {
                        if (phonebookContact.firstName.length != 0)
                            sectionLetter = [phonebookContact.firstName characterAtIndex:0];
                        else if (phonebookUser.lastName.length != 0)
                            sectionLetter = [phonebookContact.lastName characterAtIndex:0];
                        else
                            sectionLetter = '#';
                    }
                    else
                    {
                        if (phonebookContact.lastName.length != 0)
                            sectionLetter = [phonebookContact.lastName characterAtIndex:0];
                        else if (phonebookContact.firstName.length != 0)
                            sectionLetter = [phonebookContact.firstName characterAtIndex:0];
                        else
                            sectionLetter = '#';
                    }
                    
                    if (sectionLetter != '#' && ((sectionLetter >= '0' && sectionLetter <= '9') || [symbolCharacterSet characterIsMember:sectionLetter] || ![characterSet characterIsMember:sectionLetter]))
                        sectionLetter = '#';
                    
                    if (_currentInviteesList.count > 0)
                        sectionLetter = '#';
                    
                    std::map<unichar, unichar>::iterator uppercaseIt = uppercaseMap.find(sectionLetter);
                    if (uppercaseIt == uppercaseMap.end())
                    {
                        unichar uppercaseLetter = [[[[NSString alloc] initWithCharacters:&sectionLetter length:1] uppercaseString] characterAtIndex:0];
                        uppercaseMap.insert(std::pair<unichar, unichar>(sectionLetter, uppercaseLetter));
                        sectionLetter = uppercaseLetter;
                    }
                    else
                        sectionLetter = uppercaseIt->second;
                    
                    if ((_contactsMode & TGContactsModeCombineSections) || brandedMainContacts)
                    {
                        bool found = false;
                        for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = newSectionListTelegraph.begin(); it != newSectionListTelegraph.end(); it++)
                        {
                            if (it->get()->sortLetter == sectionLetter)
                            {
                                it->get()->addItem(phonebookUser);
                                
                                found = true;
                                break;
                            }
                        }
                        
                        if (!found)
                        {
                            std::tr1::shared_ptr<TGContactListSection> newSection(new TGContactListSection());
                            newSection->addItem(phonebookUser);
                            newSection->setSortLetter(sectionLetter);
                            newSectionListTelegraph.push_back(newSection);
                        }
                    }
                    else
                    {
                        bool found = false;
                        for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = newSectionListAll.begin(); it != newSectionListAll.end(); it++)
                        {
                            if (it->get()->sortLetter == sectionLetter)
                            {
                                it->get()->addItem(phonebookUser);
                                
                                found = true;
                                break;
                            }
                        }
                        
                        if (!found)
                        {
                            std::tr1::shared_ptr<TGContactListSection> newSection(new TGContactListSection());
                            newSection->addItem(phonebookUser);
                            newSection->setSortLetter(sectionLetter);
                            newSectionListAll.push_back(newSection);
                            
                            if (_currentInviteesList.count > 0)
                                newSection->letter = TGLocalized(@"Contacts.TopSection");
                        }
                    }
                }
                
                if (foundInRemoteContacts)
                    continue;
            }
        }
        else
        {
            for (TGPhonebookContact *phonebookContact in addressBook)
            {
                if (phonebookContact.phoneNumbers.count == 0)
                    continue;
                
                TGUser *phonebookUser = nil;

                bool foundInRemoteContacts = false;
                for (TGPhoneNumber *phoneNumber in phonebookContact.phoneNumbers)
                {
                    if (remoteContactIds.find(phoneNumber.phoneId) != remoteContactIds.end())
                    {
                        foundInRemoteContacts = true;
                        break;
                    }
                }
                
                if (foundInRemoteContacts)
                    continue;
                
                phonebookUser = [[TGUser alloc] init];
                phonebookUser.firstName = phonebookContact.firstName;
                phonebookUser.lastName = phonebookContact.lastName;
                phonebookUser.uid = -ABS(phonebookContact.nativeId);
                
                unichar sectionLetter = '#';
                if (sortOrder & TGContactListSortOrderFirst)
                {
                    if (phonebookContact.firstName.length != 0)
                        sectionLetter = [phonebookContact.firstName characterAtIndex:0];
                    else if (phonebookContact.lastName.length != 0)
                        sectionLetter = [phonebookContact.lastName characterAtIndex:0];
                    else
                        sectionLetter = '#';
                }
                else
                {
                    if (phonebookContact.lastName.length != 0)
                        sectionLetter = [phonebookContact.lastName characterAtIndex:0];
                    else if (phonebookContact.firstName.length != 0)
                        sectionLetter = [phonebookContact.firstName characterAtIndex:0];
                    else
                        sectionLetter = '#';
                }
                
                if (sectionLetter != '#' && ((sectionLetter >= '0' && sectionLetter <= '9') || [symbolCharacterSet characterIsMember:sectionLetter] || ![characterSet characterIsMember:sectionLetter]))
                    sectionLetter = '#';
                
                std::map<unichar, unichar>::iterator uppercaseIt = uppercaseMap.find(sectionLetter);
                if (uppercaseIt == uppercaseMap.end())
                {
                    unichar uppercaseLetter = [[[[NSString alloc] initWithCharacters:&sectionLetter length:1] uppercaseString] characterAtIndex:0];
                    uppercaseMap.insert(std::pair<unichar, unichar>(sectionLetter, uppercaseLetter));
                    sectionLetter = uppercaseLetter;
                }
                else
                    sectionLetter = uppercaseIt->second;
                
                if ((_contactsMode & TGContactsModeCombineSections) || brandedMainContacts)
                {
                    bool found = false;
                    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = newSectionListTelegraph.begin(); it != newSectionListTelegraph.end(); it++)
                    {
                        if (it->get()->sortLetter == sectionLetter)
                        {
                            it->get()->addItem(phonebookUser);
                            
                            found = true;
                            break;
                        }
                    }
                    
                    if (!found)
                    {
                        std::tr1::shared_ptr<TGContactListSection> newSection(new TGContactListSection());
                        newSection->addItem(phonebookUser);
                        newSection->setSortLetter(sectionLetter);
                        newSectionListTelegraph.push_back(newSection);
                    }
                }
                else
                {
                    bool found = false;
                    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = newSectionListAll.begin(); it != newSectionListAll.end(); it++)
                    {
                        if (it->get()->sortLetter == sectionLetter)
                        {
                            it->get()->addItem(phonebookUser);
                            
                            found = true;
                            break;
                        }
                    }
                    
                    if (!found)
                    {
                        std::tr1::shared_ptr<TGContactListSection> newSection(new TGContactListSection());
                        newSection->addItem(phonebookUser);
                        newSection->setSortLetter(sectionLetter);
                        newSectionListAll.push_back(newSection);
                    }
                }
            }
        }
    }

    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = newSectionListAll.begin(); it != newSectionListAll.end(); it++)
    {
        if (_contactsMode & TGContactsModeSortByImporters && _currentInviteesList.count > 0)
            it->get()->sortByImporters();
        else if (sortOrder & TGContactListSortOrderFirst)
            it->get()->sortByFirstName();
        else
            it->get()->sortByLastName();
    }
    
    for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = newSectionListTelegraph.begin(); it != newSectionListTelegraph.end(); it++)
    {
        if (_contactsMode & TGContactsModeSortByLastSeen)
            it->get()->sortByLastSeen();
        else if (sortOrder & TGContactListSortOrderFirst)
            it->get()->sortByFirstName();
        else
            it->get()->sortByLastName();
    }
    
    if (newSectionListTelegraph.size() == 1 || (((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts) && ![TGPresentation brandedIOS6Style]))
    {
        if (newSectionListTelegraph.size() > 0)
            newSectionListTelegraph[0]->letter = nil;
    }
    
    std::sort(newSectionListAll.begin(), newSectionListAll.end(), TGContactListSectionComparator);
    std::sort(newSectionListTelegraph.begin(), newSectionListTelegraph.end(), TGContactListSectionComparator);
    
    if (_contactsMode & TGContactsModeManualFirstSection)
    {
        std::tr1::shared_ptr<TGContactListSection> serviceSection(new TGContactListSection());
        newSectionListTelegraph.insert(newSectionListTelegraph.begin(), serviceSection);
    }
    else if ((((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts) && ![TGPresentation brandedIOS6Style]) || ((_contactsMode & TGContactsModeCreateGroupOption) == TGContactsModeCreateGroupOption) || ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite))
    {
            std::tr1::shared_ptr<TGContactListSection> serviceSection(new TGContactListSection());
        
            if (!TGAppDelegateInstance.contactsInhibitSync || ((_contactsMode & TGContactsModeCreateGroupOption) == TGContactsModeCreateGroupOption))
            {
                TGUser *serviceUser = [[TGUser alloc] init];
                serviceUser.uid = TGContactListActionItemUid;
                serviceSection->addItem(serviceUser);
            }
        
            if ((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts && ![TGPresentation classicTelegramStyle]) {
                serviceSection->letter = TGLocalized(@"Contacts.TopSection");
            }
            newSectionListTelegraph.insert(newSectionListTelegraph.begin(), serviceSection);
            
            {
                if ((_contactsMode & TGContactsModeMainContacts) != TGContactsModeMainContacts && (_contactsMode & TGContactsModeModalInvite) != TGContactsModeModalInvite) {
                    TGUser *serviceUser1 = [[TGUser alloc] init];
                    serviceUser1.uid = TGContactListEncryptionItemUid;
                    serviceSection->addItem(serviceUser1);
                }
                
                if ((_contactsMode & TGContactsModeCreateGroupOption) == TGContactsModeCreateGroupOption) {
                    TGUser *serviceUser2 = [[TGUser alloc] init];
                    serviceUser2.uid = TGContactListChannelsItemUid;
                    serviceSection->addItem(serviceUser2);
                }
            }
    }
    
    newSectionListTelegraph.insert(newSectionListTelegraph.end(), newSectionListAll.begin(), newSectionListAll.end());
    
    TGContactListSectionListHolder *holder = [[TGContactListSectionListHolder alloc] init];
    holder.sectionList = newSectionListTelegraph;
    
    NSArray *newIndices = [self displaysIndices] ? [self generateIndices:newSectionListTelegraph] : nil;
    
    _selfUser = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
    
    dispatch_block_t mainThreadBlock =^
    {
        int64_t selectedUid = 0;
        if (self.isViewLoaded)
        {
            if ([_tableView indexPathForSelectedRow] != nil)
            {
                NSIndexPath *indexPath = [_tableView indexPathForSelectedRow];
                if (indexPath.section < (int)_sectionList.size() && indexPath.row < (int)_sectionList[indexPath.section]->items.size())
                {
                    TGUser *user = _sectionList[indexPath.section]->items.at(indexPath.row);
                    selectedUid = user.uid;
                }
            }
        }
        
        _currentSortOrder = sortOrder;
        
        _sectionList = holder.sectionList;
        
        if (brandedMainContacts ? newIndices.count > 1 : newIndices.count > 10)
            _sectionIndices = newIndices;
        else
            _sectionIndices = nil;
        
        _materialListReady = true;
        
        if (self.isViewLoaded)
        {
            [_tableView reloadData];
            [self updateMaterialContent];
            
            if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite) {
                [self updateSelectionInterface];
            }
            
            if (selectedUid != 0)
            {
                int sectionIndex = -1;
                for (std::vector<std::tr1::shared_ptr<TGContactListSection> >::iterator it = _sectionList.begin(); it != _sectionList.end(); it++)
                {
                    sectionIndex++;
                    bool found = false;
                    
                    int itemIndex = -1;
                    for (std::vector<TGUser *>::iterator userIt = (*it)->items.begin(); userIt != (*it)->items.end(); userIt++)
                    {
                        itemIndex++;
                        
                        if ((*userIt).uid == selectedUid)
                        {
                            [_tableView selectRowAtIndexPath:[NSIndexPath indexPathForRow:itemIndex inSection:sectionIndex] animated:false scrollPosition:UITableViewScrollPositionNone];
                            
                            found = true;
                            break;
                        }
                    }
                    
                    if (found)
                        break;
                }
            }
            
            [_tableView layoutSubviews];
            
            if (_searchMixin.isActive)
                [self _setIndexViewHidden:true animated:false];
        }
        
    };
    
    if ([NSThread isMainThread])
        mainThreadBlock();
    else
        dispatch_async(dispatch_get_main_queue(), mainThreadBlock);
}

#pragma mark - Material

- (bool)createMaterialViewIfAvailable
{
#if ONEGRAM_MATERIAL
    if (![TGMaterialListView available])
        return false;
    
    _materialView = [[TGMaterialListView alloc] initWithController:self];
    _materialView.searchPlaceholder = [self materialSearchPlaceholder];
    __weak TGContactsController *weakSelf = self;
    _materialView.queryChanged = ^(NSString *query)
    {
        [weakSelf materialQueryChanged:query];
    };
    _materialView.actionHandler = ^(NSString *action, NSString *key, __unused NSDictionary *payload)
    {
        if ([action isEqualToString:@"select"])
            [weakSelf materialRowSelected:key];
    };
    _materialView.chipRemoved = ^(NSString *key)
    {
        [weakSelf materialChipRemoved:key];
    };
    _materialView.bottomActionPressed = ^
    {
        [weakSelf inviteButtonPressed];
    };
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
    
    if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
        [self updateSelectionInterface];
    [self updateMaterialContent];
    [self updateMaterialSelection];
    return true;
#else
    return false;
#endif
}

- (void)materialSearchCompleted
{
    _materialSearching = false;
    [self updateMaterialContent];
}

- (void)scheduleMaterialContentUpdate
{
    if (_materialView == nil || _materialUpdateScheduled)
        return;
    _materialUpdateScheduled = true;
    __weak TGContactsController *weakSelf = self;
    TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
    {
        __strong TGContactsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_materialUpdateScheduled = false;
        [strongSelf updateMaterialContent];
    });
}

- (void)updateMaterialContent
{
#if ONEGRAM_MATERIAL
    if (_materialView == nil)
        return;
    
    if ([TGSynchronizeContactsManager instance].phonebookAccessStatus == TGPhonebookAccessStatusDisabled)
    {
        NSString *rawModel = [[[UIDevice currentDevice] model] lowercaseString];
        NSString *model = [rawModel rangeOfString:@"ipod"].location != NSNotFound ? @"iPod" : ([rawModel rangeOfString:@"ipad"].location != NSNotFound ? @"iPad" : @"iPhone");
        _materialView.searchPlaceholder = nil;
        _materialView.emptyIcon = @"contacts";
        _materialView.emptyText = TGLocalized(@"Contacts.AccessDeniedError");
        _materialView.emptyComment = [[NSString alloc] initWithFormat:TGLocalized(@"Contacts.AccessDeniedHelpPortrait"), model];
        _materialView.loading = false;
        _materialUsers = nil;
        _materialView.rows = @[];
        return;
    }
    
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    NSMutableDictionary *users = [[NSMutableDictionary alloc] init];
    bool searching = _materialQuery.length != 0;
    if (searching)
    {
        [self appendMaterialUsers:_localSearchResults title:TGLocalized(@"Contacts.Title") key:@"local" globalSearch:false rows:rows users:users];
        [self appendMaterialUsers:_globalSearchResults title:TGLocalized(@"Contacts.GlobalSearch") key:@"global" globalSearch:true rows:rows users:users];
        if ((_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts && [self searchQueryIsPhoneNumber])
        {
            [rows addObject:[self materialHeaderWithTitle:TGLocalized(@"Contacts.PhoneNumber") key:@"phoneHeader" first:rows.count == 0]];
            [rows addObject:@{
                TGMaterialFormRowKey: @"phone",
                @"title": [[NSString alloc] initWithFormat:TGLocalized(@"Contacts.AddPhoneNumber"), [TGPhoneUtils formatPhone:[TGPhoneUtils cleanPhone:_uiSearchString] forceInternational:true]],
                @"icon": @"person_add",
                @"tone": @"accent"
            }];
        }
    }
    else
        [self appendMaterialSectionsToRows:rows users:users];
    
    _materialUsers = users;
    _materialView.searchPlaceholder = [self materialSearchPlaceholder];
    _materialView.fastScroll = !searching && _sectionIndices != nil;
    _materialView.loading = searching ? _materialSearching : !_materialListReady;
    _materialView.emptyIcon = searching ? @"search" : @"contacts";
    _materialView.emptyText = searching ? TGLocalized(@"Conversation.SearchNoResults") : nil;
    _materialView.emptyComment = nil;
    _materialView.rows = rows;
#endif
}

#if ONEGRAM_MATERIAL

- (NSString *)materialSearchPlaceholder
{
    if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
        return _composePlaceholder.length != 0 ? _composePlaceholder : TGLocalized(@"Contacts.SearchLabel");
    if (_contactsMode & TGContactsModeSearchDisabled)
        return nil;
    if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
        return TGLocalized(@"Contacts.InviteSearchLabel");
    return TGLocalized(@"Contacts.SearchLabel");
}

- (void)materialQueryChanged:(NSString *)query
{
    _materialQuery = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    _materialSearching = _materialQuery.length != 0;
    if (!_materialSearching)
    {
        _localSearchResults = nil;
        _globalSearchResults = nil;
    }
    [self updateMaterialContent];
    [self beginSearch:query];
}

- (bool)materialSelectionEnabledForUser:(TGUser *)user
{
    if ((_contactsMode & TGContactsModeCompose) == TGContactsModeCompose)
        return _multipleSelectionEnabled;
    return (_contactsMode & TGContactsModeInvite) == TGContactsModeInvite && user.uid < 0;
}

- (NSDictionary *)materialHeaderWithTitle:(NSString *)title key:(NSString *)key first:(bool)first
{
    return @{
        TGMaterialFormRowKey: key,
        TGMaterialFormRowKind: TGMaterialFormKindHeader,
        TGMaterialFormRowCard: @false,
        TGMaterialFormRowGap: first ? @0 : @8,
        @"title": title ?: @""
    };
}

- (NSDictionary *)materialRowForServiceUser:(TGUser *)user key:(NSString *)key
{
    NSString *title = nil;
    NSString *icon = nil;
    if (user.uid == TGContactListEncryptionItemUid)
    {
        title = TGLocalized(@"Compose.NewEncryptedChat");
        icon = @"lock";
    }
    else if (user.uid == TGContactListChannelsItemUid)
    {
        title = TGLocalized(@"Compose.NewChannel");
        icon = @"campaign";
    }
    else if (user.uid == TGContactListChannelGroupItemUid)
    {
        title = TGLocalized(@"Compose.NewChannelGroupButton");
        icon = @"groups";
    }
    else if (user.uid == TGContactListSavedMessagesItemUid)
    {
        title = TGLocalized(@"DialogList.SavedMessages");
        icon = @"bookmark";
    }
    else if ((_contactsMode & TGContactsModeCreateGroupOption) == TGContactsModeCreateGroupOption)
    {
        title = TGLocalized(@"Compose.NewGroup");
        icon = @"group_add";
    }
    else if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
    {
        title = TGLocalized(@"Contacts.ShareTelegram");
        icon = @"share";
    }
    else
    {
        title = TGLocalized(@"Contacts.InviteFriends");
        icon = @"person_add";
    }
    return @{TGMaterialFormRowKey: key, @"title": title, @"icon": icon, @"tone": @"accent"};
}

- (NSString *)materialTitleForUser:(TGUser *)user
{
    if ((_currentSortOrder & TGContactListSortOrderDisplayFirstFirst) || user.firstName.length == 0 || user.lastName.length == 0)
        return user.displayName;
    return [[NSString alloc] initWithFormat:@"%@ %@", user.lastName, user.firstName];
}

- (NSMutableDictionary *)materialRowForUser:(TGUser *)user key:(NSString *)key globalSearch:(bool)globalSearch
{
    NSMutableDictionary *row = [TGMaterialFormRows rowForPeer:user key:key];
    row[@"title"] = [self materialTitleForUser:user] ?: @"";
    row[@"verified"] = @(user.isVerified);
    
    NSString *subtitle = nil;
    bool subtitleActive = false;
    int importers = [user.customProperties[@"importers"] intValue];
    if (user.userName.length != 0 && (globalSearch || (_materialQuery.length != 0 && [user.userName.lowercaseString hasPrefix:_materialQuery.lowercaseString])))
        subtitle = [@"@" stringByAppendingString:user.userName];
    else if (importers > 0)
        subtitle = [[NSString alloc] initWithFormat:TGLocalized([TGStringUtils integerValueFormat:@"Contacts.ImportersCount_" value:importers]), [[NSString alloc] initWithFormat:@"%d%@", importers, importers >= 1000 ? @"+" : @""]];
    else
        subtitle = subtitleStringForUser(user, subtitleActive);
    row[@"subtitle"] = subtitle ?: @"";
    row[@"subtitleTone"] = subtitleActive ? @"accent" : @"";
    
    if ([self materialSelectionEnabledForUser:user])
    {
        row[@"trailing"] = @"checkbox";
        row[@"on"] = @(_selectedUsers.find(user.uid) != _selectedUsers.end());
    }
    row[@"enabledRow"] = @(_disabledUserIds.find(user.uid) == _disabledUserIds.end());
    return row;
}

- (void)appendMaterialUsers:(NSArray *)list title:(NSString *)title key:(NSString *)key globalSearch:(bool)globalSearch rows:(NSMutableArray *)rows users:(NSMutableDictionary *)users
{
    bool hasHeader = false;
    for (TGUser *user in list)
    {
        if (![user isKindOfClass:[TGUser class]] || users[@(user.uid)] != nil)
            continue;
        if (!hasHeader)
        {
            [rows addObject:[self materialHeaderWithTitle:title key:key first:rows.count == 0]];
            hasHeader = true;
        }
        users[@(user.uid)] = user;
        [rows addObject:[self materialRowForUser:user key:[[NSString alloc] initWithFormat:@"%lld", (int64_t)user.uid] globalSearch:globalSearch]];
    }
}

- (void)appendMaterialSectionsToRows:(NSMutableArray *)rows users:(NSMutableDictionary *)users
{
    for (size_t index = 0; index < _sectionList.size(); index++)
    {
        if (index == 0 && (_contactsMode & TGContactsModeManualFirstSection))
        {
            NSInteger count = [self numberOfRowsInFirstSection];
            for (NSInteger row = 0; row < count; row++)
            {
                NSMutableDictionary *materialRow = [[self materialRowInFirstSection:row] mutableCopy];
                if (materialRow == nil)
                    continue;
                materialRow[TGMaterialFormRowKey] = [[NSString alloc] initWithFormat:@"first%d", (int)row];
                [rows addObject:materialRow];
            }
            continue;
        }
        
        std::tr1::shared_ptr<TGContactListSection> section = _sectionList[index];
        if (section->items.empty())
            continue;
        
        bool contacts = [self isContactUser:section->items[0]];
        NSString *letter = contacts ? section->letter : nil;
        if (letter != nil)
        {
            NSMutableDictionary *header = [[self materialHeaderWithTitle:letter key:[[NSString alloc] initWithFormat:@"section%d:%@", (int)index, letter] first:rows.count == 0] mutableCopy];
            header[TGMaterialFormRowSection] = letter;
            [rows addObject:header];
        }
        
        bool firstRow = true;
        for (std::vector<TGUser *>::iterator it = section->items.begin(); it != section->items.end(); it++)
        {
            TGUser *user = *it;
            if (users[@(user.uid)] != nil)
                continue;
            users[@(user.uid)] = user;
            NSString *key = [[NSString alloc] initWithFormat:@"%lld", (int64_t)user.uid];
            NSMutableDictionary *row = contacts ? [self materialRowForUser:user key:key globalSearch:false] : [[self materialRowForServiceUser:user key:key] mutableCopy];
            if (firstRow && letter == nil && rows.count != 0)
                row[TGMaterialFormRowGap] = @16;
            row[TGMaterialFormRowSection] = letter ?: @"";
            firstRow = false;
            [rows addObject:row];
        }
    }
}

- (void)updateMaterialSelection
{
    if (_materialSelectionOrder == nil)
    {
        _materialSelectionOrder = [[NSMutableArray alloc] init];
        _materialSelectedUsers = [[NSMutableDictionary alloc] init];
    }
    for (NSNumber *uid in [_materialSelectionOrder copy])
    {
        if (_selectedUsers.find([uid longLongValue]) == _selectedUsers.end())
            [_materialSelectionOrder removeObject:uid];
    }
    for (std::map<int64_t, TGUser *>::iterator it = _selectedUsers.begin(); it != _selectedUsers.end(); it++)
    {
        NSNumber *uid = @(it->first);
        if (![_materialSelectionOrder containsObject:uid])
            [_materialSelectionOrder addObject:uid];
        _materialSelectedUsers[uid] = it->second;
    }
    
    NSMutableDictionary *changes = [[NSMutableDictionary alloc] init];
    for (NSDictionary *row in _materialView.rows)
    {
        if (![row[@"trailing"] isEqualToString:@"checkbox"])
            continue;
        bool selected = _selectedUsers.find([row[TGMaterialFormRowKey] longLongValue]) != _selectedUsers.end();
        if ([row[@"on"] boolValue] != selected)
            changes[row[TGMaterialFormRowKey]] = @{@"on": @(selected)};
    }
    if (changes.count != 0)
        [_materialView applyRowChanges:changes];
    
    if ((_contactsMode & TGContactsModeCompose) != TGContactsModeCompose)
        return;
    
    NSMutableArray *chips = [[NSMutableArray alloc] init];
    for (NSNumber *uid in _materialSelectionOrder)
    {
        TGUser *user = _materialSelectedUsers[uid];
        if (user != nil)
            [chips addObject:[TGMaterialFormRows rowForPeer:user key:[uid stringValue]]];
    }
    _materialView.chips = chips;
}

- (void)materialRowSelected:(NSString *)key
{
    if ([key hasPrefix:@"first"])
    {
        [self didSelectRowInFirstSection:[[key substringFromIndex:5] integerValue]];
        return;
    }
    if ([key isEqualToString:@"phone"])
    {
        [self presentCreateContactForSearchQuery];
        return;
    }
    
    TGUser *user = _materialUsers[@([key longLongValue])];
    if (user == nil)
        return;
    
    if ([self isContactUser:user] && [self materialSelectionEnabledForUser:user])
    {
        bool selected = _selectedUsers.find(user.uid) != _selectedUsers.end();
        [self actionStageActionRequested:@"/contactlist/toggleItem" options:@{@"itemId": @(user.uid), @"selected": @(selected)}];
    }
    else
        [self openUser:user];
}

- (void)materialChipRemoved:(NSString *)key
{
    std::map<int64_t, TGUser *>::iterator it = _selectedUsers.find([key longLongValue]);
    if (it != _selectedUsers.end())
        [self setUsersSelected:@[it->second] selected:@[@false] callback:true];
}

#endif

- (void)clearFirstResponder:(UIView *)v
{
    if (v == nil)
        return;
    
    for (UIView *view in v.subviews)
    {
        if ([view isFirstResponder])
        {
            [view resignFirstResponder];
            return;
        }
        [self clearFirstResponder:view];
    }
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView
{
    if (scrollView == _tableView)
    {
        _draggingStartOffset = scrollView.contentOffset.y;
    }
    
    [self clearFirstResponder:self.view];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate
{
    if (scrollView == _tableView && !decelerate)
        [self updateContactListAfterScrollingIfNeeded];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView
{
    if (scrollView == _tableView)
        [self updateContactListAfterScrollingIfNeeded];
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

- (void)localizationUpdated
{
    [_searchBar localizationUpdated];
    NSString *placeholder = [TGPresentation brandedIOS6Style] && (_contactsMode & TGContactsModeMainContacts) == TGContactsModeMainContacts ? TGLocalized(@"Common.Search") : TGLocalized(@"Contacts.SearchLabel");
    if ((_contactsMode & TGContactsModeModalInvite) == TGContactsModeModalInvite)
        placeholder = TGLocalized(@"Contacts.InviteSearchLabel");
    
    _searchBar.placeholder = placeholder;
    
    self.titleText = _customTitle != nil ? _customTitle : TGLocalized(@"Contacts.Title");
    
    [_tableView reloadData];
#if ONEGRAM_MATERIAL
    _materialView.searchPlaceholder = [self materialSearchPlaceholder];
#endif
    [self updateMaterialContent];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (tableView == _tableView && _editingContacts)
        return [self deletableContactAtIndexPath:indexPath] != nil;
    
    if (indexPath.section == 0)
    {
        return (_contactsMode & TGContactsModeManualFirstSection) ? true : false;
    }
    
    return false;
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (tableView == _tableView && _editingContacts)
        return [self deletableContactAtIndexPath:indexPath] != nil ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
    
    if (indexPath.section == 0)
    {
        return (_contactsMode & TGContactsModeManualFirstSection) ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
    }
    
    return UITableViewCellEditingStyleNone;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if ((_contactsMode & TGContactsModeManualFirstSection) && indexPath.section == 0)
    {
        [self commitDeleteItemInFirstSection:indexPath.row];
        return;
    }
    
    if (tableView == _tableView && editingStyle == UITableViewCellEditingStyleDelete)
    {
        TGUser *user = [self deletableContactAtIndexPath:indexPath];
        if (user != nil)
            [self deleteContact:user];
    }
}

- (NSString *)tableView:(UITableView *)__unused tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)__unused indexPath
{
    return TGLocalized(@"Common.Delete");
}

- (void)commitDeleteItemInFirstSection:(NSInteger)__unused row
{
}

- (bool)searchQueryIsPhoneNumber
{
    return [TGPhoneUtils maybePhone:_uiSearchString];
}

- (void)selectPreviousSearchItem
{
    if (!_searchMixin.isActive)
        return;
    
    UITableView *tableView = _searchMixin.searchResultsTableView;
    NSIndexPath *newIndexPath = tableView.indexPathForSelectedRow;
    
    if (newIndexPath == nil)
    {
        newIndexPath = [NSIndexPath indexPathForRow:0 inSection:0];
    }
    else if (newIndexPath.row > 0)
    {
        newIndexPath = [NSIndexPath indexPathForRow:newIndexPath.row - 1 inSection:newIndexPath.section];
    }
    else if (newIndexPath.section > 0)
    {
        if ([self tableView:tableView numberOfRowsInSection:newIndexPath.section - 1] > 0)
            newIndexPath = [NSIndexPath indexPathForRow:[self tableView:tableView numberOfRowsInSection:newIndexPath.section - 1] - 1 inSection:newIndexPath.section - 1];
    }
    
    if (tableView.indexPathForSelectedRow != nil)
        [tableView deselectRowAtIndexPath:tableView.indexPathForSelectedRow animated:false];
    
    if (newIndexPath != nil)
        [tableView selectRowAtIndexPath:newIndexPath animated:false scrollPosition:UITableViewScrollPositionMiddle];
}

- (void)selectNextSearchItem
{
    if (!_searchMixin.isActive)
        return;
    
    UITableView *tableView = _searchMixin.searchResultsTableView;
    NSIndexPath *newIndexPath = tableView.indexPathForSelectedRow;
    
    if (newIndexPath == nil)
    {
        newIndexPath = [NSIndexPath indexPathForRow:0 inSection:0];
    }
    else if (newIndexPath.row < [self tableView:tableView numberOfRowsInSection:newIndexPath.section] - 1)
    {
        newIndexPath = [NSIndexPath indexPathForRow:newIndexPath.row + 1 inSection:newIndexPath.section];
    }
    else if (newIndexPath.section < [self numberOfSectionsInTableView:tableView] - 1)
    {
        if ([self tableView:tableView numberOfRowsInSection:newIndexPath.section + 1] > 0)
            newIndexPath = [NSIndexPath indexPathForRow:0 inSection:newIndexPath.section + 1];
    }
    
    if (_searchMixin.searchResultsTableView.indexPathForSelectedRow != nil)
        [_searchMixin.searchResultsTableView deselectRowAtIndexPath:_searchMixin.searchResultsTableView.indexPathForSelectedRow animated:false];
    
    if (newIndexPath != nil)
        [_searchMixin.searchResultsTableView selectRowAtIndexPath:newIndexPath animated:false scrollPosition:UITableViewScrollPositionMiddle];
}

- (void)openSelectedSearchItem
{
    if (!_searchMixin.isActive)
        return;
    
    if (_localSearchResults.count == 0 && _globalSearchResults.count == 0)
        return;
    
    NSIndexPath *selectedIndexPath = _searchMixin.searchResultsTableView.indexPathForSelectedRow;
    if (selectedIndexPath == nil)
        selectedIndexPath = [NSIndexPath indexPathForRow:0 inSection:0];
    
    [self tableView:_searchMixin.searchResultsTableView didSelectRowAtIndexPath:selectedIndexPath];
    
    [self.searchBar resignFirstResponder];
    [_searchMixin setIsActive:false animated:true];
}

- (void)processKeyCommand:(UIKeyCommand *)keyCommand
{
    if ([keyCommand.input isEqualToString:@"\r"])
    {
        [self openSelectedSearchItem];
    }
    else if ([keyCommand.input isEqualToString:UIKeyInputUpArrow])
    {
        [self selectPreviousSearchItem];
    }
    else if ([keyCommand.input isEqualToString:UIKeyInputDownArrow])
    {
        [self selectNextSearchItem];
    }
}

- (NSArray *)availableKeyCommands
{
    NSMutableArray *keyCommands = [[NSMutableArray alloc] init];
    
    if (_searchBar.isFirstResponder)
    {
        [keyCommands addObject:[TGKeyCommand keyCommandWithTitle:nil input:@"\r" modifierFlags:0]];
        [keyCommands addObject:[TGKeyCommand keyCommandWithTitle:nil input:UIKeyInputUpArrow modifierFlags:0]];
        [keyCommands addObject:[TGKeyCommand keyCommandWithTitle:nil input:UIKeyInputDownArrow modifierFlags:0]];
    }
    
    return keyCommands;
}

- (BOOL)prefersStatusBarHidden
{
    if (iosMajorVersion() >= 7)
    {
        if (self.navigationController != nil)
            return self.navigationController.prefersStatusBarHidden;
        
        return [super prefersStatusBarHidden];
    }
    
    return false;
}

+ (NSString *)localizedLabel:(NSString *)label
{
    if ([label isEqualToString:@"_$!<Home>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelHome");
    } else if ([label isEqualToString:@"_$!<Work>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelWork");
    } else if ([label isEqualToString:@"_$!<Mobile>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelMobile");
    } else if ([label isEqualToString:@"_$!<Main>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelMain");
    } else if ([label isEqualToString:@"_$!<HomeFAX>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelHomeFax");
    } else if ([label isEqualToString:@"_$!<WorkFax>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelWorkFax");
    } else if ([label isEqualToString:@"_$!<WorkFax>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelWorkFax");
    } else if ([label isEqualToString:@"_$!<Pager>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelPager");
    } else if ([label isEqualToString:@"_$!<Other>!$_"]) {
        return TGLocalized(@"ContactInfo.PhoneLabelOther");
    } else if ([label isEqualToString:@"_$!<HomePage>!$_"]) {
        return TGLocalized(@"ContactInfo.URLLabelHomepage");
    } else if ([label isEqualToString:@"X-iPhone"]) {
        return @"iPhone";
    } else if ([label hasPrefix:@"_$!<"] && [label hasSuffix:@">!$_"]) {
        return (__bridge_transfer NSString *)(ABAddressBookCopyLocalizedLabel((__bridge CFStringRef)(label)));
    } else if (label.length == 0) {
        return TGLocalized(@"ContactInfo.PhoneLabelMain");
    } else {
        return label;
    }
}

@end
