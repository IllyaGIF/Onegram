#import <Foundation/Foundation.h>

@interface TGOnegramCalculator : NSObject

+ (NSString *)resultForExpression:(NSString *)expression;
+ (NSString *)completionForText:(NSString *)text;

@end
