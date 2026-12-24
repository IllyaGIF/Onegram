#ifndef OG_TL_TLDIALOG_DECLARED
#define OG_TL_TLDIALOG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;
@class TLPeerNotifySettings;
@class TLDraftMessage;
@class TLFeedPosition;

@interface TLDialog : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t top_message;

@end

@interface TLDialog$dialogMeta : TLDialog

@property (assign, nonatomic) int32_t read_inbox_max_id;
@property (assign, nonatomic) int32_t read_outbox_max_id;
@property (assign, nonatomic) int32_t unread_count;
@property (assign, nonatomic) int32_t unread_mentions_count;
@property (assign, nonatomic) int32_t folder_id;
@property (retain, nonatomic) TLPeerNotifySettings *notify_settings;
@property (assign, nonatomic) int32_t pts;
@property (retain, nonatomic) TLDraftMessage *draft;

@end

@interface TLDialog$dialogFeedMeta : TLDialog

@property (assign, nonatomic) int32_t feed_id;
@property (retain, nonatomic) NSArray *feed_other_channels;
@property (retain, nonatomic) TLFeedPosition *read_max_position;
@property (assign, nonatomic) int32_t unread_count;
@property (assign, nonatomic) int32_t unread_muted_count;

@end

#endif
