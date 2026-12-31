#import "TGFaceAgeAnalyzer.h"

#if defined(__arm64__)
#import <CoreImage/CoreImage.h>
#import <dlfcn.h>
#endif

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#if defined(__arm64__)

static const int TGFaceAgeMinimumSystemVersion = 15;
static const uint32_t TGFaceAgeLeftMirroredOrientation = 5;
static const NSInteger TGFaceAgeFramesPerEstimate = 33;
static const CGFloat TGFaceAgePadding = 0.1f;

@protocol TGVisionRequest <NSObject>

- (id)initWithCompletionHandler:(void (^)(id request, NSError *error))completionHandler;
- (id)initWithModel:(id)model completionHandler:(void (^)(id request, NSError *error))completionHandler;
- (NSArray *)results;

@end

@protocol TGVisionRequestHandler <NSObject>

- (id)initWithCVPixelBuffer:(CVPixelBufferRef)pixelBuffer orientation:(uint32_t)orientation options:(NSDictionary *)options;
- (id)initWithCIImage:(CIImage *)image options:(NSDictionary *)options;
- (BOOL)performRequests:(NSArray *)requests error:(NSError **)error;

@end

@protocol TGVisionFaceObservation <NSObject>

- (CGRect)boundingBox;
- (NSNumber *)yaw;
- (NSNumber *)pitch;

@end

@protocol TGVisionFeatureObservation <NSObject>

- (id)featureValue;
- (id)multiArrayValue;
- (id)objectAtIndexedSubscript:(NSInteger)index;

@end

@protocol TGVisionModelLoader <NSObject>

+ (id)modelWithContentsOfURL:(NSURL *)url error:(NSError **)error;
+ (id)modelForMLModel:(id)model error:(NSError **)error;

@end

@interface TGFacePose ()

- (instancetype)initWithObservation:(id<TGVisionFaceObservation>)observation;

@end

@implementation TGFacePose

- (instancetype)initWithObservation:(id<TGVisionFaceObservation>)observation
{
    self = [super init];
    if (self != nil)
    {
        CGRect bounds = [observation boundingBox];
        _center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
        _yaw = [[observation yaw] doubleValue];
        _pitch = [[observation pitch] doubleValue];
    }
    return self;
}

@end

@interface TGFaceAgeAnalyzer ()
{
    id _model;
    NSInteger _frameCount;
}

@end

@implementation TGFaceAgeAnalyzer

+ (bool)isSupported
{
    if (iosMajorVersion() < TGFaceAgeMinimumSystemVersion)
        return false;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        dlopen("/System/Library/Frameworks/CoreML.framework/CoreML", RTLD_LAZY | RTLD_LOCAL);
        dlopen("/System/Library/Frameworks/Vision.framework/Vision", RTLD_LAZY | RTLD_LOCAL);
    });
    return NSClassFromString(@"MLModel") != Nil && NSClassFromString(@"VNCoreMLModel") != Nil && NSClassFromString(@"VNCoreMLRequest") != Nil && NSClassFromString(@"VNImageRequestHandler") != Nil && NSClassFromString(@"VNDetectFaceRectanglesRequest") != Nil;
}

- (bool)loadModelAtPath:(NSString *)path
{
    Class<TGVisionModelLoader> modelClass = (Class<TGVisionModelLoader>)NSClassFromString(@"MLModel");
    Class<TGVisionModelLoader> visionModelClass = (Class<TGVisionModelLoader>)NSClassFromString(@"VNCoreMLModel");
    id model = [modelClass modelWithContentsOfURL:[NSURL fileURLWithPath:path] error:NULL];
    id visionModel = model == nil ? nil : [visionModelClass modelForMLModel:model error:NULL];
    @synchronized(self)
    {
        _model = visionModel;
    }
    return visionModel != nil;
}

- (void)analyzePixelBuffer:(CVPixelBufferRef)pixelBuffer faceDetected:(void (^)(bool, TGFacePose *))faceDetected ageEstimated:(void (^)(double))ageEstimated
{
    id<TGVisionRequest> request = [(id<TGVisionRequest>)[NSClassFromString(@"VNDetectFaceRectanglesRequest") alloc] initWithCompletionHandler:nil];
    id<TGVisionRequestHandler> handler = [(id<TGVisionRequestHandler>)[NSClassFromString(@"VNImageRequestHandler") alloc] initWithCVPixelBuffer:pixelBuffer orientation:TGFaceAgeLeftMirroredOrientation options:@{}];
    if (request == nil || ![handler performRequests:@[request] error:NULL])
        return;

    id<TGVisionFaceObservation> face = [request results].firstObject;
    if (face == nil)
    {
        faceDetected(false, nil);
        return;
    }
    bool hasPose = [face yaw] != nil && [face pitch] != nil;
    faceDetected(true, hasPose ? [[TGFacePose alloc] initWithObservation:face] : nil);

    _frameCount++;
    if (_frameCount < TGFaceAgeFramesPerEstimate)
        return;
    _frameCount = 0;
    [self estimateAgeInImage:[self faceImageInPixelBuffer:pixelBuffer bounds:[face boundingBox]] completion:ageEstimated];
}

- (CIImage *)faceImageInPixelBuffer:(CVPixelBufferRef)pixelBuffer bounds:(CGRect)bounds
{
    CIImage *image = [CIImage imageWithCVPixelBuffer:pixelBuffer];
    CGSize size = image.extent.size;
    CGRect faceRect = CGRectMake((1.0f - CGRectGetMaxY(bounds)) * size.width, (1.0f - CGRectGetMaxX(bounds)) * size.height, bounds.size.height * size.width, bounds.size.width * size.height);
    CGRect paddedRect = CGRectInset(faceRect, -faceRect.size.width * TGFaceAgePadding, -faceRect.size.height * TGFaceAgePadding);
    CIImage *croppedImage = [image imageByCroppingToRect:CGRectIntersection(paddedRect, image.extent)];
    return [croppedImage imageByApplyingOrientation:TGFaceAgeLeftMirroredOrientation];
}

- (void)estimateAgeInImage:(CIImage *)image completion:(void (^)(double))completion
{
    id model = nil;
    @synchronized(self)
    {
        model = _model;
    }
    if (model == nil || image == nil)
        return;
    id<TGVisionRequest> request = [(id<TGVisionRequest>)[NSClassFromString(@"VNCoreMLRequest") alloc] initWithModel:model completionHandler:nil];
    id<TGVisionRequestHandler> handler = [(id<TGVisionRequestHandler>)[NSClassFromString(@"VNImageRequestHandler") alloc] initWithCIImage:image options:@{}];
    if (request == nil || ![handler performRequests:@[request] error:NULL])
        return;
    id observation = [request results].lastObject;
    if (![observation respondsToSelector:@selector(featureValue)])
        return;
    id values = [[(id<TGVisionFeatureObservation>)observation featureValue] multiArrayValue];
    if (values != nil)
        completion([[(id<TGVisionFeatureObservation>)values objectAtIndexedSubscript:0] doubleValue]);
}

@end

#else

@implementation TGFacePose

@end

@implementation TGFaceAgeAnalyzer

+ (bool)isSupported
{
    return false;
}

- (bool)loadModelAtPath:(NSString *)__unused path
{
    return false;
}

@end

#endif
