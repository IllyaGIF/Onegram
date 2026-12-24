#ifndef OG_TL_TLSTICKERSETCOVERED_DECLARED
#define OG_TL_TLSTICKERSETCOVERED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStickerSet;
@class TLDocument;

@interface TLStickerSetCovered : NSObject <TLObject>

@property (retain, nonatomic) TLStickerSet *set;

@end

@interface TLStickerSetCovered$stickerSetCovered : TLStickerSetCovered
@property (retain, nonatomic) TLDocument *cover;
@end

@interface TLStickerSetCovered$stickerSetMultiCovered : TLStickerSetCovered
@property (retain, nonatomic) NSArray *covers;
@end

#endif
