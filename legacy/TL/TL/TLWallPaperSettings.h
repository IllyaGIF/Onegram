#ifndef OG_TL_TLWALLPAPERSETTINGS_DECLARED
#define OG_TL_TLWALLPAPERSETTINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLWallPaperSettings : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t background_color;
@property (assign, nonatomic) int32_t second_background_color;
@property (assign, nonatomic) int32_t third_background_color;
@property (assign, nonatomic) int32_t fourth_background_color;
@property (assign, nonatomic) int32_t intensity;
@property (assign, nonatomic) int32_t rotation;
@property (retain, nonatomic) NSString *emoticon;

@end

@interface TLWallPaperSettings$wallPaperSettings : TLWallPaperSettings
@end

#endif
