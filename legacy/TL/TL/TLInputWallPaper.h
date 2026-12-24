#ifndef OG_TL_TLINPUTWALLPAPER_DECLARED
#define OG_TL_TLINPUTWALLPAPER_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLInputWallPaper : NSObject <TLObject>
@end

@interface TLInputWallPaper$inputWallPaper : TLInputWallPaper
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@end

@interface TLInputWallPaper$inputWallPaperSlug : TLInputWallPaper
@property (retain, nonatomic) NSString *slug;
@end

@interface TLInputWallPaper$inputWallPaperNoFile : TLInputWallPaper
@property (assign, nonatomic) int64_t n_id;
@end

#endif
