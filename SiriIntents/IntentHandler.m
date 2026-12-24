#import "IntentHandler.h"

#import <Contacts/Contacts.h>

#import "../OnegramExtensions/OGExtensionAccount.h"
#import "../OnegramExtensions/OGExtensionPeer.h"
#import "../OnegramExtensions/OGExtensionSession.h"

static NSString *const OGSiriUserHandlePrefix = @"TGCA";

static NSString *OGSiriUserHandle(int64_t userId)
{
    return [NSString stringWithFormat:@"%@%lld", OGSiriUserHandlePrefix, (long long)userId];
}

static int64_t OGSiriUserIdFromHandle(NSString *handle)
{
    return [handle hasPrefix:OGSiriUserHandlePrefix] ? [[handle substringFromIndex:OGSiriUserHandlePrefix.length] longLongValue] : 0;
}

static int64_t OGSiriUserIdForPerson(INPerson *person)
{
    int64_t userId = OGSiriUserIdFromHandle(person.customIdentifier);
    return userId != 0 ? userId : OGSiriUserIdFromHandle(person.personHandle.value);
}

static INPerson *OGSiriPersonForPeer(OGExtensionPeer *peer)
{
    NSString *identifier = OGSiriUserHandle(peer.peerId);
    INPersonHandle *handle = peer.phoneNumber.length == 0 ? [[INPersonHandle alloc] initWithValue:identifier type:INPersonHandleTypeUnknown] : [[INPersonHandle alloc] initWithValue:peer.phoneNumber type:INPersonHandleTypePhoneNumber];
    return [[INPerson alloc] initWithPersonHandle:handle nameComponents:nil displayName:peer.title image:nil contactIdentifier:nil customIdentifier:identifier];
}

static NSUserActivity *OGSiriActivity(Class intentClass, NSArray *people)
{
    NSUserActivity *activity = [[NSUserActivity alloc] initWithActivityType:NSStringFromClass(intentClass)];
    int64_t userId = OGSiriUserIdForPerson(people.firstObject);
    if (userId != 0)
        activity.userInfo = @{@"handle": OGSiriUserHandle(userId)};
    return activity;
}

@interface IntentHandler () <INSendMessageIntentHandling, INStartAudioCallIntentHandling>

@end

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 130000
@interface IntentHandler () <INStartCallIntentHandling>

@end
#endif

@implementation IntentHandler
{
    OGExtensionAccount *_account;
}

- (id)handlerForIntent:(INIntent *)__unused intent
{
    return self;
}

- (OGExtensionAccount *)account
{
    @synchronized (self)
    {
        if (_account == nil)
        {
            OGExtensionAuthorization *authorization = [OGExtensionAuthorization storedAuthorization];
            if (!authorization.isProtected)
                _account = [authorization accountWithPasscode:nil];
        }
        return _account;
    }
}

- (NSArray *)phoneNumbersForPerson:(INPerson *)person
{
    NSMutableArray *phoneNumbers = [[NSMutableArray alloc] init];
    if (person.personHandle.type == INPersonHandleTypePhoneNumber && person.personHandle.value.length != 0)
        [phoneNumbers addObject:person.personHandle.value];
    if (person.contactIdentifier.length == 0 || [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized)
        return phoneNumbers;
    CNContact *contact = [[[CNContactStore alloc] init] unifiedContactWithIdentifier:person.contactIdentifier keysToFetch:@[CNContactPhoneNumbersKey] error:NULL];
    for (CNLabeledValue *phoneNumber in contact.phoneNumbers)
        [phoneNumbers addObject:[(CNPhoneNumber *)phoneNumber.value stringValue]];
    return phoneNumbers;
}

- (NSArray *)usersPassingTest:(bool (^)(OGExtensionPeer *peer))test
{
    NSMutableArray *users = [[NSMutableArray alloc] init];
    NSMutableSet *identifiers = [[NSMutableSet alloc] init];
    for (NSArray *peers in @[self.account.contacts, self.account.dialogs])
    {
        for (OGExtensionPeer *peer in peers)
        {
            if (!peer.isUser || [identifiers containsObject:@(peer.peerId)] || !test(peer))
                continue;
            [identifiers addObject:@(peer.peerId)];
            [users addObject:peer];
        }
    }
    return users;
}

- (NSArray *)usersMatchingPerson:(INPerson *)person
{
    OGExtensionPeer *user = [self.account userWithId:OGSiriUserIdForPerson(person)];
    if (user != nil)
        return @[user];

    NSArray *phoneNumbers = [self phoneNumbersForPerson:person];
    NSArray *users = [self usersPassingTest:^bool(OGExtensionPeer *peer)
    {
        for (NSString *phoneNumber in phoneNumbers)
        {
            if ([peer matchesPhoneNumber:phoneNumber])
                return true;
        }
        return false;
    }];
    NSString *name = [person.displayName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (users.count != 0 || name.length == 0)
        return users;
    return [self usersPassingTest:^bool(OGExtensionPeer *peer)
    {
        return [peer matchesQuery:name];
    }];
}

- (NSArray *)resolutionResultsForPeople:(NSArray *)people resultClass:(Class)resultClass
{
    if (people.count == 0)
        return @[[resultClass needsValue]];
    NSMutableArray *results = [[NSMutableArray alloc] init];
    for (INPerson *person in people)
    {
        if (self.account == nil)
        {
            [results addObject:[resultClass successWithResolvedPerson:person]];
            continue;
        }
        NSMutableArray *matches = [[NSMutableArray alloc] init];
        for (OGExtensionPeer *user in [self usersMatchingPerson:person])
            [matches addObject:OGSiriPersonForPeer(user)];
        if (matches.count == 0)
            [results addObject:[resultClass unsupported]];
        else if (matches.count == 1)
            [results addObject:[resultClass successWithResolvedPerson:matches[0]]];
        else
            [results addObject:[resultClass disambiguationWithPeopleToDisambiguate:matches]];
    }
    return results;
}

- (NSArray *)resolvedUsersForPeople:(NSArray *)people
{
    NSMutableArray *users = [[NSMutableArray alloc] init];
    for (INPerson *person in people)
    {
        OGExtensionPeer *user = [self.account userWithId:OGSiriUserIdForPerson(person)];
        if (user == nil)
            return nil;
        [users addObject:user];
    }
    return users.count == 0 ? nil : users;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
- (void)resolveRecipientsForSendMessage:(INSendMessageIntent *)intent completion:(void (^)(NSArray<INSendMessageRecipientResolutionResult *> *results))completion
{
    completion([self resolutionResultsForPeople:intent.recipients resultClass:[INSendMessageRecipientResolutionResult class]]);
}
#else
- (void)resolveRecipientsForSendMessage:(INSendMessageIntent *)intent withCompletion:(void (^)(NSArray<INPersonResolutionResult *> *results))completion
{
    completion([self resolutionResultsForPeople:intent.recipients resultClass:[INPersonResolutionResult class]]);
}
#endif

- (void)resolveContentForSendMessage:(INSendMessageIntent *)intent withCompletion:(void (^)(INStringResolutionResult *result))completion
{
    completion(intent.content.length == 0 ? [INStringResolutionResult needsValue] : [INStringResolutionResult successWithResolvedString:intent.content]);
}

- (INSendMessageIntentResponse *)sendMessageResponseWithCode:(INSendMessageIntentResponseCode)code intent:(INSendMessageIntent *)intent
{
    return [[INSendMessageIntentResponse alloc] initWithCode:code userActivity:OGSiriActivity([INSendMessageIntent class], intent.recipients)];
}

- (bool)canSendMessages
{
    return self.account != nil && !self.account.requiresTunnel;
}

- (void)confirmSendMessage:(INSendMessageIntent *)intent completion:(void (^)(INSendMessageIntentResponse *response))completion
{
    completion([self sendMessageResponseWithCode:[self canSendMessages] ? INSendMessageIntentResponseCodeReady : INSendMessageIntentResponseCodeFailureRequiringAppLaunch intent:intent]);
}

- (void)handleSendMessage:(INSendMessageIntent *)intent completion:(void (^)(INSendMessageIntentResponse *response))completion
{
    NSArray *users = [self resolvedUsersForPeople:intent.recipients];
    if (![self canSendMessages] || users == nil || intent.content.length == 0)
    {
        completion([self sendMessageResponseWithCode:INSendMessageIntentResponseCodeFailureRequiringAppLaunch intent:intent]);
        return;
    }

    OGExtensionSession *session = [[OGExtensionSession alloc] initWithAccount:self.account];
    __block NSUInteger remaining = users.count;
    __block bool failed = false;
    for (OGExtensionPeer *user in users)
    {
        [session sendText:intent.content toPeer:user completion:^(NSError *error)
        {
            failed = failed || error != nil;
            remaining--;
            if (remaining != 0)
                return;
            [session stop];
            completion([self sendMessageResponseWithCode:failed ? INSendMessageIntentResponseCodeFailure : INSendMessageIntentResponseCodeSuccess intent:intent]);
        }];
    }
}

- (void)resolveContactsForStartAudioCall:(INStartAudioCallIntent *)intent withCompletion:(void (^)(NSArray<INPersonResolutionResult *> *results))completion
{
    completion([self resolutionResultsForPeople:intent.contacts resultClass:[INPersonResolutionResult class]]);
}

- (void)handleStartAudioCall:(INStartAudioCallIntent *)intent completion:(void (^)(INStartAudioCallIntentResponse *response))completion
{
    INStartAudioCallIntentResponseCode code = [self resolvedUsersForPeople:intent.contacts] == nil ? INStartAudioCallIntentResponseCodeFailureRequiringAppLaunch : INStartAudioCallIntentResponseCodeContinueInApp;
    completion([[INStartAudioCallIntentResponse alloc] initWithCode:code userActivity:OGSiriActivity([INStartAudioCallIntent class], intent.contacts)]);
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 130000
- (void)resolveContactsForStartCall:(INStartCallIntent *)intent withCompletion:(void (^)(NSArray<INStartCallContactResolutionResult *> *results))completion API_AVAILABLE(ios(13.0))
{
    completion([self resolutionResultsForPeople:intent.contacts resultClass:[INStartCallContactResolutionResult class]]);
}

- (void)handleStartCall:(INStartCallIntent *)intent completion:(void (^)(INStartCallIntentResponse *response))completion API_AVAILABLE(ios(13.0))
{
    INStartCallIntentResponseCode code = [self resolvedUsersForPeople:intent.contacts] == nil ? INStartCallIntentResponseCodeFailureRequiringAppLaunch : INStartCallIntentResponseCodeContinueInApp;
    completion([[INStartCallIntentResponse alloc] initWithCode:code userActivity:OGSiriActivity([INStartCallIntent class], intent.contacts)]);
}
#endif

@end
