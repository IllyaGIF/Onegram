#ifndef OG_TL_TLRPCPHOTOS_UPLOADPROFILEPHOTO_DECLARED
#define OG_TL_TLRPCPHOTOS_UPLOADPROFILEPHOTO_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputFile;
@class TLInputUser;
@class TLVideoSize;
@class TLphotos_Photo;

@interface TLRPCphotos_uploadProfilePhoto : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputUser *bot;
@property (retain, nonatomic) TLInputFile *file;
@property (retain, nonatomic) TLInputFile *video;
@property (assign, nonatomic) double video_start_ts;
@property (retain, nonatomic) TLVideoSize *video_emoji_markup;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphotos_uploadProfilePhoto$photos_uploadProfilePhoto : TLRPCphotos_uploadProfilePhoto
@end

#endif
