#import "TGBotSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGTelegramNetworking.h"

#import "TGTelegraph.h"

#import "TL/TLMetaScheme.h"
#import "TLChat$chat.h"

#import "TLUpdates+TG.h"
#import "TGUserDataRequestBuilder.h"
#import "TGMessage+Telegraph.h"
#import "TGConversation+Telegraph.h"
#import "TGConversationAddMessagesActor.h"
#import "TGMediaOriginInfo+Telegraph.h"

#import "TGBotContextResults.h"
#import "TGBotContextExternalResult.h"
#import "TGBotContextMediaResult.h"

#import "TLWebPage$webPageExternal.h"
#import "TGWebPageMediaAttachment+Telegraph.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGImageMediaAttachment+Telegraph.h"
#import "TGWebDocument+Telegraph.h"

#import "TLMessages_BotResults$botResults.h"

#import "TLWebPage_manual.h"
#import "TLBotInlineResult$botInlineResult.h"

#import "TLBotInlineMessage$botInlineMessageMediaAuto.h"
#import "TLBotInlineMessage$botInlineMessageText.h"
#import "TLBotInlineMessage$botInlineMessageMediaGeo.h"
#import "TLBotInlineMessage$botInlineMessageMediaVenue.h"
#import "TLBotInlineMessage$botInlineMessageMediaContact.h"

#import "TGBotContextResultSendMessageAuto.h"
#import "TGBotContextResultSendMessageText.h"
#import "TGBotContextResultSendMessageGeo.h"
#import "TGBotContextResultSendMessageContact.h"

#import "TLUserFull$userFull.h"

#import "TLmessages_BotCallbackAnswer$botCallbackAnswer.h"

#import "TLRPCmessages_getInlineBotResults.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGLocationSignals.h"

#import "TLBotInlineResult$botInlineMediaResult.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"

#import "TLRPCmessages_getBotCallbackAnswer.h"
#import "TLRPCmessages_sendMedia_manual.h"
#import "TLRPCmessages_forwardMessages.h"

#import "../OnegramRuntime/OGRemoteClock.h"
#import "TGStarsPaymentSignals.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"

@implementation TGBotSignals

+ (TGBotInfo *)botInfoForInfo:(TLBotInfo *)info
{
    if ([info isKindOfClass:[TLBotInfo$botInfo class]])
    {
        TLBotInfo$botInfo *concreteBotInfo = (TLBotInfo$botInfo *)info;
        NSMutableArray *commands = [[NSMutableArray alloc] init];
        for (TLBotCommand *command in concreteBotInfo.commands)
        {
            [commands addObject:[[TGBotComandInfo alloc] initWithCommand:command.command commandDescription:command.n_description]];
        }
        TGBotInfo *botInfo = [[TGBotInfo alloc] initWithVersion:INT32_MAX shortDescription:nil botDescription:concreteBotInfo.n_description commandList:commands];
        return botInfo;
    }
    else
        return nil;
}

+ (TGBotReplyMarkup *)botReplyMarkupForMarkup:(TLReplyMarkup *)markup userId:(int64_t)userId messageId:(int32_t)messageId hidePreviousMarkup:(bool *)hidePreviousMarkup forceReply:(bool *)forceReply onlyIfRelevantToUser:(bool *)onlyIfRelevantToUser
{
    if ([markup isKindOfClass:[TLReplyMarkup$replyKeyboardMarkup class]])
    {
        TLReplyMarkup$replyKeyboardMarkup *concreteMarkup = (TLReplyMarkup$replyKeyboardMarkup *)markup;
        
        NSMutableArray *rows = [[NSMutableArray alloc] init];
        for (TLKeyboardButtonRow *rowInfo in concreteMarkup.rows)
        {
            NSMutableArray *buttons = [[NSMutableArray alloc] init];
            for (TLKeyboardButton *button in rowInfo.buttons)
            {
                id<NSCoding, PSCoding> action = nil;
                
                if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonUrl class]]) {
                    action = [[TGBotReplyMarkupButtonActionUrl alloc] initWithUrl:((TLKeyboardButton$keyboardButtonUrl *)button).url];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonCallback class]]) {
                    action = [[TGBotReplyMarkupButtonActionCallback alloc] initWithData:((TLKeyboardButton$keyboardButtonCallback *)button).data];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonRequestPhone class]]) {
                    action = [[TGBotReplyMarkupButtonActionRequestPhone alloc] init];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonRequestGeoLocation class]]) {
                    action = [[TGBotReplyMarkupButtonActionRequestLocation alloc] init];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonSwitchInline class]]) {
                    action = [[TGBotReplyMarkupButtonActionSwitchInline alloc] initWithQuery:((TLKeyboardButton$keyboardButtonSwitchInline *)button).query samePeer:((TLKeyboardButton$keyboardButtonSwitchInline *)button).flags & (1 << 0)];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonGame class]]) {
                    TLKeyboardButton$keyboardButtonGame *gameButton = (TLKeyboardButton$keyboardButtonGame *)button;
                    action = [[TGBotReplyMarkupButtonActionGame alloc] initWithText:gameButton.text];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonBuy class]]) {
                    TLKeyboardButton$keyboardButtonBuy *purchaseButton = (TLKeyboardButton$keyboardButtonBuy *)button;
                    action = [[TGBotReplyMarkupButtonActionPurchase alloc] initWithText:purchaseButton.text];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonWebView class]]) {
                    action = [[TGBotReplyMarkupButtonActionWebApp alloc] initWithUrl:((TLKeyboardButton$keyboardButtonWebView *)button).url fromKeyboard:true];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonCopy class]]) {
                    action = [[TGBotReplyMarkupButtonActionCopyText alloc] initWithText:((TLKeyboardButton$keyboardButtonCopy *)button).copiedText];
                }
                
                [buttons addObject:[[TGBotReplyMarkupButton alloc] initWithText:button.text action:action]];
            }
            [rows addObject:[[TGBotReplyMarkupRow alloc] initWithButtons:buttons]];
        }
        
        if (onlyIfRelevantToUser)
           *onlyIfRelevantToUser = concreteMarkup.flags & (1 << 2);
        
        return [[TGBotReplyMarkup alloc] initWithUserId:userId messageId:messageId rows:rows matchDefaultHeight:(concreteMarkup.flags & (1 << 0)) == 0 hideKeyboardOnActivation:(concreteMarkup.flags & (1 << 1)) != 0 alreadyActivated:false manuallyHidden:false isInline:false];
    }
    else if ([markup isKindOfClass:[TLReplyMarkup$replyInlineMarkup class]]) {
        TLReplyMarkup$replyInlineMarkup *concreteMarkup = (TLReplyMarkup$replyInlineMarkup *)markup;
        
        NSMutableArray *rows = [[NSMutableArray alloc] init];
        for (TLKeyboardButtonRow *rowInfo in concreteMarkup.rows)
        {
            NSMutableArray *buttons = [[NSMutableArray alloc] init];
            for (TLKeyboardButton *button in rowInfo.buttons)
            {
                id<NSCoding, PSCoding> action = nil;
                
                if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonUrl class]]) {
                    action = [[TGBotReplyMarkupButtonActionUrl alloc] initWithUrl:((TLKeyboardButton$keyboardButtonUrl *)button).url];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonCallback class]]) {
                    action = [[TGBotReplyMarkupButtonActionCallback alloc] initWithData:((TLKeyboardButton$keyboardButtonCallback *)button).data];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonRequestPhone class]]) {
                    action = [[TGBotReplyMarkupButtonActionRequestPhone alloc] init];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonRequestGeoLocation class]]) {
                    action = [[TGBotReplyMarkupButtonActionRequestLocation alloc] init];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonSwitchInline class]]) {
                    action = [[TGBotReplyMarkupButtonActionSwitchInline alloc] initWithQuery:((TLKeyboardButton$keyboardButtonSwitchInline *)button).query samePeer:((TLKeyboardButton$keyboardButtonSwitchInline *)button).flags & (1 << 0)];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonGame class]]) {
                    TLKeyboardButton$keyboardButtonGame *gameButton = (TLKeyboardButton$keyboardButtonGame *)button;
                    action = [[TGBotReplyMarkupButtonActionGame alloc] initWithText:gameButton.text];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonBuy class]]) {
                    TLKeyboardButton$keyboardButtonBuy *purchaseButton = (TLKeyboardButton$keyboardButtonBuy *)button;
                    action = [[TGBotReplyMarkupButtonActionPurchase alloc] initWithText:purchaseButton.text];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonWebView class]]) {
                    action = [[TGBotReplyMarkupButtonActionWebApp alloc] initWithUrl:((TLKeyboardButton$keyboardButtonWebView *)button).url fromKeyboard:false];
                } else if ([button isKindOfClass:[TLKeyboardButton$keyboardButtonCopy class]]) {
                    action = [[TGBotReplyMarkupButtonActionCopyText alloc] initWithText:((TLKeyboardButton$keyboardButtonCopy *)button).copiedText];
                }
                
                [buttons addObject:[[TGBotReplyMarkupButton alloc] initWithText:button.text action:action]];
            }
            [rows addObject:[[TGBotReplyMarkupRow alloc] initWithButtons:buttons]];
        }
        
        return [[TGBotReplyMarkup alloc] initWithUserId:userId messageId:messageId rows:rows matchDefaultHeight:false hideKeyboardOnActivation:false alreadyActivated:false manuallyHidden:false isInline:true];
    }
    else if ([markup isKindOfClass:[TLReplyMarkup$replyKeyboardHide class]])
    {
        TLReplyMarkup$replyKeyboardHide *concreteMarkup = (TLReplyMarkup$replyKeyboardHide *)markup;
        
        if (hidePreviousMarkup)
           *hidePreviousMarkup = true;
        if (onlyIfRelevantToUser)
           *onlyIfRelevantToUser = concreteMarkup.flags & (1 << 2);
        return nil;
    }
    else if ([markup isKindOfClass:[TLReplyMarkup$replyKeyboardForceReply class]])
    {
        TLReplyMarkup$replyKeyboardForceReply *concreteMarkup = (TLReplyMarkup$replyKeyboardForceReply *)markup;
        if (forceReply)
           *forceReply = true;
        if (onlyIfRelevantToUser)
           *onlyIfRelevantToUser = concreteMarkup.flags & (1 << 2);
    }
    
    return nil;
}

+ (SSignal *)botInfoForUserId:(int64_t)userId
{
    SSignal *cached = [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGUser *user = [TGDatabaseInstance() loadUser:userId];
        TGBotInfo *botInfo = [TGDatabaseInstance() botInfoForUserId:userId];
        if (botInfo == nil)
            [subscriber putError:nil];
        else
        {
            [subscriber putNext:botInfo];
            if (botInfo.version < user.botInfoVersion)
                [subscriber putError:nil];
            else
                [subscriber putCompletion];
        }
        return nil;
    }];
    
    return [cached catch:^SSignal *(__unused id error)
    {
        TLRPCusers_getFullUser$users_getFullUser *getFullUser = [[TLRPCusers_getFullUser$users_getFullUser alloc] init];
        getFullUser.n_id = [TGTelegraphInstance createInputUserForUid:userId];
        SSignal *remote = [[[TGTelegramNetworking instance] requestSignal:getFullUser] mapToSignal:^SSignal *(TLUserFull$userFull *result)
        {
            TGBotInfo *botInfo = [self botInfoForInfo:result.bot_info];
            if (botInfo != nil)
            {
                [TGDatabaseInstance() storeBotInfo:botInfo forUserId:userId];
                return [SSignal single:botInfo];
            }
            else
                return [SSignal fail:nil];
        }];
        
        return remote;
    }];
}

+ (SSignal *)botStartForUserId:(int64_t)userId payload:(NSString *)payload
{
    TLRPCmessages_startBot$messages_startBot *startBot = [[TLRPCmessages_startBot$messages_startBot alloc] init];
    startBot.bot = [TGTelegraphInstance createInputUserForUid:userId];
    startBot.peer = [TGTelegraphInstance createInputPeerForConversation:userId accessHash:0];
    int64_t randomId = 0;
    arc4random_buf(&randomId, 8);
    startBot.random_id = randomId;
    startBot.start_param = payload;
    
    return [[[TGTelegramNetworking instance] requestSignal:startBot] map:^id(TLUpdates *updates)
    {
        [[TGTelegramNetworking instance] addUpdates:updates];
        
        return nil;
    }];
}

+ (SSignal *)botInviteUserId:(int64_t)userId toPeerId:(int64_t)peerId accessHash:(int64_t)accessHash payload:(NSString *)payload {
    TLRPCmessages_startBot$messages_startBot *startBot = [[TLRPCmessages_startBot$messages_startBot alloc] init];
    startBot.bot = [TGTelegraphInstance createInputUserForUid:userId];
    startBot.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    int64_t randomId = 0;
    arc4random_buf(&randomId, 8);
    startBot.random_id = randomId;
    startBot.start_param = payload;
    
    return [[[TGTelegramNetworking instance] requestSignal:startBot] map:^id(TLUpdates *updates)
    {
        [TGUserDataRequestBuilder executeUserDataUpdate:updates.users];
        
        NSMutableArray *channelsFromUpdates = [[NSMutableArray alloc] init];
        for (TLChat *chat in [updates chats]) {
            TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chat];
            if (conversation.isChannel) {
                [channelsFromUpdates addObject:conversation];
            }
        }
        
        if (channelsFromUpdates.count != 0) {
            [TGDatabaseInstance() updateChannels:channelsFromUpdates];
        }
        
        if (!TGPeerIdIsChannel(peerId)) {
            TGConversation *chatConversation = nil;
            
            if (updates.chats.count != 0)
            {
                NSMutableDictionary *chats = [[NSMutableDictionary alloc] init];
                
                TGMessage *message = updates.messages.count == 0 ? nil : [[TGMessage alloc] initWithTelegraphMessageDesc:updates.messages.firstObject];
                
                for (TLChat *chatDesc in updates.chats)
                {
                    TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chatDesc];
                    if (conversation != nil)
                    {
                        if (chatConversation == nil)
                        {
                            chatConversation = conversation;
                            
                            TGConversation *oldConversation = [TGDatabaseInstance() loadConversationWithId:chatConversation.conversationId];
                            chatConversation.chatParticipants = [oldConversation.chatParticipants copy];
                            
                            if ([chatDesc isKindOfClass:[TLChat$chat class]])
                            {
                                chatConversation.chatParticipants.version = ((TLChat$chat *)chatDesc).version;
                                chatConversation.chatVersion = ((TLChat$chat *)chatDesc).version;
                            }
                            
                            if (![chatConversation.chatParticipants.chatParticipantUids containsObject:@(userId)])
                            {
                                NSMutableArray *newUids = [[NSMutableArray alloc] initWithArray:chatConversation.chatParticipants.chatParticipantUids];
                                [newUids addObject:@(userId)];
                                chatConversation.chatParticipants.chatParticipantUids = newUids;
                                
                                NSMutableDictionary *newInvitedBy = [[NSMutableDictionary alloc] initWithDictionary:chatConversation.chatParticipants.chatInvitedBy];
                                [newInvitedBy setObject:@(TGTelegraphInstance.clientUserId) forKey:@(userId)];
                                chatConversation.chatParticipants.chatInvitedBy = newInvitedBy;
                                
                                NSMutableDictionary *newInvitedDates = [[NSMutableDictionary alloc] initWithDictionary:chatConversation.chatParticipants.chatInvitedDates];
                                [newInvitedDates setObject:@(message.date) forKey:@(userId)];
                                chatConversation.chatParticipants.chatInvitedDates = newInvitedDates;
                            }
                            
                            conversation = chatConversation;
                        }
                        
                        [chats setObject:conversation forKey:[[NSNumber alloc] initWithLongLong:conversation.conversationId]];
                    }
                }
                
                [TGDatabaseInstance() transactionAddMessages:message != nil ? @[message] : @[] updateConversationDatas:chats notifyAdded:true];
            }
        }
        
        [[TGTelegramNetworking instance] addUpdates:updates];
        
        return nil;
    }];
}

+ (SSignal *)userLocationForInlineBot:(int64_t)userId force:(bool)force {
    return [[SSignal defer:^SSignal *{
        static NSMutableDictionary *disabledTimestamps = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            disabledTimestamps = [[NSMutableDictionary alloc] init];
        });
        
        NSTimeInterval disabledTimestamp = 0.0;
        @synchronized (disabledTimestamps) {
            disabledTimestamp = [disabledTimestamps[@(userId)] doubleValue];
        }
        
        NSData *data = [TGDatabaseInstance() conversationCustomPropertySync:userId name:murMurHash32(@"botLocationAccessGranted")];
    
        if (data != nil || force) {
            return [SSignal single:@true];
        } else if (disabledTimestamp > CFAbsoluteTimeGetCurrent() - 10.0 * 60.0) {
            return [SSignal single:@false];
        } else {
            return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
                [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Conversation.ShareBotLocationConfirmationTitle") message:TGLocalized(@"Conversation.ShareInlineBotLocationConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed) {
                    if (okButtonPressed) {
                        int8_t one = 1;
                        [TGDatabaseInstance() setConversationCustomProperty:userId name:murMurHash32(@"botLocationAccessGranted") value:[NSData dataWithBytes:&one length:1]];
                        [subscriber putNext:@true];
                        [subscriber putCompletion];
                    } else {
                        @synchronized (disabledTimestamps) {
                            disabledTimestamps[@(userId)] = @(CFAbsoluteTimeGetCurrent());
                        }
                        [subscriber putNext:@false];
                        [subscriber putCompletion];
                    }
                } disableKeyboardWorkaround:false];
                
                return nil;
            }] startOn:[SQueue mainQueue]];
        }
    }] mapToSignal:^SSignal *(id next) {
        if ([next boolValue]) {
            SVariable *locationRequired = [[SVariable alloc] init];
            [locationRequired set:[SSignal single:@true]];
            return [TGLocationSignals userLocation:locationRequired];
        } else {
            return [SSignal single:nil];
        }
    }];
}

+ (SSignal *)botContextResultForUserId:(int64_t)userId peerId:(int64_t)peerId accessHash:(int64_t)accessHash query:(NSString *)query geoPoint:(SSignal *)__unused geoPoint offset:(NSString *)offset forceAllowLocation:(bool)forceAllowLocation {
    return [[TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id{
        return [TGDatabaseInstance() loadUser:userId];
    }] mapToSignal:^SSignal *(TGUser *user) {
        if (user != nil) {
            SSignal *geoSignal = [SSignal single:nil];
            if (user.botInlineGeo) {
                geoSignal = [[self userLocationForInlineBot:userId force:forceAllowLocation] take:1];
            }
            return [geoSignal mapToSignal:^SSignal *(CLLocation *location) {
                TLRPCmessages_getInlineBotResults *getContextBotResults = [[TLRPCmessages_getInlineBotResults alloc] init];
                TLInputUser$inputUser *inputUser = [[TLInputUser$inputUser alloc] init];
                inputUser.user_id = user.uid;
                inputUser.access_hash = user.phoneNumberHash;
                if (peerId != 0) {
                    getContextBotResults.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
                } else {
                    getContextBotResults.peer = [[TLInputPeer$inputPeerEmpty alloc] init];
                }
                getContextBotResults.bot = inputUser;
                getContextBotResults.query = query;
                getContextBotResults.offset = offset;
                if (location != nil) {
                    getContextBotResults.flags |= (1 << 0);
                    TLInputGeoPoint$inputGeoPoint *geoPoint = [[TLInputGeoPoint$inputGeoPoint alloc] init];
                    geoPoint.lat = location.coordinate.latitude;
                    geoPoint.n_long = location.coordinate.longitude;
                    getContextBotResults.geo_point = geoPoint;
                }
                
                return [[TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id {
                    NSMutableData *request = [[NSMutableData alloc] init];
                    int32_t magic = 0x751236f4;
                    [request appendBytes:&magic length:4];
                    int64_t userId = user.uid;
                    [request appendBytes:&userId length:4];
                    int64_t localPeerId = peerId;
                    [request appendBytes:&localPeerId length:8];
                    [request appendData:[query dataUsingEncoding:NSUTF8StringEncoding]];
                    [request appendData:[offset dataUsingEncoding:NSUTF8StringEncoding]];
                    
                    NSData *response = location != nil ? nil : [TGDatabaseInstance() _cachedBotCallbackResponse:request];
                    TGBotContextResults *result = nil;
                    @try {
                        if (response != nil) {
                            NSDictionary *maybeResult = [NSKeyedUnarchiver unarchiveObjectWithData:response];
                            if ([maybeResult respondsToSelector:@selector(objectForKey:)]) {
                                if ([maybeResult[@"result"] isKindOfClass:[TGBotContextResults class]]) {
                                    int32_t timestamp = (int32_t)OGRemoteClockTime();
                                    if (maybeResult[@"cacheTime"] != nil && maybeResult[@"cacheTimestamp"] != nil && timestamp <= ([maybeResult[@"cacheTimestamp"] intValue] + [maybeResult[@"cacheTime"] intValue])) {
                                        result = maybeResult[@"result"];
                                    }
                                }
                            }
                        }
                    } @catch (__unused NSException *e) {
                    }
                    
                    if (result != nil) {
                        return [SSignal single:result];
                    }
                    
                    SSignal *ensuredGeoSignal = [[[TGTelegramNetworking instance] requestSignal:getContextBotResults] catch:^SSignal *(id error) {
                        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
                        if ([errorType isEqual:@"BOT_INLINE_GEO_REQUIRED"]) {
                            SSignal *geoSignal = [[self userLocationForInlineBot:userId force:forceAllowLocation] take:1];
                            return [geoSignal mapToSignal:^SSignal *(CLLocation *location) {
                                TLRPCmessages_getInlineBotResults *getContextBotResults = [[TLRPCmessages_getInlineBotResults alloc] init];
                                TLInputUser$inputUser *inputUser = [[TLInputUser$inputUser alloc] init];
                                inputUser.user_id = user.uid;
                                inputUser.access_hash = user.phoneNumberHash;
                                getContextBotResults.bot = inputUser;
                                getContextBotResults.query = query;
                                getContextBotResults.offset = offset;
                                if (location != nil) {
                                    getContextBotResults.flags |= (1 << 0);
                                    TLInputGeoPoint$inputGeoPoint *geoPoint = [[TLInputGeoPoint$inputGeoPoint alloc] init];
                                    geoPoint.lat = location.coordinate.latitude;
                                    geoPoint.n_long = location.coordinate.longitude;
                                    getContextBotResults.geo_point = geoPoint;
                                }
                                return [[TGTelegramNetworking instance] requestSignal:getContextBotResults];
                            }];
                        }
                        return [SSignal fail:error];
                    }];
                    
                    return [ensuredGeoSignal map:^id(TLMessages_BotResults$botResults *result) {
                        NSMutableArray *array = [[NSMutableArray alloc] init];
                        
                        for (TLBotInlineResult *item in result.results) {
                            if ([item isKindOfClass:[TLBotInlineResult$botInlineMediaResult class]]) {
                                TLBotInlineResult$botInlineMediaResult *concreteResult = (TLBotInlineResult$botInlineMediaResult *)item;
                                
                                TGImageMediaAttachment *photo = nil;
                                if (concreteResult.photo != nil) {
                                    photo = [[TGImageMediaAttachment alloc] initWithTelegraphDesc:concreteResult.photo];
                                    photo.originInfo = [TGMediaOriginInfo mediaOriginInfoForPhoto:concreteResult.photo];
                                }
                                
                                TGDocumentMediaAttachment *document = nil;
                                if (concreteResult.document != nil) {
                                    document = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:concreteResult.document];
                                    document.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:concreteResult.document];
                                }
                                
                                [array addObject:[[TGBotContextMediaResult alloc] initWithQueryId:result.query_id resultId:concreteResult.n_id type:concreteResult.type photo:photo document:document title:concreteResult.title resultDescription:concreteResult.n_description sendMessage:[self parseBotContextSendMessage:concreteResult.send_message]]];
                            } else if ([item isKindOfClass:[TLBotInlineResult$botInlineResult class]]) {
                                TLBotInlineResult$botInlineResult *concreteResult = (TLBotInlineResult$botInlineResult *)item;
                                [array addObject:[[TGBotContextExternalResult alloc] initWithQueryId:result.query_id resultId:concreteResult.n_id sendMessage:[self parseBotContextSendMessage:concreteResult.send_message] url:concreteResult.url displayUrl:concreteResult.url type:concreteResult.type title:concreteResult.title pageDescription:concreteResult.n_description thumb:[[TGWebDocument alloc] initWithTL:concreteResult.thumb] content:[[TGWebDocument alloc] initWithTL:concreteResult.content]]];
                            }
                        }
                        
                        TGBotContextResultsSwitchPm *switchPm = nil;
                        if (result.switch_pm != nil) {
                            switchPm = [[TGBotContextResultsSwitchPm alloc] initWithText:result.switch_pm.text startParam:result.switch_pm.start_param];
                        }
                        
                        TGBotContextResults *apiResults = [[TGBotContextResults alloc] initWithUserId:userId peerId:peerId accessHash:accessHash isMedia:result.isMedia query:query nextOffset:result.next_offset results:array switchPm:switchPm];
                        if (location == nil && result.cache_time > 0) {
                            @try {
                                int32_t cacheTime = result.cache_time;
                                int32_t timestamp = (int32_t)OGRemoteClockTime();
                                NSData *data = [NSKeyedArchiver archivedDataWithRootObject:@{@"result": apiResults, @"cacheTimestamp": @(timestamp), @"cacheTime": @(cacheTime)}];
                                [TGDatabaseInstance() cacheBotCallbackResponse:request response:data];
                            } @catch(__unused NSException *e) {
                            }
                        }
                        
                        return apiResults;
                    }];
                }] switchToLatest];
            }];
        } else {
            return [SSignal fail:nil];
        }
    }];
}
            
+ (id)parseBotContextSendMessage:(TLBotInlineMessage *)message {
    if ([message isKindOfClass:[TLBotInlineMessage$botInlineMessageMediaAuto class]]) {
        TLBotInlineMessage$botInlineMessageMediaAuto *concreteMessage = ((TLBotInlineMessage$botInlineMessageMediaAuto *)message);
        TGBotReplyMarkup *replyMarkup = nil;
        if (concreteMessage.reply_markup != nil) {
            replyMarkup = [self botReplyMarkupForMarkup:concreteMessage.reply_markup userId:0 messageId:0 hidePreviousMarkup:NULL forceReply:NULL onlyIfRelevantToUser:NULL];
        }
        return [[TGBotContextResultSendMessageAuto alloc] initWithText:((TLBotInlineMessage$botInlineMessageMediaAuto *)message).message entities:[TGMessage parseTelegraphEntities:((TLBotInlineMessage$botInlineMessageMediaAuto *)message).entities] replyMarkup:replyMarkup];
    } else if ([message isKindOfClass:[TLBotInlineMessage$botInlineMessageText class]]) {
        TLBotInlineMessage$botInlineMessageText *concreteMessage = (TLBotInlineMessage$botInlineMessageText *)message;
        TGBotReplyMarkup *replyMarkup = nil;
        if (concreteMessage.reply_markup != nil) {
            replyMarkup = [self botReplyMarkupForMarkup:concreteMessage.reply_markup userId:0 messageId:0 hidePreviousMarkup:NULL forceReply:NULL onlyIfRelevantToUser:NULL];
        }
        return [[TGBotContextResultSendMessageText alloc] initWithMessage:concreteMessage.message entities:[TGMessage parseTelegraphEntities:concreteMessage.entities] noWebpage:concreteMessage.no_webpage replyMarkup:replyMarkup];
    } else if ([message isKindOfClass:[TLBotInlineMessage$botInlineMessageMediaGeo class]]) {
        TLBotInlineMessage$botInlineMessageMediaGeo *concreteMessage = (TLBotInlineMessage$botInlineMessageMediaGeo *)message;
        TGLocationMediaAttachment *locationMediaAttachment = [[TGLocationMediaAttachment alloc] init];
        if ([concreteMessage.geo_point isKindOfClass:[TLGeoPoint$geoPoint class]]) {
            TLGeoPoint$geoPoint *concreteGeo = (TLGeoPoint$geoPoint *)concreteMessage.geo_point;
            locationMediaAttachment.latitude = concreteGeo.lat;
            locationMediaAttachment.longitude = concreteGeo.n_long;
            locationMediaAttachment.period = concreteMessage.period;
            
            TGBotReplyMarkup *replyMarkup = nil;
            if (concreteMessage.reply_markup != nil) {
                replyMarkup = [self botReplyMarkupForMarkup:concreteMessage.reply_markup userId:0 messageId:0 hidePreviousMarkup:NULL forceReply:NULL onlyIfRelevantToUser:NULL];
            }
            
            return [[TGBotContextResultSendMessageGeo alloc] initWithLocation:locationMediaAttachment replyMarkup:replyMarkup];
        }
    } else if ([message isKindOfClass:[TLBotInlineMessage$botInlineMessageMediaVenue class]]) {
        TLBotInlineMessage$botInlineMessageMediaVenue *concreteMessage = (TLBotInlineMessage$botInlineMessageMediaVenue *)message;
        TGLocationMediaAttachment *locationMediaAttachment = [[TGLocationMediaAttachment alloc] init];
        if ([concreteMessage.geo_point isKindOfClass:[TLGeoPoint$geoPoint class]]) {
            TLGeoPoint$geoPoint *concreteGeo = (TLGeoPoint$geoPoint *)concreteMessage.geo_point;
            
            locationMediaAttachment.latitude = concreteGeo.lat;
            locationMediaAttachment.longitude = concreteGeo.n_long;
            
            TGVenueAttachment *venue = [[TGVenueAttachment alloc] initWithTitle:concreteMessage.title address:concreteMessage.address provider:concreteMessage.provider venueId:concreteMessage.venue_id type:concreteMessage.venue_type];
            
            locationMediaAttachment.venue = venue;
            
            TGBotReplyMarkup *replyMarkup = nil;
            if (concreteMessage.reply_markup != nil) {
                replyMarkup = [self botReplyMarkupForMarkup:concreteMessage.reply_markup userId:0 messageId:0 hidePreviousMarkup:NULL forceReply:NULL onlyIfRelevantToUser:NULL];
            }
            
            return [[TGBotContextResultSendMessageGeo alloc] initWithLocation:locationMediaAttachment replyMarkup:replyMarkup];
        }
    } else if ([message isKindOfClass:[TLBotInlineMessage$botInlineMessageMediaContact class]]) {
        TLBotInlineMessage$botInlineMessageMediaContact *concreteMessage = (TLBotInlineMessage$botInlineMessageMediaContact *)message;
        TGContactMediaAttachment *contactAttachment = [[TGContactMediaAttachment alloc] init];
        contactAttachment.firstName = concreteMessage.first_name;
        contactAttachment.lastName = concreteMessage.last_name;
        contactAttachment.phoneNumber = concreteMessage.phone_number;
        contactAttachment.vcard = concreteMessage.vcard;
        
        TGBotReplyMarkup *replyMarkup = nil;
        if (concreteMessage.reply_markup != nil) {
            replyMarkup = [self botReplyMarkupForMarkup:concreteMessage.reply_markup userId:0 messageId:0 hidePreviousMarkup:NULL forceReply:NULL onlyIfRelevantToUser:NULL];
        }
        
        return [[TGBotContextResultSendMessageContact alloc] initWithContact:contactAttachment replyMarkup:replyMarkup];
    }
    return nil;
}

+ (SSignal *)botCallback:(int64_t)conversationId accessHash:(int64_t)accessHash messageId:(int32_t)messageId data:(NSData *)data isGame:(bool)isGame {
    return [[TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id{
        NSMutableData *request = [[NSMutableData alloc] init];
        int64_t peerId = conversationId;
        int64_t localAccessHash = accessHash;
        int32_t localMessageId = messageId;
        [request appendBytes:&peerId length:8];
        [request appendBytes:&localAccessHash length:8];
        [request appendBytes:&localMessageId length:4];
        if (data != nil) {
            [request appendData:data];
        }
        int8_t localIsGame = isGame ? 1 : 0;
        [request appendBytes:&localIsGame length:1];
        NSData *response = [TGDatabaseInstance() _cachedBotCallbackResponse:request];
        NSDictionary *result = nil;
        if (response != nil) {
            @try {
                NSDictionary *maybeResult = [NSKeyedUnarchiver unarchiveObjectWithData:response];
                if ([maybeResult respondsToSelector:@selector(objectForKey:)]) {
                    int32_t timestamp = (int32_t)OGRemoteClockTime();
                    if (maybeResult[@"cacheTime"] != nil && maybeResult[@"cacheTimestamp"] != nil && timestamp <= [maybeResult[@"cacheTimestamp"] intValue] + [maybeResult[@"cacheTime"] intValue]) {
                        result = maybeResult;
                    }
                }
            } @catch(__unused NSException *e) {
            }
        }
        if (result != nil) {
            return [SSignal single:result];
        } else {
            TLRPCmessages_getBotCallbackAnswer *getBotCallbackAnswer = [[TLRPCmessages_getBotCallbackAnswer alloc] init];
            getBotCallbackAnswer.peer = [TGTelegraphInstance createInputPeerForConversation:conversationId accessHash:accessHash];
            getBotCallbackAnswer.msg_id = messageId;
            getBotCallbackAnswer.data = data;
            getBotCallbackAnswer.game = isGame;
            return [[[[TGTelegramNetworking instance] requestSignal:getBotCallbackAnswer continueOnServerErrors:false failOnFloodErrors:false failOnServerErrorsImmediately:true] map:^id(TLmessages_BotCallbackAnswer$botCallbackAnswer *result) {
                NSDictionary *response = @{@"text": result.message == nil ? @"" : result.message, @"alert": @(result.alert), @"url": result.url == nil ? @"" : result.url, @"cacheTimestamp": @((int32_t)OGRemoteClockTime()), @"cacheTime": @(result.cache_time), @"nativeUI": @(result.flags & (1 << 4))};
                if (result.cache_time > 0) {
                    [TGDatabaseInstance() cacheBotCallbackResponse:request response:[NSKeyedArchiver archivedDataWithRootObject:response]];
                }
                return response;
            }] catch:^SSignal *(id error) {
                TGLog(@"BOT button in %lld/%d got no answer: %@", conversationId, messageId, error);
                return [SSignal fail:error];
            }];
        }
    }] switchToLatest];
}

+ (TLInputPeer *)inputPeerWithPeerId:(int64_t)peerId {
    if (TGPeerIdIsUser(peerId)) {
        TGUser *user = [TGDatabaseInstance() loadUser:peerId];
        if (user != nil) {
            TLInputPeer$inputPeerUser *inputPeerUser = [[TLInputPeer$inputPeerUser alloc] init];
            inputPeerUser.user_id = user.uid;
            inputPeerUser.access_hash = user.phoneNumberHash;
            return inputPeerUser;
        }
    } else {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        if (conversation != nil) {
            if (TGPeerIdIsChannel(peerId)) {
                TLInputPeer$inputPeerChannel *inputPeerChannel = [[TLInputPeer$inputPeerChannel alloc] init];
                inputPeerChannel.channel_id = TGChannelIdFromPeerId(peerId);
                inputPeerChannel.access_hash = conversation.accessHash;
                return inputPeerChannel;
            } else{
                TLInputPeer$inputPeerChat *inputPeerChat = [[TLInputPeer$inputPeerChat alloc] init];
                inputPeerChat.chat_id = TGGroupIdFromPeerId(peerId);
                return inputPeerChat;
            }
        }
    }
    return nil;
}

+ (SSignal *)shareBotGame:(int64_t)fromPeerId messageId:(int32_t)messageId toPeerId:(int64_t)peerId withScore:(bool)withScore {
    return [[TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id{
        TLInputPeer *fromPeer = [self inputPeerWithPeerId:fromPeerId];
        TLInputPeer *toPeer = [self inputPeerWithPeerId:peerId];
        
        if (fromPeer != nil && toPeer != nil) {
            return @[fromPeer, toPeer];
        } else {
            return nil;
        }
    }] mapToSignal:^SSignal *(NSArray *peers) {
        if (peers == nil) {
            return [SSignal fail:nil];
        } else {
            TLRPCmessages_forwardMessages$messages_forwardMessages *forwardMessages = [[TLRPCmessages_forwardMessages$messages_forwardMessages alloc] init];
            forwardMessages.flags |= (withScore ? (1 << 8) : 0);
            forwardMessages.from_peer = peers[0];
            forwardMessages.n_id = @[@(messageId)];
            int64_t randomId = 0;
            arc4random_buf(&randomId, 8);
            forwardMessages.random_id = @[@(randomId)];
            forwardMessages.to_peer = peers[1];
            
            return [[[TGTelegramNetworking instance] requestSignal:forwardMessages] mapToQueue:^SSignal *(TLUpdates *updates) {
                [[TGTelegramNetworking instance] addUpdates:updates];
                return [SSignal complete];
            }];
        }
    }];
}

+ (SSignal *)sendBotGame:(NSString *)shortName toPeerId:(int64_t)peerId botId:(int64_t)botId {
    return [[TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id{
        TLInputPeer *toPeer = [self inputPeerWithPeerId:peerId];
        TLInputUser *botUser = [TGTelegraphInstance createInputUserForUid:botId];
        if (toPeer == nil || botUser == nil) {
            return nil;
        } else {
            return @[toPeer, botUser];
        }
    }] mapToSignal:^SSignal *(NSArray *peers) {
        if (peers == nil) {
            return [SSignal fail:nil];
        } else {
            TLInputPeer *toPeer = peers[0];
            TLInputUser *botUser = peers[1];
            
            TLRPCmessages_sendMedia_manual *sendMedia = [[TLRPCmessages_sendMedia_manual alloc] init];
            sendMedia.peer = toPeer;
            int64_t randomId = 0;
            arc4random_buf(&randomId, 8);
            sendMedia.random_id = randomId;
            
            TLInputMedia$inputMediaGame *inputMediaGame = [[TLInputMedia$inputMediaGame alloc] init];
            TLInputGame$inputGameShortName *inputGame = [[TLInputGame$inputGameShortName alloc] init];
            inputGame.short_name = shortName;
            inputGame.bot_id = botUser;
            inputMediaGame.n_id = inputGame;
            
            sendMedia.media = inputMediaGame;
            
            return [[[TGTelegramNetworking instance] requestSignal:sendMedia] mapToQueue:^SSignal *(TLUpdates *updates) {
                [[TGTelegramNetworking instance] addUpdates:updates];
                return [SSignal complete];
            }];
        }
    }];
}

+ (NSArray *)invoicePricesWithObjects:(NSArray *)objects {
    NSMutableArray *prices = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *price in objects) {
        if ([price isKindOfClass:[TGTLDynamicObject class]]) {
            [prices addObject:[[TGInvoicePrice alloc] initWithLabel:[price stringField:@"label"] amount:[price int64Field:@"amount"]]];
        }
    }
    return prices;
}

+ (TGInvoice *)invoiceWithObject:(TGTLDynamicObject *)object {
    return [[TGInvoice alloc] initWithIsTest:[object flag:@"test"] nameRequested:[object flag:@"name_requested"] phoneRequested:[object flag:@"phone_requested"] emailRequested:[object flag:@"email_requested"] shippingAddressRequested:[object flag:@"shipping_address_requested"] flexible:[object flag:@"flexible"] currency:[object stringField:@"currency"] prices:[self invoicePricesWithObjects:[object arrayField:@"prices"]]];
}

+ (TGPaymentRequestedInfo *)requestedInfoWithObject:(TGTLDynamicObject *)object {
    TGPostAddress *shippingAddress = nil;
    TGTLDynamicObject *address = [object objectField:@"shipping_address"];
    if (address != nil) {
        shippingAddress = [[TGPostAddress alloc] initWithStreetLine1:[address stringField:@"street_line1"] streetLine2:[address stringField:@"street_line2"] city:[address stringField:@"city"] state:[address stringField:@"state"] countryIso2:[address stringField:@"country_iso2"] postCode:[address stringField:@"post_code"]];
    }
    return [[TGPaymentRequestedInfo alloc] initWithName:[object stringField:@"name"] phone:[object stringField:@"phone"] email:[object stringField:@"email"] shippingAddress:shippingAddress];
}

+ (TGShippingOption *)shippingOptionWithObject:(TGTLDynamicObject *)object {
    return [[TGShippingOption alloc] initWithOptionId:[object stringField:@"id"] title:[object stringField:@"title"] prices:[self invoicePricesWithObjects:[object arrayField:@"prices"]]];
}

+ (TGTLDynamicObject *)inputRequestedInfo:(TGPaymentRequestedInfo *)info {
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
    if (info.name != nil) {
        fields[@"name"] = info.name;
    }
    if (info.phone != nil) {
        fields[@"phone"] = info.phone;
    }
    if (info.email != nil) {
        fields[@"email"] = info.email;
    }
    if (info.shippingAddress != nil) {
        TGPostAddress *address = info.shippingAddress;
        fields[@"shipping_address"] = [TGTLDynamicObject objectWithConstructor:@"postAddress" fields:@{@"street_line1": address.streetLine1 ?: @"", @"street_line2": address.streetLine2 ?: @"", @"city": address.city ?: @"", @"state": address.state ?: @"", @"country_iso2": address.countryIso2 ?: @"", @"post_code": address.postCode ?: @""}];
    }
    return [TGTLDynamicObject objectWithConstructor:@"paymentRequestedInfo" fields:fields];
}

+ (TGTLDynamicObject *)inputCredentialsWithData:(NSString *)data saveCredentials:(bool)saveCredentials {
    TGTLDynamicObject *dataJson = [TGTLDynamicObject objectWithConstructor:@"dataJSON" fields:@{@"data": data}];
    return [TGTLDynamicObject objectWithConstructor:@"inputPaymentCredentials" fields:@{@"data": dataJson, @"save": @(saveCredentials)}];
}

+ (TGTLDynamicObject *)inputCredentials:(id)credentials {
    if ([credentials isKindOfClass:[TGPaymentCredentialsSaved class]]) {
        TGPaymentCredentialsSaved *savedCredentials = credentials;
        if (savedCredentials.cardId == nil || savedCredentials.tmpPassword == nil) {
            return nil;
        }
        return [TGTLDynamicObject objectWithConstructor:@"inputPaymentCredentialsSaved" fields:@{@"id": savedCredentials.cardId, @"tmp_password": savedCredentials.tmpPassword}];
    }
    if ([credentials isKindOfClass:[TGPaymentCredentialsStripeToken class]]) {
        TGPaymentCredentialsStripeToken *stripeToken = credentials;
        return [self inputCredentialsWithData:[NSString stringWithFormat:@"{\"type\": \"card\", \"id\": \"%@\"}", stripeToken.tokenId] saveCredentials:stripeToken.saveCredentials];
    }
    if ([credentials isKindOfClass:[TGPaymentCredentialsWebToken class]]) {
        TGPaymentCredentialsWebToken *webToken = credentials;
        return webToken.data == nil ? nil : [self inputCredentialsWithData:webToken.data saveCredentials:webToken.saveCredentials];
    }
    if ([credentials isKindOfClass:[TGPaymentCredentialsApplePay class]]) {
        TGPaymentCredentialsApplePay *applePay = credentials;
        if (applePay.data == nil) {
            return nil;
        }
        TGTLDynamicObject *dataJson = [TGTLDynamicObject objectWithConstructor:@"dataJSON" fields:@{@"data": applePay.data}];
        return [TGTLDynamicObject objectWithConstructor:@"inputPaymentCredentialsApplePay" fields:@{@"payment_data": dataJson}];
    }
    return nil;
}

+ (SSignal *)paymentFormForInvoice:(TGTLDynamicObject *)inputInvoice {
    if (inputInvoice == nil) {
        return [SSignal fail:nil];
    }
    return [[TGTLDynamicRpc requestSignalWithMethod:@"payments.getPaymentForm" parameters:@{@"invoice": inputInvoice}] mapToSignal:^SSignal *(TGTLDynamicObject *result) {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"payments.paymentForm"]) {
            return [SSignal fail:nil];
        }
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:nil];
        
        TGPaymentSavedCredentialsCard *savedCredentials = nil;
        for (TGTLDynamicObject *credentials in [result arrayField:@"saved_credentials"]) {
            if ([credentials isKindOfClass:[TGTLDynamicObject class]] && [credentials isConstructor:@"paymentSavedCredentialsCard"]) {
                savedCredentials = [[TGPaymentSavedCredentialsCard alloc] initWithCardId:[credentials stringField:@"id"] title:[credentials stringField:@"title"]];
                break;
            }
        }
        
        return [SSignal single:[[TGPaymentForm alloc] initWithFormId:[result int64Field:@"form_id"] title:[result stringField:@"title"] text:[result stringField:@"description"] photo:[TGStarsPaymentSignals photoWithWebDocument:[result objectField:@"photo"]] canSaveCredentials:[result flag:@"can_save_credentials"] passwordMissing:[result flag:@"password_missing"] botId:TGPeerIdFromUserId([result int64Field:@"bot_id"]) url:[result stringField:@"url"] invoice:[self invoiceWithObject:[result objectField:@"invoice"]] providerId:TGPeerIdFromUserId([result int64Field:@"provider_id"]) nativeProvider:[result stringField:@"native_provider"] nativeParams:[[result objectField:@"native_params"] stringField:@"data"] savedInfo:[self requestedInfoWithObject:[result objectField:@"saved_info"]] savedCredentials:savedCredentials]];
    }];
}

+ (SSignal *)paymentReceiptForPeerId:(int64_t)peerId messageId:(int32_t)messageId {
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil || messageId == 0) {
        return [SSignal fail:nil];
    }
    return [[TGTLDynamicRpc requestSignalWithMethod:@"payments.getPaymentReceipt" parameters:@{@"peer": inputPeer, @"msg_id": @(messageId)}] mapToSignal:^SSignal *(TGTLDynamicObject *result) {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"payments.paymentReceipt"]) {
            return [SSignal fail:nil];
        }
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:nil];
        
        TGTLDynamicObject *info = [result objectField:@"info"];
        TGTLDynamicObject *shipping = [result objectField:@"shipping"];
        return [SSignal single:[[TGPaymentReceipt alloc] initWithDate:[result int32Field:@"date"] botId:TGPeerIdFromUserId([result int64Field:@"bot_id"]) invoice:[self invoiceWithObject:[result objectField:@"invoice"]] providerId:TGPeerIdFromUserId([result int64Field:@"provider_id"]) info:info != nil ? [self requestedInfoWithObject:info] : nil shippingOption:shipping != nil ? [self shippingOptionWithObject:shipping] : nil currency:[result stringField:@"currency"] totalAmount:[result int64Field:@"total_amount"] credentialsTitle:[result stringField:@"credentials_title"]]];
    }];
}

+ (SSignal *)validateRequestedPaymentInfo:(TGPaymentRequestedInfo *)info invoice:(TGTLDynamicObject *)inputInvoice saveInfo:(bool)saveInfo {
    if (inputInvoice == nil) {
        return [SSignal fail:nil];
    }
    SSignal *clearInfo = [SSignal single:@true];
    if (!saveInfo) {
        clearInfo = [TGTLDynamicRpc requestSignalWithMethod:@"payments.clearSavedInfo" parameters:@{@"info": @true}];
    }
    SSignal *validateInfo = [TGTLDynamicRpc requestSignalWithMethod:@"payments.validateRequestedInfo" parameters:@{@"save": @(saveInfo), @"invoice": inputInvoice, @"info": [self inputRequestedInfo:info]}];
    
    return [[SSignal combineSignals:@[clearInfo, validateInfo]] mapToSignal:^SSignal *(NSArray *combined) {
        TGTLDynamicObject *result = combined[1];
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"payments.validatedRequestedInfo"]) {
            return [SSignal fail:nil];
        }
        NSMutableArray *shippingOptions = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *option in [result arrayField:@"shipping_options"]) {
            if ([option isKindOfClass:[TGTLDynamicObject class]]) {
                [shippingOptions addObject:[self shippingOptionWithObject:option]];
            }
        }
        return [SSignal single:[[TGValidatedRequestedInfo alloc] initWithInfoId:[result stringField:@"id"] shippingOptions:shippingOptions]];
    }];
}

+ (SSignal *)sendPaymentFormWithId:(int64_t)formId invoice:(TGTLDynamicObject *)inputInvoice infoId:(NSString *)infoId shippingOptionId:(NSString *)shippingOptionId credentials:(id)credentials {
    TGTLDynamicObject *inputCredentials = [self inputCredentials:credentials];
    if (inputInvoice == nil || inputCredentials == nil) {
        return [SSignal fail:nil];
    }
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:@{@"form_id": @(formId), @"invoice": inputInvoice, @"credentials": inputCredentials}];
    if (infoId != nil) {
        parameters[@"requested_info_id"] = infoId;
    }
    if (shippingOptionId != nil) {
        parameters[@"shipping_option_id"] = shippingOptionId;
    }
    
    return [[TGTLDynamicRpc requestSignalWithMethod:@"payments.sendPaymentForm" parameters:parameters dynamicTypes:[NSSet setWithObject:@"payments.PaymentResult"]] mapToSignal:^SSignal *(TGTLDynamicObject *result) {
        if (![result isKindOfClass:[TGTLDynamicObject class]]) {
            return [SSignal fail:nil];
        }
        if ([result isConstructor:@"payments.paymentVerificationNeeded"]) {
            NSString *url = [result stringField:@"url"];
            return url.length != 0 ? [SSignal single:url] : [SSignal fail:nil];
        }
        if (![result isConstructor:@"payments.paymentResult"]) {
            return [SSignal fail:nil];
        }
        id updates = [result field:@"updates"];
        if ([updates isKindOfClass:[TLUpdates class]]) {
            [[TGTelegramNetworking instance] addUpdates:updates];
        }
        return [SSignal single:nil];
    }];
}

@end
