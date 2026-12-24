#import <Foundation/Foundation.h>

@class TGMessageEntity;

@interface TGOnegramTranslatorChunk : NSObject

@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) NSArray *entities;
@property (nonatomic, strong, readonly) NSString *separator;

@end

@interface TGOnegramTranslatorMarkup : NSObject

+ (bool)entitiesAreRepresentable:(NSArray *)entities;
+ (NSString *)markupForText:(NSString *)text entities:(NSArray *)entities;
+ (NSString *)textFromMarkup:(NSString *)markup entities:(NSArray **)entities;
+ (TGMessageEntity *)entity:(TGMessageEntity *)entity withRange:(NSRange)range;
+ (NSArray *)chunksForText:(NSString *)text entities:(NSArray *)entities maximumLength:(NSUInteger)maximumLength;

@end
