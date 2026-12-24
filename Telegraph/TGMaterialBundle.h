#import <Foundation/Foundation.h>

#import "../OnegramMaterial/Public/OGMaterial.h"

@interface TGMaterialBundle : NSObject

+ (bool)available;

+ (Class<OGMaterialRuntime>)runtime;

+ (Class<OGMaterialRuntime>)loadedRuntime;
+ (void)loadInBackground:(void (^)(void))completion;

@end
