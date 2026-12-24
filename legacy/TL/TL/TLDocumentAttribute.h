#ifndef OG_TL_TLDOCUMENTATTRIBUTE_DECLARED
#define OG_TL_TLDOCUMENTATTRIBUTE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputStickerSet;
@class TLMaskCoords;

@interface TLDocumentAttribute : NSObject <TLObject>


@end

@interface TLDocumentAttribute$documentAttributeImageSize : TLDocumentAttribute
@property (assign, nonatomic) int32_t w;
@property (assign, nonatomic) int32_t h;
@end

@interface TLDocumentAttribute$documentAttributeAnimated : TLDocumentAttribute
@end

@interface TLDocumentAttribute$documentAttributeFilename : TLDocumentAttribute
@property (retain, nonatomic) NSString *file_name;
@end

@interface TLDocumentAttribute$documentAttributeStickerMeta : TLDocumentAttribute

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *alt;
@property (retain, nonatomic) TLInputStickerSet *stickerset;
@property (retain, nonatomic) TLMaskCoords *mask_coords;

@end

@interface TLDocumentAttribute$documentAttributeHasStickers : TLDocumentAttribute
@end

@interface TLDocumentAttribute$documentAttributeVideo : TLDocumentAttribute

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t duration;
@property (assign, nonatomic) int32_t w;
@property (assign, nonatomic) int32_t h;
@property (retain, nonatomic) NSString *video_codec;

@end

#endif
