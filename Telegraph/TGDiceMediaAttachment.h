#import "TGStructuredMediaAttachment.h"

#define TGDiceMediaAttachmentType ((int)0x3b6d1e42)

@class TGTLDynamicObject;

@interface TGDiceMediaAttachment : TGStructuredMediaAttachment

@property (nonatomic, strong, readonly) NSString *emoji;
@property (nonatomic, readonly) int32_t value;
@property (nonatomic, readonly) bool hasStake;
@property (nonatomic, readonly) int64_t stakeNanotons;
@property (nonatomic, readonly) int64_t outcomeNanotons;

- (instancetype)initWithEmoji:(NSString *)emoji value:(int32_t)value;
- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object;

- (bool)isSlotMachine;

@end
