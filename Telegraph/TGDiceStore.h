#import <Foundation/Foundation.h>

@interface TGDiceStore : NSObject

+ (NSString *)strippedEmoji:(NSString *)emoji;
+ (NSString *)sendableEmojiForText:(NSString *)text;
+ (NSString *)hintForEmoji:(NSString *)emoji;
+ (bool)successForEmoji:(NSString *)emoji value:(int32_t)value delay:(NSTimeInterval *)delay;

+ (NSArray *)cachedDocumentsForEmoji:(NSString *)emoji;
+ (void)loadDocumentsForEmoji:(NSString *)emoji completion:(void (^)(NSArray *documents))completion;

@end
