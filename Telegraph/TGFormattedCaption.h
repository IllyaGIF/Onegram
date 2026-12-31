#import <Foundation/Foundation.h>

@interface TGFormattedCaption : NSObject

+ (NSArray *)entitiesFromServerObjects:(NSArray *)objects;
+ (NSArray *)inputObjectsForEntities:(NSArray *)entities;
+ (NSArray *)textCheckingResultsForText:(NSString *)text entities:(NSArray *)entities;

@end
