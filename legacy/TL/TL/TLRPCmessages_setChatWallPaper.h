#ifndef OG_TL_TLRPCMESSAGES_SETCHATWALLPAPER_DECLARED
#define OG_TL_TLRPCMESSAGES_SETCHATWALLPAPER_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputWallPaper;
@class TLUpdates;
@class TLWallPaperSettings;

@interface TLRPCmessages_setChatWallPaper : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputWallPaper *wallpaper;
@property (retain, nonatomic) TLWallPaperSettings *settings;
@property (assign, nonatomic) int32_t n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_setChatWallPaper$messages_setChatWallPaper : TLRPCmessages_setChatWallPaper
@end

#endif
