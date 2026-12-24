#import <UIKit/UIKit.h>

typedef enum {
    OGPlatformQRCodeCorrectionLow = 0,
    OGPlatformQRCodeCorrectionMedium = 1,
    OGPlatformQRCodeCorrectionQuartile = 2,
    OGPlatformQRCodeCorrectionHigh = 3
} OGPlatformQRCodeCorrection;

@interface OGPlatformQRCodeMatrix : NSObject

@property (nonatomic, readonly) NSInteger size;

- (bool)isDarkAtX:(NSInteger)x y:(NSInteger)y;

@end

@interface OGPlatformQRCodeDetection : NSObject

@property (nonatomic, strong, readonly) NSString *payload;
@property (nonatomic, readonly) CGPoint topLeft;
@property (nonatomic, readonly) CGPoint topRight;
@property (nonatomic, readonly) CGPoint bottomRight;
@property (nonatomic, readonly) CGPoint bottomLeft;

@end

@interface OGPlatformQRCodeDetector : NSObject

- (NSArray *)detectInGrayscalePixels:(const uint8_t *)pixels width:(int)width height:(int)height bytesPerRow:(size_t)bytesPerRow;

@end

FOUNDATION_EXPORT OGPlatformQRCodeMatrix *OGPlatformQRCodeEncode(NSString *text, OGPlatformQRCodeCorrection correction);
FOUNDATION_EXPORT NSArray *OGPlatformDetectQRCodes(UIImage *image);
FOUNDATION_EXPORT NSString *OGPlatformReadQRCode(UIImage *image);
