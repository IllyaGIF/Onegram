#import <Foundation/Foundation.h>

@interface OGPluginImageCodec : NSObject

+ (NSData *)pixelsFromWebPData:(NSData *)data;
+ (NSData *)webPDataFromPixels:(NSData *)pixels width:(NSInteger)width height:(NSInteger)height maximumSize:(NSUInteger)maximumSize;

@end
