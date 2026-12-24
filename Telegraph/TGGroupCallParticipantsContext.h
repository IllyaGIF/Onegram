#import <Foundation/Foundation.h>

#import "TGGroupCallModels.h"

@interface TGGroupCallParticipantsState : NSObject

@property (nonatomic, strong, readonly) NSArray *participants;
@property (nonatomic, readonly) int32_t totalCount;
@property (nonatomic, readonly) int32_t version;
@property (nonatomic, readonly) bool hasMore;

- (TGGroupCallParticipant *)participantWithPeerId:(int64_t)peerId;
- (TGGroupCallParticipant *)participantWithSsrc:(uint32_t)ssrc;

@end

@interface TGGroupCallParticipantsContext : NSObject

@property (nonatomic, copy) void (^stateUpdated)(TGGroupCallParticipantsState *state);
@property (nonatomic, copy) void (^memberJoined)(int64_t peerId);
@property (nonatomic, strong, readonly) TGGroupCallParticipantsState *state;

- (instancetype)initWithReference:(TGGroupCallReference *)reference myPeerId:(int64_t)myPeerId sortAscending:(bool)sortAscending;

- (void)resetWithParticipants:(NSArray *)participants nextOffset:(NSString *)nextOffset totalCount:(int32_t)totalCount version:(int32_t)version;
- (void)setSortAscending:(bool)sortAscending;
- (void)setMyPeerId:(int64_t)myPeerId;
- (void)setTotalCount:(int32_t)totalCount;

- (void)addParticipantsUpdate:(NSArray *)participants version:(int32_t)version;
- (void)loadMore;
- (void)ensureHaveParticipantsWithSsrcs:(NSSet *)ssrcs;
- (void)reportSpeakingPeerIds:(NSSet *)peerIds;
- (void)updateLocalParticipant:(TGGroupCallParticipant *)participant;
- (void)removeParticipantWithPeerId:(int64_t)peerId;
- (void)resetFromServer;

@end
