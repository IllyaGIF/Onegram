#ifndef OG_TL_TLFOUNDGIF_DECLARED
#define OG_TL_TLFOUNDGIF_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPhoto;
@class TLDocument;

@interface TLFoundGif : NSObject <TLObject>

@property (retain, nonatomic) NSString *url;

@end

@interface TLFoundGif$foundGif : TLFoundGif

@property (retain, nonatomic) NSString *thumb_url;
@property (retain, nonatomic) NSString *content_url;
@property (retain, nonatomic) NSString *content_type;
@property (assign, nonatomic) int32_t w;
@property (assign, nonatomic) int32_t h;

@end

@interface TLFoundGif$foundGifCached : TLFoundGif

@property (retain, nonatomic) TLPhoto *photo;
@property (retain, nonatomic) TLDocument *document;

@end

#endif
