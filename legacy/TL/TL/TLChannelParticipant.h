#ifndef OG_TL_TLCHANNELPARTICIPANT_DECLARED
#define OG_TL_TLCHANNELPARTICIPANT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChannelAdminRights;
@class TLChannelBannedRights;

@interface TLChannelParticipant : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) NSString *rank;

@end

@interface TLChannelParticipant$channelParticipant : TLChannelParticipant

@property (assign, nonatomic) int32_t date;

@end

@interface TLChannelParticipant$channelParticipantSelf : TLChannelParticipant

@property (assign, nonatomic) int64_t inviter_id;
@property (assign, nonatomic) int32_t date;

@end

@interface TLChannelParticipant$channelParticipantCreator : TLChannelParticipant


@end

@interface TLChannelParticipant$channelParticipantAdmin : TLChannelParticipant

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t inviter_id;
@property (assign, nonatomic) int64_t promoted_by;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) TLChannelAdminRights *admin_rights;

@end

@interface TLChannelParticipant$channelParticipantBanned : TLChannelParticipant

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t kicked_by;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) TLChannelBannedRights *banned_rights;

@end

#endif
