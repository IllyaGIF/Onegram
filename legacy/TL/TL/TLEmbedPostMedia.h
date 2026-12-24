#ifndef OG_TL_TLEMBEDPOSTMEDIA_DECLARED
#define OG_TL_TLEMBEDPOSTMEDIA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLEmbedPostMedia : NSObject <TLObject>


@end

@interface TLEmbedPostMedia$embedPostPhoto : TLEmbedPostMedia

@property (assign, nonatomic) int64_t photo_id;

@end

@interface TLEmbedPostMedia$embedPostVideo : TLEmbedPostMedia

@property (assign, nonatomic) int64_t video_id;

@end

#endif
