#ifndef OG_TL_TLCHANNELADMINLOGEVENT_DECLARED
#define OG_TL_TLCHANNELADMINLOGEVENT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChannelAdminLogEventAction;

@interface TLChannelAdminLogEvent : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) TLChannelAdminLogEventAction *action;

@end

@interface TLChannelAdminLogEvent$channelAdminLogEvent : TLChannelAdminLogEvent


@end

#endif
