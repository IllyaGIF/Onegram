#import <UIKit/UIKit.h>

@class SSignal;

@interface TGOnegramTextRecognizer : NSObject

+ (bool)available;
+ (SSignal *)recognizeTextInImage:(UIImage *)image;

@end
