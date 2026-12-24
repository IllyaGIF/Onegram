#ifndef OG_TL_TLSAVEDDIALOG_DECLARED
#define OG_TL_TLSAVEDDIALOG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;
@class TLDraftMessage;

@interface TLSavedDialog : NSObject <TLObject>


@end

@interface TLSavedDialog$savedDialog : TLSavedDialog
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t top_message;
@end

@interface TLSavedDialog$monoForumDialog : TLSavedDialog
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t top_message;
@property (assign, nonatomic) int32_t read_inbox_max_id;
@property (assign, nonatomic) int32_t read_outbox_max_id;
@property (assign, nonatomic) int32_t unread_count;
@property (assign, nonatomic) int32_t unread_reactions_count;
@property (retain, nonatomic) TLDraftMessage *draft;
@end

#endif
