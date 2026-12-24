#ifndef OG_TL_TLCHANNELS_CHANNELPARTICIPANTS_DECLARED
#define OG_TL_TLCHANNELS_CHANNELPARTICIPANTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLchannels_ChannelParticipants : NSObject <TLObject>


@end

@interface TLchannels_ChannelParticipants$channels_channelParticipants : TLchannels_ChannelParticipants

@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *participants;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLchannels_ChannelParticipants$channels_channelParticipantsNotModified : TLchannels_ChannelParticipants
@end

#endif
