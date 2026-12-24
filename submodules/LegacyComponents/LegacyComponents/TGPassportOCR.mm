#import "TGPassportOCR.h"

#import "LegacyComponentsInternal.h"
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
#import <Vision/Vision.h>
#elif defined(__arm64__)
#include <dlfcn.h>

@interface VNRequest : NSObject
@property (nonatomic, readonly) NSArray *results;
- (instancetype)initWithCompletionHandler:(void (^)(VNRequest *, NSError *))completionHandler;
@end

@interface VNBarcodeObservation : NSObject
@property (nonatomic, readonly) NSString *symbology;
@property (nonatomic, readonly) NSString *payloadStringValue;
@end

@interface VNImageRequestHandler : NSObject
- (instancetype)initWithCGImage:(CGImageRef)image options:(NSDictionary *)options;
- (BOOL)performRequests:(NSArray *)requests error:(NSError **)error;
@end
#endif

#import "TGPassportMRZ.h"
#import "ocr.h"

@implementation TGPassportOCR

+ (SSignal *)recognizeDataInImage:(UIImage *)image shouldBeDriversLicense:(bool)shouldBeDriversLicense
{
    if (iosMajorVersion() < 11)
        return [self recognizeMRZInImage:image];
    
    SSignal *initial = shouldBeDriversLicense ? [self recognizeBarcodeInImage:image] : [self recognizeMRZInImage:image];
    SSignal *fallback = shouldBeDriversLicense ? [self recognizeMRZInImage:image] : [self recognizeBarcodeInImage:image];
    
    return [initial mapToSignal:^SSignal *(id value)
    {
        if (value != nil)
            return [SSignal single:value];
        return fallback;
    }];
}

+ (SSignal *)recognizeMRZInImage:(UIImage *)image
{
    return [[SSignal defer:^SSignal *
    {
        CGRect boundingRect;
        NSString *string = recognizeMRZ(image, &boundingRect);
        
        NSArray *lines = [string componentsSeparatedByString:@"\n"];
        TGPassportMRZ *mrz = [TGPassportMRZ parseLines:lines];
        
        return [SSignal single:mrz];
    }] startOn:[SQueue concurrentDefaultQueue]];
}

+ (SSignal *)recognizeBarcodeInImage:(UIImage *)image
{
#if defined(__arm64__)
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 110000
    Class requestClass = [VNDetectBarcodesRequest class];
    Class handlerClass = [VNImageRequestHandler class];
    Class observationClass = [VNBarcodeObservation class];
    NSString *pdf417 = VNBarcodeSymbologyPDF417;
#else
    static void *vision;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        vision = dlopen("/System/Library/Frameworks/Vision.framework/Vision", RTLD_LAZY | RTLD_LOCAL);
    });
    if (vision == NULL)
        return [SSignal single:nil];
    NSString *const *symbol = (NSString *const *)dlsym(vision, "VNBarcodeSymbologyPDF417");
    NSString *pdf417 = symbol != NULL ? *symbol : nil;
    Class requestClass = NSClassFromString(@"VNDetectBarcodesRequest");
    Class handlerClass = NSClassFromString(@"VNImageRequestHandler");
    Class observationClass = NSClassFromString(@"VNBarcodeObservation");
#endif
    if (requestClass == Nil || handlerClass == Nil || observationClass == Nil || pdf417 == nil)
        return [SSignal single:nil];

    return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        VNRequest *barcodeRequest = [(VNRequest *)[requestClass alloc] initWithCompletionHandler:^(VNRequest *  request, NSError *  error)
        {
            TGPassportMRZ *mrz = nil;
            NSArray *results = request.results;
            for (VNBarcodeObservation *barcode in results)
            {
                if (![barcode isKindOfClass:observationClass])
                    continue;
                
                if (![barcode.symbology isEqualToString:pdf417])
                    continue;
                
                NSString *payload = barcode.payloadStringValue;
                mrz = [TGPassportMRZ parseBarcodePayload:payload];
            }
            
            [subscriber putNext:mrz];
            [subscriber putCompletion];
        }];
    
        NSError *error;
        VNImageRequestHandler *handler = [(VNImageRequestHandler *)[handlerClass alloc] initWithCGImage:image.CGImage options:@{}];
        [handler performRequests:@[barcodeRequest] error:&error];
        
        return nil;
    }] startOn:[SQueue concurrentDefaultQueue]];
#else
    (void)image;
    return [SSignal single:nil];
#endif
}

@end
