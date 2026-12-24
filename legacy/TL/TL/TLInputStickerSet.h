#ifndef OG_TL_TLINPUTSTICKERSET_DECLARED
#define OG_TL_TLINPUTSTICKERSET_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputStickerSet : NSObject <TLObject>


@end

@interface TLInputStickerSet$inputStickerSetEmpty : TLInputStickerSet
@end

@interface TLInputStickerSet$inputStickerSetID : TLInputStickerSet
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@end

@interface TLInputStickerSet$inputStickerSetShortName : TLInputStickerSet
@property (retain, nonatomic) NSString *short_name;
@end

#endif
