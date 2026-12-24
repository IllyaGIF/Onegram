#ifndef OG_TL_TLACCOUNT_WALLPAPERS_DECLARED
#define OG_TL_TLACCOUNT_WALLPAPERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLaccount_WallPapers : NSObject <TLObject>


@end

@interface TLaccount_WallPapers$account_wallPapers : TLaccount_WallPapers
@property (assign, nonatomic) int64_t n_hash;
@property (retain, nonatomic) NSArray *wallpapers;
@end

@interface TLaccount_WallPapers$account_wallPapersNotModified : TLaccount_WallPapers
@end

#endif
