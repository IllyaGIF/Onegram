#import <Foundation/Foundation.h>

#import "PSCoding.h"

typedef enum {
    TGChannelBannedRightsViewMessages = 1 << 0,
    TGChannelBannedRightsSendMessages = 1 << 1,
    TGChannelBannedRightsSendMedia = 1 << 2,
    TGChannelBannedRightsSendStickers = 1 << 3,
    TGChannelBannedRightsSendGifs = 1 << 4,
    TGChannelBannedRightsSendGames = 1 << 5,
    TGChannelBannedRightsSendInline = 1 << 6,
    TGChannelBannedRightsEmbedLinks = 1 << 7,
    TGChannelBannedRightsSendPolls = 1 << 8,
    TGChannelBannedRightsChangeInfo = 1 << 10,
    TGChannelBannedRightsInviteUsers = 1 << 15,
    TGChannelBannedRightsPinMessages = 1 << 17,
    TGChannelBannedRightsManageTopics = 1 << 18,
    TGChannelBannedRightsSendPhotos = 1 << 19,
    TGChannelBannedRightsSendVideos = 1 << 20,
    TGChannelBannedRightsSendRoundVideos = 1 << 21,
    TGChannelBannedRightsSendAudios = 1 << 22,
    TGChannelBannedRightsSendVoices = 1 << 23,
    TGChannelBannedRightsSendDocs = 1 << 24,
    TGChannelBannedRightsSendPlain = 1 << 25,
    TGChannelBannedRightsSendReactions = 1 << 27
} TGChannelBannedRightsFlags;

#define TGChannelBannedRightsAllMedia (TGChannelBannedRightsSendMedia | TGChannelBannedRightsSendStickers | TGChannelBannedRightsSendGifs | TGChannelBannedRightsSendGames | TGChannelBannedRightsSendInline | TGChannelBannedRightsEmbedLinks | TGChannelBannedRightsSendPolls | TGChannelBannedRightsSendPhotos | TGChannelBannedRightsSendVideos | TGChannelBannedRightsSendRoundVideos | TGChannelBannedRightsSendAudios | TGChannelBannedRightsSendVoices | TGChannelBannedRightsSendDocs)

@interface TGChannelBannedRights : NSObject <PSCoding>

@property (nonatomic, readonly) bool banReadMessages;
@property (nonatomic, readonly) bool banSendMessages;
@property (nonatomic, readonly) bool banSendMedia;
@property (nonatomic, readonly) bool banSendStickers;
@property (nonatomic, readonly) bool banSendGifs;
@property (nonatomic, readonly) bool banSendGames;
@property (nonatomic, readonly) bool banSendInline;
@property (nonatomic, readonly) bool banEmbedLinks;
@property (nonatomic, readonly) int32_t timeout;

- (instancetype)initWithBanReadMessages:(bool)banReadMessages banSendMessages:(bool)banSendMessages banSendMedia:(bool)banSendMedia banSendStickers:(bool)banSendStickers banSendGifs:(bool)banSendGifs banSendGames:(bool)banSendGames banSendInline:(bool)banSendInline banEmbedLinks:(bool)banEmbedLinks timeout:(int32_t)timeout;

- (instancetype)initWithFlags:(int32_t)flags timeout:(int32_t)timeout;

- (int32_t)tlFlags;
- (bool)hasFlag:(TGChannelBannedRightsFlags)flag;
- (TGChannelBannedRights *)withFlag:(TGChannelBannedRightsFlags)flag enabled:(bool)enabled;
- (TGChannelBannedRights *)withTimeout:(int32_t)timeout;

- (int32_t)numberOfRestrictions;

@end
