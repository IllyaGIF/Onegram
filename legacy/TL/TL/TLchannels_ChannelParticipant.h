#ifndef OG_TL_TLCHANNELS_CHANNELPARTICIPANT_DECLARED
#define OG_TL_TLCHANNELS_CHANNELPARTICIPANT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChannelParticipant;

@interface TLchannels_ChannelParticipant : NSObject <TLObject>

@property (retain, nonatomic) TLChannelParticipant *participant;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLchannels_ChannelParticipant$channels_channelParticipant : TLchannels_ChannelParticipant
@end

#endif
