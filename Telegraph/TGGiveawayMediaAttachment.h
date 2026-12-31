#import "TGStructuredMediaAttachment.h"

#define TGGiveawayMediaAttachmentType ((int)0x64e0b85d)

@class TGTLDynamicObject;

@interface TGGiveawayMediaAttachment : TGStructuredMediaAttachment

@property (nonatomic, readonly) bool isResults;
@property (nonatomic, readonly) bool onlyNewSubscribers;
@property (nonatomic, readonly) bool winnersAreVisible;
@property (nonatomic, readonly) bool refunded;
@property (nonatomic, strong, readonly) NSArray *channelPeerIds;
@property (nonatomic, strong, readonly) NSArray *countries;
@property (nonatomic, strong, readonly) NSString *prizeDescription;
@property (nonatomic, readonly) int32_t quantity;
@property (nonatomic, readonly) int32_t months;
@property (nonatomic, readonly) int64_t stars;
@property (nonatomic, readonly) int32_t untilDate;
@property (nonatomic, readonly) int32_t launchMessageId;
@property (nonatomic, readonly) int32_t additionalChannelsCount;
@property (nonatomic, readonly) int32_t winnersCount;
@property (nonatomic, readonly) int32_t unclaimedCount;
@property (nonatomic, strong, readonly) NSArray *winnerPeerIds;

- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object;

@end
