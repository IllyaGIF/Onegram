#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#if defined(__arm64__)
#import <CoreVideo/CoreVideo.h>
#endif

@interface TGFacePose : NSObject

@property (nonatomic, readonly) CGPoint center;
@property (nonatomic, readonly) double yaw;
@property (nonatomic, readonly) double pitch;

@end

@interface TGFaceAgeAnalyzer : NSObject

+ (bool)isSupported;

- (bool)loadModelAtPath:(NSString *)path;
#if defined(__arm64__)
- (void)analyzePixelBuffer:(CVPixelBufferRef)pixelBuffer faceDetected:(void (^)(bool visible, TGFacePose *pose))faceDetected ageEstimated:(void (^)(double age))ageEstimated;
#endif

@end
