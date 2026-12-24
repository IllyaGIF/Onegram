#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TLStatsGraph;

@interface TGStatsSignals : NSObject

+ (SSignal *)datacenterIdForPeerId:(int64_t)peerId;
+ (SSignal *)broadcastStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash datacenterId:(int32_t)datacenterId dark:(bool)dark;
+ (SSignal *)megagroupStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash datacenterId:(int32_t)datacenterId dark:(bool)dark;
+ (SSignal *)messageStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId datacenterId:(int32_t)datacenterId dark:(bool)dark;
+ (SSignal *)pollStatsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId datacenterId:(int32_t)datacenterId dark:(bool)dark;
+ (SSignal *)publicForwardsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId offset:(NSString *)offset datacenterId:(int32_t)datacenterId;
+ (SSignal *)graph:(TLStatsGraph *)graph peerId:(int64_t)peerId datacenterId:(int32_t)datacenterId;

@end
