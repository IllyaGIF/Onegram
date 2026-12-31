#import "TGSendMessageSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGDatabase.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

#import "TGStickersSignals.h"

#import "TL/TLMetaScheme.h"

#import "TGModernSendCommonMessageActor.h"

#import "TLRPCmessages_sendMessage_manual.h"
#import "TLRPCmessages_sendMedia_manual.h"
#import "TLRPCmessages_sendMultiMedia.h"
#import "TLRPCmessages_forwardMessages.h"
#import "TGForwardOptions.h"
#import "TGMessageRangeLoader.h"

#import "TLInputMediaUploadedPhoto.h"
#import "TLInputMediaUploadedDocument.h"
#import "TLDocumentAttribute$documentAttributeAudio.h"
#import "TGPreparedLocalDocumentMessage.h"
#import "TGUploadFileSignals.h"

#import "TLUpdates+TG.h"
#import "TGMessage+Telegraph.h"
#import "TLMessage$modernMessage.h"
#import "TLMessage$modernMessageService.h"
#import "TLUpdates$updateShortSentMessage.h"
#import "../OnegramRuntime/OGRemoteClock.h"
#import "TGPaidMessagesSignals.h"
#import "TGPaidMessagesConfirmation.h"

NSString *const TGAccessHashKey = @"accessHash";
NSString *const TGChannelGroupKey = @"channelGroup";

static int64_t OGCompatChannelInfoAccessHash(NSDictionary *info)
{
    return [[info objectForKey:TGAccessHashKey] longLongValue];
}

static bool OGCompatChannelInfoIsGroup(NSDictionary *info)
{
    return [[info objectForKey:TGChannelGroupKey] boolValue];
}

@implementation TGSendMessageSignals

+ (SSignal *)_requestSignal:(TLMetaRpc *)request peerId:(int64_t)peerId
{
    return [[[[TGTelegramNetworking instance] requestSignal:request] onNext:^(__unused id next)
    {
        [TGTelegraphInstance scheduleOfflineStatusAfterSend];
    }] onError:^(id error)
    {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        if ([TGPaidMessagesSignals isPaidMessagesError:errorType])
            [TGPaidMessagesConfirmation handleSendError:errorType peerId:peerId];
    }];
}

+ (NSArray *)messagePartRangesForText:(NSString *)text
{
    static const NSUInteger messagePartLimit = 4096;
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSMutableArray *ranges = [[NSMutableArray alloc] init];
    NSUInteger start = 0;
    while (start < text.length)
    {
        NSUInteger end = text.length;
        if (end - start > messagePartLimit)
        {
            end = [text rangeOfComposedCharacterSequenceAtIndex:start + messagePartLimit].location;
            NSUInteger halfLimit = messagePartLimit / 2;
            NSRange searchRange = NSMakeRange(start + halfLimit, end > start + halfLimit ? end - start - halfLimit : 0);
            NSRange breakRange = [text rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet] options:NSBackwardsSearch range:searchRange];
            if (breakRange.location == NSNotFound)
                breakRange = [text rangeOfCharacterFromSet:whitespace options:NSBackwardsSearch range:searchRange];
            if (breakRange.location != NSNotFound)
                end = NSMaxRange(breakRange);
            if (end <= start)
                end = start + messagePartLimit;
        }
        NSRange range = NSMakeRange(start, end - start);
        if ([[text substringWithRange:range] stringByTrimmingCharactersInSet:whitespace].length != 0)
            [ranges addObject:[NSValue valueWithRange:range]];
        start = end;
    }
    return ranges;
}

+ (SSignal *)sendTextMessageWithPeerId:(int64_t)peerId text:(NSString *)text  replyToMid:(int32_t)replyToMid
{
    return [self sendTextMessageWithPeerId:peerId text:text entities:nil replyToMid:replyToMid];
}

+ (SSignal *)sendTextMessageWithPeerId:(int64_t)peerId text:(NSString *)text entities:(NSArray *)entities replyToMid:(int32_t)replyToMid
{
    return [self sendTextMessageWithPeerId:peerId text:text entities:entities replyToMid:replyToMid replyToStoryId:0];
}

+ (SSignal *)sendStoryReplyWithPeerId:(int64_t)peerId storyId:(int32_t)storyId text:(NSString *)text entities:(NSArray *)entities
{
    if (peerId == 0 || storyId == 0 || text.length == 0)
        return [SSignal fail:nil];
    return [self sendTextMessageWithPeerId:peerId text:text entities:entities replyToMid:0 replyToStoryId:storyId];
}

+ (SSignal *)sendTextMessageWithPeerId:(int64_t)peerId text:(NSString *)text entities:(NSArray *)entities replyToMid:(int32_t)replyToMid replyToStoryId:(int32_t)replyToStoryId
{
    SSignal *(^sendMessage)(TGMessage *, int64_t, bool) = ^SSignal *(TGMessage *message, int64_t accessHash, bool isChannelGroup)
    {
        TLRPCmessages_sendMessage_manual *sendMessage = [[TLRPCmessages_sendMessage_manual alloc] init];
        sendMessage.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
        sendMessage.message = message.text;
        sendMessage.random_id = message.randomId;
        sendMessage.reply_to_msg_id = replyToMid;
        if (replyToStoryId != 0)
        {
            sendMessage.replyToStoryPeer = sendMessage.peer;
            sendMessage.replyToStoryId = replyToStoryId;
        }
        
        int32_t flags = 0;
        if (replyToMid != 0)
            flags |= (1 << 0);
        if (TGPeerIdIsChannel(peerId) && !isChannelGroup)
            flags |= 16;
        
        if (entities.count > 0) {
            sendMessage.entities = [TGModernSendCommonMessageActor convertEntities:entities];
            flags |= (1 << 3);
        }
        
        sendMessage.flags = flags;
        sendMessage.allowPaidStars = [TGPaidMessagesSignals allowedStarsForPeerId:peerId];
        CFAbsoluteTime sendStart = CFAbsoluteTimeGetCurrent();
        
        return [[SSignal single:message] then:[[[[self _requestSignal:sendMessage peerId:peerId] mapToSignal:^SSignal *(TLUpdates *updates)
        {
            TLMessage *updateMessage = updates.messages.firstObject;
            
            if ([updates isKindOfClass:[TLUpdates$updateShortSentMessage class]])
            {
                TLUpdates$updateShortSentMessage *sentMessage = (TLUpdates$updateShortSentMessage *)updates;
                
                TGMessage *updatedMessage = [message copy];
                updatedMessage.mid = sentMessage.n_id;
                updatedMessage.deliveryState = TGMessageDeliveryStateDelivered;
                updatedMessage.date = sentMessage.date;
                if ([sentMessage.media isKindOfClass:[TLMessageMedia$messageMediaWebPage class]])
                {
                    NSMutableArray *attachments = [[NSMutableArray alloc] initWithArray:updatedMessage.mediaAttachments];
                    for (id attachment in attachments)
                    {
                        if ([attachment isKindOfClass:[TGWebPageMediaAttachment class]])
                        {
                            [attachments removeObject:attachment];
                            break;
                        }
                    }
                    [attachments addObjectsFromArray:[TGMessage parseTelegraphMedia:sentMessage.media mediaLifetime:nil cid:updatedMessage.cid mid:updatedMessage.mid]];
                    updatedMessage.mediaAttachments = attachments;
                }
                
                [TGDatabaseInstance() removeTempIds:@[@(message.randomId)]];
                
                TGDatabaseUpdateMessageWithMessage *messageUpdate = [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:0 messageId:message.mid message:updatedMessage dispatchEdited:false];
                [TGDatabaseInstance() transactionUpdateMessages:@[messageUpdate] updateConversationDatas:nil];
                
                [[TGTelegramNetworking instance] updatePts:sentMessage.pts ptsCount:sentMessage.pts_count seq:0];
                
                id resource = [[SGraphObjectNode alloc] initWithObject:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithInt:message.mid], updatedMessage, nil]];
                [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesChanged", (long long)peerId] resource:resource];
                
                return [SSignal single:updatedMessage];
            }
            else if (updateMessage != nil)
            {
                TGMessage *updatedMessage = [[TGMessage alloc] initWithTelegraphMessageDesc:updateMessage];
                
                TGDatabaseUpdateMessageWithMessage *messageUpdate = [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:0 messageId:message.mid message:updatedMessage dispatchEdited:false];
                [TGDatabaseInstance() transactionUpdateMessages:@[messageUpdate] updateConversationDatas:nil];
                
                [TGDatabaseInstance() removeTempIds:@[@(message.randomId)]];
                
                id resource = [[SGraphObjectNode alloc] initWithObject:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithInt:message.mid], updatedMessage, nil]];
                [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesChanged", (long long)peerId] resource:resource];
                
                [[TGTelegramNetworking instance] addUpdates:updates];
                
                return [SSignal single:updatedMessage];
            }
            else
                return [SSignal fail:nil];
        }] take:1] catch:^SSignal *(id error)
        {
            TGLog(@"SEND signal.fail peer=%lld random=%lld ms=%.1f error=%@", peerId, message.randomId, (CFAbsoluteTimeGetCurrent() - sendStart) * 1000.0, error);
            TGMessage *updatedMessage = [message copy];
            updatedMessage.deliveryState = TGMessageDeliveryStateFailed;
            return [SSignal single:updatedMessage];
        }]];
    };
    
    return [[self _channelInfoSignalForPeerId:peerId] mapToSignal:^SSignal *(NSDictionary *info)
    {
        return [[self _addMessageToDatabaseWithPeerId:peerId replyToMid:replyToMid replyToStoryId:replyToStoryId text:text entities:entities attachment:nil isChannelGroup:[info[TGChannelGroupKey] boolValue] groupedId:0] mapToSignal:^SSignal *(TGMessage *message)
        {
            return sendMessage(message, OGCompatChannelInfoAccessHash(info), OGCompatChannelInfoIsGroup(info));
        }];
    }];
}

+ (SSignal *)_channelInfoSignalForPeerId:(int64_t)peerId
{
    return TGPeerIdIsChannel(peerId) ? [[[TGDatabaseInstance() existingChannel:peerId] take:1] map:^NSDictionary *(TGConversation *channel)
    {
        return @{ TGAccessHashKey: @(channel.accessHash), TGChannelGroupKey: @(channel.isChannelGroup) };
    }] : [SSignal single:nil];
}

+ (SSignal *)_addMessageToDatabaseWithPeerId:(int64_t)peerId replyToMid:(int32_t)replyToMid text:(NSString *)text entities:(NSArray *)entities attachment:(TGMediaAttachment *)attachment isChannelGroup:(bool)isChannelGroup groupedId:(int64_t)groupedId
{
    return [self _addMessageToDatabaseWithPeerId:peerId replyToMid:replyToMid replyToStoryId:0 text:text entities:entities attachment:attachment isChannelGroup:isChannelGroup groupedId:groupedId];
}

+ (SSignal *)_addMessageToDatabaseWithPeerId:(int64_t)peerId replyToMid:(int32_t)replyToMid replyToStoryId:(int32_t)replyToStoryId text:(NSString *)text entities:(NSArray *)entities attachment:(TGMediaAttachment *)attachment isChannelGroup:(bool)isChannelGroup groupedId:(int64_t)groupedId
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGMessage *message = [[TGMessage alloc] init];
        
        message.cid = peerId;
        message.outgoing = true;
        message.fromUid = TGTelegraphInstance.clientUserId;
        message.toUid = peerId;
        message.deliveryState = TGMessageDeliveryStatePending;
        message.entities = entities;
        if (groupedId != 0)
            message.groupedId = groupedId;
        
        int64_t randomId = 0;
        arc4random_buf(&randomId, 8);
        message.randomId = randomId;

        if (text != nil)
            message.text = text;
        
        if (isChannelGroup)
            message.sortKey = TGMessageSortKeyMake(peerId, TGMessageSpaceUnimportant, (int32_t)message.date, message.mid);
        
        NSMutableArray *attachments = [[NSMutableArray alloc] init];
        TGMessage *replyMessage = nil;
        if (replyToMid != 0)
            replyMessage = [TGDatabaseInstance() loadMessageWithMid:replyToMid peerId:peerId];
        
        if (replyMessage != nil)
        {
            TGReplyMessageMediaAttachment *replyMedia = [[TGReplyMessageMediaAttachment alloc] init];
            replyMedia.replyMessageId = replyMessage.mid;
            replyMedia.replyMessage = replyMessage;
            [attachments addObject:replyMedia];
        }
        
        if (attachment != nil)
            [attachments addObject:attachment];
        
        message.mediaAttachments = attachments;
        if (replyToStoryId != 0)
            [message setStoryReplyPeerId:peerId storyId:replyToStoryId];
        
        message.mid = [[[TGDatabaseInstance() generateLocalMids:1] firstObject] intValue];
        message.date = (int)OGRemoteClockTime();
        
        [TGDatabaseInstance() transactionAddMessages:@[message] updateConversationDatas:nil notifyAdded:true];
        
        [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messages", (long long)peerId] resource:[[SGraphObjectNode alloc] initWithObject:@[message]]];
        
        [subscriber putNext:message];
        [subscriber putCompletion];
        
        return nil;
    }];
}

+ (SSignal *)_sendMediaWithMessage:(TGMessage *)message accessHash:(int64_t)accessHash isChannelGroup:(bool)isChannelGroup replyToMid:(int32_t)replyToMid uploadInfo:(NSDictionary *)uploadInfo mediaProducer:(TLInputMedia *(^)(NSDictionary *uploadInfo))mediaProducer
{
    int64_t peerId = message.toUid;
    
    TLRPCmessages_sendMedia_manual *sendMedia = [[TLRPCmessages_sendMedia_manual alloc] init];
    sendMedia.peer = [TGTelegraphInstance createInputPeerForConversation:message.toUid accessHash:accessHash];
    sendMedia.media = mediaProducer(uploadInfo);
    sendMedia.random_id = message.randomId;
    sendMedia.reply_to_msg_id = replyToMid;
    
    int32_t flags = 0;
    if (replyToMid != 0)
        flags |= (1 << 0);
    if (TGPeerIdIsChannel(peerId) && !isChannelGroup)
        flags |= 16;
    
    sendMedia.message = message.text;
    if (message.entities.count > 0) {
        sendMedia.entities = [TGModernSendCommonMessageActor convertEntities:message.entities];
        flags |= (1 << 3);
    }
    
    sendMedia.flags = flags;
    sendMedia.allowPaidStars = [TGPaidMessagesSignals allowedStarsForPeerId:peerId];
    
    return [[SSignal single:message] then:[[[[self _requestSignal:sendMedia peerId:peerId] mapToSignal:^SSignal *(TLUpdates *updates)
    {
        TLMessage *updateMessage = updates.messages.firstObject;
        
        if (updateMessage != nil)
        {
            TGMessage *updatedMessage = [[TGMessage alloc] initWithTelegraphMessageDesc:updateMessage];
            
            TGDatabaseUpdateMessageWithMessage *messageUpdate = [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:0 messageId:message.mid message:updatedMessage dispatchEdited:false];
            [TGDatabaseInstance() transactionUpdateMessages:@[messageUpdate] updateConversationDatas:nil];

            [TGDatabaseInstance() removeTempIds:@[@(message.randomId)]];

            id resource = [[SGraphObjectNode alloc] initWithObject:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithInt:message.mid], updatedMessage, nil]];
            [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesChanged", (long long)message.toUid] resource:resource];

            [[TGTelegramNetworking instance] addUpdates:updates];
            
            return [SSignal single:updatedMessage];
        }
        else
            return [SSignal fail:nil];
    }] take:1] catch:^SSignal *(__unused id error)
    {
        TGMessage *updatedMessage = [message copy];
        updatedMessage.deliveryState = TGMessageDeliveryStateFailed;
        return [SSignal single:updatedMessage];
    }]];
}

+ (SSignal *)_sendMultiMediaWithMessages:(NSArray *)messages accessHash:(int64_t)accessHash isChannelGroup:(bool)isChannelGroup replyToMid:(int32_t)replyToMid groupedId:(int64_t)__unused groupedId
{
    int64_t peerId = ((TGMessage *)messages.firstObject).toUid;
    
    NSMutableArray *multiMedia = [[NSMutableArray alloc] init];
    for (TGMessage *message in messages)
    {
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGImageMediaAttachmentType)
            {
                TGImageMediaAttachment *photo = (TGImageMediaAttachment *)attachment;
                
                TLInputMediaPhoto *remotePhoto = [[TLInputMediaPhoto alloc] init];
                TLInputPhoto$inputPhoto *inputId = [[TLInputPhoto$inputPhoto alloc] init];
                inputId.n_id = photo.imageId;
                inputId.access_hash = photo.accessHash;
                inputId.file_reference = photo.originInfo.fileReference;
                remotePhoto.n_id = inputId;
                
                TLInputSingleMedia$inputSingleMediaMeta *singleMedia = [[TLInputSingleMedia$inputSingleMediaMeta alloc] init];
                singleMedia.random_id = message.randomId;
                singleMedia.media = remotePhoto;
                
                [multiMedia addObject:singleMedia];
            }
            else if (attachment.type == TGVideoMediaAttachmentType)
            {
                TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)attachment;
                
                TLInputMediaDocument *remoteDocument = [[TLInputMediaDocument alloc] init];
                TLInputDocument$inputDocument *inputDocument = [[TLInputDocument$inputDocument alloc] init];
                inputDocument.n_id = video.videoId;
                inputDocument.access_hash = video.accessHash;
                inputDocument.file_reference = video.originInfo.fileReference;
                remoteDocument.n_id = inputDocument;
                
                TLInputSingleMedia$inputSingleMediaMeta *singleMedia = [[TLInputSingleMedia$inputSingleMediaMeta alloc] init];
                singleMedia.random_id = message.randomId;
                singleMedia.media = remoteDocument;
                
                [multiMedia addObject:singleMedia];
            }
        }
    }
    
    TLRPCmessages_sendMultiMedia *sendMultiMedia = [[TLRPCmessages_sendMultiMedia alloc] init];
    sendMultiMedia.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    sendMultiMedia.multi_media = multiMedia;
    sendMultiMedia.reply_to_msg_id = replyToMid;
    
    int32_t flags = 0;
    if (replyToMid != 0)
        flags |= (1 << 0);
    if (TGPeerIdIsChannel(peerId) && !isChannelGroup)
        flags |= 16;
    
    sendMultiMedia.flags = flags;
    sendMultiMedia.allowPaidStars = [TGPaidMessagesSignals allowedStarsForPeerId:peerId] * (int64_t)messages.count;

    return [[SSignal single:messages] then:[[[[self _requestSignal:sendMultiMedia peerId:peerId] mapToSignal:^SSignal *(TLUpdates *updates)
    {
        NSMutableDictionary *randomIdToId = [[NSMutableDictionary alloc] init];
        for (TLUpdate *update in updates.updatesList)
        {
            if ([update isKindOfClass:[TLUpdate$updateMessageID class]])
            {
                TLUpdate$updateMessageID *idUpdate = (TLUpdate$updateMessageID *)update;
                randomIdToId[@(idUpdate.random_id)] = @(idUpdate.n_id);
            }
        }
        
        NSMutableDictionary *updatedMessages = [[NSMutableDictionary alloc] init];
        for (TLMessage *message in updates.messages)
        {
            TGMessage *updatedMessage = [[TGMessage alloc] initWithTelegraphMessageDesc:message];
            if (updatedMessage)
                updatedMessages[@(updatedMessage.mid)] = updatedMessage;
        }
        
        NSMutableArray *finalUpdatedMessages = [[NSMutableArray alloc] init];
        for (TGMessage *message in messages)
        {
            NSNumber *mid = randomIdToId[@(message.randomId)];
            if (mid == nil)
                continue;
            
            TGMessage *updatedMessage = updatedMessages[mid];
            
            TGDatabaseUpdateMessageWithMessage *messageUpdate = [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:0 messageId:message.mid message:updatedMessage dispatchEdited:false];
            [TGDatabaseInstance() transactionUpdateMessages:@[messageUpdate] updateConversationDatas:nil];
            
            [TGDatabaseInstance() removeTempIds:@[@(message.randomId)]];
            
            id resource = [[SGraphObjectNode alloc] initWithObject:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithInt:message.mid], updatedMessage, nil]];
            [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesChanged", (long long)message.toUid] resource:resource];
            
            [finalUpdatedMessages addObject:updatedMessage];
        }
        
        [[TGTelegramNetworking instance] addUpdates:updates];
        
        return [SSignal single:finalUpdatedMessages];
    }] take:1] catch:^SSignal *(__unused id error)
    {
        NSMutableArray *updatedMessages = [[NSMutableArray alloc] init];
        for (TGMessage *message in messages)
        {
            TGMessage *updatedMessage = [message copy];
            updatedMessage.deliveryState = TGMessageDeliveryStateFailed;
            [updatedMessages addObject:updatedMessage];
        }
        return [SSignal single:updatedMessages];
    }]];
}

+ (SSignal *)commitSendMediaWithMessage:(TGMessage *)message mediaProducer:(TLInputMedia *(^)(NSDictionary *))mediaProducer
{
    return [[self _channelInfoSignalForPeerId:message.cid] mapToSignal:^SSignal *(NSDictionary *info)
    {
        int64_t accessHash = OGCompatChannelInfoAccessHash(info);
        bool channelGroup = OGCompatChannelInfoIsGroup(info);
        
        return [self _sendMediaWithMessage:message accessHash:accessHash isChannelGroup:channelGroup replyToMid:0 uploadInfo:nil mediaProducer:mediaProducer];
    }];
}

+ (SSignal *)sendMediaWithPeerId:(int64_t)peerId replyToMid:(int32_t)replyToMid attachment:(TGMediaAttachment *)attachment uploadSignal:(SSignal *)uploadSignal mediaProducer:(TLInputMedia *(^)(NSDictionary *uploadInfo))mediaProducer
{
    return [[self _channelInfoSignalForPeerId:peerId] mapToSignal:^SSignal *(NSDictionary *info)
    {
        int64_t accessHash = OGCompatChannelInfoAccessHash(info);
        bool channelGroup = OGCompatChannelInfoIsGroup(info);
        
        return [[self _addMessageToDatabaseWithPeerId:peerId replyToMid:replyToMid text:nil entities:nil attachment:attachment isChannelGroup:channelGroup groupedId:0] mapToSignal:^SSignal *(TGMessage *message)
        {
            SSignal *(^sendSignal)(NSDictionary *) = ^SSignal *(NSDictionary *uploadInfo)
            {
                return [self _sendMediaWithMessage:message accessHash:accessHash isChannelGroup:channelGroup replyToMid:replyToMid uploadInfo:uploadInfo mediaProducer:mediaProducer];
            };
            
            if (uploadSignal != nil)
            {
                return [uploadSignal mapToSignal:^SSignal *(NSDictionary *uploadInfo)
                {
                    return sendSignal(uploadInfo);
                }];
            }
            
            return sendSignal(nil);
        }];
    }];
}

+ (SSignal *)sendMultiMediaWithPeerId:(int64_t)peerId replyToMid:(int32_t)replyToMid attachments:(NSArray *)attachments groupedId:(int64_t)groupedId
{
    return [[self _channelInfoSignalForPeerId:peerId] mapToSignal:^SSignal *(NSDictionary *info)
    {
        int64_t accessHash = OGCompatChannelInfoAccessHash(info);
        bool channelGroup = OGCompatChannelInfoIsGroup(info);
        
        NSMutableArray *signals = [[NSMutableArray alloc] init];
        for (TGMediaAttachment *attachment in attachments)
        {
            [signals addObject:[self _addMessageToDatabaseWithPeerId:peerId replyToMid:replyToMid text:nil entities:nil attachment:attachment isChannelGroup:channelGroup groupedId:groupedId]];
        }

        return [[SSignal combineSignals:signals] mapToSignal:^SSignal *(NSArray *messages)
        {
            return [self _sendMultiMediaWithMessages:messages accessHash:accessHash isChannelGroup:channelGroup replyToMid:replyToMid groupedId:groupedId];
        }];
    }];
}

+ (SSignal *)sendLocationWithPeerId:(int64_t)peerId replyToMid:(int32_t)replyToMid locationAttachment:(TGLocationMediaAttachment *)locationAttachment
{
    return [self sendMediaWithPeerId:peerId replyToMid:replyToMid attachment:locationAttachment uploadSignal:nil mediaProducer:^TLInputMedia *(__unused NSDictionary *uploadInfo)
    {
        TLInputGeoPoint$inputGeoPoint *geoPoint = [[TLInputGeoPoint$inputGeoPoint alloc] init];
        geoPoint.lat = locationAttachment.latitude;
        geoPoint.n_long = locationAttachment.longitude;

        TLInputMedia *media = nil;
        
        if (locationAttachment.venue != nil)
        {
            TGVenueAttachment *venue = locationAttachment.venue;
            
            TLInputMedia$inputMediaVenue *inputVenue = [[TLInputMedia$inputMediaVenue alloc] init];
            inputVenue.geo_point = geoPoint;
            inputVenue.title = venue.title;
            inputVenue.address = venue.address;
            inputVenue.provider = venue.provider;
            inputVenue.venue_id = venue.venueId;
            media = inputVenue;
        }
        else
        {
            TLInputMedia$inputMediaGeoPoint *inputGeoPoint = [[TLInputMedia$inputMediaGeoPoint alloc] init];
            inputGeoPoint.geo_point = geoPoint;
            media = inputGeoPoint;
        }
        
        return media;
    }];
}

+ (SSignal *)sendRemoteDocumentWithPeerId:(int64_t)peerId replyToMid:(int32_t)replyToMid documentAttachment:(TGDocumentMediaAttachment *)documentAttachment
{
    bool isSticker = false;
    for (id attribute in documentAttachment.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
        {
            isSticker = true;
            break;
        }
    }

    if (isSticker)
    {
        [[SQueue concurrentDefaultQueue] dispatch:^{
            [TGStickersSignals addUseCountForDocumentId:documentAttachment.documentId];
        }];
    }
    
    return [self sendMediaWithPeerId:peerId replyToMid:replyToMid attachment:documentAttachment uploadSignal:nil mediaProducer:^TLInputMedia *(__unused NSDictionary *uploadInfo)
    {
        TLInputMediaDocument *remoteDocument = [[TLInputMediaDocument alloc] init];
        
        TLInputDocument$inputDocument *inputDocument = [[TLInputDocument$inputDocument alloc] init];
        inputDocument.n_id = documentAttachment.documentId;
        inputDocument.access_hash = documentAttachment.accessHash;
        inputDocument.file_reference = documentAttachment.originInfo.fileReference;
        remoteDocument.n_id = inputDocument;
        
        return remoteDocument;
    }];
}

+ (SSignal *)forwardMessageWithMid:(int32_t)mid peerId:(int64_t)peerId
{
    SSignal *addToDatabaseSignal = [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGMessage *forwardedMessage = [TGDatabaseInstance() loadMessageWithMid:mid peerId:peerId];
        int32_t forwardMid = forwardedMessage.mid;
        bool keepForwarded = true;
        
        NSMutableArray *attachments = [[NSMutableArray alloc] init];
        for (TGMediaAttachment *attachment in forwardedMessage.mediaAttachments)
        {
            if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
            {
                TGForwardedMessageMediaAttachment *forwardedMessageAttachment = (TGForwardedMessageMediaAttachment *)attachment;
                forwardedMessage.fromUid = forwardedMessageAttachment.forwardPeerId;
                forwardedMessage.date = forwardedMessageAttachment.forwardDate;
                if (forwardedMessageAttachment.forwardMid != 0)
                    forwardMid = forwardedMessageAttachment.forwardMid;
            }
            else if (![attachment isKindOfClass:[TGReplyMessageMediaAttachment class]])
            {
                [attachments addObject:attachment];
            }
        }
        
        TGForwardedMessageMediaAttachment *forwardAttachment = nil;
        if (keepForwarded)
        {
            forwardAttachment = [[TGForwardedMessageMediaAttachment alloc] init];
            forwardAttachment.forwardPeerId = forwardedMessage.fromUid;
            forwardAttachment.forwardDate = (int32_t)forwardedMessage.date;
            forwardAttachment.forwardMid = forwardMid;
        }
        
        if (forwardAttachment != nil)
            [attachments addObject:forwardAttachment];
        
        TGMessage *message = [forwardedMessage copy];
        if (message.contentProperties != nil)
        {
            NSMutableDictionary *contentProperties = [[NSMutableDictionary alloc] initWithDictionary:message.contentProperties];
            [contentProperties removeObjectForKey:@"contentsRead"];
            message.contentProperties = contentProperties;
        }
        
        message.outgoing = true;
        message.fromUid = TGTelegraphInstance.clientUserId;
        message.toUid = peerId;
        message.deliveryState = TGMessageDeliveryStatePending;
        int64_t randomId = 0;
        arc4random_buf(&randomId, 8);
        message.randomId = randomId;
        
        message.mediaAttachments = attachments;
        
        message.mid = [[[TGDatabaseInstance() generateLocalMids:1] firstObject] intValue];
        message.date = (int)OGRemoteClockTime();
        
        [TGDatabaseInstance() transactionAddMessages:@[message] updateConversationDatas:nil notifyAdded:true];
        
        [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messages", (long long)peerId] resource:[[SGraphObjectNode alloc] initWithObject:@[message]]];
        
        [subscriber putNext:message];
        [subscriber putCompletion];
        
        return nil;
    }];
    
    SSignal *(^sendMessage)(TGMessage *) = ^SSignal *(TGMessage *message)
    {
        TLRPCmessages_forwardMessages$messages_forwardMessages *forwardMessages = [[TLRPCmessages_forwardMessages$messages_forwardMessages alloc] init];
        forwardMessages.to_peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:0];
        forwardMessages.from_peer = [[TLInputPeer$inputPeerEmpty alloc] init];
        forwardMessages.n_id = @[@(mid)];
        forwardMessages.random_id = @[@(message.randomId)];
        
        return [[SSignal single:message] then:[[[[self _requestSignal:forwardMessages peerId:peerId] mapToSignal:^SSignal *(TLUpdates *updates)
        {
            TLMessage *updateMessage = updates.messages.firstObject;
            
            if (updateMessage != nil)
            {
                TGMessage *updatedMessage = [[TGMessage alloc] initWithTelegraphMessageDesc:updateMessage];
                
                TGDatabaseUpdateMessageWithMessage *messageUpdate = [[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:0 messageId:message.mid message:updatedMessage dispatchEdited:false];
                [TGDatabaseInstance() transactionUpdateMessages:@[messageUpdate] updateConversationDatas:nil];
                
                [TGDatabaseInstance() removeTempIds:@[@(message.randomId)]];
                
                id resource = [[SGraphObjectNode alloc] initWithObject:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithInt:message.mid], updatedMessage, nil]];
                [ActionStageInstance() dispatchResource:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/messagesChanged", (long long)peerId] resource:resource];
                
                [[TGTelegramNetworking instance] addUpdates:updates];
                
                return [SSignal single:updatedMessage];
            }
            else
                return [SSignal fail:nil];
        }] take:1] catch:^SSignal *(__unused id error)
        {
            TGMessage *updatedMessage = [message copy];
            updatedMessage.deliveryState = TGMessageDeliveryStateFailed;
            return [SSignal single:updatedMessage];
        }]];
    };
    
    return [addToDatabaseSignal mapToSignal:^SSignal *(TGMessage *message)
    {
        return sendMessage(message);
    }];
}

+ (SSignal *)forwardMessageWithMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId accessHash:(int64_t)accessHash fromPeerId:(int64_t)fromPeerId fromPeerAccessHash:(int64_t)fromPeerAccessHash grouped:(bool)grouped options:(TGForwardOptions *)options
{
    if (messageIds.count > TGServerMessageBatchSize)
    {
        SSignal *signal = [SSignal complete];
        for (NSArray *batch in TGServerMessageBatches(messageIds))
            signal = [signal then:[self forwardMessageWithMessageIds:batch peerId:peerId accessHash:accessHash fromPeerId:fromPeerId fromPeerAccessHash:fromPeerAccessHash grouped:grouped options:options]];
        return signal;
    }
    
    SSignal *(^sendMessage)() = ^SSignal *()
    {
        TLRPCmessages_forwardMessages$messages_forwardMessages *forwardMessages = [[TLRPCmessages_forwardMessages$messages_forwardMessages alloc] init];
        forwardMessages.to_peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
        forwardMessages.from_peer = [TGTelegraphInstance createInputPeerForConversation:fromPeerId accessHash:fromPeerAccessHash];
        if (TGPeerIdIsChannel(peerId)) {
            TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
            if (!conversation.isChannelGroup) {
                forwardMessages.flags |= 16;
            }
        }
        
        if (grouped)
            forwardMessages.flags |= (1 << 9);
        
        NSMutableArray *randomIds = [[NSMutableArray alloc] init];
        for (NSUInteger i = 0; i < messageIds.count; i++) {
            int64_t randomId = 0;
            arc4random_buf(&randomId, 8);
            [randomIds addObject:@(randomId)];
        }
        
        forwardMessages.n_id = messageIds;
        forwardMessages.random_id = randomIds;
        
        TLMetaRpc *request = forwardMessages;
        int64_t allowedStars = [TGPaidMessagesSignals allowedStarsForPeerId:peerId];
        if (allowedStars > 0 || options.requestFlags != 0)
        {
            TGIOS6ForwardMessagesToThreadRpc *paidForwardMessages = [[TGIOS6ForwardMessagesToThreadRpc alloc] init];
            paidForwardMessages.flags = options.requestFlags;
            paidForwardMessages.fromPeer = forwardMessages.from_peer;
            paidForwardMessages.toPeer = forwardMessages.to_peer;
            paidForwardMessages.messageIds = messageIds;
            paidForwardMessages.randomIds = randomIds;
            paidForwardMessages.allowPaidStars = MAX((int64_t)0, allowedStars) * (int64_t)messageIds.count;
            request = paidForwardMessages;
        }
        
        return [[[[self _requestSignal:request peerId:peerId] mapToSignal:^SSignal *(TLUpdates *updates)
        {
            [[TGTelegramNetworking instance] addUpdates:updates];
            return [SSignal complete];
        }] take:1] catch:^SSignal *(__unused id error)
        {
            return [SSignal fail:nil];
        }];
    };
    
    return sendMessage();
}

+ (SSignal *)forwardMessagesWithMessageIds:(NSArray *)messageIds toPeerIds:(NSArray *)peerIds fromPeerId:(int64_t)fromPeerId fromPeerAccessHash:(int64_t)fromPeerAccessHash grouped:(bool)grouped {
    return [self forwardMessagesWithMessageIds:messageIds toPeerIds:peerIds fromPeerId:fromPeerId fromPeerAccessHash:fromPeerAccessHash grouped:grouped options:nil];
}

+ (SSignal *)forwardMessagesWithMessageIds:(NSArray *)messageIds toPeerIds:(NSArray *)peerIds fromPeerId:(int64_t)fromPeerId fromPeerAccessHash:(int64_t)fromPeerAccessHash grouped:(bool)grouped options:(TGForwardOptions *)options {
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    
    for (NSNumber *nPeerId in peerIds) {
        int64_t accessHash = 0;
        if (TGPeerIdIsChannel([nPeerId longLongValue])) {
            accessHash = ((TGConversation *)[TGDatabaseInstance() loadChannels:@[nPeerId]][nPeerId]).accessHash;
        }
        SSignal *signal = [self forwardMessageWithMessageIds:messageIds peerId:[nPeerId longLongValue] accessHash:accessHash fromPeerId:fromPeerId fromPeerAccessHash:fromPeerAccessHash grouped:grouped options:options];
        [signals addObject:signal];
    }
    
    return [SSignal combineSignals:signals];
}

+ (SSignal *)broadcastMessageWithText:(NSString *)text toPeerIds:(NSArray *)peerIds {
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    
    for (NSNumber *nPeerId in peerIds) {
        SSignal *signal = [[self sendTextMessageWithPeerId:[nPeerId longLongValue] text:text replyToMid:0] catch:^SSignal *(__unused id error) {
            return [SSignal complete];
        }];
        [signals addObject:signal];
    }
    
    return [SSignal combineSignals:signals];
}

@end


@implementation TGShareSignals

+ (SSignal *)shareText:(NSString *)text toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    return [self shareText:text entities:nil toPeerIds:peerIds caption:caption];
}

+ (SSignal *)shareText:(NSString *)text entities:(NSArray *)entities toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    
    for (NSNumber *peerIdVal in peerIds)
    {
        int64_t peerId = [peerIdVal longLongValue];
        SSignal *signal = [TGSendMessageSignals sendTextMessageWithPeerId:peerId text:text entities:entities replyToMid:0];
        if (caption.length > 0)
            signal = [[TGSendMessageSignals sendTextMessageWithPeerId:peerId text:caption replyToMid:0] then:signal];
        
        [signals addObject:signal];
    }
    
    return [SSignal combineSignals:signals];
}

+ (SSignal *)sharePhoto:(TGImageMediaAttachment *)photo toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    TLInputMediaPhoto *remotePhoto = [[TLInputMediaPhoto alloc] init];
    TLInputPhoto$inputPhoto *inputId = [[TLInputPhoto$inputPhoto alloc] init];
    inputId.n_id = photo.imageId;
    inputId.access_hash = photo.accessHash;
    inputId.file_reference = photo.originInfo.fileReference;
    remotePhoto.n_id = inputId;
    
    TGImageMediaAttachment *attachment = [photo copy];
    attachment.caption = nil;
    
    return [self _shareMedia:remotePhoto attachment:attachment toPeerIds:peerIds caption:caption];
}

+ (SSignal *)shareVideo:(TGVideoMediaAttachment *)video toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    TLInputMediaDocument *remoteDocument = [[TLInputMediaDocument alloc] init];
    TLInputDocument$inputDocument *inputDocument = [[TLInputDocument$inputDocument alloc] init];
    inputDocument.n_id = video.videoId;
    inputDocument.access_hash = video.accessHash;
    inputDocument.file_reference = video.originInfo.fileReference;
    remoteDocument.n_id = inputDocument;
    
    TGVideoMediaAttachment *attachment = [video copy];
    attachment.caption = nil;
    
    return [self _shareMedia:remoteDocument attachment:attachment toPeerIds:peerIds caption:caption];
}

+ (SSignal *)shareMultiMedia:(NSArray *)multiMedia toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    NSMutableArray *attachments = [[NSMutableArray alloc] init];
    for (TGMessage *message in multiMedia)
    {
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGImageMediaAttachmentType || attachment.type == TGVideoMediaAttachmentType)
                [attachments addObject:attachment];
        }
    }
    
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    for (NSNumber *peerIdVal in peerIds)
    {
        int64_t peerId = [peerIdVal longLongValue];
        SSignal *signal = [TGSendMessageSignals sendMultiMediaWithPeerId:peerId replyToMid:0 attachments:attachments groupedId:[self generateGroupedId]];
        if (caption.length > 0)
            signal = [[TGSendMessageSignals sendTextMessageWithPeerId:peerId text:caption replyToMid:0] then:signal];
        
        [signals addObject:signal];
    }
    
    return [SSignal combineSignals:signals];
}

+ (int64_t)generateGroupedId
{
    int64_t value;
    arc4random_buf(&value, sizeof(int64_t));
    return value;
}

+ (SSignal *)shareContact:(TGContactMediaAttachment *)contact toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    TLInputMedia$inputMediaContact *inputContact = [[TLInputMedia$inputMediaContact alloc] init];
    inputContact.first_name = contact.firstName;
    inputContact.last_name = contact.lastName;
    inputContact.phone_number = contact.phoneNumber;
 
    return [self _shareMedia:inputContact attachment:contact toPeerIds:peerIds caption:caption];
}

+ (SSignal *)shareLocation:(TGLocationMediaAttachment *)location toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    TLInputGeoPoint$inputGeoPoint *geoPoint = [[TLInputGeoPoint$inputGeoPoint alloc] init];
    geoPoint.lat = location.latitude;
    geoPoint.n_long = location.longitude;
    
    TLInputMedia *inputLocation = nil;
    
    if (location.venue != nil)
    {
        TGVenueAttachment *venue = location.venue;
        
        TLInputMedia$inputMediaVenue *inputVenue = [[TLInputMedia$inputMediaVenue alloc] init];
        inputVenue.geo_point = geoPoint;
        inputVenue.title = venue.title;
        inputVenue.address = venue.address;
        inputVenue.provider = venue.provider;
        inputVenue.venue_id = venue.venueId;
        inputLocation = inputVenue;
    }
    else
    {
        TLInputMedia$inputMediaGeoPoint *inputGeoPoint = [[TLInputMedia$inputMediaGeoPoint alloc] init];
        inputGeoPoint.geo_point = geoPoint;
        inputLocation = inputGeoPoint;
    }

    return [self _shareMedia:inputLocation attachment:location toPeerIds:peerIds caption:caption];
}

+ (SSignal *)shareDocument:(TGDocumentMediaAttachment *)document toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    TLInputMediaDocument *remoteDocument = [[TLInputMediaDocument alloc] init];
    TLInputDocument$inputDocument *inputDocument = [[TLInputDocument$inputDocument alloc] init];
    inputDocument.n_id = document.documentId;
    inputDocument.access_hash = document.accessHash;
    inputDocument.file_reference = document.originInfo.fileReference;
    remoteDocument.n_id = inputDocument;
    
    TGDocumentMediaAttachment *attachment = [document copy];
    attachment.caption = nil;
    
    return [self _shareMedia:remoteDocument attachment:attachment toPeerIds:peerIds caption:caption];
}

+ (SSignal *)shareAudioFileAtPath:(NSString *)path fileName:(NSString *)fileName mimeType:(NSString *)mimeType title:(NSString *)title performer:(NSString *)performer duration:(int32_t)duration cover:(UIImage *)cover toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    NSDictionary *fileAttributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    int64_t size = [fileAttributes[NSFileSize] longLongValue];
    if (size <= 0 || size > INT32_MAX)
        return [SSignal fail:nil];
    
    NSData *thumbnailData = cover != nil ? UIImageJPEGRepresentation(TGScaleImageToPixelSize(cover, CGSizeMake(320.0f, 320.0f)), 0.8f) : nil;
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    for (NSNumber *peerIdVal in peerIds)
    {
        int64_t peerId = [peerIdVal longLongValue];
        int64_t localDocumentId = 0;
        arc4random_buf(&localDocumentId, sizeof(localDocumentId));
        localDocumentId = localDocumentId == INT64_MIN ? INT64_MAX : llabs(localDocumentId);
        
        TGDocumentMediaAttachment *document = [[TGDocumentMediaAttachment alloc] init];
        document.localDocumentId = localDocumentId;
        document.attributes = @[[[TGDocumentAttributeFilename alloc] initWithFilename:fileName], [[TGDocumentAttributeAudio alloc] initWithIsVoice:false title:title performer:performer duration:duration waveform:nil]];
        document.size = (int32_t)size;
        document.mimeType = mimeType;
        
        NSString *directory = [TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:localDocumentId version:0];
        NSString *localPath = [directory stringByAppendingPathComponent:[document safeFileName]];
        SSignal *prepare = [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
        {
            NSFileManager *manager = [NSFileManager defaultManager];
            NSError *error = nil;
            if (![manager createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:&error] || (![manager linkItemAtPath:path toPath:localPath error:&error] && ![manager copyItemAtPath:path toPath:localPath error:&error]))
            {
                [subscriber putError:error];
                return nil;
            }
            [subscriber putNext:localPath];
            [subscriber putCompletion];
            return nil;
        }];
        
        SSignal *uploadSignal = [[TGUploadFileSignals uploadedFileWithPath:localPath liveData:nil mediaTypeTag:TGNetworkMediaTypeTagAudio] mapToSignal:^SSignal *(TLInputFile *file)
        {
            if (thumbnailData == nil)
                return [SSignal single:@{@"file": file}];
            return [[TGUploadFileSignals uploadedFileWithData:thumbnailData mediaTypeTag:TGNetworkMediaTypeTagImage] map:^id(TLInputFile *thumb)
            {
                return @{@"file": file, @"thumb": thumb};
            }];
        }];
        
        SSignal *signal = [[prepare mapToSignal:^SSignal *(__unused NSString *preparedPath)
        {
            return [TGSendMessageSignals sendMediaWithPeerId:peerId replyToMid:0 attachment:document uploadSignal:uploadSignal mediaProducer:^TLInputMedia *(NSDictionary *uploadInfo)
            {
                TLInputMediaUploadedDocument *uploadedDocument = [[TLInputMediaUploadedDocument alloc] init];
                uploadedDocument.file = uploadInfo[@"file"];
                uploadedDocument.mime_type = mimeType;
                if (uploadInfo[@"thumb"] != nil)
                {
                    uploadedDocument.thumb = uploadInfo[@"thumb"];
                    uploadedDocument.flags |= (1 << 2);
                }
                
                TLDocumentAttribute$documentAttributeFilename *filenameAttribute = [[TLDocumentAttribute$documentAttributeFilename alloc] init];
                filenameAttribute.file_name = fileName;
                TLDocumentAttribute$documentAttributeAudio *audioAttribute = [[TLDocumentAttribute$documentAttributeAudio alloc] init];
                audioAttribute.duration = duration;
                if (title.length != 0)
                {
                    audioAttribute.title = title;
                    audioAttribute.flags |= (1 << 0);
                }
                if (performer.length != 0)
                {
                    audioAttribute.performer = performer;
                    audioAttribute.flags |= (1 << 1);
                }
                uploadedDocument.attributes = @[filenameAttribute, audioAttribute];
                return uploadedDocument;
            }];
        }] onNext:^(TGMessage *message)
        {
            for (TGMediaAttachment *attachment in message.mediaAttachments)
            {
                if (![attachment isKindOfClass:[TGDocumentMediaAttachment class]] || ((TGDocumentMediaAttachment *)attachment).documentId == 0)
                    continue;
                TGDocumentMediaAttachment *sent = (TGDocumentMediaAttachment *)attachment;
                NSString *sentDirectory = [TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:sent.documentId version:sent.version];
                NSString *sentPath = [sentDirectory stringByAppendingPathComponent:[sent safeFileName]];
                NSFileManager *manager = [NSFileManager defaultManager];
                NSError *error = nil;
                if (![manager fileExistsAtPath:sentPath] && (![manager createDirectoryAtPath:sentDirectory withIntermediateDirectories:true attributes:nil error:&error] || ![manager linkItemAtPath:localPath toPath:sentPath error:&error]))
                    TGLog(@"Shared audio %lld is not cached locally: %@", sent.documentId, error);
            }
        }];
        if (caption.length > 0)
            signal = [[TGSendMessageSignals sendTextMessageWithPeerId:peerId text:caption replyToMid:0] then:signal];
        [signals addObject:signal];
    }
    
    return [SSignal combineSignals:signals];
}

+ (SSignal *)_shareMedia:(TLInputMedia *)media attachment:(TGMediaAttachment *)attachment toPeerIds:(NSArray *)peerIds caption:(NSString *)caption
{
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    
    TLInputMedia *(^mediaProducer)(__unused NSDictionary *) = ^(__unused NSDictionary *uploadInfo)
    {
        return media;
    };
    
    for (NSNumber *peerIdVal in peerIds)
    {
        int64_t peerId = [peerIdVal longLongValue];
        SSignal *signal = [TGSendMessageSignals sendMediaWithPeerId:peerId replyToMid:0 attachment:attachment uploadSignal:nil mediaProducer:mediaProducer];
        if (caption.length > 0)
            signal = [[TGSendMessageSignals sendTextMessageWithPeerId:peerId text:caption replyToMid:0] then:signal];
        
        [signals addObject:signal];
    }
    
    return [SSignal combineSignals:signals];
}
@end
