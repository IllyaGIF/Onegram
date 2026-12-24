#ifndef OG_TL_TLCHATPHOTO_DECLARED
#define OG_TL_TLCHATPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLFileLocation;

@interface TLChatPhoto : NSObject <TLObject>


@end

@interface TLChatPhoto$chatPhotoEmpty : TLChatPhoto
@end

@interface TLChatPhoto$chatPhoto : TLChatPhoto

@property (assign, nonatomic) int64_t photo_id;
@property (assign, nonatomic) int32_t dc_id;
@property (retain, nonatomic) TLFileLocation *photo_small;
@property (retain, nonatomic) TLFileLocation *photo_big;

@end

#endif
