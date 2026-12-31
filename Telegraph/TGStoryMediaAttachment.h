#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAttachment.h"

#define TGStoryMediaAttachmentType ((int)0x4a7d21c6)

@class TGMessage;
@class TGStoryItem;

typedef enum {
    TGStoryMediaStateNotLoaded = 0,
    TGStoryMediaStateLoaded = 1,
    TGStoryMediaStateUnavailable = 2
} TGStoryMediaState;

@interface TGStoryMediaAttachment : TGMediaAttachment <TGMediaAttachmentParser, NSCoding>

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) int32_t storyId;
@property (nonatomic, readonly) bool viaMention;
@property (nonatomic, readonly) TGStoryMediaState state;

- (instancetype)initWithPeerId:(int64_t)peerId storyId:(int32_t)storyId viaMention:(bool)viaMention state:(TGStoryMediaState)state;

- (NSArray *)attachmentsWithStory:(TGStoryItem *)story conversationId:(int64_t)conversationId messageId:(int32_t)messageId;

+ (TGStoryMediaAttachment *)storyInMediaAttachments:(NSArray *)mediaAttachments;
+ (NSString *)displayTextForMessage:(TGMessage *)message;

@end
