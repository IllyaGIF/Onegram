#ifndef OG_TL_TLDRAFTMESSAGE_DECLARED
#define OG_TL_TLDRAFTMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLDraftMessage : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t date;

@end

@interface TLDraftMessage$draftMessageEmptyMeta : TLDraftMessage


@end

@interface TLDraftMessage$draftMessageMeta : TLDraftMessage

@property (assign, nonatomic) int32_t reply_to_msg_id;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) NSArray *entities;

@end

#endif
