#ifndef OG_TL_TLCHANNELPARTICIPANTSFILTER_DECLARED
#define OG_TL_TLCHANNELPARTICIPANTSFILTER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChannelParticipantsFilter : NSObject <TLObject>


@end

@interface TLChannelParticipantsFilter$channelParticipantsRecent : TLChannelParticipantsFilter
@end

@interface TLChannelParticipantsFilter$channelParticipantsAdmins : TLChannelParticipantsFilter
@end

@interface TLChannelParticipantsFilter$channelParticipantsBanned : TLChannelParticipantsFilter
@property (retain, nonatomic) NSString *q;
@end

@interface TLChannelParticipantsFilter$channelParticipantsSearch : TLChannelParticipantsFilter
@property (retain, nonatomic) NSString *q;
@end

@interface TLChannelParticipantsFilter$channelParticipantsKicked : TLChannelParticipantsFilter
@property (retain, nonatomic) NSString *q;
@end

#endif
