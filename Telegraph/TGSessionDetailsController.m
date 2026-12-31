#import "TGSessionDetailsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDateUtils.h"

#import "TGPresentation.h"
#import "TGAuthSession.h"
#import "TGAppSession.h"
#import "TGAuthSessionListSignals.h"
#import "TGPrivacyInterface.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGButtonCollectionItem.h"

static const int32_t TGSessionTestApiId = 22;
static const int32_t TGSessionDesktopApiId = 2040;
static const int32_t TGSessionWebApiId = 2496;

@interface TGSessionDetailsController ()
{
    TGAuthSession *_authSession;
    TGSwitchCollectionItem *_secretChatsItem;
    TGSwitchCollectionItem *_callsItem;
    SMetaDisposable *_secretChatsDisposable;
    SMetaDisposable *_callsDisposable;
}

@end

@implementation TGSessionDetailsController

- (instancetype)initWithAuthSession:(TGAuthSession *)session
{
    self = [super init];
    if (self != nil)
    {
        _authSession = session;
        _secretChatsDisposable = [[SMetaDisposable alloc] init];
        _callsDisposable = [[SMetaDisposable alloc] init];
        self.title = session.deviceModel.length == 0 ? session.appName : session.deviceModel;

        NSString *application = [[NSString alloc] initWithFormat:@"%@ %@", session.appName, session.appVersion];
        NSString *status = session.isCurrent ? TGLocalized(@"Presence.online") : [TGDateUtils stringForMessageListDate:session.dateActive];
        [self addDetailsSectionWithStatus:status rows:@[
            @[TGLocalized(@"AuthSessions.View.Application"), application],
            @[TGLocalized(@"AuthSessions.View.IP"), session.ip ?: @""],
            @[TGLocalized(@"AuthSessions.View.Location"), session.country ?: @""]
        ] footer:TGLocalized(@"AuthSessions.View.LocationInfo")];
        [self addPermissionsSection];
        if (!session.isCurrent)
            [self addTerminateSectionWithTitle:TGLocalized(@"AuthSessions.View.TerminateSession")];
    }
    return self;
}

- (instancetype)initWithAppSession:(TGAppSession *)session
{
    self = [super init];
    if (self != nil)
    {
        self.title = session.bot.displayName.length == 0 ? session.domain : session.bot.displayName;
        NSMutableArray *browserParts = [[NSMutableArray alloc] init];
        if (session.browser.length != 0)
            [browserParts addObject:session.browser];
        if (session.platform.length != 0)
            [browserParts addObject:session.platform];
        [self addDetailsSectionWithStatus:session.domain rows:@[
            @[TGLocalized(@"AuthSessions.View.Browser"), [browserParts componentsJoinedByString:@", "]],
            @[TGLocalized(@"AuthSessions.View.IP"), session.ip ?: @""],
            @[TGLocalized(@"AuthSessions.View.Location"), session.region ?: @""]
        ] footer:TGLocalized(@"AuthSessions.View.LocationInfo")];
        [self addTerminateSectionWithTitle:TGLocalized(@"AuthSessions.View.Logout")];
    }
    return self;
}

- (void)addDetailsSectionWithStatus:(NSString *)status rows:(NSArray *)rows footer:(NSString *)footer
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if (status.length != 0)
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:status]];
    for (NSArray *row in rows)
    {
        if ([row[1] length] == 0)
            continue;
        TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:row[0] variant:row[1] action:NULL];
        item.hideArrow = true;
        item.selectable = false;
        [items addObject:item];
    }
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:footer]];
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    UIEdgeInsets insets = section.insets;
    insets.top = 32.0f;
    section.insets = insets;
    [self.menuSections addSection:section];
}

- (void)addPermissionsSection
{
    if (_authSession.isPasswordPending || _authSession.apiId == TGSessionTestApiId)
        return;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"AuthSessions.View.AcceptTitle")]];
    __weak TGSessionDetailsController *weakSelf = self;
    if (_authSession.apiId != TGSessionDesktopApiId && _authSession.apiId != TGSessionWebApiId)
    {
        _secretChatsItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"AuthSessions.View.AcceptSecretChats") isOn:_authSession.acceptsSecretChats];
        _secretChatsItem.toggled = ^(bool value, TGSwitchCollectionItem *item)
        {
            __strong TGSessionDetailsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf saveSignal:[TGAuthSessionListSignals setAcceptsSecretChats:value sessionHash:strongSelf->_authSession.sessionHash] value:value item:item disposable:strongSelf->_secretChatsDisposable];
        };
        [items addObject:_secretChatsItem];
    }
    _callsItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"AuthSessions.View.AcceptIncomingCalls") isOn:_authSession.acceptsCalls];
    _callsItem.toggled = ^(bool value, TGSwitchCollectionItem *item)
    {
        __strong TGSessionDetailsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf saveSignal:[TGAuthSessionListSignals setAcceptsCalls:value sessionHash:strongSelf->_authSession.sessionHash] value:value item:item disposable:strongSelf->_callsDisposable];
    };
    [items addObject:_callsItem];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:items]];
}

- (void)saveSignal:(SSignal *)signal value:(bool)value item:(TGSwitchCollectionItem *)item disposable:(SMetaDisposable *)disposable
{
    [disposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [item setIsOn:!value animated:true];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

- (void)addTerminateSectionWithTitle:(NSString *)title
{
    TGButtonCollectionItem *item = [[TGButtonCollectionItem alloc] initWithTitle:title action:@selector(terminatePressed)];
    item.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
    item.deselectAutomatically = true;
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[item]]];
}

- (void)terminatePressed
{
    if (_terminateRequested != nil)
        _terminateRequested();
}

@end
