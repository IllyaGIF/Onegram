#import "TGForumTopicSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGTLDynamic.h"
#import "TGPeerSettingsSignals.h"
#import "TGCustomEmojiThumbnail.h"
#import "TGDocumentMediaAttachment+Telegraph.h"

@implementation TGForumTopic

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    self = [super init];
    if (self != nil) {
        _topicId = [coder decodeInt32ForCKey:"id"];
        _flags = [coder decodeInt32ForCKey:"f"];
        _title = [coder decodeStringForCKey:"t"] ?: @"";
        _iconColor = [coder decodeInt32ForCKey:"ic"];
        _iconEmojiId = [coder decodeInt64ForCKey:"ie"];
        _topMessage = [coder decodeInt32ForCKey:"tm"];
        _readInboxMaxId = [coder decodeInt32ForCKey:"rim"];
        _unreadCount = [coder decodeInt32ForCKey:"uc"];
        _unreadMentionsCount = [coder decodeInt32ForCKey:"umc"];
    }
    return self;
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:_topicId forCKey:"id"];
    [coder encodeInt32:_flags forCKey:"f"];
    [coder encodeString:_title ?: @"" forCKey:"t"];
    [coder encodeInt32:_iconColor forCKey:"ic"];
    [coder encodeInt64:_iconEmojiId forCKey:"ie"];
    [coder encodeInt32:_topMessage forCKey:"tm"];
    [coder encodeInt32:_readInboxMaxId forCKey:"rim"];
    [coder encodeInt32:_unreadCount forCKey:"uc"];
    [coder encodeInt32:_unreadMentionsCount forCKey:"umc"];
}

- (id)copyWithZone:(NSZone *)__unused zone {
    TGForumTopic *topic = [[TGForumTopic alloc] init];
    topic.topicId = _topicId;
    topic.flags = _flags;
    topic.title = _title;
    topic.iconColor = _iconColor;
    topic.iconEmojiId = _iconEmojiId;
    topic.topMessage = _topMessage;
    topic.readInboxMaxId = _readInboxMaxId;
    topic.unreadCount = _unreadCount;
    topic.unreadMentionsCount = _unreadMentionsCount;
    return topic;
}

@end

@implementation TGForumTopicSignals

+ (NSArray *)iconColors {
    return @[@0x6FB9F0, @0xFFD67E, @0xCB86DB, @0x8EEE98, @0xFF93B2, @0xFB6F5F];
}

+ (SSignal *)updatesSignal:(TLMetaRpc *)request {
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLUpdates *updates) {
        [TGPeerSettingsSignals applyUpdates:updates];
        return [SSignal complete];
    }];
}

+ (SSignal *)defaultIconDocumentIds {
    TGTLDynamicObject *stickerSet = [TGTLDynamicObject objectWithConstructor:@"inputStickerSetEmojiDefaultTopicIcons" fields:@{}];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getStickerSet" parameters:@{@"stickerset": stickerSet, @"hash": @0}] map:^id(id result) {
        NSMutableArray *documentIds = [[NSMutableArray alloc] init];
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return documentIds;
        for (id document in [(TGTLDynamicObject *)result arrayField:@"documents"]) {
            if (![document isKindOfClass:[TLDocument class]] || ((TLDocument *)document).n_id == 0)
                continue;
            TGDocumentMediaAttachment *attachment = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:document];
            NSString *thumbnailUri = TGCustomEmojiThumbnailUri(attachment);
            if (thumbnailUri.length != 0)
                TGCustomEmojiRegisterThumbnailUri(attachment.documentId, thumbnailUri);
            [documentIds addObject:@(((TLDocument *)document).n_id)];
        }
        return documentIds;
    }];
}

+ (SSignal *)createTopicWithTitle:(NSString *)title iconColor:(int32_t)iconColor iconEmojiId:(int64_t)iconEmojiId peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_createForumTopic$messages_createForumTopic *request = [[TLRPCmessages_createForumTopic$messages_createForumTopic alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.title = title;
    int32_t flags = (1 << 0);
    request.icon_color = iconColor;
    if (iconEmojiId != 0) {
        flags |= (1 << 3);
        request.icon_emoji_id = iconEmojiId;
    }
    request.flags = flags;
    int64_t randomId = 0;
    arc4random_buf(&randomId, sizeof(randomId));
    request.random_id = randomId;
    return [self updatesSignal:request];
}

+ (TLRPCmessages_editForumTopic$messages_editForumTopic *)editRequestForTopicId:(int32_t)topicId peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_editForumTopic$messages_editForumTopic *request = [[TLRPCmessages_editForumTopic$messages_editForumTopic alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.topic_id = topicId;
    return request;
}

+ (SSignal *)editTopicId:(int32_t)topicId title:(NSString *)title iconEmojiId:(int64_t)iconEmojiId peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_editForumTopic$messages_editForumTopic *request = [self editRequestForTopicId:topicId peerId:peerId accessHash:accessHash];
    request.flags = (1 << 0) | (1 << 1);
    request.title = title;
    request.icon_emoji_id = iconEmojiId;
    return [self updatesSignal:request];
}

+ (SSignal *)setTopicId:(int32_t)topicId closed:(bool)closed peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_editForumTopic$messages_editForumTopic *request = [self editRequestForTopicId:topicId peerId:peerId accessHash:accessHash];
    request.flags = (1 << 2);
    request.closed = closed;
    return [self updatesSignal:request];
}

+ (SSignal *)setTopicId:(int32_t)topicId hidden:(bool)hidden peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_editForumTopic$messages_editForumTopic *request = [self editRequestForTopicId:topicId peerId:peerId accessHash:accessHash];
    request.flags = (1 << 3);
    request.hidden = hidden;
    return [self updatesSignal:request];
}

+ (SSignal *)setTopicId:(int32_t)topicId pinned:(bool)pinned peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_updatePinnedForumTopic$messages_updatePinnedForumTopic *request = [[TLRPCmessages_updatePinnedForumTopic$messages_updatePinnedForumTopic alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.topic_id = topicId;
    request.pinned = pinned;
    return [self updatesSignal:request];
}

+ (SSignal *)deleteTopicId:(int32_t)topicId peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_deleteTopicHistory$messages_deleteTopicHistory *request = [[TLRPCmessages_deleteTopicHistory$messages_deleteTopicHistory alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.top_msg_id = topicId;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLmessages_AffectedHistory *result) {
        if (result.offset > 0)
            return [self deleteTopicId:topicId peerId:peerId accessHash:accessHash];
        return [SSignal complete];
    }];
}

@end
