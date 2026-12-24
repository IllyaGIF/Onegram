#import <Foundation/Foundation.h>
#import "OGPlugins.h"
#import "../Telegraph/OGStickerFrameSource.h"

@interface OGSceneAnimatedSource : NSObject <OGStickerFrameSource>

+ (BOOL)supportsFormat:(NSString *)format;
- (instancetype)initWithData:(NSData *)data width:(size_t)width height:(size_t)height format:(NSString *)format;

@end
