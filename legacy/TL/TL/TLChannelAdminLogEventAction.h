#ifndef OG_TL_TLCHANNELADMINLOGEVENTACTION_DECLARED
#define OG_TL_TLCHANNELADMINLOGEVENTACTION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatPhoto;
@class TLMessage;
@class TLChannelParticipant;
@class TLInputStickerSet;

@interface TLChannelAdminLogEventAction : NSObject <TLObject>


@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionChangeTitle : TLChannelAdminLogEventAction
@property (retain, nonatomic) NSString *prev_value;
@property (retain, nonatomic) NSString *n_new_value;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionChangeAbout : TLChannelAdminLogEventAction
@property (retain, nonatomic) NSString *prev_value;
@property (retain, nonatomic) NSString *n_new_value;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionChangeUsername : TLChannelAdminLogEventAction
@property (retain, nonatomic) NSString *prev_value;
@property (retain, nonatomic) NSString *n_new_value;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionChangePhoto : TLChannelAdminLogEventAction

@property (retain, nonatomic) TLChatPhoto *prev_photo;
@property (retain, nonatomic) TLChatPhoto *n_new_photo;

@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionToggleInvites : TLChannelAdminLogEventAction
@property (assign, nonatomic) bool n_new_value;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionToggleSignatures : TLChannelAdminLogEventAction
@property (assign, nonatomic) bool n_new_value;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionUpdatePinned : TLChannelAdminLogEventAction
@property (retain, nonatomic) TLMessage *message;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionEditMessage : TLChannelAdminLogEventAction
@property (retain, nonatomic) TLMessage *prev_message;
@property (retain, nonatomic) TLMessage *n_new_message;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionDeleteMessage : TLChannelAdminLogEventAction
@property (retain, nonatomic) TLMessage *message;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantJoin : TLChannelAdminLogEventAction
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantLeave : TLChannelAdminLogEventAction
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantInvite : TLChannelAdminLogEventAction
@property (retain, nonatomic) TLChannelParticipant *participant;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleBan : TLChannelAdminLogEventAction
@property (retain, nonatomic) TLChannelParticipant *prev_participant;
@property (retain, nonatomic) TLChannelParticipant *n_new_participant;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleAdmin : TLChannelAdminLogEventAction
@property (retain, nonatomic) TLChannelParticipant *prev_participant;
@property (retain, nonatomic) TLChannelParticipant *n_new_participant;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionChangeStickerSet : TLChannelAdminLogEventAction
@property (retain, nonatomic) TLInputStickerSet *prev_stickerset;
@property (retain, nonatomic) TLInputStickerSet *n_new_stickerset;
@end

@interface TLChannelAdminLogEventAction$channelAdminLogEventActionTogglePreHistoryHidden : TLChannelAdminLogEventAction
@property (assign, nonatomic) bool n_new_value;
@end

#endif
