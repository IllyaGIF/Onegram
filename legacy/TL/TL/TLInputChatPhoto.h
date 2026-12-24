#ifndef OG_TL_TLINPUTCHATPHOTO_DECLARED
#define OG_TL_TLINPUTCHATPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputFile;
@class TLInputPhoto;
@class TLVideoSize;

@interface TLInputChatPhoto : NSObject <TLObject>


@end

@interface TLInputChatPhoto$inputChatPhotoEmpty : TLInputChatPhoto
@end

@interface TLInputChatPhoto$inputChatUploadedPhoto : TLInputChatPhoto
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputFile *file;
@property (retain, nonatomic) TLInputFile *video;
@property (assign, nonatomic) double video_start_ts;
@property (retain, nonatomic) TLVideoSize *video_emoji_markup;
@end

@interface TLInputChatPhoto$inputChatPhoto : TLInputChatPhoto
@property (retain, nonatomic) TLInputPhoto *n_id;
@end

#endif
