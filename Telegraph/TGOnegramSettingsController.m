#import "TGOnegramSettingsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGPresentation.h"
#import "TGOnegramSettings.h"
#import "TGOnegramSliderCollectionItem.h"
#import "TGForwardTargetController.h"
#import "TGOnegramBookmarks.h"
#import "TGCustomActionSheet.h"

static NSString *const TGOnegramSettingsLinkPrefix = @"https://t.me/onegramSettings?s=";

NSString *TGOnegramSettingsLinkForAlias(NSString *alias)
{
    return [TGOnegramSettingsLinkPrefix stringByAppendingString:alias];
}

static NSSet *TGOnegramSettingsGroupsNamedInAliases(void)
{
    static NSSet *groups = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        groups = [[NSSet alloc] initWithObjects:@"AI", @"AccountScope", @"Confirm", @"Filters", @"Ghost", @"History", @"Material", @"Plugins", @"PowerSaving", @"Swipe", @"Transcription", @"Translator", nil];
    });
    return groups;
}

static NSString *TGOnegramSettingsStringWithLowercasePrefix(NSString *string)
{
    NSUInteger capitals = 0;
    while (capitals < string.length && [[NSCharacterSet uppercaseLetterCharacterSet] characterIsMember:[string characterAtIndex:capitals]])
        capitals++;
    NSUInteger prefixLength = capitals > 1 && capitals < string.length ? capitals - 1 : capitals;
    return [[[string substringToIndex:prefixLength] lowercaseString] stringByAppendingString:[string substringFromIndex:prefixLength]];
}

static NSString *TGOnegramSettingsAliasForKey(NSString *key)
{
    NSArray *components = [key componentsSeparatedByString:@"."];
    NSString *name = [components lastObject];
    if (components.count > 2 && [TGOnegramSettingsGroupsNamedInAliases() containsObject:components[1]])
        name = [components[1] stringByAppendingString:name];
    return TGOnegramSettingsStringWithLowercasePrefix(name);
}

@interface TGOnegramActionCollectionItem ()
{
    UILongPressGestureRecognizer *_longPressRecognizer;
}

@end

@implementation TGOnegramActionCollectionItem

- (instancetype)initWithTitle:(NSString *)title variant:(NSString *)variant pressed:(void (^)(void))pressed
{
    self = [super initWithTitle:title variant:variant action:NULL];
    if (self != nil)
    {
        _pressed = [pressed copy];
        self.deselectAutomatically = true;
    }
    return self;
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil && self.enabled)
        _pressed();
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    if (_longPressed == nil)
        return;
    if (_longPressRecognizer == nil)
        _longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressRecognized:)];
    [view addGestureRecognizer:_longPressRecognizer];
}

- (void)unbindView
{
    [_longPressRecognizer.view removeGestureRecognizer:_longPressRecognizer];
    [super unbindView];
}

- (void)longPressRecognized:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan && _longPressed != nil && self.enabled)
        _longPressed();
}

@end

@implementation TGOnegramGroupCheckCollectionItem

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed();
}

@end

@interface TGOnegramChoiceController : TGCollectionMenuController
{
    NSArray *_items;
    NSMutableIndexSet *_selected;
    bool _multiple;
}

@property (nonatomic, copy) void (^singleCompletion)(NSInteger index);
@property (nonatomic, copy) void (^multipleCompletion)(NSIndexSet *indices);

- (instancetype)initWithTitle:(NSString *)title options:(NSArray *)options selected:(NSIndexSet *)selected multiple:(bool)multiple footer:(NSString *)footer;

@end

@implementation TGOnegramChoiceController

- (instancetype)initWithTitle:(NSString *)title options:(NSArray *)options selected:(NSIndexSet *)selected multiple:(bool)multiple footer:(NSString *)footer
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:title];
        _multiple = multiple;
        _selected = [selected mutableCopy] ?: [[NSMutableIndexSet alloc] init];
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (NSString *option in options)
        {
            TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:option action:@selector(checkPressed:)];
            item.deselectAutomatically = true;
            [items addObject:item];
        }
        _items = items;
        NSMutableArray *sectionItems = [[NSMutableArray alloc] initWithArray:items];
        if (footer.length != 0)
            [sectionItems addObject:[[TGCommentCollectionItem alloc] initWithText:footer]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:sectionItems];
        UIEdgeInsets insets = section.insets;
        insets.top = 32.0f;
        section.insets = insets;
        [self.menuSections addSection:section];
        [self updateChecks];
    }
    return self;
}

- (void)updateChecks
{
    [_items enumerateObjectsUsingBlock:^(TGCheckCollectionItem *item, NSUInteger index, __unused BOOL *stop)
    {
        item.isChecked = [_selected containsIndex:index];
    }];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    NSUInteger first = _selected.firstIndex;
    if (!_multiple && first != NSNotFound && first < _items.count)
    {
        NSIndexPath *indexPath = [self indexPathForItem:_items[first]];
        if (indexPath != nil)
            [self.collectionView scrollToItemAtIndexPath:indexPath atScrollPosition:PSTCollectionViewScrollPositionCenteredVertically animated:false];
    }
}

- (void)checkPressed:(TGCheckCollectionItem *)item
{
    NSUInteger index = [_items indexOfObject:item];
    if (index == NSNotFound)
        return;
    if (_multiple)
    {
        if ([_selected containsIndex:index])
            [_selected removeIndex:index];
        else
            [_selected addIndex:index];
        [self updateChecks];
        if (_multipleCompletion != nil)
            _multipleCompletion([_selected copy]);
        return;
    }
    [_selected removeAllIndexes];
    [_selected addIndex:index];
    [self updateChecks];
    if (_singleCompletion != nil)
        _singleCompletion((NSInteger)index);
    [self.navigationController popViewControllerAnimated:true];
}

@end

@interface TGOnegramTextInputController : TGViewController <UITextFieldDelegate>
{
    UITextField *_textField;
    UILabel *_footerLabel;
    NSString *_text;
    NSString *_placeholder;
    NSString *_footer;
    bool _secure;
}

@property (nonatomic, copy) void (^completion)(NSString *text);

- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text placeholder:(NSString *)placeholder secure:(bool)secure footer:(NSString *)footer;

@end

@implementation TGOnegramTextInputController

- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text placeholder:(NSString *)placeholder secure:(bool)secure footer:(NSString *)footer
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:title];
        _text = text;
        _placeholder = placeholder;
        _secure = secure;
        _footer = footer;
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
    }
    return self;
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    self.view.backgroundColor = pallete.collectionMenuBackgroundColor;

    _textField = [[UITextField alloc] init];
    _textField.backgroundColor = pallete.collectionMenuCellBackgroundColor;
    _textField.textColor = pallete.collectionMenuTextColor;
    _textField.font = TGSystemFontOfSize(17.0f);
    _textField.placeholder = _placeholder;
    _textField.text = _text;
    _textField.secureTextEntry = _secure;
    _textField.autocorrectionType = UITextAutocorrectionTypeNo;
    _textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _textField.returnKeyType = UIReturnKeyDone;
    _textField.delegate = self;
    _textField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 15.0f, 1.0f)];
    _textField.leftViewMode = UITextFieldViewModeAlways;
    _textField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    [self.view addSubview:_textField];

    _footerLabel = [[UILabel alloc] init];
    _footerLabel.backgroundColor = [UIColor clearColor];
    _footerLabel.font = TGSystemFontOfSize(13.0f);
    _footerLabel.textColor = pallete.collectionMenuCommentColor;
    _footerLabel.numberOfLines = 0;
    _footerLabel.text = _footer;
    [self.view addSubview:_footerLabel];

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    CGFloat width = self.view.bounds.size.width;
    CGFloat y = self.controllerInset.top + 32.0f;
    _textField.frame = CGRectMake(0.0f, y, width, 44.0f);
    CGSize footerSize = [_footerLabel sizeThatFits:CGSizeMake(width - 30.0f, CGFLOAT_MAX)];
    _footerLabel.frame = CGRectMake(15.0f, y + 44.0f + 8.0f, width - 30.0f, footerSize.height);
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_textField becomeFirstResponder];
}

- (BOOL)textFieldShouldReturn:(UITextField *)__unused textField
{
    [self donePressed];
    return false;
}

- (void)donePressed
{
    if (_completion != nil)
        _completion([_textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"");
    [self.navigationController popViewControllerAnimated:true];
}

@end

@interface TGOnegramSettingsController () <UIGestureRecognizerDelegate>
{
    bool _rebuildScheduled;
    bool _recreatesViews;
    NSString *_focusedLinkAlias;
    NSMutableSet *_expandedGroups;
    NSMutableSet *_groupedSettingKeys;
    bool _expandsAllGroups;
    ASHandle *_peerPickerHandle;
    void (^_peerPickerCompletion)(int64_t);
}

@end

@implementation TGOnegramSettingsController

- (instancetype)initWithTitle:(NSString *)title
{
    self = [super init];
    if (self != nil)
    {
        _settingsTitle = [title copy];
        [self setTitleText:title];
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_peerPickerHandle reset];
}

- (ASHandle *)actionHandle
{
    if (_peerPickerHandle == nil)
        _peerPickerHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
    return _peerPickerHandle;
}

- (void)presentPeerPickerWithCompletion:(void (^)(int64_t peerId))completion
{
    _peerPickerCompletion = [completion copy];
    TGForwardTargetController *controller = [[TGForwardTargetController alloc] initWithSelectTarget:false];
    controller.watcherHandle = [self actionHandle];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)peerPickerSelectedPeerId:(int64_t)peerId
{
    void (^completion)(int64_t) = _peerPickerCompletion;
    _peerPickerCompletion = nil;
    [self dismissViewControllerAnimated:true completion:nil];
    if (completion != nil && peerId != 0)
    {
        TGDispatchAfter(0.4, dispatch_get_main_queue(), ^
        {
            completion(peerId);
        });
    }
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if ([action isEqualToString:@"conversationSelected"] && [options isKindOfClass:[TGConversation class]])
        [self peerPickerSelectedPeerId:((TGConversation *)options).conversationId];
    else if ([action isEqualToString:@"userSelected"] && [options isKindOfClass:[TGUser class]])
        [self peerPickerSelectedPeerId:((TGUser *)options).uid];
}

- (NSString *)titleForPeerId:(int64_t)peerId
{
    NSString *title = [TGOnegramBookmarks titleForPeerId:peerId];
    return title.length != 0 ? title : [[NSString alloc] initWithFormat:@"%lld", peerId];
}

- (void)viewWillAppear:(BOOL)animated
{
    [self rebuild];
    [super viewWillAppear:animated];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self revealFocusedItem];
}

- (bool)focusItemWithLinkAlias:(NSString *)linkAlias
{
    if (linkAlias.length == 0)
        return false;
    TGCollectionItem *item = [self itemWithLinkAlias:linkAlias inSections:[self buildSections]];
    if (item == nil)
        item = [self groupedItemWithLinkAlias:linkAlias];
    if (item == nil)
        return false;
    _focusedLinkAlias = item.linkAlias;
    return true;
}

- (NSArray *)searchableSections
{
    _expandsAllGroups = true;
    NSArray *sections = [self buildSections];
    _expandsAllGroups = false;
    return sections;
}

- (TGCollectionItem *)groupedItemWithLinkAlias:(NSString *)linkAlias
{
    NSArray *sections = [self searchableSections];
    TGCollectionItem *item = [self itemWithLinkAlias:linkAlias inSections:sections];
    if ([item isKindOfClass:[TGOnegramGroupCheckCollectionItem class]])
        [self setGroup:((TGOnegramGroupCheckCollectionItem *)item).userInfo expanded:true];
    return item;
}

- (void)setGroup:(NSString *)group expanded:(bool)expanded
{
    if (_expandedGroups == nil)
        _expandedGroups = [[NSMutableSet alloc] init];
    if (expanded)
        [_expandedGroups addObject:group];
    else
        [_expandedGroups removeObject:group];
}

- (TGCollectionItem *)itemWithLinkAlias:(NSString *)linkAlias inSections:(NSArray *)sections
{
    for (TGCollectionMenuSection *section in sections)
    {
        for (TGCollectionItem *item in section.items)
        {
            if (item.linkAlias.length != 0 && [item.linkAlias caseInsensitiveCompare:linkAlias] == NSOrderedSame)
                return item;
        }
    }
    return nil;
}

- (void)revealFocusedItem
{
    if (_focusedLinkAlias == nil)
        return;
    TGCollectionItem *item = [self itemWithLinkAlias:_focusedLinkAlias inSections:self.menuSections.sections];
    _focusedLinkAlias = nil;
    NSIndexPath *indexPath = item == nil ? nil : [self indexPathForItem:item];
    if (indexPath != nil)
        [self.collectionView focusItemAtIndexPath:indexPath];
}

- (void)_resetCollectionView
{
    [super _resetCollectionView];
    UILongPressGestureRecognizer *linkRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(linkedItemHeld:)];
    linkRecognizer.delegate = self;
    [self.collectionView addGestureRecognizer:linkRecognizer];
}

- (NSIndexPath *)indexPathOfLinkedItemForRecognizer:(UIGestureRecognizer *)recognizer
{
    NSIndexPath *indexPath = [self.collectionView indexPathForItemAtPoint:[recognizer locationInView:self.collectionView]];
    if (indexPath == nil || indexPath.section >= (NSInteger)self.menuSections.sections.count)
        return nil;
    NSArray *items = ((TGCollectionMenuSection *)self.menuSections.sections[indexPath.section]).items;
    if (indexPath.item >= (NSInteger)items.count)
        return nil;
    return ((TGCollectionItem *)items[indexPath.item]).linkAlias.length == 0 ? nil : indexPath;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)__unused gestureRecognizer shouldReceiveTouch:(UITouch *)touch
{
    if (self.collectionView.contentHost != nil)
        return false;
    for (UIView *view = touch.view; view != nil && view != self.collectionView; view = view.superview)
    {
        if ([view isKindOfClass:[UIControl class]])
            return false;
    }
    return true;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    return [self indexPathOfLinkedItemForRecognizer:gestureRecognizer] != nil;
}

- (void)linkedItemHeld:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    NSIndexPath *indexPath = [self indexPathOfLinkedItemForRecognizer:recognizer];
    if (indexPath == nil)
        return;
    TGCollectionItem *item = ((TGCollectionMenuSection *)self.menuSections.sections[indexPath.section]).items[indexPath.item];
    NSString *link = TGOnegramSettingsLinkForAlias(item.linkAlias);
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuCopyLink") action:@"copyLink"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    CGRect frame = [self.collectionView layoutAttributesForItemAtIndexPath:indexPath].frame;
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:link actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"copyLink"])
            [UIPasteboard generalPasteboard].string = link;
    } target:self];
    [actionSheet showFromRect:[self.collectionView convertRect:frame toView:self.view] inView:self.view animated:true];
}

- (id)linkedItem:(TGCollectionItem *)item alias:(NSString *)alias
{
    item.linkAlias = alias;
    return item;
}

- (id)linkedItem:(TGCollectionItem *)item settingKey:(NSString *)key
{
    return [self linkedItem:item alias:TGOnegramSettingsAliasForKey(key)];
}

- (NSArray *)buildSections
{
    return @[];
}

- (bool)rebuildsForSettingKey:(NSString *)__unused key
{
    return false;
}

- (void)settingDidChange:(NSString *)__unused key
{
}

- (void)settingsChanged:(NSNotification *)notification
{
    NSString *key = notification.userInfo[TGOnegramSettingsChangedKey];
    [self settingDidChange:key];
    if (([key isEqualToString:TGOnegramSettingMaterialSwitches] || [key isEqualToString:TGOnegramSettingMaterialSliders]) && [self isViewLoaded])
        _recreatesViews = true;
    bool rebuilds = key != nil && ([_groupedSettingKeys containsObject:key] || [self rebuildsForSettingKey:key]);
    if (!rebuilds || _rebuildScheduled)
        return;
    _rebuildScheduled = true;
    __weak TGOnegramSettingsController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGOnegramSettingsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_rebuildScheduled = false;
        [strongSelf rebuild];
    });
}

- (void)rebuild
{
    bool recreatesViews = _recreatesViews;
    CGPoint contentOffset = self.collectionView.contentOffset;
    _recreatesViews = false;
    if (recreatesViews)
    {
        [self _resetCollectionView];
        [self _updateControllerInset:false];
    }
    NSArray *sections = [self buildSections];
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];
    bool first = true;
    for (TGCollectionMenuSection *section in sections)
    {
        if (first)
        {
            UIEdgeInsets insets = section.insets;
            insets.top = 32.0f;
            section.insets = insets;
            first = false;
        }
        [self.menuSections addSection:section];
    }
    [self.collectionView reloadData];
    if (recreatesViews)
    {
        [self.collectionView layoutIfNeeded];
        [self.collectionView setContentOffset:contentOffset animated:false];
    }
}

- (TGCollectionMenuSection *)sectionWithHeader:(NSString *)header items:(NSArray *)items footer:(NSString *)footer
{
    NSMutableArray *sectionItems = [[NSMutableArray alloc] init];
    if (header.length != 0)
        [sectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:header]];
    [sectionItems addObjectsFromArray:items];
    if (footer.length != 0)
        [sectionItems addObject:[[TGCommentCollectionItem alloc] initWithText:footer]];
    return [[TGCollectionMenuSection alloc] initWithItems:sectionItems];
}

- (NSArray *)switchGroupWithTitle:(NSString *)title alias:(NSString *)alias keys:(NSArray *)keys titles:(NSArray *)titles
{
    if (_groupedSettingKeys == nil)
        _groupedSettingKeys = [[NSMutableSet alloc] init];
    [_groupedSettingKeys addObjectsFromArray:keys];

    NSUInteger enabledCount = 0;
    for (NSString *key in keys)
        enabledCount += [TGOnegramSettings boolForKey:key] ? 1 : 0;

    __weak TGOnegramSettingsController *weakSelf = self;
    bool expanded = [_expandedGroups containsObject:alias];
    TGSwitchCollectionItem *groupItem = [self switchWithTitle:title value:enabledCount != 0 toggled:^(bool value)
    {
        for (NSString *key in keys)
            [TGOnegramSettings setBool:value forKey:key];
    }];
    groupItem.counterText = [[NSString alloc] initWithFormat:@"%d/%d", (int)enabledCount, (int)keys.count];
    groupItem.isExpanded = expanded;
    groupItem.selected = ^(__unused TGSwitchCollectionItem *item)
    {
        [weakSelf setGroup:alias expanded:!expanded];
        [weakSelf rebuild];
    };

    NSMutableArray *items = [[NSMutableArray alloc] initWithObjects:[self linkedItem:groupItem alias:alias], nil];
    if (!expanded && !_expandsAllGroups)
        return items;
    [keys enumerateObjectsUsingBlock:^(NSString *key, NSUInteger index, __unused BOOL *stop)
    {
        TGOnegramGroupCheckCollectionItem *item = [[TGOnegramGroupCheckCollectionItem alloc] initWithTitle:titles[index] action:NULL];
        item.isChecked = [TGOnegramSettings boolForKey:key];
        item.userInfo = alias;
        item.pressed = ^
        {
            [TGOnegramSettings setBool:![TGOnegramSettings boolForKey:key] forKey:key];
        };
        [items addObject:[self linkedItem:item settingKey:key]];
    }];
    return items;
}

- (TGSwitchCollectionItem *)switchWithTitle:(NSString *)title value:(bool)value toggled:(void (^)(bool))toggled
{
    TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:title isOn:value];
    void (^block)(bool) = [toggled copy];
    item.toggled = ^(bool newValue, __unused TGSwitchCollectionItem *switchItem)
    {
        block(newValue);
    };
    return item;
}

- (TGSwitchCollectionItem *)switchWithTitle:(NSString *)title key:(NSString *)key
{
    TGSwitchCollectionItem *item = [self switchWithTitle:title value:[TGOnegramSettings boolForKey:key] toggled:^(bool value)
    {
        [TGOnegramSettings setBool:value forKey:key];
    }];
    return [self linkedItem:item settingKey:key];
}

- (TGSwitchCollectionItem *)switchWithTitle:(NSString *)title key:(NSString *)key description:(NSString *)description
{
    TGSwitchCollectionItem *item = [self switchWithTitle:title key:key];
    item.descriptionText = description;
    return item;
}

- (TGOnegramActionCollectionItem *)choiceWithTitle:(NSString *)title key:(NSString *)key options:(NSArray *)options description:(NSString *)description
{
    TGOnegramActionCollectionItem *item = [self choiceWithTitle:title key:key options:options];
    item.descriptionText = description;
    return item;
}

- (TGOnegramActionCollectionItem *)actionWithTitle:(NSString *)title variant:(NSString *)variant description:(NSString *)description pressed:(void (^)(void))pressed
{
    TGOnegramActionCollectionItem *item = [self actionWithTitle:title variant:variant pressed:pressed];
    item.descriptionText = description;
    return item;
}

- (TGOnegramActionCollectionItem *)actionWithTitle:(NSString *)title variant:(NSString *)variant pressed:(void (^)(void))pressed
{
    return [[TGOnegramActionCollectionItem alloc] initWithTitle:title variant:variant pressed:pressed];
}

- (TGOnegramActionCollectionItem *)choiceWithTitle:(NSString *)title key:(NSString *)key options:(NSArray *)options
{
    NSInteger selected = [TGOnegramSettings integerForKey:key];
    NSString *variant = selected >= 0 && selected < (NSInteger)options.count ? options[(NSUInteger)selected] : @"";
    __weak TGOnegramSettingsController *weakSelf = self;
    TGOnegramActionCollectionItem *item = [self actionWithTitle:title variant:variant pressed:^
    {
        __strong TGOnegramSettingsController *strongSelf = weakSelf;
        [strongSelf pushChoiceWithTitle:title options:options selectedIndex:[TGOnegramSettings integerForKey:key] footer:nil completion:^(NSInteger index)
        {
            [TGOnegramSettings setInteger:index forKey:key];
        }];
    }];
    return [self linkedItem:item settingKey:key];
}

- (TGOnegramSliderCollectionItem *)sliderWithTitle:(NSString *)title key:(NSString *)key minimumValue:(NSInteger)minimumValue maximumValue:(NSInteger)maximumValue formatter:(NSString *(^)(NSInteger))formatter
{
    TGOnegramSliderCollectionItem *item = [[TGOnegramSliderCollectionItem alloc] initWithTitle:title minimumValue:minimumValue maximumValue:maximumValue value:[TGOnegramSettings integerForKey:key]];
    item.valueFormatter = formatter;
    item.valueCommitted = ^(NSInteger value)
    {
        [TGOnegramSettings setInteger:value forKey:key];
    };
    return [self linkedItem:item settingKey:key];
}

- (void)pushChoiceWithTitle:(NSString *)title options:(NSArray *)options selectedIndex:(NSInteger)selectedIndex footer:(NSString *)footer completion:(void (^)(NSInteger))completion
{
    NSIndexSet *selected = selectedIndex >= 0 ? [NSIndexSet indexSetWithIndex:(NSUInteger)selectedIndex] : [NSIndexSet indexSet];
    TGOnegramChoiceController *controller = [[TGOnegramChoiceController alloc] initWithTitle:title options:options selected:selected multiple:false footer:footer];
    controller.singleCompletion = completion;
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (void)pushMultipleChoiceWithTitle:(NSString *)title options:(NSArray *)options selectedIndices:(NSIndexSet *)selectedIndices footer:(NSString *)footer completion:(void (^)(NSIndexSet *))completion
{
    TGOnegramChoiceController *controller = [[TGOnegramChoiceController alloc] initWithTitle:title options:options selected:selectedIndices multiple:true footer:footer];
    controller.multipleCompletion = completion;
    controller.presentation = self.presentation;
    [self.navigationController pushViewController:controller animated:true];
}

- (void)pushTextInputWithTitle:(NSString *)title text:(NSString *)text placeholder:(NSString *)placeholder secure:(bool)secure footer:(NSString *)footer completion:(void (^)(NSString *))completion
{
    TGOnegramTextInputController *controller = [[TGOnegramTextInputController alloc] initWithTitle:title text:text placeholder:placeholder secure:secure footer:footer];
    controller.completion = completion;
    [self.navigationController pushViewController:controller animated:true];
}

@end
