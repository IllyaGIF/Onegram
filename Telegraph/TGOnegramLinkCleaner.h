#import <Foundation/Foundation.h>

@interface TGOnegramLinkCleaner : NSObject

+ (NSString *)cleanedURLString:(NSString *)urlString;
+ (NSString *)cleanText:(NSString *)text entities:(NSArray *)entities resultEntities:(NSArray **)resultEntities;

@end
