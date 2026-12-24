#ifndef OG_TL_TLSTICKERSET_DECLARED
#define OG_TL_TLSTICKERSET_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLStickerSet : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t installed_date;
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *short_name;
@property (assign, nonatomic) int32_t count;
@property (assign, nonatomic) int32_t n_hash;

@end

@interface TLStickerSet$stickerSetMeta : TLStickerSet


@end

#endif
