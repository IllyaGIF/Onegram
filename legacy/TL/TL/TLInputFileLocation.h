#ifndef OG_TL_TLINPUTFILELOCATION_DECLARED
#define OG_TL_TLINPUTFILELOCATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;


@interface TLInputFileLocation : NSObject <TLObject>


@end

@interface TLInputFileLocation$inputFileLocation : TLInputFileLocation
@property (assign, nonatomic) int64_t volume_id;
@property (assign, nonatomic) int32_t local_id;
@property (assign, nonatomic) int64_t secret;
@property (retain, nonatomic) NSData *file_reference;
@end

@interface TLInputFileLocation$inputEncryptedFileLocation : TLInputFileLocation
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@end

@interface TLInputFileLocation$inputDocumentFileLocation : TLInputFileLocation

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSData *file_reference;
@property (retain, nonatomic) NSString *thumb_size;

@end

@interface TLInputFileLocation$inputPhotoFileLocation : TLInputFileLocation

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSData *file_reference;
@property (retain, nonatomic) NSString *thumb_size;

@end

static const int32_t TLInputPeerPhotoSelfPeerType = 4;

@interface TLInputFileLocation$inputPeerPhotoFileLocation : TLInputFileLocation

@property (assign, nonatomic) int64_t peer_id;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int64_t photo_id;
@property (assign, nonatomic) int32_t peer_type;
@property (assign, nonatomic) bool big;

@end

@interface TLInputFileLocation$inputSecureFileLocation : TLInputFileLocation

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;

@end

@interface TLInputFileLocation$inputGroupCallStream : TLInputFileLocation
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputGroupCall *call;
@property (assign, nonatomic) int64_t time_ms;
@property (assign, nonatomic) int32_t scale;
@property (assign, nonatomic) int32_t video_channel;
@property (assign, nonatomic) int32_t video_quality;
@end

#endif
