#import "TGStatsSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"
#import "TLRPCmessages_sendMessage_manual.h"

#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGUserDataRequestBuilder.h"
#import "TGStatsGraph.h"
#import "TGPeerSettingsSignals.h"
#import "TGConversationExtendedSettings.h"
#import "TGDatabase.h"

@implementation TGStatsSignals

+ (SSignal *)request:(TLMetaRpc *)request datacenterId:(int32_t)datacenterId {
    if (datacenterId <= 0 || datacenterId == [[TGTelegramNetworking instance] masterDatacenterId])
        return [[TGTelegramNetworking instance] requestSignal:request];
    return [[[TGTelegramNetworking instance] downloadWorkerForDatacenterId:datacenterId type:TGNetworkMediaTypeTagGeneric] mapToSignal:^SSignal *(TGNetworkWorkerGuard *worker) {
        return [[TGTelegramNetworking instance] requestSignal:request worker:worker];
    }];
}

+ (SSignal *)request:(TLMetaRpc *)request peerId:(int64_t)peerId datacenterId:(int32_t)datacenterId {
    return [[self request:request datacenterId:datacenterId] catch:^SSignal *(id error) {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        NSString *prefix = @"STATS_MIGRATE_";
        if ([errorType hasPrefix:prefix]) {
            int32_t migratedDatacenterId = (int32_t)[[errorType substringFromIndex:prefix.length] intValue];
            if (migratedDatacenterId > 0 && migratedDatacenterId != datacenterId) {
                [TGPeerSettingsSignals updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
                    return [settings withStatsDc:migratedDatacenterId];
                }];
                return [self request:request datacenterId:migratedDatacenterId];
            }
        }
        return [SSignal fail:error];
    }];
}

+ (TLInputChannel *)inputChannel:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLInputPeer *peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    TLInputChannel$inputChannel *inputChannel = [[TLInputChannel$inputChannel alloc] init];
    inputChannel.channel_id = TGChannelIdFromPeerId(peerId);
    inputChannel.access_hash = [peer isKindOfClass:[TLInputPeer$inputPeerChannel class]] ? ((TLInputPeer$inputPeerChannel *)peer).access_hash : accessHash;
    return inputChannel;
}

+ (SSignal *)datacenterIdForPeerId:(int64_t)peerId {
    return [[[TGDatabaseInstance() channelCachedData:peerId] take:1] map:^id(TGCachedConversationData *cachedData) {
        return @(cachedData.extendedSettings.statsDc);
    }];
}

+ (SSignal *)broadcastStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash datacenterId:(int32_t)datacenterId dark:(bool)dark {
    TLRPCstats_getBroadcastStats$stats_getBroadcastStats *request = [[TLRPCstats_getBroadcastStats$stats_getBroadcastStats alloc] init];
    request.flags = dark ? (1 << 0) : 0;
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    return [self request:request peerId:peerId datacenterId:datacenterId];
}

+ (SSignal *)megagroupStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash datacenterId:(int32_t)datacenterId dark:(bool)dark {
    TLRPCstats_getMegagroupStats$stats_getMegagroupStats *request = [[TLRPCstats_getMegagroupStats$stats_getMegagroupStats alloc] init];
    request.flags = dark ? (1 << 0) : 0;
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    return [[self request:request peerId:peerId datacenterId:datacenterId] map:^id(TLstats_MegagroupStats *result) {
        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        return result;
    }];
}

+ (SSignal *)messageStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId datacenterId:(int32_t)datacenterId dark:(bool)dark {
    TLRPCstats_getMessageStats$stats_getMessageStats *request = [[TLRPCstats_getMessageStats$stats_getMessageStats alloc] init];
    request.flags = dark ? (1 << 0) : 0;
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.msg_id = messageId;
    return [self request:request peerId:peerId datacenterId:datacenterId];
}

+ (SSignal *)pollStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId datacenterId:(int32_t)datacenterId dark:(bool)dark {
    TLRPCstats_getPollStats_manual *request = [[TLRPCstats_getPollStats_manual alloc] init];
    request.dark = dark;
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.msg_id = messageId;
    return [[self request:request peerId:peerId datacenterId:datacenterId] mapToSignal:^SSignal *(TLPollStats_manual *result) {
        if (![result isKindOfClass:[TLPollStats_manual class]] || ![result.votesGraph isKindOfClass:[TLStatsGraph class]])
            return [SSignal fail:nil];
        return [SSignal single:result.votesGraph];
    }];
}

+ (SSignal *)publicForwardsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId offset:(NSString *)offset datacenterId:(int32_t)datacenterId {
    TLRPCstats_getMessagePublicForwards$stats_getMessagePublicForwards *request = [[TLRPCstats_getMessagePublicForwards$stats_getMessagePublicForwards alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.msg_id = messageId;
    request.offset = offset == nil ? @"" : offset;
    request.limit = 50;
    return [[self request:request peerId:peerId datacenterId:datacenterId] map:^id(TLstats_PublicForwards *result) {
        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        [TGPeerSettingsSignals applyChats:result.chats];
        return result;
    }];
}

+ (SSignal *)graph:(TLStatsGraph *)graph peerId:(int64_t)peerId datacenterId:(int32_t)datacenterId {
    if ([graph isKindOfClass:[TLStatsGraph$statsGraph class]]) {
        TGStatsGraph *parsed = [TGStatsGraph graphWithJSON:((TLStatsGraph$statsGraph *)graph).json.data];
        return parsed != nil ? [SSignal single:parsed] : [SSignal fail:nil];
    }
    if ([graph isKindOfClass:[TLStatsGraph$statsGraphAsync class]]) {
        TLRPCstats_loadAsyncGraph$stats_loadAsyncGraph *request = [[TLRPCstats_loadAsyncGraph$stats_loadAsyncGraph alloc] init];
        request.token = ((TLStatsGraph$statsGraphAsync *)graph).token;
        return [[self request:request peerId:peerId datacenterId:datacenterId] mapToSignal:^SSignal *(TLStatsGraph *loaded) {
            if ([loaded isKindOfClass:[TLStatsGraph$statsGraphAsync class]])
                return [SSignal fail:nil];
            return [self graph:loaded peerId:peerId datacenterId:datacenterId];
        }];
    }
    return [SSignal fail:nil];
}

@end
