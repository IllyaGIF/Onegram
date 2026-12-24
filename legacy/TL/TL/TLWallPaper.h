#ifndef OG_TL_TLWALLPAPER_DECLARED
#define OG_TL_TLWALLPAPER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDocument;
@class TLWallPaperSettings;

@interface TLWallPaper : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;
@property (retain, nonatomic) NSString *title;
@property (assign, nonatomic) int32_t color;

@end

@interface TLWallPaper$wallPaper : TLWallPaper
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSString *slug;
@property (retain, nonatomic) TLDocument *document;
@property (retain, nonatomic) TLWallPaperSettings *settings;
@end

@interface TLWallPaper$wallPaperSolid : TLWallPaper

@property (assign, nonatomic) int32_t bg_color;

@end

@interface TLWallPaper$wallPaperNoFile : TLWallPaper
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLWallPaperSettings *settings;
@end

#endif
