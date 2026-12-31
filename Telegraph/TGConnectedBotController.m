#import "TGConnectedBotController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDateUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocalization.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGConnectedBot.h"
#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGPresentation.h"
#import "TGPrivacyExceptionsController.h"
#import "TGPrivacyInterface.h"

#import "TGButtonCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGVariantCollectionItem.h"

static const NSUInteger TGConnectedBotRecipientLimit = 100;

@interface TGConnectedBotController ()
{
    TGConnectedBot *_connectedBot;
}

@end

@implementation TGConnectedBotController

- (instancetype)initWithConnectedBot:(TGConnectedBot *)connectedBot
{
    self = [super init];
    if (self != nil)
    {
        _connectedBot = connectedBot;
        self.title = [TGDatabaseInstance() loadUser:connectedBot.botId].displayName;
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];
        [self rebuild];
    }
    return self;
}

- (void)rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    TGCollectionMenuSection *profileSection = [[TGCollectionMenuSection alloc] initWithItems:@[[self profileItem]]];
    UIEdgeInsets insets = profileSection.insets;
    insets.top = 32.0f;
    profileSection.insets = insets;
    [self.menuSections addSection:profileSection];

    NSArray *connectionItems = [self connectionItems];
    if (connectionItems.count > 1)
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:connectionItems]];

    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"ChatbotSetup.RecipientsSectionHeader")],
        [self accessItemWithTitle:TGLocalized(@"BusinessMessageSetup.RecipientsOptionAllExcept") checked:_connectedBot.accessesAllChatsByDefault action:@selector(allChatsPressed)],
        [self accessItemWithTitle:TGLocalized(@"BusinessMessageSetup.RecipientsOptionOnly") checked:!_connectedBot.accessesAllChatsByDefault action:@selector(selectedChatsPressed)]
    ]]];

    NSInteger recipientCount = (NSInteger)[TGPrivacyPeersPickerController categoryListFromMask:_connectedBot.categories].count + (NSInteger)_connectedBot.peerIds.count;
    [self addRecipientsSectionWithCount:recipientCount excluded:_connectedBot.accessesAllChatsByDefault action:@selector(recipientsPressed)];
    if (!_connectedBot.accessesAllChatsByDefault)
        [self addRecipientsSectionWithCount:(NSInteger)_connectedBot.excludedPeerIds.count excluded:true action:@selector(excludedPeersPressed)];

    TGButtonCollectionItem *terminateItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"AuthSessions.View.TerminateSession") action:@selector(terminatePressed)];
    terminateItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
    terminateItem.deselectAutomatically = true;
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[terminateItem]]];

    [self.collectionView reloadData];
}

- (TGCommentCollectionItem *)profileItem
{
    NSString *username = [TGDatabaseInstance() loadUser:_connectedBot.botId].userName;
    NSString *subtitle = TGLocalized(@"RecentSession.ConnectedBot.Subtitle");
    if (username.length == 0)
        return [[TGCommentCollectionItem alloc] initWithText:subtitle];
    TGCommentCollectionItem *item = [[TGCommentCollectionItem alloc] initWithFormattedText:[[NSString alloc] initWithFormat:@"%@\n[@%@]", subtitle, username]];
    int64_t botId = _connectedBot.botId;
    item.action = ^
    {
        [[TGInterfaceManager instance] navigateToProfileOfUser:botId];
    };
    return item;
}

- (NSArray *)connectionItems
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"RecentSession.ConnectedBot.ConnectedFrom")]];
    NSString *date = _connectedBot.date == 0 ? @"" : [TGDateUtils stringForPreciseDate:_connectedBot.date];
    for (NSArray *row in @[
        @[TGLocalized(@"RecentSession.ConnectedBot.Device"), _connectedBot.device ?: @""],
        @[TGLocalized(@"AuthSessions.View.Location"), _connectedBot.location ?: @""],
        @[TGLocalized(@"RecentSession.ConnectedBot.Date"), date]
    ])
    {
        if ([row[1] length] == 0)
            continue;
        TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:row[0] variant:row[1] action:NULL];
        item.hideArrow = true;
        item.selectable = false;
        [items addObject:item];
    }
    return items;
}

- (TGCheckCollectionItem *)accessItemWithTitle:(NSString *)title checked:(bool)checked action:(SEL)action
{
    TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:title action:action];
    item.alignToRight = true;
    item.isChecked = checked;
    item.deselectAutomatically = true;
    return item;
}

- (void)addRecipientsSectionWithCount:(NSInteger)count excluded:(bool)excluded action:(SEL)action
{
    NSString *title = excluded ? TGLocalized(@"ChatbotSetup.RecipientSummary.ExcludedChatsItem") : TGLocalized(@"ChatbotSetup.RecipientSummary.IncludedChatsItem");
    NSString *value = count == 0 ? TGLocalized(@"ChatbotSetup.RecipientSummary.ValueEmpty") : [effectiveLocalization() getPluralized:@"ChatbotSetup.RecipientSummary.ValueItems" count:(int32_t)count];
    NSString *footer = excluded ? TGLocalized(@"ChatbotSetup.Recipients.ExcludedSectionFooter") : TGLocalized(@"ChatbotSetup.Recipients.IncludedSectionFooter");
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGVariantCollectionItem alloc] initWithTitle:title variant:value action:action],
        [[TGCommentCollectionItem alloc] initWithFormattedText:footer]
    ]]];
}

- (void)applyConnectedBot:(TGConnectedBot *)connectedBot
{
    TGConnectedBot *previousBot = _connectedBot;
    [self displayConnectedBot:connectedBot];
    __weak TGConnectedBotController *weakSelf = self;
    [[[TGConnectedBot saveConnectedBot:connectedBot] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGConnectedBotController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_connectedBot == connectedBot)
            [strongSelf displayConnectedBot:previousBot];
        [TGPrivacyInterface presentSaveError];
    } completed:nil];
}

- (void)displayConnectedBot:(TGConnectedBot *)connectedBot
{
    _connectedBot = connectedBot;
    if (_changed != nil)
        _changed(connectedBot);
    [self rebuild];
}

- (void)selectAccessToAllChats:(bool)accessesAllChatsByDefault
{
    if (_connectedBot.accessesAllChatsByDefault != accessesAllChatsByDefault)
        [self applyConnectedBot:[_connectedBot botAccessingAllChatsByDefault:accessesAllChatsByDefault]];
}

- (void)allChatsPressed
{
    [self selectAccessToAllChats:true];
}

- (void)selectedChatsPressed
{
    [self selectAccessToAllChats:false];
}

- (TGPrivacyExceptionsConfiguration *)listConfigurationForExcluded:(bool)excluded categories:(int32_t)categories
{
    NSString *title = excluded ? TGLocalized(@"ChatbotSetup.Recipients.ExcludedListTitle") : TGLocalized(@"ChatbotSetup.Recipients.IncludedListTitle");
    TGPrivacyExceptionsConfiguration *configuration = [[TGPrivacyExceptionsConfiguration alloc] initWithTitle:title categories:categories];
    configuration.header = title;
    configuration.addTitle = TGLocalized(@"ChatbotSetup.Recipients.AddUsers");
    configuration.removeAllTitle = TGLocalized(@"ChatbotSetup.Recipients.RemoveAll");
    configuration.pickerTitle = TGLocalized(@"ChatbotSetup.Recipients.SelectionTitle");
    configuration.pickerPlaceholder = TGLocalized(@"ChatListFilter.AddChatsSearchPlaceholder");
    configuration.showsOnlyPeople = true;
    configuration.maximumPeerCount = TGConnectedBotRecipientLimit;
    return configuration;
}

- (void)recipientsPressed
{
    bool excluded = _connectedBot.accessesAllChatsByDefault;
    int32_t categories = (excluded ? TGPrivacyPeersCategoryExistingChats : TGPrivacyPeersCategoryNewChats) | TGPrivacyPeersCategoryContacts | TGPrivacyPeersCategoryNonContacts;
    __weak TGConnectedBotController *weakSelf = self;
    [TGPrivacyExceptionsController openFromController:self configuration:[self listConfigurationForExcluded:excluded categories:categories | _connectedBot.categories] peerIds:_connectedBot.peerIds selectedCategories:_connectedBot.categories changed:^(NSArray *peerIds, int32_t selectedCategories)
    {
        __strong TGConnectedBotController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyConnectedBot:[strongSelf->_connectedBot botWithCategories:selectedCategories peerIds:peerIds]];
    }];
}

- (void)excludedPeersPressed
{
    __weak TGConnectedBotController *weakSelf = self;
    [TGPrivacyExceptionsController openFromController:self configuration:[self listConfigurationForExcluded:true categories:TGPrivacyPeersCategoryNone] peerIds:_connectedBot.excludedPeerIds selectedCategories:TGPrivacyPeersCategoryNone changed:^(NSArray *peerIds, __unused int32_t selectedCategories)
    {
        __strong TGConnectedBotController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyConnectedBot:[strongSelf->_connectedBot botWithExcludedPeerIds:peerIds]];
    }];
}

- (void)terminatePressed
{
    if (_terminateRequested != nil)
        _terminateRequested();
}

@end
