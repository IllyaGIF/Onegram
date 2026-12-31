#import "TGConnectedBot.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGDatabase.h"
#import "TGPrivacyPeersPickerController.h"
#import "TGStoriesSignals.h"
#import "TGTelegramNetworking.h"
#import "TGTLDynamic.h"

static NSDictionary *TGConnectedBotCategoryFields(void)
{
    return @{
        @(TGPrivacyPeersCategoryExistingChats): @"existing_chats",
        @(TGPrivacyPeersCategoryNewChats): @"new_chats",
        @(TGPrivacyPeersCategoryContacts): @"contacts",
        @(TGPrivacyPeersCategoryNonContacts): @"non_contacts"
    };
}

@interface TGConnectedBot ()
{
    TGTLDynamicObject *_rights;
}

@end

@implementation TGConnectedBot

- (instancetype)initWithServerBot:(TGTLDynamicObject *)serverBot
{
    self = [super init];
    if (self != nil)
    {
        TGTLDynamicObject *recipients = [serverBot objectField:@"recipients"];
        _botId = TGPeerIdFromUserId([serverBot int64Field:@"bot_id"]);
        _device = [serverBot stringField:@"device"];
        _location = [serverBot stringField:@"location"];
        _date = [serverBot int32Field:@"date"];
        _rights = [serverBot objectField:@"rights"];
        _accessesAllChatsByDefault = [recipients flag:@"exclude_selected"];
        _peerIds = [TGConnectedBot peerIdsFromServerIds:[recipients arrayField:@"users"]];
        _excludedPeerIds = [TGConnectedBot peerIdsFromServerIds:[recipients arrayField:@"exclude_users"]];
        NSDictionary *categoryFields = TGConnectedBotCategoryFields();
        for (NSNumber *category in categoryFields)
        {
            if ([recipients flag:categoryFields[category]])
                _categories |= category.intValue;
        }
    }
    return self;
}

- (instancetype)initWithBot:(TGConnectedBot *)bot accessesAllChatsByDefault:(bool)accessesAllChatsByDefault categories:(int32_t)categories peerIds:(NSArray *)peerIds excludedPeerIds:(NSArray *)excludedPeerIds
{
    self = [super init];
    if (self != nil)
    {
        _botId = bot->_botId;
        _device = bot->_device;
        _location = bot->_location;
        _date = bot->_date;
        _rights = bot->_rights;
        _accessesAllChatsByDefault = accessesAllChatsByDefault;
        _categories = categories;
        _peerIds = [peerIds copy] ?: @[];
        _excludedPeerIds = [excludedPeerIds copy] ?: @[];
    }
    return self;
}

+ (NSArray *)peerIdsFromServerIds:(NSArray *)serverIds
{
    NSMutableArray *peerIds = [[NSMutableArray alloc] init];
    for (NSNumber *serverId in serverIds)
        [peerIds addObject:@(TGPeerIdFromUserId([serverId longLongValue]))];
    return peerIds;
}

- (NSString *)mention
{
    TGUser *user = [TGDatabaseInstance() loadUser:_botId];
    return user.userName.length == 0 ? user.displayName : [@"@" stringByAppendingString:user.userName];
}

- (TGConnectedBot *)botAccessingAllChatsByDefault:(bool)accessesAllChatsByDefault
{
    return [[TGConnectedBot alloc] initWithBot:self accessesAllChatsByDefault:accessesAllChatsByDefault categories:TGPrivacyPeersCategoryNone peerIds:nil excludedPeerIds:_excludedPeerIds];
}

- (TGConnectedBot *)botWithCategories:(int32_t)categories peerIds:(NSArray *)peerIds
{
    return [[TGConnectedBot alloc] initWithBot:self accessesAllChatsByDefault:_accessesAllChatsByDefault categories:categories peerIds:peerIds excludedPeerIds:_excludedPeerIds];
}

- (TGConnectedBot *)botWithExcludedPeerIds:(NSArray *)excludedPeerIds
{
    return [[TGConnectedBot alloc] initWithBot:self accessesAllChatsByDefault:_accessesAllChatsByDefault categories:_categories peerIds:_peerIds excludedPeerIds:excludedPeerIds];
}

+ (NSArray *)inputUsersForPeerIds:(NSArray *)peerIds
{
    NSMutableArray *inputUsers = [[NSMutableArray alloc] init];
    for (NSNumber *peerId in peerIds)
    {
        id inputUser = [TGStoriesSignals inputUserForUserId:[peerId longLongValue]];
        if (inputUser != nil)
            [inputUsers addObject:inputUser];
    }
    return inputUsers;
}

- (TGTLDynamicObject *)inputRecipients
{
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
    NSDictionary *categoryFields = TGConnectedBotCategoryFields();
    for (NSNumber *category in categoryFields)
    {
        if ((_categories & category.intValue) != 0)
            fields[categoryFields[category]] = @true;
    }
    if (_accessesAllChatsByDefault)
        fields[@"exclude_selected"] = @true;
    NSArray *users = [TGConnectedBot inputUsersForPeerIds:_peerIds];
    if (users.count != 0)
        fields[@"users"] = users;
    NSArray *excludedUsers = [TGConnectedBot inputUsersForPeerIds:_excludedPeerIds];
    if (excludedUsers.count != 0)
        fields[@"exclude_users"] = excludedUsers;
    return [TGTLDynamicObject objectWithConstructor:@"inputBusinessBotRecipients" fields:fields];
}

- (TGTLDynamicObject *)inputRights
{
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:_rights.fields ?: @{}];
    [fields removeObjectForKey:@"flags"];
    return [TGTLDynamicObject objectWithConstructor:@"businessBotRights" fields:fields];
}

+ (SSignal *)connectedBot
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getConnectedBots" parameters:@{}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"account.connectedBots"])
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:nil];
        TGTLDynamicObject *serverBot = [result arrayField:@"connected_bots"].firstObject;
        return [SSignal single:serverBot == nil ? nil : [[TGConnectedBot alloc] initWithServerBot:serverBot]];
    }];
}

+ (SSignal *)updateWithParameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.updateConnectedBot" parameters:parameters dynamicTypes:[NSSet set] failOnFloodErrors:true] onNext:^(id updates)
    {
        [[TGTelegramNetworking instance] addUpdates:updates];
    }];
}

+ (SSignal *)saveConnectedBot:(TGConnectedBot *)bot
{
    id inputUser = [TGStoriesSignals inputUserForUserId:bot.botId];
    if (inputUser == nil)
        return [SSignal fail:nil];
    return [self updateWithParameters:@{@"bot": inputUser, @"rights": [bot inputRights], @"recipients": [bot inputRecipients]}];
}

+ (SSignal *)removeConnectedBot
{
    return [self updateWithParameters:@{
        @"deleted": @true,
        @"bot": [TGTLDynamicObject objectWithConstructor:@"inputUserEmpty" fields:nil],
        @"recipients": [TGTLDynamicObject objectWithConstructor:@"inputBusinessBotRecipients" fields:nil]
    }];
}

@end
