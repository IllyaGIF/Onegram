#import <Foundation/Foundation.h>

@interface TGZipExtractor : NSObject

+ (bool)extractArchiveAtPath:(NSString *)archivePath toDirectory:(NSString *)directory;

@end
