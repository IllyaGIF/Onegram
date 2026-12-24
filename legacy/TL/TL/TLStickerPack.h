#ifndef OG_TL_TLSTICKERPACK_DECLARED
#define OG_TL_TLSTICKERPACK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLStickerPack : NSObject <TLObject>

@property (retain, nonatomic) NSString *emoticon;
@property (retain, nonatomic) NSArray *documents;

@end

@interface TLStickerPack$stickerPack : TLStickerPack
@end

#endif
