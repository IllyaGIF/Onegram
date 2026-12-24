#import "TGWalletCardView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <QuartzCore/QuartzCore.h>
#include <pthread.h>
#include <string.h>

#import "TGWalletCard.h"
#import "TGWalletCardMotion.h"
#import "TGStarGift.h"
#import "TGAnimatedStickerView.h"
#import "TGAnimatedStickerFrames.h"
#import "TGWalletGiftPalette.h"
#import "TGWalletStickerOutline.h"
#import "UIImage+WebP.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "../OnegramPlatform/OGPlatformMedia.h"
#import "../OnegramRuntime/OGRuntime.h"

static const CGFloat TGWalletCardReferenceWidth = 370.0f;
static const CGFloat TGWalletCardReferenceHeight = 220.0f;

static const CGFloat TGWalletMaterialWidth = 336.0f;
static const CGFloat TGWalletMaterialHeight = 205.0f;
static const CGFloat TGWalletMaterialRadius = 25.2f;
static const CGFloat TGWalletMaterialFaceSide = 420.0f;
static const CGFloat TGWalletMaterialSweepSide = 400.0f;

static const double TGWalletCardMaxRotation = 15.0;
static const double TGWalletCardMaxLightTilt = 0.82;
static const double TGWalletCardGyroHorizontalMultiplier = 1.5;
static const double TGWalletCardDragSensitivity = 0.09;
static const double TGWalletCardMaxDragX = 22.0;
static const double TGWalletCardMaxDragY = 32.0;
static const double TGWalletCardReleaseDuration = 0.6;
static const double TGWalletCardReleaseTension = 1.2;
static const double TGWalletCardPressDuration = 0.08;

static const double TGWalletCardRecenterDelay = 1.0;
static const double TGWalletCardStationaryRadiusRatio = 0.075;
static const double TGWalletCardRecenterTimeConstant = 1.0;
static const double TGWalletCardMaxFrameSeconds = 0.1;

static const double TGWalletCardModelTop = 0.618561;
static const double TGWalletCardModelBottom = -0.593561;
static const double TGWalletCardModelHalfThickness = 0.0125;
static const double TGWalletCardModelScale = 0.965;
static const double TGWalletCardModelOffset = 0.02;
static const double TGWalletCardCameraDistance = 6.70;

static const double TGWalletCardSecondLightWidth = 2.0;
static const double TGWalletCardQrExposure = 6.0;
static const double TGWalletCardEdgeBrightness = 1.5;
static const double TGWalletCardFlatDepthSin = 0.01;
static const CGFloat TGWalletCardFacePadding = 1.0f;
static const CGFloat TGWalletCardTextSupersampling = 2.0f;

enum {
    TGWalletCardStarCount = 22,
    TGWalletCardDepthPoints = 76,
    TGWalletCardQrColorCount = 65,
    TGWalletCardIconDirections = 8
};

static const float TGWalletCardStars[TGWalletCardStarCount][6] = {
    {248.9122f, 69.8005f, 3.1587f, 0.29380f, -0.32748f, 0.89802f},
    {119.4444f, 177.3678f, 3.8624f, 0.18250f, 0.14026f, 0.97315f},
    {41.9896f, 77.3081f, 3.9891f, -0.35859f, -0.18324f, 0.91534f},
    {310.4958f, 148.7220f, 3.3751f, -0.25027f, 0.20060f, 0.94717f},
    {163.8427f, 63.5877f, 0.6687f, -0.34371f, 0.05456f, 0.93749f},
    {212.1723f, 146.5390f, 2.2941f, 0.08015f, 0.06260f, 0.99482f},
    {26.6248f, 192.5852f, 3.8508f, -0.29916f, 0.07279f, 0.95142f},
    {217.9857f, 3.4822f, 4.4585f, -0.01809f, -0.29607f, 0.95500f},
    {298.0212f, 16.3985f, 1.4102f, -0.04461f, -0.22864f, 0.97249f},
    {111.3439f, 94.2561f, 2.6326f, 0.10917f, -0.09871f, 0.98911f},
    {314.9248f, 92.8145f, 4.3195f, -0.19134f, -0.26247f, 0.94578f},
    {67.9778f, 130.6055f, 3.2496f, -0.04672f, 0.07376f, 0.99618f},
    {93.4010f, 21.8667f, 2.7977f, -0.05826f, -0.04250f, 0.99740f},
    {278.9865f, 183.8642f, 3.3537f, -0.06728f, 0.27598f, 0.95881f},
    {146.3062f, 125.1474f, 3.8521f, -0.17110f, -0.13599f, 0.97582f},
    {177.7645f, 184.5448f, 2.8005f, 0.04693f, -0.32739f, 0.94372f},
    {262.0627f, 114.6016f, 2.8441f, -0.05367f, 0.27245f, 0.96067f},
    {78.7299f, 174.0636f, 4.2755f, 0.02595f, 0.12253f, 0.99213f},
    {26.7773f, 33.2794f, 0.8946f, -0.39204f, 0.17288f, 0.90356f},
    {204.4127f, 65.2186f, 1.5261f, -0.27945f, 0.09833f, 0.95511f},
    {316.1749f, 53.8988f, 3.6248f, 0.06715f, 0.09303f, 0.99340f},
    {24.8944f, 140.7878f, 4.2133f, -0.10718f, -0.32313f, 0.94026f}
};

typedef struct {
    double pitch;
    double yaw;
    double sweep;
    double shine;
    double lx, ly, lz;
    double hx, hy, hz;
    double energy;
    double floor;
} TGWalletCardLighting;

typedef struct {
    bool hasPose;
    double sensorX;
    double sensorY;
    double baselineX;
    double baselineY;
    double anchorX;
    double anchorY;
    double stationarySince;
    double latestSensor;
    double lastFrame;
} TGWalletCardTiltBaseline;

static double TGWalletClamp01(double value)
{
    return MAX(0.0, MIN(1.0, value));
}

static double TGWalletClampRange(double value, double minValue, double maxValue)
{
    return MAX(minValue, MIN(maxValue, value));
}

static double TGWalletMix(double a, double b, double t)
{
    return a + (b - a) * t;
}

static double TGWalletSmooth(double a, double b, double x)
{
    double t = TGWalletClamp01((x - a) / (b - a));
    return t * t * (3.0 - 2.0 * t);
}

static double TGWalletBroad(double angle)
{
    double c = cos(angle);
    return pow(fabs(c), c >= 0.0 ? 2.0 / 0.649 : 5.0);
}

static double TGWalletSecondary(double angle)
{
    double s = sin(angle) / (0.32 * TGWalletCardSecondLightWidth);
    return pow(1.0 + s * s, -2.0);
}

static double TGWalletStudio(double x, double y, double z)
{
    return TGWalletMix(0.061, 0.356, TGWalletSmooth(-0.45, 0.72, y))
        + 0.2556 * pow(MAX(0.0, y * 0.2191 + z * 0.9757), 3.365)
        + 0.1133 * pow(MAX(0.0, y * 0.821 + z * 0.571), 4.65)
        + 2.5191 * pow(MAX(0.0, -x * 0.52 + y * 0.46 + z * 0.72), 16.55)
        + 0.7832 * pow(MAX(0.0, x * 0.72 + y * 0.12 + z * 0.68), 31.15);
}

static double TGWalletRadians(double degrees)
{
    return degrees * M_PI / 180.0;
}

static TGWalletCardLighting TGWalletCardLightingMake(double pitch, double yaw)
{
    TGWalletCardLighting lighting;
    lighting.pitch = pitch;
    lighting.yaw = yaw;
    double ax = TGWalletRadians(pitch);
    double ay = TGWalletRadians(yaw);
    double vx = cos(ax) * sin(ay);
    double vy = sin(ax);
    double vz = cos(ax) * cos(ay);
    double lx = 0.175 * cos(ay) + 0.83 * vx;
    double ly = 0.83 * vy;
    double lz = -0.175 * sin(ay) + 0.83 * vz;
    double n = sqrt(lx * lx + ly * ly + lz * lz);
    lx /= n;
    ly /= n;
    lz /= n;
    double hx = lx + vx;
    double hy = ly + vy;
    double hz = lz + vz;
    n = sqrt(hx * hx + hy * hy + hz * hz);
    hx /= n;
    hy /= n;
    hz /= n;
    lighting.lx = lx;
    lighting.ly = ly;
    lighting.lz = lz;
    lighting.hx = hx;
    lighting.hy = hy;
    lighting.hz = hz;
    lighting.sweep = TGWalletRadians(1.72 + yaw * 2.0 - pitch * 1.25);
    lighting.shine = -2.0 * (hx - 0.103713069) + 4.0 * hy;

    double ca = cos(ax);
    double sa = sin(ax);
    double cb = cos(ay);
    double sb = -sin(ay);
    double reflectedX = -cb * vx + sb * vz;
    double reflectedY = -sa * sb * vx - ca * vy - sa * cb * vz;
    double reflectedZ = ca * sb * vx - sa * vy + ca * cb * vz;
    double environment = TGWalletClamp01((TGWalletStudio(reflectedX, reflectedY, reflectedZ) - 0.12) / 1.8);
    lighting.energy = TGWalletMix(0.25, 2.2, environment);
    lighting.floor = 0.35 * TGWalletMix(0.9, 1.2, environment);
    return lighting;
}

static void TGWalletCardTiltBaselineReset(TGWalletCardTiltBaseline *baseline)
{
    baseline->hasPose = false;
    baseline->stationarySince = 0.0;
    baseline->latestSensor = 0.0;
    baseline->lastFrame = 0.0;
}

static void TGWalletCardTiltBaselineSetSensor(TGWalletCardTiltBaseline *baseline, double rotationX, double rotationY, double timestamp)
{
    if (!isfinite(rotationX) || !isfinite(rotationY))
        return;
    baseline->sensorX = rotationX;
    baseline->sensorY = rotationY;
    baseline->latestSensor = timestamp;
    if (!baseline->hasPose)
    {
        baseline->hasPose = true;
        baseline->baselineX = rotationX;
        baseline->baselineY = rotationY;
        baseline->anchorX = rotationX;
        baseline->anchorY = rotationY;
        baseline->stationarySince = timestamp;
        return;
    }
    double movementX = rotationX - baseline->anchorX;
    double movementY = rotationY - baseline->anchorY;
    double radius = TGWalletCardMaxRotation * TGWalletCardStationaryRadiusRatio;
    if (movementX * movementX + movementY * movementY > radius * radius)
    {
        baseline->anchorX = rotationX;
        baseline->anchorY = rotationY;
        baseline->stationarySince = timestamp;
    }
}

static void TGWalletCardTiltBaselineUpdate(TGWalletCardTiltBaseline *baseline, double timestamp)
{
    if (!baseline->hasPose)
        return;
    if (baseline->lastFrame == 0.0)
    {
        baseline->lastFrame = timestamp;
        return;
    }
    double seconds = MIN(TGWalletCardMaxFrameSeconds, MAX(0.0, timestamp - baseline->lastFrame));
    baseline->lastFrame = timestamp;
    if (baseline->latestSensor - baseline->stationarySince < TGWalletCardRecenterDelay)
        return;
    double amount = 1.0 - exp(-seconds / TGWalletCardRecenterTimeConstant);
    baseline->baselineX += (baseline->sensorX - baseline->baselineX) * amount;
    baseline->baselineY += (baseline->sensorY - baseline->baselineY) * amount;
}

static double TGWalletCardTiltBaselineRotationX(TGWalletCardTiltBaseline *baseline)
{
    if (!baseline->hasPose)
        return 0.0;
    return TGWalletClampRange(baseline->sensorX - baseline->baselineX, -TGWalletCardMaxRotation, TGWalletCardMaxRotation);
}

static double TGWalletCardTiltBaselineRotationY(TGWalletCardTiltBaseline *baseline)
{
    if (!baseline->hasPose)
        return 0.0;
    return TGWalletClampRange(baseline->sensorY - baseline->baselineY, -TGWalletCardMaxRotation, TGWalletCardMaxRotation);
}

static double TGWalletCardFaceZ(bool front)
{
    double faceX = front ? -TGWalletCardModelHalfThickness : TGWalletCardModelHalfThickness;
    return TGWalletCardModelOffset - TGWalletCardModelScale * faceX;
}

static CGPoint TGWalletCardProject(double pitch, double yaw, double u, double v, bool front, CGSize size, double *depth)
{
    double x = TGWalletCardModelScale * u;
    double y = TGWalletCardModelScale * v;
    double z = TGWalletCardFaceZ(front);

    double thetaY = TGWalletRadians(-yaw);
    double x1 = x * cos(thetaY) + z * sin(thetaY);
    double z1 = -x * sin(thetaY) + z * cos(thetaY);
    double thetaX = TGWalletRadians(-pitch);
    double y2 = y * cos(thetaX) - z1 * sin(thetaX);
    double z2 = y * sin(thetaX) + z1 * cos(thetaX);

    double distance = MAX(0.1, TGWalletCardCameraDistance - z2);
    if (depth != NULL)
        *depth = distance;
    double px = x1 / distance;
    double py = y2 / distance;

    double restDistance = TGWalletCardCameraDistance - TGWalletCardFaceZ(true);
    double maxX = TGWalletCardModelScale / restDistance;
    double topY = TGWalletCardModelScale * TGWalletCardModelTop / restDistance;
    double bottomY = TGWalletCardModelScale * TGWalletCardModelBottom / restDistance;
    return CGPointMake((CGFloat)((px + maxX) / (2.0 * maxX) * size.width), (CGFloat)((topY - py) / (topY - bottomY) * size.height));
}

static CATransform3D TGWalletCardHomography(CGSize size, CGPoint p0, CGPoint p1, CGPoint p2, CGPoint p3)
{
    double x0 = p0.x, y0 = p0.y, x1 = p1.x, y1 = p1.y, x2 = p2.x, y2 = p2.y, x3 = p3.x, y3 = p3.y;
    double dx1 = x1 - x2, dx2 = x3 - x2, dx3 = x0 - x1 + x2 - x3;
    double dy1 = y1 - y2, dy2 = y3 - y2, dy3 = y0 - y1 + y2 - y3;
    double a, b, c, d, e, f, g, h;
    double determinant = dx1 * dy2 - dx2 * dy1;
    if ((fabs(dx3) < 1e-9 && fabs(dy3) < 1e-9) || fabs(determinant) < 1e-12)
    {
        a = x1 - x0;
        b = x2 - x1;
        c = x0;
        d = y1 - y0;
        e = y2 - y1;
        f = y0;
        g = 0.0;
        h = 0.0;
    }
    else
    {
        g = (dx3 * dy2 - dx2 * dy3) / determinant;
        h = (dx1 * dy3 - dx3 * dy1) / determinant;
        a = x1 - x0 + g * x1;
        b = x3 - x0 + h * x3;
        c = x0;
        d = y1 - y0 + g * y1;
        e = y3 - y0 + h * y3;
        f = y0;
    }
    double width = MAX(1.0, size.width);
    double height = MAX(1.0, size.height);
    CATransform3D transform = CATransform3DIdentity;
    transform.m11 = (CGFloat)(a / width);
    transform.m21 = (CGFloat)(b / height);
    transform.m41 = (CGFloat)c;
    transform.m12 = (CGFloat)(d / width);
    transform.m22 = (CGFloat)(e / height);
    transform.m42 = (CGFloat)f;
    transform.m14 = (CGFloat)(g / width);
    transform.m24 = (CGFloat)(h / height);
    transform.m44 = 1.0f;
    return transform;
}

static double TGWalletCardCubicBezier(double x1, double y1, double x2, double y2, double progress)
{
    if (progress <= 0.0)
        return 0.0;
    if (progress >= 1.0)
        return 1.0;
    double t = progress;
    for (int index = 0; index < 8; index++)
    {
        double inverse = 1.0 - t;
        double x = 3.0 * inverse * inverse * t * x1 + 3.0 * inverse * t * t * x2 + t * t * t - progress;
        double derivative = 3.0 * inverse * inverse * x1 + 6.0 * inverse * t * (x2 - x1) + 3.0 * t * t * (1.0 - x2);
        if (fabs(x) < 1e-6 || fabs(derivative) < 1e-6)
            break;
        t = TGWalletClamp01(t - x / derivative);
    }
    double inverse = 1.0 - t;
    return 3.0 * inverse * inverse * t * y1 + 3.0 * inverse * t * t * y2 + t * t * t;
}

static UIColor *TGWalletCardColor(uint32_t rgb, double factor, double alpha)
{
    return [UIColor colorWithRed:(CGFloat)MIN(1.0, ((rgb >> 16) & 0xff) / 255.0 * factor) green:(CGFloat)MIN(1.0, ((rgb >> 8) & 0xff) / 255.0 * factor) blue:(CGFloat)MIN(1.0, (rgb & 0xff) / 255.0 * factor) alpha:(CGFloat)alpha];
}

static UIColor *TGWalletCardBlend(uint32_t from, uint32_t to, double t, double alpha)
{
    double r = TGWalletMix((from >> 16) & 0xff, (to >> 16) & 0xff, t) / 255.0;
    double g = TGWalletMix((from >> 8) & 0xff, (to >> 8) & 0xff, t) / 255.0;
    double b = TGWalletMix(from & 0xff, to & 0xff, t) / 255.0;
    return [UIColor colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)alpha];
}

static pthread_mutex_t TGWalletCardCacheMutex;

static void TGWalletCardCacheLock(void)
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        pthread_mutexattr_t attributes;
        pthread_mutexattr_init(&attributes);
        pthread_mutexattr_settype(&attributes, PTHREAD_MUTEX_RECURSIVE);
        pthread_mutex_init(&TGWalletCardCacheMutex, &attributes);
        pthread_mutexattr_destroy(&attributes);
    });
    pthread_mutex_lock(&TGWalletCardCacheMutex);
}

static void TGWalletCardCacheUnlock(void)
{
    pthread_mutex_unlock(&TGWalletCardCacheMutex);
}

static NSMutableDictionary *TGWalletCardStickerImageCache(void)
{
    static NSMutableDictionary *cache = nil;
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    return cache;
}

static UIImage *TGWalletCardDecodedImage(CGImageRef source)
{
    if (source == NULL)
        return nil;
    size_t width = CGImageGetWidth(source);
    size_t height = CGImageGetHeight(source);
    if (width == 0 || height == 0)
        return nil;
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, colorSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL)
        return [UIImage imageWithCGImage:source];
    CGContextDrawImage(context, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height), source);
    CGImageRef decoded = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (decoded == NULL)
        return [UIImage imageWithCGImage:source];
    UIImage *image = [UIImage imageWithCGImage:decoded];
    CGImageRelease(decoded);
    return image;
}

static UIImage *TGWalletCardResourceUnlocked(NSString *name)
{
    static NSMutableDictionary *cache = nil;
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    UIImage *image = [cache objectForKey:name];
    if (image == nil)
    {
        double perfStart = CACurrentMediaTime();
        NSString *path = [[NSBundle mainBundle] pathForResource:name ofType:@"png" inDirectory:@"WalletCard"];
        UIImage *file = path == nil ? nil : [[UIImage alloc] initWithContentsOfFile:path];
        image = TGWalletCardDecodedImage(file.CGImage);
        if (image != nil)
        {
            [cache setObject:image forKey:name];
            OGPlatformDiagnosticLog(@"[WalletPerf] resource %@ %zux%zu decoded in %.2fms", name, CGImageGetWidth(image.CGImage), CGImageGetHeight(image.CGImage), (CACurrentMediaTime() - perfStart) * 1000.0);
        }
        else
            OGPlatformDiagnosticLog(@"[WalletPerf] missing resource WalletCard/%@.png", name);
    }
    return image;
}

static UIImage *TGWalletCardResource(NSString *name)
{
    TGWalletCardCacheLock();
    UIImage *image = TGWalletCardResourceUnlocked(name);
    TGWalletCardCacheUnlock();
    return image;
}

static NSArray *TGWalletCardIconFramesUnlocked(void)
{
    static NSArray *frames = nil;
    if (frames != nil)
        return frames;
    UIImage *sprite = TGWalletCardResource(@"qr_icon");
    if (sprite.CGImage == NULL)
        return nil;
    size_t width = CGImageGetWidth(sprite.CGImage);
    size_t height = CGImageGetHeight(sprite.CGImage);
    size_t count = 1 + 2 * TGWalletCardIconDirections;
    if (height % count != 0)
        return nil;
    size_t frameHeight = height / count;
    NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity:count];
    for (size_t index = 0; index < count; index++)
    {
        CGImageRef frameImage = CGImageCreateWithImageInRect(sprite.CGImage, CGRectMake(0.0f, (CGFloat)(index * frameHeight), (CGFloat)width, (CGFloat)frameHeight));
        if (frameImage == NULL)
            return nil;
        UIImage *frame = TGWalletCardDecodedImage(frameImage);
        CGImageRelease(frameImage);
        if (frame == nil)
            return nil;
        [result addObject:frame];
    }
    frames = result;
    return frames;
}

static NSArray *TGWalletCardIconFrames(void)
{
    TGWalletCardCacheLock();
    NSArray *frames = TGWalletCardIconFramesUnlocked();
    TGWalletCardCacheUnlock();
    return frames;
}

static CGContextRef TGWalletCardCreateBitmapContext(size_t width, size_t height)
{
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, colorSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);
    return context;
}

static UIImage *TGWalletCardImageFromContext(CGContextRef context)
{
    CGImageRef image = CGBitmapContextCreateImage(context);
    if (image == NULL)
        return nil;
    UIImage *result = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    return result;
}

static void TGWalletCardSetFillRGB(CGContextRef context, uint32_t rgb, CGFloat alpha)
{
    CGContextSetRGBFillColor(context, ((rgb >> 16) & 0xff) / 255.0f, ((rgb >> 8) & 0xff) / 255.0f, (rgb & 0xff) / 255.0f, alpha);
}

static UIImage *TGWalletCardTintedImage(UIImage *source, uint32_t rgb, CGFloat alpha)
{
    if (source.CGImage == NULL)
        return nil;
    size_t width = CGImageGetWidth(source.CGImage);
    size_t height = CGImageGetHeight(source.CGImage);
    CGContextRef context = TGWalletCardCreateBitmapContext(width, height);
    if (context == NULL)
        return nil;
    CGRect rect = CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height);
    CGContextSetAlpha(context, alpha);
    CGContextDrawImage(context, rect, source.CGImage);
    CGContextSetAlpha(context, 1.0f);
    CGContextSetBlendMode(context, kCGBlendModeSourceIn);
    TGWalletCardSetFillRGB(context, rgb, 1.0f);
    CGContextFillRect(context, rect);
    UIImage *result = TGWalletCardImageFromContext(context);
    CGContextRelease(context);
    return result;
}

static NSArray *TGWalletCardGiftFaceMasks(void)
{
    static NSArray *masks = nil;
    if (masks != nil)
        return masks;
    NSString *path = [[NSBundle mainBundle] pathForResource:@"face_gift" ofType:@"png" inDirectory:@"WalletCard"];
    UIImage *sprite = path == nil ? nil : [[UIImage alloc] initWithContentsOfFile:path];
    if (sprite.CGImage == NULL)
    {
        OGPlatformDiagnosticLog(@"[WalletPerf] missing resource WalletCard/face_gift.png");
        return nil;
    }
    size_t width = CGImageGetWidth(sprite.CGImage);
    size_t height = CGImageGetHeight(sprite.CGImage);
    if (width == 0 || height % 8 != 0)
        return nil;
    CGColorSpaceRef graySpace = CGColorSpaceCreateDeviceGray();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width, graySpace, kCGImageAlphaNone);
    CGColorSpaceRelease(graySpace);
    if (context == NULL)
        return nil;
    CGContextDrawImage(context, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height), sprite.CGImage);
    CGImageRef gray = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (gray == NULL)
        return nil;
    size_t frameHeight = height / 8;
    NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity:8];
    for (size_t index = 0; index < 8; index++)
    {
        CGImageRef frame = CGImageCreateWithImageInRect(gray, CGRectMake(0.0f, (CGFloat)(index * frameHeight), (CGFloat)width, (CGFloat)frameHeight));
        if (frame == NULL)
        {
            CGImageRelease(gray);
            return nil;
        }
        [result addObject:(__bridge_transfer id)frame];
    }
    CGImageRelease(gray);
    masks = result;
    return masks;
}

static UIImage *TGWalletCardGiftFaceImage(const uint32_t *colors)
{
    NSArray *masks = TGWalletCardGiftFaceMasks();
    if (masks.count != 8)
        return nil;
    CGImageRef first = (__bridge CGImageRef)[masks objectAtIndex:0];
    size_t width = CGImageGetWidth(first);
    size_t height = CGImageGetHeight(first);
    CGContextRef context = TGWalletCardCreateBitmapContext(width, height);
    if (context == NULL)
        return nil;
    CGRect rect = CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height);
    TGWalletCardSetFillRGB(context, colors[0], 1.0f);
    CGContextFillRect(context, rect);
    for (int index = 0; index < 8; index++)
    {
        CGContextSaveGState(context);
        CGContextClipToMask(context, rect, (__bridge CGImageRef)[masks objectAtIndex:(NSUInteger)index]);
        TGWalletCardSetFillRGB(context, colors[index + 1], 1.0f);
        CGContextFillRect(context, rect);
        CGContextRestoreGState(context);
    }
    UIImage *result = TGWalletCardImageFromContext(context);
    CGContextRelease(context);
    return result;
}

static UIImage *TGWalletCardStickerArtImage(CGImageRef frame, bool outlined)
{
    if (frame == NULL)
        return nil;
    if (!outlined)
        return TGWalletCardDecodedImage(frame);
    size_t side = TGWalletStickerOutlineSize;
    CGContextRef context = TGWalletCardCreateBitmapContext(side, side);
    if (context == NULL)
        return nil;
    CGFloat padding = TGWalletStickerOutlinePadding;
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextDrawImage(context, CGRectMake(padding, padding, side - padding * 2.0f, side - padding * 2.0f), frame);
    uint32_t *pixels = (uint32_t *)CGBitmapContextGetData(context);
    size_t count = side * side;
    uint32_t *source = (uint32_t *)malloc(count * sizeof(uint32_t));
    uint32_t *output = (uint32_t *)malloc(count * sizeof(uint32_t));
    bool composed = false;
    if (source != NULL && output != NULL && pixels != NULL && CGBitmapContextGetBytesPerRow(context) == side * 4)
    {
        for (size_t index = 0; index < count; index++)
        {
            uint32_t pixel = pixels[index];
            uint32_t alpha = pixel >> 24;
            if (alpha == 0 || alpha == 255)
            {
                source[index] = alpha == 0 ? 0 : pixel;
                continue;
            }
            uint32_t red = MIN(255u, (((pixel >> 16) & 0xff) * 255 + alpha / 2) / alpha);
            uint32_t green = MIN(255u, (((pixel >> 8) & 0xff) * 255 + alpha / 2) / alpha);
            uint32_t blue = MIN(255u, ((pixel & 0xff) * 255 + alpha / 2) / alpha);
            source[index] = (alpha << 24) | (red << 16) | (green << 8) | blue;
        }
        composed = TGWalletStickerOutlineCompose(source, output);
        if (composed)
        {
            for (size_t index = 0; index < count; index++)
            {
                uint32_t pixel = output[index];
                uint32_t alpha = pixel >> 24;
                uint32_t red = (((pixel >> 16) & 0xff) * alpha + 127) / 255;
                uint32_t green = (((pixel >> 8) & 0xff) * alpha + 127) / 255;
                uint32_t blue = ((pixel & 0xff) * alpha + 127) / 255;
                pixels[index] = (alpha << 24) | (red << 16) | (green << 8) | blue;
            }
        }
    }
    free(source);
    free(output);
    if (!composed)
        OGPlatformDiagnosticLog(@"[WalletCard] sticker outline failed");
    UIImage *result = TGWalletCardImageFromContext(context);
    CGContextRelease(context);
    return result;
}

static NSString *TGWalletCardStickerCacheKey(TGDocumentMediaAttachment *document, int pixelSide, bool outlined)
{
    return [[NSString alloc] initWithFormat:@"%lld-%d-%d", document.documentId, pixelSide, outlined ? 1 : 0];
}

static UIImage *TGWalletCardCachedStickerImage(NSString *key)
{
    TGWalletCardCacheLock();
    UIImage *image = [TGWalletCardStickerImageCache() objectForKey:key];
    TGWalletCardCacheUnlock();
    return image;
}

static void TGWalletCardStoreStickerImage(NSString *key, UIImage *image)
{
    if (image == nil)
        return;
    TGWalletCardCacheLock();
    NSMutableDictionary *cache = TGWalletCardStickerImageCache();
    if (cache.count >= 16 && [cache objectForKey:key] == nil)
        [cache removeAllObjects];
    [cache setObject:image forKey:key];
    TGWalletCardCacheUnlock();
}

static NSMutableDictionary *TGWalletCardPendingStickerLoads(void)
{
    static NSMutableDictionary *pending = nil;
    if (pending == nil)
        pending = [[NSMutableDictionary alloc] init];
    return pending;
}

static void TGWalletCardFinishStickerLoad(NSString *key, UIImage *image)
{
    NSMutableArray *completions = [TGWalletCardPendingStickerLoads() objectForKey:key];
    [TGWalletCardPendingStickerLoads() removeObjectForKey:key];
    for (void (^completion)(UIImage *) in completions)
        completion(image);
}

static void TGWalletCardRenderStickerImage(TGDocumentMediaAttachment *document, NSString *filePath, int pixelSide, bool outlined, NSString *key, double start)
{
    bool animated = [TGAnimatedStickerView isAnimatedStickerDocument:document];
    NSString *framesKey = [[NSString alloc] initWithFormat:@"walletcard-%llx-%d", document.documentId, pixelSide];
    int64_t documentId = document.documentId;
    dispatch_async(TGAnimatedStickerRenderQueue(), ^
    {
        UIImage *image = nil;
        @autoreleasepool
        {
            CGImageRef frame = NULL;
            if (animated)
            {
                TGAnimatedStickerFrames *frames = [TGAnimatedStickerFrames framesWithKey:framesKey filePath:filePath pixelSize:CGSizeMake(pixelSide, pixelSide)];
                frame = [frames copyPosterImage];
            }
            else
            {
                UIImage *still = [[UIImage alloc] initWithContentsOfFile:filePath];
                if (still == nil)
                    still = [UIImage convertFromWebP:filePath compressedData:NULL error:NULL];
                if (still.CGImage != NULL)
                    frame = CGImageRetain(still.CGImage);
            }
            image = TGWalletCardStickerArtImage(frame, outlined);
            if (frame != NULL)
                CGImageRelease(frame);
        }
        TGWalletCardStoreStickerImage(key, image);
        OGPlatformDiagnosticLog(@"[WalletCard] sticker document=%lld side=%d outlined=%d ready=%d in %.0fms", documentId, pixelSide, (int)outlined, (int)(image != nil), (CACurrentMediaTime() - start) * 1000.0);
        dispatch_async(dispatch_get_main_queue(), ^
        {
            TGWalletCardFinishStickerLoad(key, image);
        });
    });
}

static void TGWalletCardLoadStickerImage(TGDocumentMediaAttachment *document, int pixelSide, bool outlined, bool allowDownload, void (^completion)(UIImage *image))
{
    if (document == nil)
    {
        completion(nil);
        return;
    }
    NSString *key = TGWalletCardStickerCacheKey(document, pixelSide, outlined);
    UIImage *cached = TGWalletCardCachedStickerImage(key);
    if (cached != nil)
    {
        completion(cached);
        return;
    }
    NSMutableArray *pending = [TGWalletCardPendingStickerLoads() objectForKey:key];
    if (pending != nil)
    {
        [pending addObject:[completion copy]];
        return;
    }
    NSString *existingPath = [TGAnimatedStickerView filePathForDocument:document];
    bool fileExists = existingPath != nil && [[NSFileManager defaultManager] fileExistsAtPath:existingPath];
    if (!fileExists && !allowDownload)
    {
        completion(nil);
        return;
    }
    [TGWalletCardPendingStickerLoads() setObject:[[NSMutableArray alloc] initWithObjects:[completion copy], nil] forKey:key];
    double start = CACurrentMediaTime();
    if (fileExists)
    {
        TGWalletCardRenderStickerImage(document, existingPath, pixelSide, outlined, key, start);
        return;
    }
    [TGAnimatedStickerView ensureFileForDocument:document completion:^(NSString *filePath)
    {
        if (filePath == nil)
        {
            OGPlatformDiagnosticLog(@"[WalletCard] sticker file unavailable document=%lld", document.documentId);
            TGWalletCardFinishStickerLoad(key, nil);
            return;
        }
        TGWalletCardRenderStickerImage(document, filePath, pixelSide, outlined, key, start);
    }];
}

static NSArray *TGWalletCardGiftMaterialImages(TGWalletGiftPalette palette)
{
    static NSMutableDictionary *cache = nil;
    NSString *key = [[NSString alloc] initWithFormat:@"%06x-%06x", (int)palette.rimDark, (int)palette.rimLight];
    TGWalletCardCacheLock();
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    NSArray *images = [cache objectForKey:key];
    if (images == nil)
    {
        uint32_t base = palette.faceColors[5];
        UIImage *face = TGWalletCardGiftFaceImage(palette.faceColors);
        UIImage *reflection = TGWalletCardTintedImage(TGWalletCardResource(@"reflection"), TGWalletGiftScreenColor(base, palette.reflectionTint), (CGFloat)(palette.reflectionStrength / 0.25));
        UIImage *grooveAlong = TGWalletCardTintedImage(TGWalletCardResource(@"groove_along"), TGWalletGiftScreenColor(base, palette.grooveTint), 1.0f);
        UIImage *grooveAcross = TGWalletCardTintedImage(TGWalletCardResource(@"groove_across"), TGWalletGiftScreenColor(base, palette.grooveTint), 1.0f);
        if (face != nil && reflection != nil && grooveAlong != nil && grooveAcross != nil)
        {
            images = @[face, reflection, grooveAlong, grooveAcross];
            if (cache.count >= 4)
                [cache removeAllObjects];
            [cache setObject:images forKey:key];
        }
        else
            OGPlatformDiagnosticLog(@"[WalletCard] gift material unavailable face=%d reflection=%d along=%d across=%d", (int)(face != nil), (int)(reflection != nil), (int)(grooveAlong != nil), (int)(grooveAcross != nil));
    }
    TGWalletCardCacheUnlock();
    return images;
}

static dispatch_queue_t TGWalletCardPrepareQueue(void)
{
    static dispatch_queue_t queue = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("org.onegram.wallet-card", NULL);
        dispatch_set_target_queue(queue, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0));
    });
    return queue;
}

static CGImageRef TGWalletCardCreatePatternImage(CGImageRef glyph, CGSize size, CGFloat scale)
{
    size_t width = (size_t)CGCeil(size.width * scale);
    size_t height = (size_t)CGCeil(size.height * scale);
    if (glyph == NULL || width == 0 || height == 0)
        return NULL;
    CGFloat scaleX = size.width / TGWalletMaterialWidth;
    CGFloat scaleY = size.height / TGWalletMaterialHeight;
    size_t glyphSide = (size_t)MAX(1.0f, CGRound(12.0f * scaleX * scale));
    CGContextRef glyphContext = TGWalletCardCreateBitmapContext(glyphSide, glyphSide);
    if (glyphContext == NULL)
        return NULL;
    CGContextSetInterpolationQuality(glyphContext, kCGInterpolationHigh);
    CGContextDrawImage(glyphContext, CGRectMake(0.0f, 0.0f, (CGFloat)glyphSide, (CGFloat)glyphSide), glyph);
    CGImageRef scaledGlyph = CGBitmapContextCreateImage(glyphContext);
    CGContextRelease(glyphContext);
    if (scaledGlyph == NULL)
        return NULL;
    CGContextRef context = TGWalletCardCreateBitmapContext(width, height);
    if (context == NULL)
    {
        CGImageRelease(scaledGlyph);
        return NULL;
    }
    CGContextScaleCTM(context, scale, scale);
    CGContextSetInterpolationQuality(context, kCGInterpolationLow);
    int column = 0;
    for (int gx = 16; gx < 336; gx += 33, column++)
    {
        for (int gy = 16 + (column % 2) * 18; gy < 205; gy += 37)
        {
            CGFloat x = gx * scaleX;
            CGFloat y = gy * scaleY;
            CGFloat side = (CGFloat)glyphSide / scale;
            double edgeDistance = MIN(MIN(gx, 336 - gx), MIN(gy, 205 - gy));
            double fade = TGWalletClamp01(edgeDistance / 48.0);
            fade = fade * fade * (3.0 - 2.0 * fade);
            CGContextSetAlpha(context, (CGFloat)(0.15 * fade));
            CGContextDrawImage(context, CGRectMake(CGRound((x - side / 2.0f) * scale) / scale, CGRound((size.height - y - side / 2.0f) * scale) / scale, side, side), scaledGlyph);
        }
    }
    CGImageRelease(scaledGlyph);
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return image;
}

static UIImage *TGWalletCardStarImage(void)
{
    static UIImage *image = nil;
    if (image != nil)
        return image;
    CGFloat side = 64.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 1.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat c = side / 2.0f;
    CGFloat r = side / 2.0f;
    CGFloat t = r * 0.15f;
    CGContextMoveToPoint(context, c - r, c);
    CGContextAddLineToPoint(context, c - t, c - t);
    CGContextAddLineToPoint(context, c, c - r);
    CGContextAddLineToPoint(context, c + t, c - t);
    CGContextAddLineToPoint(context, c + r, c);
    CGContextAddLineToPoint(context, c + t, c + t);
    CGContextAddLineToPoint(context, c, c + r);
    CGContextAddLineToPoint(context, c - t, c + t);
    CGContextClosePath(context);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextFillPath(context);
    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static CGPathRef TGWalletCardCreateRoundedRectPath(CGRect rect, CGFloat radius)
{
    return CGPathRetain([UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius].CGPath);
}

typedef struct {
    int count;
    double total;
    double max;
} TGWalletPerfStat;


static void TGWalletPerfAdd(TGWalletPerfStat *stat, double seconds)
{
    double milliseconds = seconds * 1000.0;
    stat->count++;
    stat->total += milliseconds;
    stat->max = MAX(stat->max, milliseconds);
}

static NSString *TGWalletPerfDescription(TGWalletPerfStat stat)
{
    return [[NSString alloc] initWithFormat:@"n=%d avg=%.2fms max=%.2fms", stat.count, stat.count == 0 ? 0.0 : stat.total / stat.count, stat.max];
}

static void TGWalletPerfReset(TGWalletPerfStat *stat)
{
    stat->count = 0;
    stat->total = 0.0;
    stat->max = 0.0;
}

UIFont *TGWalletMonospaceFont(CGFloat size, bool bold)
{
    NSArray *names = bold ? @[@"Menlo-Bold", @"CourierNewPS-BoldMT", @"Courier-Bold"] : @[@"Menlo-Regular", @"CourierNewPSMT", @"Courier"];
    for (NSString *name in names)
    {
        UIFont *font = [UIFont fontWithName:name size:size];
        if (font != nil)
            return font;
    }
    return bold ? TGBoldSystemFontOfSize(size) : TGSystemFontOfSize(size);
}

@protocol TGWalletCardDisplayLinkClient <NSObject>

- (void)displayLinkTick:(CFTimeInterval)timestamp;

@end

@interface TGWalletCardDisplayLinkTarget : NSObject

@property (nonatomic, weak) id<TGWalletCardDisplayLinkClient> target;

- (void)displayLinkFired:(CADisplayLink *)displayLink;

@end

@implementation TGWalletCardDisplayLinkTarget

- (void)displayLinkFired:(CADisplayLink *)displayLink
{
    id<TGWalletCardDisplayLinkClient> target = _target;
    [target displayLinkTick:displayLink.timestamp];
}

@end

enum {
    TGWalletCardDepthGroupCount = 16
};

static CGColorRef TGWalletCardCreateColor(CGFloat red, CGFloat green, CGFloat blue, CGFloat alpha)
{
    static CGColorSpaceRef colorSpace = NULL;
    if (colorSpace == NULL)
        colorSpace = CGColorSpaceCreateDeviceRGB();
    CGFloat components[4] = {red, green, blue, alpha};
    return CGColorCreate(colorSpace, components);
}

static void TGWalletCardDepthColor(uint32_t dark, uint32_t light, double diffuse, double ambient, double specular, double *components)
{
    components[0] = MIN(1.0, (((dark >> 16) & 0xff) * diffuse + ((light >> 16) & 0xff) * ambient + 255.0 * specular) / 255.0);
    components[1] = MIN(1.0, (((dark >> 8) & 0xff) * diffuse + ((light >> 8) & 0xff) * ambient + 255.0 * specular) / 255.0);
    components[2] = MIN(1.0, ((dark & 0xff) * diffuse + (light & 0xff) * ambient + 255.0 * specular) / 255.0);
}

static void TGWalletCardDepthGroupRange(int group, int *start, int *count)
{
    int corner = group / 4;
    int part = group % 4;
    int base = corner * 19;
    if (part < 3)
    {
        *start = base + part * 6;
        *count = 6;
    }
    else
    {
        *start = base + 18;
        *count = 1;
    }
}

@interface TGWalletCardDepthView : UIView
{
@public
    bool _visible;
}

- (void)updateWithFront:(const CGPoint *)front back:(const CGPoint *)back depth:(const double *)depth normals:(const double *)normals lighting:(TGWalletCardLighting)lighting lineScale:(CGFloat)lineScale;
- (void)setDepthVisible:(bool)visible;
- (void)setDarkColor:(uint32_t)darkColor lightColor:(uint32_t)lightColor;

@end

@implementation TGWalletCardDepthView
{
    CAShapeLayer *_backLayer;
    CAShapeLayer *_seamLayer;
    NSArray *_groupLayers;
    uint32_t _darkColor;
    uint32_t _lightColor;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;

        _backLayer = [CAShapeLayer layer];
        _backLayer.zPosition = -1000.0f;
        [self.layer addSublayer:_backLayer];

        NSMutableArray *groups = [[NSMutableArray alloc] initWithCapacity:TGWalletCardDepthGroupCount];
        for (int index = 0; index < TGWalletCardDepthGroupCount; index++)
        {
            CAShapeLayer *group = [CAShapeLayer layer];
            group.lineJoin = kCALineJoinRound;
            [self.layer addSublayer:group];
            [groups addObject:group];
        }
        _groupLayers = groups;

        _seamLayer = [CAShapeLayer layer];
        _seamLayer.fillColor = nil;
        _seamLayer.zPosition = 1000.0f;
        [self.layer addSublayer:_seamLayer];
        self.hidden = true;
    }
    return self;
}

- (void)setDarkColor:(uint32_t)darkColor lightColor:(uint32_t)lightColor
{
    _darkColor = darkColor;
    _lightColor = lightColor;
}

- (void)setDepthVisible:(bool)visible
{
    if (_visible == visible)
        return;
    _visible = visible;
    self.hidden = !visible;
}

- (void)updateWithFront:(const CGPoint *)front back:(const CGPoint *)back depth:(const double *)depth normals:(const double *)normals lighting:(TGWalletCardLighting)lighting lineScale:(CGFloat)lineScale
{
    double stripColors[TGWalletCardDepthPoints][3];
    double stripDepth[TGWalletCardDepthPoints];
    double seamColor[3] = {0.0, 0.0, 0.0};
    for (int index = 0; index < TGWalletCardDepthPoints; index++)
    {
        int next = (index + 1) % TGWalletCardDepthPoints;
        double nx = (normals[index * 2] + normals[next * 2]) * 0.5;
        double ny = (normals[index * 2 + 1] + normals[next * 2 + 1]) * 0.5;
        double inverse = 1.0 / sqrt(nx * nx + ny * ny + 0.12 * 0.12);
        nx *= inverse;
        ny *= inverse;
        double nz = 0.12 * inverse;
        double diffuse = TGWalletClamp01(nx * lighting.lx + ny * lighting.ly + nz * lighting.lz);
        double specular = pow(TGWalletClamp01(nx * lighting.hx + ny * lighting.hy + nz * lighting.hz), 24.0);
        double edgeDiffuse = (0.36 + 0.38 * diffuse) * TGWalletCardEdgeBrightness;
        double edgeAmbient = 0.06 * TGWalletCardEdgeBrightness;
        double edgeSpecular = 0.10 * specular * TGWalletCardEdgeBrightness;
        TGWalletCardDepthColor(_darkColor, _lightColor, edgeDiffuse, edgeAmbient, edgeSpecular, stripColors[index]);
        double seam[3];
        TGWalletCardDepthColor(_darkColor, _lightColor, edgeDiffuse * 0.75, edgeAmbient * 0.75, edgeSpecular * 0.75, seam);
        seamColor[0] += seam[0] / TGWalletCardDepthPoints;
        seamColor[1] += seam[1] / TGWalletCardDepthPoints;
        seamColor[2] += seam[2] / TGWalletCardDepthPoints;
        stripDepth[index] = (depth[index] + depth[next]) * 0.5;
    }

    [CATransaction begin];
    [CATransaction setDisableActions:true];

    CGMutablePathRef backPath = CGPathCreateMutable();
    CGPathMoveToPoint(backPath, NULL, back[0].x, back[0].y);
    for (int index = 1; index < TGWalletCardDepthPoints; index++)
        CGPathAddLineToPoint(backPath, NULL, back[index].x, back[index].y);
    CGPathCloseSubpath(backPath);
    double backColor[3];
    TGWalletCardDepthColor(_darkColor, _lightColor, 0.55 * TGWalletCardEdgeBrightness, 0.0, 0.0, backColor);
    CGColorRef backFill = TGWalletCardCreateColor((CGFloat)backColor[0], (CGFloat)backColor[1], (CGFloat)backColor[2], 1.0f);
    _backLayer.path = backPath;
    _backLayer.fillColor = backFill;
    CGColorRelease(backFill);

    _seamLayer.path = backPath;
    CGColorRef seamStroke = TGWalletCardCreateColor((CGFloat)seamColor[0], (CGFloat)seamColor[1], (CGFloat)seamColor[2], 1.0f);
    _seamLayer.strokeColor = seamStroke;
    CGColorRelease(seamStroke);
    _seamLayer.lineWidth = 0.7f * lineScale;
    CGPathRelease(backPath);

    for (int group = 0; group < TGWalletCardDepthGroupCount; group++)
    {
        int start = 0, count = 0;
        TGWalletCardDepthGroupRange(group, &start, &count);
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathMoveToPoint(path, NULL, front[start].x, front[start].y);
        for (int step = 1; step <= count; step++)
        {
            int index = (start + step) % TGWalletCardDepthPoints;
            CGPathAddLineToPoint(path, NULL, front[index].x, front[index].y);
        }
        for (int step = count; step >= 0; step--)
        {
            int index = (start + step) % TGWalletCardDepthPoints;
            CGPathAddLineToPoint(path, NULL, back[index].x, back[index].y);
        }
        CGPathCloseSubpath(path);

        double color[3] = {0.0, 0.0, 0.0};
        double averageDepth = 0.0;
        for (int step = 0; step < count; step++)
        {
            int index = (start + step) % TGWalletCardDepthPoints;
            color[0] += stripColors[index][0] / count;
            color[1] += stripColors[index][1] / count;
            color[2] += stripColors[index][2] / count;
            averageDepth += stripDepth[index] / count;
        }
        CAShapeLayer *layer = [_groupLayers objectAtIndex:group];
        CGColorRef fill = TGWalletCardCreateColor((CGFloat)color[0], (CGFloat)color[1], (CGFloat)color[2], 1.0f);
        layer.path = path;
        layer.fillColor = fill;
        layer.strokeColor = fill;
        layer.lineWidth = 0.6f * lineScale;
        layer.zPosition = (CGFloat)(-averageDepth * 100.0);
        CGColorRelease(fill);
        CGPathRelease(path);
    }

    [CATransaction commit];
}

@end

static double TGWalletCardQrValue(TGWalletCardLighting lighting, double c)
{
    double value = (lighting.energy * (0.72 + 0.40 * c * c) + 0.65 * c * c + 13.0 * pow(c, 22.0)) * TGWalletCardQrExposure * (0.65 + 0.35 * TGWalletClamp01(lighting.lz));
    return TGWalletMix(lighting.floor, 1.0, pow(value / (1.0 + value), 2.1 / 2.2));
}

static double TGWalletCardQrExcess(TGWalletCardLighting lighting, double c)
{
    double minimum = TGWalletCardQrValue(lighting, 0.0);
    return (TGWalletCardQrValue(lighting, c) - minimum) / MAX(0.0001, 1.0 - minimum);
}

static TGWalletCardLighting TGWalletCardQrReferenceLighting(void)
{
    TGWalletCardLighting lighting = TGWalletCardLightingMake(0.0, 0.0);
    lighting.energy = 2.2;
    lighting.floor = 0.35 * 1.2;
    lighting.lz = 1.0;
    return lighting;
}

static void TGWalletCardReleaseSweepPixels(__unused void *info, const void *data, __unused size_t size)
{
    free((void *)data);
}

static UIImage *TGWalletCardSweepImage(double (^alpha)(double angle))
{
    const size_t side = 128;
    const size_t bytesPerRow = side * 4;
    const size_t length = side * bytesPerRow;
    uint8_t *data = malloc(length);
    if (data == NULL)
        return nil;

    for (size_t y = 0; y < side; y++)
    {
        for (size_t x = 0; x < side; x++)
        {
            double angle = atan2((double)y + 0.5 - side / 2.0, (double)x + 0.5 - side / 2.0);
            uint8_t value = (uint8_t)lround(255.0 * TGWalletClamp01(alpha(angle)));
            uint8_t *pixel = data + y * bytesPerRow + x * 4;
            pixel[0] = value;
            pixel[1] = value;
            pixel[2] = value;
            pixel[3] = value;
        }
    }

    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, data, length, TGWalletCardReleaseSweepPixels);
    if (provider == NULL)
    {
        free(data);
        return nil;
    }
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = colorSpace == NULL ? NULL : CGImageCreate(side, side, 8, 32, bytesPerRow, colorSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little, provider, NULL, true, kCGRenderingIntentDefault);
    if (colorSpace != NULL)
        CGColorSpaceRelease(colorSpace);
    CGDataProviderRelease(provider);
    if (image == NULL)
        return nil;

    UIImage *result = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    return result;
}

static UIImage *TGWalletCardQrSweepImageUnlocked(void)
{
    static UIImage *image = nil;
    if (image == nil)
    {
        TGWalletCardLighting reference = TGWalletCardQrReferenceLighting();
        image = TGWalletCardSweepImage(^double(double angle)
        {
            return TGWalletCardQrExcess(reference, fabs(cos(angle)));
        });
    }
    return image;
}

static UIImage *TGWalletCardQrSweepImage(void)
{
    TGWalletCardCacheLock();
    UIImage *image = TGWalletCardQrSweepImageUnlocked();
    TGWalletCardCacheUnlock();
    return image;
}

static UIImage *TGWalletCardQrBrushMaskImageUnlocked(void)
{
    static UIImage *image = nil;
    if (image == nil)
    {
        image = TGWalletCardSweepImage(^double(double angle)
        {
            return 0.12 + 0.88 * pow(fabs(cos(angle)), 8.0);
        });
    }
    return image;
}

static UIImage *TGWalletCardQrBrushMaskImage(void)
{
    TGWalletCardCacheLock();
    UIImage *image = TGWalletCardQrBrushMaskImageUnlocked();
    TGWalletCardCacheUnlock();
    return image;
}

static UIImage *TGWalletCardQrIconMaskImageUnlocked(UIImage *mask)
{
    static UIImage *image = nil;
    if (image != nil || mask.CGImage == NULL)
        return image;
    size_t width = CGImageGetWidth(mask.CGImage);
    size_t height = CGImageGetHeight(mask.CGImage);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, colorSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL)
        return nil;
    CGRect rect = CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height);
    CGContextDrawImage(context, rect, mask.CGImage);
    CGContextSetBlendMode(context, kCGBlendModeSourceIn);
    CGContextSetRGBFillColor(context, 0x24 / 255.0f, 0x31 / 255.0f, 0x3c / 255.0f, 1.0f);
    CGContextFillRect(context, rect);
    CGImageRef result = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (result != NULL)
    {
        image = [UIImage imageWithCGImage:result];
        CGImageRelease(result);
    }
    return image;
}

static UIImage *TGWalletCardQrIconMaskImage(UIImage *mask)
{
    TGWalletCardCacheLock();
    UIImage *image = TGWalletCardQrIconMaskImageUnlocked(mask);
    TGWalletCardCacheUnlock();
    return image;
}

@interface TGWalletCardQrChipView : UIView

- (void)setLighting:(TGWalletCardLighting)lighting unitSize:(CGSize)unitSize;

@end

@implementation TGWalletCardQrChipView
{
    CALayer *_unitLayer;
    CALayer *_baseLayer;
    CALayer *_sweepLayer;
    CALayer *_brushLightLayer;
    CALayer *_brushDarkLayer;
    CALayer *_brushMaskedLayer;
    CALayer *_brushMaskLayer;
    CALayer *_iconMaskLayer;
    CALayer *_iconDarkLayers[2];
    CALayer *_iconLightLayers[2];
    CAGradientLayer *_strokeLayer;
    CAShapeLayer *_strokeMaskLayer;
    CGSize _unitSize;
    CGSize _layoutSize;
    int _iconIndex;
    double _referencePeak;
    NSArray *_icons;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
        self.layer.masksToBounds = true;
        _iconIndex = -1;
        _referencePeak = TGWalletCardQrExcess(TGWalletCardQrReferenceLighting(), 1.0);

        _unitLayer = [CALayer layer];
        _unitLayer.anchorPoint = CGPointZero;
        _unitLayer.position = CGPointZero;
        [self.layer addSublayer:_unitLayer];

        _baseLayer = [CALayer layer];
        [_unitLayer addSublayer:_baseLayer];

        _sweepLayer = [CALayer layer];
        _sweepLayer.contents = (__bridge id)TGWalletCardQrSweepImage().CGImage;
        [_unitLayer addSublayer:_sweepLayer];

        _brushLightLayer = [CALayer layer];
        _brushLightLayer.contents = (__bridge id)TGWalletCardResource(@"qr_brush_light").CGImage;
        _brushLightLayer.opacity = 55.0f / 255.0f;
        [_unitLayer addSublayer:_brushLightLayer];

        _brushDarkLayer = [CALayer layer];
        _brushDarkLayer.contents = (__bridge id)TGWalletCardResource(@"qr_brush_dark").CGImage;
        _brushDarkLayer.opacity = 95.0f / 255.0f;
        [_unitLayer addSublayer:_brushDarkLayer];

        _brushMaskedLayer = [CALayer layer];
        _brushMaskedLayer.contents = (__bridge id)TGWalletCardResource(@"qr_brush_light").CGImage;
        _brushMaskedLayer.opacity = 95.0f / 255.0f;
        _brushMaskLayer = [CALayer layer];
        _brushMaskLayer.contents = (__bridge id)TGWalletCardQrBrushMaskImage().CGImage;
        _brushMaskedLayer.mask = _brushMaskLayer;
        [_unitLayer addSublayer:_brushMaskedLayer];

        NSArray *icons = TGWalletCardIconFrames();
        _icons = icons;
        if (icons.count == 1 + 2 * TGWalletCardIconDirections)
        {
            _iconMaskLayer = [CALayer layer];
            _iconMaskLayer.contents = (__bridge id)TGWalletCardQrIconMaskImage([icons objectAtIndex:0]).CGImage;
            [_unitLayer addSublayer:_iconMaskLayer];
            for (int step = 0; step < 2; step++)
            {
                _iconDarkLayers[step] = [CALayer layer];
                [_unitLayer addSublayer:_iconDarkLayers[step]];
                _iconLightLayers[step] = [CALayer layer];
                [_unitLayer addSublayer:_iconLightLayers[step]];
            }
        }

        _strokeLayer = [CAGradientLayer layer];
        _strokeLayer.colors = @[
            (__bridge id)[UIColor colorWithRed:0x10 / 255.0f green:0x19 / 255.0f blue:0x26 / 255.0f alpha:0x6c / 255.0f].CGColor,
            (__bridge id)[UIColor colorWithWhite:1.0f alpha:0x0f / 255.0f].CGColor,
            (__bridge id)[UIColor colorWithWhite:1.0f alpha:0xa6 / 255.0f].CGColor
        ];
        _strokeLayer.locations = @[@0.0f, @0.45f, @1.0f];
        _strokeMaskLayer = [CAShapeLayer layer];
        _strokeMaskLayer.fillColor = nil;
        _strokeMaskLayer.strokeColor = [UIColor blackColor].CGColor;
        _strokeMaskLayer.lineWidth = 0.7f;
        _strokeLayer.mask = _strokeMaskLayer;
        [_unitLayer addSublayer:_strokeLayer];
    }
    return self;
}

- (void)layoutUnitLayers
{
    CGSize size = self.bounds.size;
    if (_unitSize.width < 1.0f || _unitSize.height < 1.0f || size.width < 1.0f || size.height < 1.0f)
        return;
    if (CGSizeEqualToSize(_layoutSize, size))
        return;
    _layoutSize = size;
    CGFloat scaleX = size.width / _unitSize.width;
    CGFloat scaleY = size.height / _unitSize.height;
    CGRect unitRect = CGRectMake(0.0f, 0.0f, _unitSize.width, _unitSize.height);
    CGFloat diagonal = CGCeil((CGFloat)sqrt(_unitSize.width * _unitSize.width + _unitSize.height * _unitSize.height)) + 2.0f;
    CGPoint center = CGPointMake(_unitSize.width / 2.0f, _unitSize.height / 2.0f);

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    self.layer.cornerRadius = 8.0f * MIN(scaleX, scaleY);
    _unitLayer.bounds = unitRect;
    _unitLayer.transform = CATransform3DMakeScale(scaleX, scaleY, 1.0f);
    _baseLayer.frame = unitRect;
    _sweepLayer.bounds = CGRectMake(0.0f, 0.0f, diagonal, diagonal);
    _sweepLayer.position = center;
    _brushLightLayer.frame = unitRect;
    _brushDarkLayer.frame = unitRect;
    _brushMaskedLayer.frame = unitRect;
    _brushMaskLayer.bounds = CGRectMake(0.0f, 0.0f, diagonal, diagonal);
    _brushMaskLayer.position = center;
    _iconMaskLayer.frame = unitRect;
    for (int step = 0; step < 2; step++)
    {
        _iconDarkLayers[step].frame = unitRect;
        _iconLightLayers[step].frame = unitRect;
    }
    _strokeLayer.frame = unitRect;
    _strokeMaskLayer.frame = unitRect;
    CGPathRef strokePath = TGWalletCardCreateRoundedRectPath(CGRectInset(unitRect, 0.35f, 0.35f), 7.65f);
    _strokeMaskLayer.path = strokePath;
    CGPathRelease(strokePath);
    [CATransaction commit];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self layoutUnitLayers];
}

- (void)setLighting:(TGWalletCardLighting)lighting unitSize:(CGSize)unitSize
{
    if (!CGSizeEqualToSize(unitSize, _unitSize))
    {
        _unitSize = unitSize;
        _layoutSize = CGSizeZero;
        [self layoutUnitLayers];
    }
    if (_unitSize.width < 1.0f || _unitSize.height < 1.0f)
        return;

    [CATransaction begin];
    [CATransaction setDisableActions:true];

    double minimum = TGWalletCardQrValue(lighting, 0.0);
    _baseLayer.backgroundColor = [UIColor colorWithRed:(CGFloat)(minimum * 0.992) green:(CGFloat)(minimum * 0.996) blue:(CGFloat)minimum alpha:1.0f].CGColor;
    CATransform3D shineTransform = CATransform3DMakeRotation((CGFloat)lighting.shine, 0.0f, 0.0f, 1.0f);
    _sweepLayer.transform = shineTransform;
    _sweepLayer.opacity = (float)TGWalletClamp01(TGWalletCardQrExcess(lighting, 1.0) / MAX(0.0001, _referencePeak));
    _brushMaskLayer.transform = shineTransform;

    if (_iconMaskLayer != nil)
    {
        NSArray *icons = _icons;
        double recess = 0.35 + 0.65 * TGWalletSmooth(0.05, 0.42, -sin(TGWalletRadians(lighting.pitch)));
        _iconMaskLayer.opacity = (float)(0.10 + 0.495 * recess);
        double direction = fmod(fmod(lighting.shine / (M_PI * 2.0), 1.0) + 1.0, 1.0) * TGWalletCardIconDirections;
        int index = MIN(TGWalletCardIconDirections - 1, (int)direction);
        double fraction = direction - index;
        if (index != _iconIndex)
        {
            _iconIndex = index;
            for (int step = 0; step < 2; step++)
            {
                int iconIndex = (index + step) % TGWalletCardIconDirections;
                _iconDarkLayers[step].contents = (__bridge id)((UIImage *)[icons objectAtIndex:1 + TGWalletCardIconDirections + iconIndex]).CGImage;
                _iconLightLayers[step].contents = (__bridge id)((UIImage *)[icons objectAtIndex:1 + iconIndex]).CGImage;
            }
        }
        for (int step = 0; step < 2; step++)
        {
            double weight = step == 0 ? 1.0 - fraction : fraction;
            _iconDarkLayers[step].opacity = (float)(204.0 / 255.0 * weight);
            _iconLightLayers[step].opacity = (float)(248.0 / 255.0 * weight);
        }
    }

    double ux = cos(lighting.shine - 0.7);
    double uy = sin(lighting.shine - 0.7);
    CGPoint center = CGPointMake(_unitSize.width / 2.0f, _unitSize.height / 2.0f);
    _strokeLayer.startPoint = CGPointMake((center.x - (CGFloat)ux * 24.0f) / _unitSize.width, (center.y - (CGFloat)uy * 18.0f) / _unitSize.height);
    _strokeLayer.endPoint = CGPointMake((center.x + (CGFloat)ux * 24.0f) / _unitSize.width, (center.y + (CGFloat)uy * 18.0f) / _unitSize.height);

    [CATransaction commit];
}

@end

static CGFloat TGWalletCardScreenScale(void)
{
    return [[UIScreen mainScreen] respondsToSelector:@selector(scale)] ? [UIScreen mainScreen].scale : 1.0f;
}

static void TGWalletCardSetContentScale(UIView *view, CGFloat scale)
{
    SEL selector = NSSelectorFromString(@"setContentScaleFactor:");
    if ([view respondsToSelector:selector])
        ((void (*)(id, SEL, CGFloat))[view methodForSelector:selector])(view, selector, scale);
}

static bool TGWalletCardGaussianBlurAlpha(uint8_t *alpha, int width, int height, double sigma)
{
    if (width <= 0 || height <= 0)
        return false;
    if (sigma <= 0.0)
        return true;
    int radius = (int)ceil(sigma * 3.0);
    int taps = radius * 2 + 1;
    float *kernel = (float *)malloc(sizeof(float) * (size_t)taps);
    float *buffer = (float *)malloc(sizeof(float) * (size_t)width * (size_t)height);
    float *row = (float *)malloc(sizeof(float) * (size_t)width);
    if (kernel == NULL || buffer == NULL || row == NULL)
    {
        free(kernel);
        free(buffer);
        free(row);
        return false;
    }
    double total = 0.0;
    for (int index = 0; index < taps; index++)
    {
        double distance = index - radius;
        kernel[index] = (float)exp(-distance * distance / (2.0 * sigma * sigma));
        total += kernel[index];
    }
    for (int index = 0; index < taps; index++)
        kernel[index] = (float)(kernel[index] / total);
    for (int y = 0; y < height; y++)
    {
        const uint8_t *source = alpha + (size_t)y * (size_t)width;
        float *target = buffer + (size_t)y * (size_t)width;
        int first = 0;
        while (first < width && source[first] == 0)
            first++;
        if (first == width)
        {
            memset(target, 0, sizeof(float) * (size_t)width);
            continue;
        }
        int last = width - 1;
        while (last > first && source[last] == 0)
            last--;
        int from = first - radius < 0 ? 0 : first - radius;
        int to = last + radius >= width ? width - 1 : last + radius;
        memset(target, 0, sizeof(float) * (size_t)width);
        for (int x = from; x <= to; x++)
        {
            int kFrom = x - radius < first ? first - (x - radius) : 0;
            int kTo = x + radius > last ? taps - (x + radius - last) : taps;
            float sum = 0.0f;
            for (int k = kFrom; k < kTo; k++)
                sum += kernel[k] * source[x - radius + k];
            target[x] = sum;
        }
    }
    for (int y = 0; y < height; y++)
    {
        memset(row, 0, sizeof(float) * (size_t)width);
        int kFrom = y - radius < 0 ? radius - y : 0;
        int kTo = y + radius >= height ? taps - (y + radius - height + 1) : taps;
        for (int k = kFrom; k < kTo; k++)
        {
            const float *source = buffer + (size_t)(y - radius + k) * (size_t)width;
            float weight = kernel[k];
            for (int x = 0; x < width; x++)
                row[x] += weight * source[x];
        }
        uint8_t *target = alpha + (size_t)y * (size_t)width;
        for (int x = 0; x < width; x++)
        {
            int value = (int)(row[x] + 0.5f);
            target[x] = (uint8_t)(value > 255 ? 255 : (value < 0 ? 0 : value));
        }
    }
    free(kernel);
    free(buffer);
    free(row);
    return true;
}

static void TGWalletCardBoxPass(const float *source, float *target, int count, int stride, int radius, float scale)
{
    float sum = 0.0f;
    for (int index = 0; index <= radius && index < count; index++)
        sum += source[(size_t)index * (size_t)stride];
    for (int index = 0; index < count; index++)
    {
        target[(size_t)index * (size_t)stride] = sum * scale;
        int add = index + radius + 1;
        int remove = index - radius;
        if (add < count)
            sum += source[(size_t)add * (size_t)stride];
        if (remove >= 0)
            sum -= source[(size_t)remove * (size_t)stride];
    }
}

static bool TGWalletCardBoxBlurAlpha(uint8_t *alpha, int width, int height, double sigma)
{
    if (width <= 0 || height <= 0)
        return false;
    if (sigma <= 0.0)
        return true;
    int boxes[3];
    double ideal = sqrt(12.0 * sigma * sigma / 3.0 + 1.0);
    int lower = (int)floor(ideal);
    if (lower % 2 == 0)
        lower--;
    if (lower < 1)
        lower = 1;
    int upper = lower + 2;
    int lowerCount = (int)lround((12.0 * sigma * sigma - 3.0 * lower * lower - 12.0 * lower - 9.0) / (-4.0 * lower - 4.0));
    for (int index = 0; index < 3; index++)
        boxes[index] = index < lowerCount ? lower : upper;
    size_t count = (size_t)width * (size_t)height;
    float *first = (float *)malloc(sizeof(float) * count);
    float *second = (float *)malloc(sizeof(float) * count);
    if (first == NULL || second == NULL)
    {
        free(first);
        free(second);
        return false;
    }
    for (size_t index = 0; index < count; index++)
        first[index] = alpha[index];
    for (int pass = 0; pass < 3; pass++)
    {
        int radius = (boxes[pass] - 1) / 2;
        float scale = 1.0f / (float)boxes[pass];
        for (int y = 0; y < height; y++)
            TGWalletCardBoxPass(first + (size_t)y * (size_t)width, second + (size_t)y * (size_t)width, width, 1, radius, scale);
        for (int x = 0; x < width; x++)
            TGWalletCardBoxPass(second + x, first + x, height, width, radius, scale);
    }
    for (size_t index = 0; index < count; index++)
    {
        int value = (int)(first[index] + 0.5f);
        alpha[index] = (uint8_t)(value > 255 ? 255 : (value < 0 ? 0 : value));
    }
    free(first);
    free(second);
    return true;
}

static bool TGWalletCardBlurAlpha(uint8_t *alpha, int width, int height, double sigma)
{
    if (sigma < 3.0)
        return TGWalletCardGaussianBlurAlpha(alpha, width, height, sigma);
    return TGWalletCardBoxBlurAlpha(alpha, width, height, sigma);
}

static double TGWalletCardShadowSigma(CGFloat radius, CGFloat scale)
{
    return radius * scale * 0.57735 + 0.5;
}

static CGFloat TGWalletCardShadowPadding(CGFloat radius, CGFloat scale, CGPoint offset)
{
    return CGCeil((CGFloat)(TGWalletCardShadowSigma(radius, scale) * 3.0 / scale) + MAX(ABS(offset.x), ABS(offset.y))) + 1.0f;
}

static NSMutableData *TGWalletCardShadowMask(CGSize contentSize, CGFloat padding, CGPoint offset, CGFloat scale, size_t *outWidth, size_t *outHeight, void (^draw)(void))
{
    CGSize size = CGSizeMake(contentSize.width + padding * 2.0f, contentSize.height + padding * 2.0f);
    size_t width = (size_t)CGCeil(size.width * scale);
    size_t height = (size_t)CGCeil(size.height * scale);
    if (width == 0 || height == 0)
        return nil;
    CGContextRef context = TGWalletCardCreateBitmapContext(width, height);
    if (context == NULL)
        return nil;
    CGContextTranslateCTM(context, 0.0f, (CGFloat)height);
    CGContextScaleCTM(context, scale, -scale);
    CGContextTranslateCTM(context, padding + offset.x, padding + offset.y);
    UIGraphicsPushContext(context);
    [[UIColor blackColor] set];
    draw();
    UIGraphicsPopContext();
    const uint32_t *pixels = (const uint32_t *)CGBitmapContextGetData(context);
    NSMutableData *mask = nil;
    if (pixels != NULL && CGBitmapContextGetBytesPerRow(context) == width * 4)
    {
        mask = [[NSMutableData alloc] initWithLength:width * height];
        uint8_t *bytes = (uint8_t *)mask.mutableBytes;
        size_t count = width * height;
        for (size_t index = 0; index < count; index++)
            bytes[index] = (uint8_t)(pixels[index] >> 24);
    }
    CGContextRelease(context);
    *outWidth = width;
    *outHeight = height;
    return mask;
}

static UIImage *TGWalletCardShadowImageFromMask(NSMutableData *mask, size_t width, size_t height, double sigma, CGFloat alpha)
{
    if (mask == nil || mask.length != width * height)
        return nil;
    uint8_t *bytes = (uint8_t *)mask.mutableBytes;
    if (!TGWalletCardBlurAlpha(bytes, (int)width, (int)height, sigma))
        return nil;
    CGContextRef context = TGWalletCardCreateBitmapContext(width, height);
    if (context == NULL)
        return nil;
    uint32_t *pixels = (uint32_t *)CGBitmapContextGetData(context);
    UIImage *result = nil;
    if (pixels != NULL && CGBitmapContextGetBytesPerRow(context) == width * 4)
    {
        size_t count = width * height;
        for (size_t index = 0; index < count; index++)
            pixels[index] = ((uint32_t)lround(bytes[index] * alpha)) << 24;
        result = TGWalletCardImageFromContext(context);
    }
    CGContextRelease(context);
    return result;
}

@interface TGWalletCardView () <TGWalletCardDisplayLinkClient>
{
    UIView *_contentView;
    UIImageView *_shadowView;
    CGRect _shadowFrame;
    TGWalletCardDepthView *_depthView;
    UIView *_faceView;
    CAShapeLayer *_faceMaskLayer;

    CALayer *_materialLayer;
    CALayer *_surfaceLayer;
    CALayer *_reflectionLayer;
    CALayer *_finishStaticLayer;
    CALayer *_finishLayer;
    CALayer *_finishMaskLayer;
    CALayer *_grooveAlongLayer;
    CALayer *_grooveAlongMaskLayer;
    CALayer *_grooveAcrossLayer;
    CALayer *_grooveAcrossMaskLayer;
    NSArray *_starLayers;
    NSArray *_rimLayers;
    CAGradientLayer *_silverLayer;
    CAShapeLayer *_silverMaskLayer;

    TGWalletCardQrChipView *_qrChipView;
    UIImageView *_gramIconView;
    UILabel *_integralLabel;
    UILabel *_fractionalLabel;
    UILabel *_currencyLabel;
    UILabel *_fiatLabel;
    UILabel *_nameLabel;
    UILabel *_addressLabel;
    UIButton *_qrButton;
    UIButton *_cardButton;
    UIPanGestureRecognizer *_panRecognizer;

    int64_t _balance;
    bool _hasBalance;
    NSString *_fiatText;
    NSString *_name;
    NSString *_address;

    CGSize _layoutSize;
    CGRect _qrUnitRect;

    TGWalletGiftPalette _palette;
    NSArray *_stickers;
    TGStarGift *_backgroundGift;
    NSUInteger _stickerGeneration;
    CALayer *_patternLayer;
    UIImage *_patternGlyph;
    bool _patternDirty;
    NSUInteger _patternGeneration;
    CALayer *_stickersLayer;
    CAGradientLayer *_sheenLayer;
    CALayer *_sheenMaskLayer;
    NSMutableArray *_stickerArtLayers;
    NSMutableArray *_stickerSheenLayers;
    NSMutableDictionary *_stickerImages;
    NSMutableDictionary *_stickerAppearStarts;
    bool _stickerLayoutDirty;
    bool _stickersAppearing;
    UIImage *_gramIconBase;
    CGFloat _gramIconSide;
    CGRect _iconTextRect;
    CGRect _integralTextRect;
    CGRect _fractionalTextRect;
    CGRect _currencyTextRect;
    CALayer *_textShadowLayers[3][2];
    NSString *_textShadowKeys[3];
    NSString *_textShadowRenderedKeys[3];
    NSUInteger _textShadowGenerations[3];
    CGRect _balanceTextRect;
    CGRect _fiatTextRect;
    CGRect _nameTextRect;
    CGRect _addressTextRect;
    CGFloat _shadowCurrent[3];
    CGFloat _shadowFrom[3];
    CGFloat _shadowTarget[3];
    double _shadowStart[3];
    CADisplayLink *_displayLink;
    bool _motionClient;
    TGWalletCardTiltBaseline _baseline;
    double _lastSilverYaw;

    CGFloat _motionScale;
    CGFloat _motionScaleFrom;
    CGFloat _motionScaleTo;
    double _motionScaleStart;
    double _motionScaleDuration;

    double _dragX;
    double _dragY;
    double _dragStartX;
    double _dragStartY;
    bool _dragging;
    bool _releasing;
    double _releaseFromX;
    double _releaseFromY;
    double _releaseStart;

    bool _pressed;
    double _pressStart;

    bool _hasRotation;
    double _renderedX;
    double _renderedY;

    double _perfWindowStart;
    double _perfLastTimestamp;
    double _perfLastTickDuration;
    int _perfFrames;
    int _perfLong20;
    int _perfLong34;
    int _perfLong100;
    int _perfGravitySamples;
    int _perfSkippedApply;
    bool _perfLoggedInfo;
    TGWalletPerfStat _perfInterval;
    TGWalletPerfStat _perfTick;
    TGWalletPerfStat _perfApply;
    TGWalletPerfStat _perfTransform;
    TGWalletPerfStat _perfStars;
    TGWalletPerfStat _perfRim;
    TGWalletPerfStat _perfChip;
    TGWalletPerfStat _perfDepth;
    TGWalletPerfStat _perfLayout;
}

@end

@implementation TGWalletCardView

+ (CGSize)sizeForWidth:(CGFloat)width
{
    CGFloat scale = width / TGWalletCardReferenceWidth;
    return CGSizeMake(width, CGFloor(TGWalletCardReferenceHeight * scale));
}

+ (UIImage *)gramIconWithSize:(CGFloat)size color:(UIColor *)color highlightColor:(UIColor *)highlightColor
{
    if (size < 1.0f)
        return nil;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat inset = size * 0.08f;
    CGFloat width = size - inset * 2.0f;
    CGFloat top = size * 0.2f;
    CGFloat crown = size * 0.42f;
    CGFloat bottom = size * 0.9f;
    CGPoint leftTop = CGPointMake(inset + width * 0.22f, top);
    CGPoint rightTop = CGPointMake(inset + width * 0.78f, top);
    CGPoint left = CGPointMake(inset, crown);
    CGPoint right = CGPointMake(inset + width, crown);
    CGPoint tip = CGPointMake(size * 0.5f, bottom);

    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextMoveToPoint(context, leftTop.x, leftTop.y);
    CGContextAddLineToPoint(context, rightTop.x, rightTop.y);
    CGContextAddLineToPoint(context, right.x, right.y);
    CGContextAddLineToPoint(context, tip.x, tip.y);
    CGContextAddLineToPoint(context, left.x, left.y);
    CGContextClosePath(context);
    CGContextFillPath(context);

    if (highlightColor != nil)
    {
        CGContextSetFillColorWithColor(context, highlightColor.CGColor);
        CGContextMoveToPoint(context, leftTop.x, leftTop.y);
        CGContextAddLineToPoint(context, size * 0.5f, top);
        CGContextAddLineToPoint(context, size * 0.36f, crown);
        CGContextAddLineToPoint(context, left.x, left.y);
        CGContextClosePath(context);
        CGContextFillPath(context);

        CGContextSetStrokeColorWithColor(context, highlightColor.CGColor);
        CGContextSetLineWidth(context, MAX(0.5f, size * 0.035f));
        CGContextMoveToPoint(context, left.x, left.y);
        CGContextAddLineToPoint(context, right.x, right.y);
        CGContextMoveToPoint(context, size * 0.36f, crown);
        CGContextAddLineToPoint(context, tip.x, tip.y);
        CGContextAddLineToPoint(context, size * 0.64f, crown);
        CGContextStrokePath(context);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (CALayer *)imageLayerWithResource:(NSString *)name side:(CGSize)size
{
    CALayer *layer = [CALayer layer];
    layer.contents = (__bridge id)TGWalletCardResource(name).CGImage;
    layer.bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
    layer.position = CGPointMake(TGWalletMaterialWidth / 2.0f, TGWalletMaterialHeight / 2.0f);
    return layer;
}

- (CALayer *)sweepMaskLayerWithResource:(NSString *)name
{
    CALayer *mask = [self imageLayerWithResource:name side:CGSizeMake(TGWalletMaterialSweepSide, TGWalletMaterialSweepSide)];
    return mask;
}

- (void)updateRimColors
{
    static const double darkFactors[3] = {0.66, 0.80, 0.92};
    static const double brightFactors[3] = {0.40, 0.24, 0.10};
    int index = 0;
    for (CAGradientLayer *rim in _rimLayers)
    {
        UIColor *low = TGWalletCardColor(_palette.rimDark, darkFactors[index], 1.0);
        UIColor *mid = TGWalletCardBlend(_palette.rimDark, _palette.rimLight, 0.45, 1.0);
        UIColor *high = TGWalletCardBlend(_palette.rimLight, 0xffffff, brightFactors[index], 1.0);
        rim.colors = @[(__bridge id)low.CGColor, (__bridge id)low.CGColor, (__bridge id)mid.CGColor, (__bridge id)high.CGColor, (__bridge id)high.CGColor];
        index++;
    }
    _lastSilverYaw = NAN;
}

- (void)setupMaterial
{
    _materialLayer = [CALayer layer];
    _materialLayer.bounds = CGRectMake(0.0f, 0.0f, TGWalletMaterialWidth, TGWalletMaterialHeight);
    [_faceView.layer insertSublayer:_materialLayer atIndex:0];

    CGSize materialSize = CGSizeMake(TGWalletMaterialWidth, TGWalletMaterialHeight);

    _surfaceLayer = [self imageLayerWithResource:@"face" side:CGSizeMake(TGWalletMaterialFaceSide, TGWalletMaterialFaceSide)];
    [_materialLayer addSublayer:_surfaceLayer];

    _reflectionLayer = [self imageLayerWithResource:@"reflection" side:CGSizeMake(TGWalletMaterialSweepSide, TGWalletMaterialSweepSide)];
    [_materialLayer addSublayer:_reflectionLayer];

    _finishStaticLayer = [self imageLayerWithResource:@"finish_static" side:materialSize];
    [_materialLayer addSublayer:_finishStaticLayer];

    _finishLayer = [self imageLayerWithResource:@"finish" side:materialSize];
    _finishMaskLayer = [self sweepMaskLayerWithResource:@"finish_mask"];
    _finishLayer.mask = _finishMaskLayer;
    [_materialLayer addSublayer:_finishLayer];

    _grooveAlongLayer = [self imageLayerWithResource:@"groove_along" side:materialSize];
    _grooveAlongMaskLayer = [self sweepMaskLayerWithResource:@"groove_along_mask"];
    _grooveAlongLayer.mask = _grooveAlongMaskLayer;
    [_materialLayer addSublayer:_grooveAlongLayer];

    _grooveAcrossLayer = [self imageLayerWithResource:@"groove_across" side:materialSize];
    _grooveAcrossMaskLayer = [self sweepMaskLayerWithResource:@"groove_across_mask"];
    _grooveAcrossLayer.mask = _grooveAcrossMaskLayer;
    [_materialLayer addSublayer:_grooveAcrossLayer];

    NSMutableArray *stars = [[NSMutableArray alloc] initWithCapacity:TGWalletCardStarCount];
    CGImageRef starImage = TGWalletCardStarImage().CGImage;
    for (int index = 0; index < TGWalletCardStarCount; index++)
    {
        CALayer *star = [CALayer layer];
        star.contents = (__bridge id)starImage;
        CGFloat radius = TGWalletCardStars[index][2];
        star.frame = CGRectMake(TGWalletCardStars[index][0] - radius, TGWalletCardStars[index][1] - radius, radius * 2.0f, radius * 2.0f);
        star.opacity = 0.0f;
        [_materialLayer addSublayer:star];
        [stars addObject:star];
    }
    _starLayers = stars;

    NSMutableArray *rims = [[NSMutableArray alloc] init];
    static const CGFloat insets[3] = {0.30f, 0.88f, 1.47f};
    static const CGFloat widths[3] = {0.60f, 1.0f, 0.43f};
    for (int index = 0; index < 3; index++)
    {
        CAGradientLayer *rim = [CAGradientLayer layer];
        rim.frame = CGRectMake(0.0f, 0.0f, TGWalletMaterialWidth, TGWalletMaterialHeight);
        rim.locations = @[@0.0f, @0.32f, @0.53f, @0.76f, @1.0f];
        CAShapeLayer *mask = [CAShapeLayer layer];
        mask.frame = rim.bounds;
        CGPathRef path = TGWalletCardCreateRoundedRectPath(CGRectMake(insets[index], insets[index], TGWalletMaterialWidth - insets[index] * 2.0f, TGWalletMaterialHeight - insets[index] * 2.0f), TGWalletMaterialRadius - insets[index]);
        mask.path = path;
        CGPathRelease(path);
        mask.fillColor = nil;
        mask.strokeColor = [UIColor blackColor].CGColor;
        mask.lineWidth = widths[index];
        rim.mask = mask;
        [_materialLayer addSublayer:rim];
        [rims addObject:rim];
    }
    _rimLayers = rims;

    _silverLayer = [CAGradientLayer layer];
    _silverLayer.frame = CGRectMake(0.0f, 0.0f, TGWalletMaterialWidth, TGWalletMaterialHeight);
    _silverLayer.startPoint = CGPointMake(0.0f, 0.5f);
    _silverLayer.endPoint = CGPointMake(1.0f, 0.5f);
    _silverLayer.locations = @[@0.0f, @0.15f, @0.34f, @0.66f, @0.85f, @1.0f];
    _silverMaskLayer = [CAShapeLayer layer];
    _silverMaskLayer.frame = _silverLayer.bounds;
    CGPathRef silverPath = TGWalletCardCreateRoundedRectPath(CGRectMake(0.95f, 0.95f, TGWalletMaterialWidth - 1.9f, TGWalletMaterialHeight - 1.9f), TGWalletMaterialRadius - 0.95f);
    _silverMaskLayer.path = silverPath;
    CGPathRelease(silverPath);
    _silverMaskLayer.fillColor = nil;
    _silverMaskLayer.strokeColor = [UIColor blackColor].CGColor;
    _silverMaskLayer.lineWidth = 1.05f;
    _silverLayer.mask = _silverMaskLayer;
    [_materialLayer addSublayer:_silverLayer];
    _lastSilverYaw = NAN;

    _patternLayer = [CALayer layer];
    _patternLayer.hidden = true;
    [_faceView.layer insertSublayer:_patternLayer above:_materialLayer];

    _stickersLayer = [CALayer layer];
    [_faceView.layer insertSublayer:_stickersLayer above:_patternLayer];

    _sheenLayer = [CAGradientLayer layer];
    _sheenLayer.colors = @[(__bridge id)[UIColor colorWithWhite:1.0f alpha:0.0f].CGColor, (__bridge id)[UIColor colorWithWhite:1.0f alpha:0.0f].CGColor, (__bridge id)[UIColor colorWithWhite:1.0f alpha:20.0f / 255.0f].CGColor, (__bridge id)[UIColor colorWithWhite:1.0f alpha:0.0f].CGColor, (__bridge id)[UIColor colorWithWhite:1.0f alpha:0.0f].CGColor];
    _sheenLayer.locations = @[@0.0f, @0.36f, @0.5f, @0.64f, @1.0f];
    _sheenMaskLayer = [CALayer layer];
    _sheenLayer.mask = _sheenMaskLayer;
    _sheenLayer.hidden = true;
    [_faceView.layer insertSublayer:_sheenLayer above:_stickersLayer];
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];

        _contentView = [[UIView alloc] init];
        _contentView.backgroundColor = [UIColor clearColor];
        [self addSubview:_contentView];

        _shadowView = [[UIImageView alloc] init];
        _shadowView.userInteractionEnabled = false;
        _shadowView.layer.anchorPoint = CGPointZero;
        [_contentView addSubview:_shadowView];

        _depthView = [[TGWalletCardDepthView alloc] initWithFrame:CGRectZero];
        [_contentView addSubview:_depthView];

        _faceView = [[UIView alloc] init];
        _faceView.backgroundColor = [UIColor clearColor];
        _faceView.layer.anchorPoint = CGPointZero;
        _faceMaskLayer = [CAShapeLayer layer];
        _faceMaskLayer.fillColor = [UIColor blackColor].CGColor;
        _faceView.layer.mask = _faceMaskLayer;
        OGCompatLayerSetShouldRasterize(_faceView.layer, true);
        OGCompatLayerSetRasterizationScale(_faceView.layer, TGWalletCardScreenScale());
        [_contentView addSubview:_faceView];

        _palette = TGWalletGiftPaletteMake(false, 0, 0, 0, 0);
        [self setupMaterial];

        _qrChipView = [[TGWalletCardQrChipView alloc] initWithFrame:CGRectZero];
        [_faceView addSubview:_qrChipView];

        _cardButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _cardButton.exclusiveTouch = true;
        [_cardButton addTarget:self action:@selector(cardTouchDown) forControlEvents:UIControlEventTouchDown];
        [_cardButton addTarget:self action:@selector(cardTouchUpInside) forControlEvents:UIControlEventTouchUpInside];
        [_cardButton addTarget:self action:@selector(cardTouchEnded) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [_faceView addSubview:_cardButton];

        _gramIconView = [[UIImageView alloc] init];
        [_faceView addSubview:_gramIconView];
        for (int group = 0; group < 3; group++)
        {
            for (int pass = 0; pass < 2; pass++)
            {
                CALayer *layer = [CALayer layer];
                layer.hidden = true;
                [_faceView.layer insertSublayer:layer below:_gramIconView.layer];
                _textShadowLayers[group][pass] = layer;
            }
        }

        _integralLabel = [[UILabel alloc] init];
        _fractionalLabel = [[UILabel alloc] init];
        _currencyLabel = [[UILabel alloc] init];
        _fiatLabel = [[UILabel alloc] init];
        _nameLabel = [[UILabel alloc] init];
        _addressLabel = [[UILabel alloc] init];
        for (UILabel *label in @[_integralLabel, _fractionalLabel, _currencyLabel, _fiatLabel, _nameLabel, _addressLabel])
        {
            TGWalletCardSetContentScale(label, TGWalletCardScreenScale() * TGWalletCardTextSupersampling);
            label.backgroundColor = [UIColor clearColor];
            label.userInteractionEnabled = false;
            [_faceView addSubview:label];
        }
        _integralLabel.textColor = [UIColor whiteColor];
        _fractionalLabel.textColor = [UIColor whiteColor];
        _currencyLabel.text = @"GRAM";
        _nameLabel.textColor = [UIColor whiteColor];
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _addressLabel.numberOfLines = 2;

        _qrButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _qrButton.exclusiveTouch = true;
        [_qrButton addTarget:self action:@selector(qrButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_faceView addSubview:_qrButton];

        _panRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panGesture:)];
        [self addGestureRecognizer:_panRecognizer];

        TGWalletCardTiltBaselineReset(&_baseline);
        [self applyPalette];
    }
    return self;
}

- (void)dealloc
{
    [_displayLink invalidate];
    if (_motionClient)
        [[TGWalletCardMotion sharedMotion] removeClient];
}

- (void)setBalance:(int64_t)balance hasBalance:(bool)hasBalance fiatText:(NSString *)fiatText name:(NSString *)name address:(NSString *)address
{
    _balance = balance;
    _hasBalance = hasBalance;
    _fiatText = fiatText;
    _name = name;
    _address = address;
    [self setNeedsLayout];
}

- (void)setMotionScale:(CGFloat)motionScale duration:(NSTimeInterval)duration
{
    if (duration <= 0.0)
    {
        _motionScale = motionScale;
        _motionScaleDuration = 0.0;
        return;
    }
    _motionScaleFrom = _motionScale;
    _motionScaleTo = motionScale;
    _motionScaleStart = CACurrentMediaTime();
    _motionScaleDuration = duration;
}

- (void)applyPalette
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    double perfStart = CACurrentMediaTime();
    NSArray *giftImages = _palette.gift ? TGWalletCardGiftMaterialImages(_palette) : nil;
    UIImage *face = giftImages.count == 4 ? [giftImages objectAtIndex:0] : nil;
    UIImage *reflection = giftImages.count == 4 ? [giftImages objectAtIndex:1] : nil;
    UIImage *grooveAlong = giftImages.count == 4 ? [giftImages objectAtIndex:2] : nil;
    UIImage *grooveAcross = giftImages.count == 4 ? [giftImages objectAtIndex:3] : nil;
    _materialLayer.backgroundColor = UIColorRGB(_palette.faceColors[5]).CGColor;
    _surfaceLayer.contents = (__bridge id)(face ?: TGWalletCardResource(@"face")).CGImage;
    _reflectionLayer.contents = (__bridge id)(reflection ?: TGWalletCardResource(@"reflection")).CGImage;
    _grooveAlongLayer.contents = (__bridge id)(grooveAlong ?: TGWalletCardResource(@"groove_along")).CGImage;
    _grooveAcrossLayer.contents = (__bridge id)(grooveAcross ?: TGWalletCardResource(@"groove_across")).CGImage;
    [self updateRimColors];
    [_depthView setDarkColor:_palette.rimDark lightColor:_palette.rimLight];

    UIColor *accentColor = UIColorRGB(_palette.textColor);
    _currencyLabel.textColor = accentColor;
    _fiatLabel.textColor = accentColor;
    _addressLabel.textColor = _palette.gift ? UIColorRGB(_palette.numberInk) : UIColorRGBA(0x055ac4, 0.8f);
    _gramIconBase = nil;
    _patternDirty = true;
    [CATransaction commit];
    OGPlatformDiagnosticLog(@"[WalletPerf] card palette gift=%d applied in %.2fms", (int)_palette.gift, (CACurrentMediaTime() - perfStart) * 1000.0);
}

+ (void)prepareForStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift
{
    bool gift = backgroundGift.hasBackdrop;
    TGWalletGiftPalette palette = TGWalletGiftPaletteMake(gift, (uint32_t)backgroundGift.backdropCenterColor, (uint32_t)backgroundGift.backdropEdgeColor, (uint32_t)backgroundGift.backdropPatternColor, (uint32_t)backgroundGift.backdropTextColor);
    TGWalletCardStarImage();
    TGWalletMonospaceFont(14.0f, true);
    TGWalletMonospaceFont(11.0f, false);
    if (!OGPlatformUsesConstrainedBackgroundExecution())
    {
        OGRuntimeDispatchAfterStartupPhase(OGRuntimePriorityUtility, ^
        {
            dispatch_async(TGWalletCardPrepareQueue(), ^
            {
                double start = CACurrentMediaTime();
                @autoreleasepool
                {
                    for (NSString *name in @[@"face", @"reflection", @"finish_static", @"finish", @"finish_mask", @"groove_along", @"groove_along_mask", @"groove_across", @"groove_across_mask", @"qr_brush_light", @"qr_brush_dark"])
                        TGWalletCardResource(name);
                    NSArray *icons = TGWalletCardIconFrames();
                    if (icons.count != 0)
                        TGWalletCardQrIconMaskImage([icons objectAtIndex:0]);
                    TGWalletCardQrSweepImage();
                    TGWalletCardQrBrushMaskImage();
                    if (palette.gift)
                        TGWalletCardGiftMaterialImages(palette);
                }
                OGPlatformDiagnosticLog(@"[WalletPerf] card resources prepared gift=%d in %.0fms", (int)palette.gift, (CACurrentMediaTime() - start) * 1000.0);
            });
        });
    }
    bool allowDownload = !OGPlatformMediaDownloadsRequireUserAction();
    for (TGWalletCardSticker *sticker in stickers)
    {
        TGWalletCardLoadStickerImage(sticker.gift.sticker, TGWalletStickerOutlineSize - TGWalletStickerOutlinePadding * 2, true, allowDownload, ^(__unused UIImage *image)
        {
        });
    }
    if (gift && backgroundGift.patternSticker != nil)
    {
        TGWalletCardLoadStickerImage(backgroundGift.patternSticker, 96, false, allowDownload, ^(__unused UIImage *image)
        {
        });
    }
}

- (UIColor *)gramIconHighlightColor
{
    if (!_palette.gift)
        return UIColorRGBA(0xbfe8ff, 1.0f);
    return [UIColor colorWithRed:(CGFloat)TGWalletMix(1.0, _palette.diamondTint[0], 0.25) green:(CGFloat)TGWalletMix(1.0, _palette.diamondTint[1], 0.25) blue:(CGFloat)TGWalletMix(1.0, _palette.diamondTint[2], 0.25) alpha:1.0f];
}

- (void)setStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift
{
    if (_stickers == stickers && _backgroundGift == backgroundGift)
        return;
    _stickers = stickers;
    _backgroundGift = backgroundGift;
    _stickerGeneration++;
    bool gift = backgroundGift.hasBackdrop;
    _palette = TGWalletGiftPaletteMake(gift, (uint32_t)backgroundGift.backdropCenterColor, (uint32_t)backgroundGift.backdropEdgeColor, (uint32_t)backgroundGift.backdropPatternColor, (uint32_t)backgroundGift.backdropTextColor);
    OGPlatformDiagnosticLog(@"[WalletCard] style gift=%d center=%06x edge=%06x pattern=%06x text=%06x dark=%06x light=%06x stickers=%d", (int)gift, (int)(backgroundGift.backdropCenterColor & 0xffffff), (int)(backgroundGift.backdropEdgeColor & 0xffffff), (int)(backgroundGift.backdropPatternColor & 0xffffff), (int)(backgroundGift.backdropTextColor & 0xffffff), (int)_palette.rimDark, (int)_palette.rimLight, (int)stickers.count);
    _patternGlyph = nil;
    [self applyPalette];
    [self rebuildStickerLayers];
    [self loadStickerContent];
    [self setNeedsLayout];
}

- (void)rebuildStickerLayers
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (CALayer *layer in _stickerArtLayers)
        [layer removeFromSuperlayer];
    for (CALayer *layer in _stickerSheenLayers)
        [layer removeFromSuperlayer];
    _stickerArtLayers = [[NSMutableArray alloc] init];
    _stickerSheenLayers = [[NSMutableArray alloc] init];
    _stickerImages = [[NSMutableDictionary alloc] init];
    _stickerAppearStarts = [[NSMutableDictionary alloc] init];
    for (NSUInteger index = 0; index < _stickers.count; index++)
    {
        CALayer *art = [CALayer layer];
        art.hidden = true;
        art.minificationFilter = kCAFilterTrilinear;
        [_stickersLayer addSublayer:art];
        [_stickerArtLayers addObject:art];
        CALayer *sheen = [CALayer layer];
        sheen.hidden = true;
        sheen.minificationFilter = kCAFilterTrilinear;
        [_sheenMaskLayer addSublayer:sheen];
        [_stickerSheenLayers addObject:sheen];
    }
    _sheenLayer.hidden = true;
    _stickersAppearing = false;
    _stickerLayoutDirty = true;
    [CATransaction commit];
}

- (void)loadStickerContent
{
    NSUInteger generation = _stickerGeneration;
    __weak TGWalletCardView *weakSelf = self;
    for (NSUInteger index = 0; index < _stickers.count; index++)
    {
        TGWalletCardSticker *sticker = [_stickers objectAtIndex:index];
        TGWalletCardLoadStickerImage(sticker.gift.sticker, TGWalletStickerOutlineSize - TGWalletStickerOutlinePadding * 2, true, true, ^(UIImage *image)
        {
            __strong TGWalletCardView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_stickerGeneration == generation)
                [strongSelf stickerImageLoaded:image index:index];
        });
    }
    if (_palette.gift && _backgroundGift.patternSticker != nil)
    {
        TGWalletCardLoadStickerImage(_backgroundGift.patternSticker, 96, false, true, ^(UIImage *image)
        {
            __strong TGWalletCardView *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf->_stickerGeneration != generation || image == nil)
                return;
            strongSelf->_patternGlyph = image;
            strongSelf->_patternDirty = true;
            [strongSelf setNeedsLayout];
        });
    }
}

- (void)stickerImageLoaded:(UIImage *)image index:(NSUInteger)index
{
    if (image == nil || index >= _stickerArtLayers.count)
        return;
    [_stickerImages setObject:image forKey:@(index)];
    [_stickerAppearStarts setObject:@(self.window != nil ? CACurrentMediaTime() : 0.0) forKey:@(index)];
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    CALayer *art = [_stickerArtLayers objectAtIndex:index];
    CALayer *sheen = [_stickerSheenLayers objectAtIndex:index];
    art.contents = (__bridge id)image.CGImage;
    sheen.contents = (__bridge id)image.CGImage;
    art.opacity = 0.0f;
    sheen.opacity = 0.0f;
    art.hidden = false;
    sheen.hidden = false;
    [CATransaction commit];
    _stickersAppearing = true;
    _stickerLayoutDirty = true;
    if (self.window == nil)
        [self setNeedsLayout];
}

- (double)stickerAppearAtIndex:(NSUInteger)index now:(double)now
{
    double start = [[_stickerAppearStarts objectForKey:@(index)] doubleValue];
    if (start <= 0.0)
        return 1.0;
    double omega = sqrt(260.0);
    double t = MAX(0.0, now - start);
    double value = 1.0 - (1.0 + omega * t) * exp(-omega * t);
    if (value > 0.998)
    {
        [_stickerAppearStarts setObject:@(0.0) forKey:@(index)];
        return 1.0;
    }
    return value;
}

- (void)layoutStickersWithRotationX:(double)rotationX y:(double)rotationY size:(CGSize)size
{
    if (_stickers.count == 0)
    {
        _stickerLayoutDirty = false;
        return;
    }
    double now = CACurrentMediaTime();
    double unit = size.width / TGWalletMaterialWidth;
    double depth = 1.5 * unit;
    double shiftX = sin(TGWalletRadians(rotationY)) * depth * 2.2;
    double shiftY = sin(TGWalletRadians(rotationX)) * depth * 2.2;
    bool appearing = false;
    bool anyImage = false;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (NSUInteger index = 0; index < _stickers.count; index++)
    {
        if ([_stickerImages objectForKey:@(index)] == nil)
            continue;
        anyImage = true;
        TGWalletCardSticker *sticker = [_stickers objectAtIndex:index];
        double appear = [self stickerAppearAtIndex:index now:now];
        if (appear < 1.0)
            appearing = true;
        CGFloat side = (CGFloat)(size.width * sticker.width / 100.0);
        CGPoint center = CGPointMake((CGFloat)(sticker.x / 100.0 * size.width + shiftX), (CGFloat)(sticker.y / 100.0 * size.height + shiftY));
        CGFloat scale = (CGFloat)(0.8 + 0.2 * appear);
        CATransform3D transform = CATransform3DRotate(CATransform3DMakeScale(scale, scale, 1.0f), (CGFloat)TGWalletRadians(sticker.rotation), 0.0f, 0.0f, 1.0f);
        for (CALayer *layer in @[[_stickerArtLayers objectAtIndex:index], [_stickerSheenLayers objectAtIndex:index]])
        {
            layer.bounds = CGRectMake(0.0f, 0.0f, side, side);
            layer.position = center;
            layer.transform = transform;
            layer.opacity = (float)appear;
        }
    }
    _sheenLayer.hidden = !anyImage;
    if (anyImage)
    {
        double shift = (rotationY + rotationX * 0.6) / 10.0;
        double width = MAX(1.0, size.width);
        double height = MAX(1.0, size.height);
        double originX = -width * 0.25 + shift * width * 0.45;
        double angle = TGWalletRadians(24.0);
        _sheenLayer.startPoint = CGPointMake((CGFloat)(originX / width), 0.0f);
        _sheenLayer.endPoint = CGPointMake((CGFloat)((originX + width * 1.5 * cos(angle)) / width), (CGFloat)(-width * 1.5 * sin(angle) / height));
    }
    [CATransaction commit];
    _stickersAppearing = appearing;
    _stickerLayoutDirty = false;
}

static CGFloat TGWalletCardCoverage(CGRect art, CGRect text)
{
    CGFloat width = MIN(CGRectGetMaxX(art), CGRectGetMaxX(text)) - MAX(CGRectGetMinX(art), CGRectGetMinX(text));
    CGFloat height = MIN(CGRectGetMaxY(art), CGRectGetMaxY(text)) - MAX(CGRectGetMinY(art), CGRectGetMinY(text));
    if (width <= 0.0f || height <= 0.0f || text.size.width <= 0.0f || text.size.height <= 0.0f)
        return 0.0f;
    return (CGFloat)TGWalletClamp01(width * height / (text.size.width * text.size.height) * 4.0);
}

- (void)updateTextShadowsAt:(double)now
{
    CGSize size = _layoutSize;
    if (size.width < 1.0f || size.height < 1.0f)
        return;
    if (_stickers.count == 0 && _shadowCurrent[0] <= 0.0f && _shadowCurrent[1] <= 0.0f && _shadowCurrent[2] <= 0.0f && _shadowTarget[0] <= 0.0f && _shadowTarget[1] <= 0.0f && _shadowTarget[2] <= 0.0f)
        return;
    CGFloat targets[3] = {0.0f, 0.0f, 0.0f};
    for (NSUInteger index = 0; index < _stickers.count; index++)
    {
        if ([_stickerImages objectForKey:@(index)] == nil)
            continue;
        TGWalletCardSticker *sticker = [_stickers objectAtIndex:index];
        double appear = [self stickerAppearAtIndex:index now:now];
        CGFloat side = (CGFloat)(size.width * sticker.width / 100.0 * (0.8 + 0.2 * appear));
        CGPoint center = CGPointMake((CGFloat)(sticker.x / 100.0 * size.width), (CGFloat)(sticker.y / 100.0 * size.height));
        CGRect art = CGRectMake(center.x - side * 0.4f, center.y - side * 0.4f, side * 0.8f, side * 0.8f);
        targets[0] = MAX(targets[0], (CGFloat)appear * MAX(TGWalletCardCoverage(art, _balanceTextRect), TGWalletCardCoverage(art, _fiatTextRect)));
        targets[1] = MAX(targets[1], (CGFloat)appear * TGWalletCardCoverage(art, _nameTextRect));
        targets[2] = MAX(targets[2], (CGFloat)appear * TGWalletCardCoverage(art, _addressTextRect));
    }
    for (int channel = 0; channel < 3; channel++)
    {
        CGFloat target = (CGFloat)(round(targets[channel] * 20.0) / 20.0);
        if (ABS(target - _shadowTarget[channel]) > 0.001f)
        {
            _shadowFrom[channel] = _shadowCurrent[channel];
            _shadowTarget[channel] = target;
            _shadowStart[channel] = now;
        }
        double progress = TGWalletClamp01((now - _shadowStart[channel]) / 0.24);
        _shadowCurrent[channel] = (CGFloat)TGWalletMix(_shadowFrom[channel], _shadowTarget[channel], TGWalletCardCubicBezier(0.23, 1.0, 0.32, 1.0, progress));
    }
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (int group = 0; group < 3; group++)
    {
        bool visible = _shadowCurrent[group] > 0.001f;
        if (visible && ![_textShadowRenderedKeys[group] isEqualToString:_textShadowKeys[group]])
            [self renderTextShadowGroup:group];
        for (int pass = 0; pass < 2; pass++)
        {
            CALayer *layer = _textShadowLayers[group][pass];
            layer.hidden = !visible || layer.contents == nil;
            layer.opacity = (float)_shadowCurrent[group];
        }
    }
    [CATransaction commit];
}

- (void)renderTextShadowGroup:(int)group
{
    double start = CACurrentMediaTime();
    CGFloat scale = TGWalletCardScreenScale();
    CGFloat dp = _layoutSize.width / 312.0f;
    bool number = group == 2;
    CGFloat radiusScale = number ? 2.0f : 1.0f;
    CGFloat alphaScale = number ? 0.5f : 1.0f;
    CGRect contentRect = CGRectZero;
    void (^draw)(void) = nil;
    if (group == 0)
    {
        contentRect = CGRectUnion(_balanceTextRect, _fiatTextRect);
        CGPoint origin = contentRect.origin;
        UIImage *icon = _gramIconBase;
        CGRect iconRect = CGRectOffset(_iconTextRect, -origin.x, -origin.y);
        NSArray *labels = _fractionalLabel.hidden ? @[_integralLabel, _currencyLabel, _fiatLabel] : @[_integralLabel, _fractionalLabel, _currencyLabel, _fiatLabel];
        NSMutableArray *rects = [[NSMutableArray alloc] init];
        for (UILabel *label in labels)
        {
            CGRect rect = label == _integralLabel ? _integralTextRect : (label == _fractionalLabel ? _fractionalTextRect : (label == _currencyLabel ? _currencyTextRect : _fiatTextRect));
            [rects addObject:[NSValue valueWithCGRect:CGRectOffset(rect, -origin.x, -origin.y)]];
        }
        draw = ^
        {
            [icon drawInRect:iconRect];
            for (NSUInteger index = 0; index < labels.count; index++)
            {
                UILabel *label = [labels objectAtIndex:index];
                [label.text drawInRect:[[rects objectAtIndex:index] CGRectValue] withFont:label.font lineBreakMode:label.lineBreakMode];
            }
        };
    }
    else if (group == 1)
    {
        contentRect = _nameTextRect;
        NSString *text = _nameLabel.text;
        UIFont *font = _nameLabel.font;
        CGRect rect = CGRectMake(0.0f, 0.0f, contentRect.size.width, contentRect.size.height);
        draw = ^
        {
            [text drawInRect:rect withFont:font lineBreakMode:NSLineBreakByTruncatingTail];
        };
    }
    else
    {
        contentRect = _addressLabel.bounds;
        NSString *text = _addressLabel.text;
        UIFont *font = _addressLabel.font;
        CGRect rect = CGRectMake(0.0f, 0.0f, contentRect.size.width, contentRect.size.height);
        draw = ^
        {
            [text drawInRect:rect withFont:font lineBreakMode:NSLineBreakByWordWrapping];
        };
    }
    if (contentRect.size.width < 1.0f || contentRect.size.height < 1.0f)
        return;
    _textShadowRenderedKeys[group] = _textShadowKeys[group];
    NSUInteger generation = ++_textShadowGenerations[group];
    __weak TGWalletCardView *weakSelf = self;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (int pass = 0; pass < 2; pass++)
    {
        CGFloat radius = (pass == 0 ? 5.0f : 1.5f) * dp * radiusScale;
        CGFloat alpha = (pass == 0 ? 89.0f : 140.0f) / 255.0f * alphaScale;
        CGPoint offset = pass == 0 ? (number ? CGPointMake(dp, 0.0f) : CGPointMake(0.0f, dp)) : CGPointZero;
        CGFloat padding = TGWalletCardShadowPadding(radius, scale, offset);
        size_t maskWidth = 0;
        size_t maskHeight = 0;
        NSMutableData *mask = TGWalletCardShadowMask(contentRect.size, padding, offset, scale, &maskWidth, &maskHeight, draw);
        double sigma = TGWalletCardShadowSigma(radius, scale);
        CALayer *layer = _textShadowLayers[group][pass];
        layer.contents = nil;
        dispatch_async(TGWalletCardPrepareQueue(), ^
        {
            double blurStart = CACurrentMediaTime();
            UIImage *image = TGWalletCardShadowImageFromMask(mask, maskWidth, maskHeight, sigma, alpha);
            double blurTime = CACurrentMediaTime() - blurStart;
            dispatch_async(dispatch_get_main_queue(), ^
            {
                __strong TGWalletCardView *strongSelf = weakSelf;
                if (strongSelf == nil || strongSelf->_textShadowGenerations[group] != generation)
                    return;
                [CATransaction begin];
                [CATransaction setDisableActions:true];
                CALayer *target = strongSelf->_textShadowLayers[group][pass];
                target.contents = (__bridge id)image.CGImage;
                target.opacity = (float)strongSelf->_shadowCurrent[group];
                target.hidden = image == nil || strongSelf->_shadowCurrent[group] <= 0.001f;
                [CATransaction commit];
                OGPlatformDiagnosticLog(@"[WalletPerf] card text shadow group=%d pass=%d blurred %zux%zu in %.2fms", group, pass, maskWidth, maskHeight, blurTime * 1000.0);
            });
        });
        if (number)
        {
            layer.transform = CATransform3DIdentity;
            layer.bounds = CGRectMake(0.0f, 0.0f, contentRect.size.width + padding * 2.0f, contentRect.size.height + padding * 2.0f);
            layer.position = _addressLabel.center;
            layer.transform = CATransform3DMakeAffineTransform(_addressLabel.transform);
        }
        else
        {
            layer.transform = CATransform3DIdentity;
            layer.frame = CGRectInset(contentRect, -padding, -padding);
        }
    }
    [CATransaction commit];
    OGPlatformDiagnosticLog(@"[WalletPerf] card text shadow group=%d masks prepared on main in %.2fms", group, (CACurrentMediaTime() - start) * 1000.0);
}

- (void)updatePatternImageForSize:(CGSize)size
{
    _patternDirty = false;
    _patternGeneration++;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _patternLayer.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
    UIImage *glyph = _palette.gift && _patternGlyph != nil ? TGWalletCardTintedImage(_patternGlyph, _palette.patternColor, 1.0f) : nil;
    if (glyph == nil || size.width < 1.0f || size.height < 1.0f)
    {
        _patternLayer.contents = nil;
        _patternLayer.hidden = true;
        [CATransaction commit];
        return;
    }
    [CATransaction commit];
    CGFloat scale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)] ? [UIScreen mainScreen].scale : 1.0f;
    NSUInteger generation = _patternGeneration;
    __weak TGWalletCardView *weakSelf = self;
    double start = CACurrentMediaTime();
    dispatch_async(TGWalletCardPrepareQueue(), ^
    {
        CGImageRef image = TGWalletCardCreatePatternImage(glyph.CGImage, size, scale);
        id imageObject = (__bridge_transfer id)image;
        OGPlatformDiagnosticLog(@"[WalletPerf] card pattern rendered %.0fx%.0f in %.1fms", size.width, size.height, (CACurrentMediaTime() - start) * 1000.0);
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGWalletCardView *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf->_patternGeneration != generation)
                return;
            [CATransaction begin];
            [CATransaction setDisableActions:true];
            strongSelf->_patternLayer.contents = imageObject;
            strongSelf->_patternLayer.hidden = imageObject == nil;
            [CATransaction commit];
        });
    });
}

- (void)cardTouchDown
{
    [self setPressed:true];
}

- (void)cardTouchUpInside
{
    double elapsed = CACurrentMediaTime() - _pressStart;
    [self setPressed:false];
    double delay = MAX(0.0, TGWalletCardPressDuration - elapsed);
    __weak TGWalletCardView *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        __strong TGWalletCardView *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_cardPressed != nil)
            strongSelf->_cardPressed();
    });
}

- (void)cardTouchEnded
{
    [self setPressed:false];
}

- (void)qrButtonPressed
{
    if (_qrPressed != nil)
        _qrPressed();
}

- (void)setPressed:(bool)pressed
{
    if (_pressed == pressed)
        return;
    _pressed = pressed;
    if (pressed)
    {
        _pressStart = CACurrentMediaTime();
        [UIView animateWithDuration:TGWalletCardPressDuration delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^
        {
            _contentView.transform = CGAffineTransformMakeScale(0.98f, 0.98f);
        } completion:nil];
    }
    else
    {
        [UIView animateWithDuration:0.3 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | (7 << 16) animations:^
        {
            _contentView.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

- (void)panGesture:(UIPanGestureRecognizer *)recognizer
{
    CGPoint translation = [recognizer translationInView:self];
    switch (recognizer.state)
    {
        case UIGestureRecognizerStateBegan:
            OGPlatformDiagnosticLog(@"[WalletPerf] card drag began");
            _releasing = false;
            _dragging = true;
            _dragStartX = _dragX;
            _dragStartY = _dragY;
            [self setPressed:false];
            break;
        case UIGestureRecognizerStateChanged:
            _dragY = TGWalletClampRange(_dragStartY - translation.x * TGWalletCardDragSensitivity, _dragStartY - TGWalletCardMaxDragY, _dragStartY + TGWalletCardMaxDragY);
            _dragX = TGWalletClampRange(_dragStartX - translation.y * TGWalletCardDragSensitivity, _dragStartX - TGWalletCardMaxDragX, _dragStartX + TGWalletCardMaxDragX);
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            OGPlatformDiagnosticLog(@"[WalletPerf] card drag ended state=%d drag=%.2f,%.2f", (int)recognizer.state, _dragX, _dragY);
            _dragging = false;
            _releasing = true;
            _releaseFromX = _dragX;
            _releaseFromY = _dragY;
            _releaseStart = CACurrentMediaTime();
            break;
        default:
            break;
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil)
    {
        [self logPerfInfo];
        OGPlatformDiagnosticLog(@"[WalletPerf] card attached to window");
        _perfWindowStart = 0.0;
        _perfLastTimestamp = 0.0;
        if (!_motionClient)
        {
            _motionClient = true;
            TGWalletCardTiltBaselineReset(&_baseline);
            [[TGWalletCardMotion sharedMotion] addClient];
        }
        if (_displayLink == nil)
        {
            TGWalletCardDisplayLinkTarget *target = [[TGWalletCardDisplayLinkTarget alloc] init];
            target.target = self;
            _displayLink = [CADisplayLink displayLinkWithTarget:target selector:@selector(displayLinkFired:)];
            [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
    }
    else
    {
        OGPlatformDiagnosticLog(@"[WalletPerf] card detached from window");
        [_displayLink invalidate];
        _displayLink = nil;
        if (_motionClient)
        {
            _motionClient = false;
            [[TGWalletCardMotion sharedMotion] removeClient];
        }
    }
}

- (void)displayLinkTick:(CFTimeInterval)timestamp
{
    double perfStart = CACurrentMediaTime();
    if (_perfLastTimestamp > 0.0)
    {
        double interval = timestamp - _perfLastTimestamp;
        TGWalletPerfAdd(&_perfInterval, interval);
        if (interval > 0.020)
            _perfLong20++;
        if (interval > 0.034)
        {
            _perfLong34++;
            OGPlatformDiagnosticLog(@"[WalletPerf] card long frame interval=%.1fms previousTick=%.2fms", interval * 1000.0, _perfLastTickDuration * 1000.0);
        }
        if (interval > 0.100)
            _perfLong100++;
    }
    _perfLastTimestamp = timestamp;
    _perfFrames++;
    [self tickAt:perfStart];
    _perfLastTickDuration = CACurrentMediaTime() - perfStart;
    TGWalletPerfAdd(&_perfTick, _perfLastTickDuration);
    if (_perfWindowStart <= 0.0)
        _perfWindowStart = perfStart;
    else if (perfStart - _perfWindowStart >= 1.0)
        [self flushPerfLogAt:perfStart];
}

- (void)flushPerfLogAt:(double)now
{
    OGPlatformDiagnosticLog(@"[WalletPerf] card window=%.2fs frames=%d interval(%@) long>20ms=%d long>34ms=%d long>100ms=%d", now - _perfWindowStart, _perfFrames, TGWalletPerfDescription(_perfInterval), _perfLong20, _perfLong34, _perfLong100);
    OGPlatformDiagnosticLog(@"[WalletPerf] card tick(%@) apply(%@) skippedApply=%d", TGWalletPerfDescription(_perfTick), TGWalletPerfDescription(_perfApply), _perfSkippedApply);
    OGPlatformDiagnosticLog(@"[WalletPerf] card parts transform(%@) stars(%@) rim(%@) chipSet(%@) depthCalc(%@)", TGWalletPerfDescription(_perfTransform), TGWalletPerfDescription(_perfStars), TGWalletPerfDescription(_perfRim), TGWalletPerfDescription(_perfChip), TGWalletPerfDescription(_perfDepth));
    OGPlatformDiagnosticLog(@"[WalletPerf] card layout(%@) gpuLayers=%d", TGWalletPerfDescription(_perfLayout), (int)(_materialLayer.sublayers.count + _depthView.layer.sublayers.count + _qrChipView.layer.sublayers.count));
    OGPlatformDiagnosticLog(@"[WalletPerf] card state gravitySamples=%d rotation=%.2f,%.2f drag=%.2f,%.2f dragging=%d releasing=%d pressed=%d motionScale=%.2f depthVisible=%d", _perfGravitySamples, _renderedX, _renderedY, _dragX, _dragY, (int)_dragging, (int)_releasing, (int)_pressed, _motionScale, (int)_depthView->_visible);
    _perfWindowStart = now;
    _perfFrames = 0;
    _perfLong20 = 0;
    _perfLong34 = 0;
    _perfLong100 = 0;
    _perfGravitySamples = 0;
    _perfSkippedApply = 0;
    TGWalletPerfReset(&_perfInterval);
    TGWalletPerfReset(&_perfTick);
    TGWalletPerfReset(&_perfApply);
    TGWalletPerfReset(&_perfTransform);
    TGWalletPerfReset(&_perfStars);
    TGWalletPerfReset(&_perfRim);
    TGWalletPerfReset(&_perfChip);
    TGWalletPerfReset(&_perfDepth);
    TGWalletPerfReset(&_perfLayout);
}

- (void)logPerfInfo
{
    if (_perfLoggedInfo)
        return;
    _perfLoggedInfo = true;
    UIDevice *device = [UIDevice currentDevice];
    CGFloat screenScale = [[UIScreen mainScreen] respondsToSelector:@selector(scale)] ? [UIScreen mainScreen].scale : 1.0f;
    NSMutableArray *missing = [[NSMutableArray alloc] init];
    for (NSString *name in @[@"face", @"reflection", @"finish_static", @"finish", @"finish_mask", @"groove_along", @"groove_along_mask", @"groove_across", @"groove_across_mask", @"qr_brush_light", @"qr_brush_dark", @"qr_icon"])
    {
        if (TGWalletCardResource(name) == nil)
            [missing addObject:name];
    }
    OGPlatformDiagnosticLog(@"[WalletPerf] card info device=%@ (%@) ios=%@ screenScale=%.1f cardSize=%.0fx%.0f motion=%@ materialSublayers=%d maskedLayers=%d missingResources=%@", [device platformString], [device platform], device.systemVersion, screenScale, self.bounds.size.width, self.bounds.size.height, [[TGWalletCardMotion sharedMotion] sourceDescription], (int)_materialLayer.sublayers.count, 3 + (int)_rimLayers.count + 1, missing.count == 0 ? @"none" : [missing componentsJoinedByString:@","]);
}

- (void)tickAt:(double)now
{
    if (_motionClient)
    {
        double gx = 0.0, gy = 0.0, gz = 0.0;
        if ([[TGWalletCardMotion sharedMotion] gravityX:&gx y:&gy z:&gz])
        {
            _perfGravitySamples++;
            double length = sqrt(gx * gx + gy * gy + gz * gz);
            if (length > 0.01)
            {
                double pitch = asin(TGWalletClampRange(gy / length, -1.0, 1.0));
                double roll = atan2(gx / length, -gz / length);
                double lightX = TGWalletClampRange(sin(roll), -TGWalletCardMaxLightTilt, TGWalletCardMaxLightTilt);
                double lightY = TGWalletClampRange(-sin(pitch), -TGWalletCardMaxLightTilt, TGWalletCardMaxLightTilt);
                TGWalletCardTiltBaselineSetSensor(&_baseline, -lightY / TGWalletCardMaxLightTilt * TGWalletCardMaxRotation, lightX / TGWalletCardMaxLightTilt * TGWalletCardMaxRotation, now);
            }
        }
        TGWalletCardTiltBaselineUpdate(&_baseline, now);
    }

    if (_motionScaleDuration > 0.0)
    {
        double progress = TGWalletClamp01((now - _motionScaleStart) / _motionScaleDuration);
        _motionScale = (CGFloat)TGWalletMix(_motionScaleFrom, _motionScaleTo, TGWalletCardCubicBezier(0.0, 0.0, 0.58, 1.0, progress));
        if (progress >= 1.0)
            _motionScaleDuration = 0.0;
    }

    if (_releasing && !_dragging)
    {
        double progress = TGWalletClamp01((now - _releaseStart) / TGWalletCardReleaseDuration);
        double t = progress - 1.0;
        double overshoot = t * t * ((TGWalletCardReleaseTension + 1.0) * t + TGWalletCardReleaseTension) + 1.0;
        _dragX = _releaseFromX * (1.0 - overshoot);
        _dragY = _releaseFromY * (1.0 - overshoot);
        if (progress >= 1.0)
        {
            _dragX = 0.0;
            _dragY = 0.0;
            _releasing = false;
        }
    }

    double sensorX = TGWalletCardTiltBaselineRotationX(&_baseline);
    double sensorY = TGWalletClampRange(TGWalletCardTiltBaselineRotationY(&_baseline) * TGWalletCardGyroHorizontalMultiplier, -TGWalletCardMaxRotation, TGWalletCardMaxRotation);
    [self applyRotationX:sensorX * _motionScale + _dragX y:sensorY * _motionScale + _dragY force:_stickerLayoutDirty || _stickersAppearing];
    [self updateTextShadowsAt:now];
}

- (void)applyRotationX:(double)rotationX y:(double)rotationY force:(bool)force
{
    CGSize size = _layoutSize;
    if (size.width < 1.0f || size.height < 1.0f)
        return;
    if (!force && _hasRotation && fabs(rotationX - _renderedX) < 0.02 && fabs(rotationY - _renderedY) < 0.02)
    {
        _perfSkippedApply++;
        return;
    }
    double perfStart = CACurrentMediaTime();
    _hasRotation = true;
    _renderedX = rotationX;
    _renderedY = rotationY;

    TGWalletCardLighting lighting = TGWalletCardLightingMake(rotationX, rotationY);

    [CATransaction begin];
    [CATransaction setDisableActions:true];

    CGPoint topLeft = TGWalletCardProject(rotationX, rotationY, -1.0, TGWalletCardModelTop, true, size, NULL);
    CGPoint topRight = TGWalletCardProject(rotationX, rotationY, 1.0, TGWalletCardModelTop, true, size, NULL);
    CGPoint bottomRight = TGWalletCardProject(rotationX, rotationY, 1.0, TGWalletCardModelBottom, true, size, NULL);
    CGPoint bottomLeft = TGWalletCardProject(rotationX, rotationY, -1.0, TGWalletCardModelBottom, true, size, NULL);
    CATransform3D faceTransform = TGWalletCardHomography(size, topLeft, topRight, bottomRight, bottomLeft);
    _faceView.layer.transform = CATransform3DConcat(CATransform3DMakeTranslation(-TGWalletCardFacePadding, -TGWalletCardFacePadding, 0.0f), faceTransform);
    _shadowView.layer.transform = CATransform3DConcat(CATransform3DMakeTranslation(_shadowFrame.origin.x, _shadowFrame.origin.y, 0.0f), faceTransform);

    _surfaceLayer.transform = CATransform3DMakeRotation((CGFloat)lighting.sweep, 0.0f, 0.0f, 1.0f);
    CATransform3D shineTransform = CATransform3DMakeRotation((CGFloat)lighting.shine, 0.0f, 0.0f, 1.0f);
    _reflectionLayer.transform = shineTransform;
    _reflectionLayer.opacity = (float)(0.72 + 0.28 * TGWalletClamp01(lighting.lz));
    _finishMaskLayer.transform = shineTransform;
    _grooveAlongMaskLayer.transform = shineTransform;
    _grooveAcrossMaskLayer.transform = shineTransform;

    double perfTransformEnd = CACurrentMediaTime();
    TGWalletPerfAdd(&_perfTransform, perfTransformEnd - perfStart);
    bool hasAddress = _address.length != 0;
    for (int index = 0; index < TGWalletCardStarCount; index++)
    {
        CALayer *star = [_starLayers objectAtIndex:index];
        const float *s = TGWalletCardStars[index];
        bool excluded = CGRectContainsPoint(_qrUnitRect, CGPointMake(s[0], s[1])) || (hasAddress && s[0] + s[2] >= 298.0f && s[0] - s[2] <= 328.0f);
        if (excluded)
        {
            star.opacity = 0.0f;
            continue;
        }
        double angle = atan2(s[1] - TGWalletMaterialHeight / 2.0, s[0] - TGWalletMaterialWidth / 2.0);
        double broad = TGWalletSmooth(0.25, 0.85, TGWalletBroad(angle - lighting.sweep));
        double second = TGWalletSmooth(0.12, 0.85, TGWalletSecondary(angle - lighting.shine));
        double diffuse = MAX(0.0, s[3] * lighting.lx + s[4] * lighting.ly + s[5] * lighting.lz);
        double specular = pow(MAX(0.0, s[3] * lighting.hx + s[4] * lighting.hy + s[5] * lighting.hz), 10.0);
        star.opacity = (float)((1.0 - (1.0 - broad) * (1.0 - second)) * TGWalletMix(0.16, 0.96, diffuse * specular));
    }

    double perfStarsEnd = CACurrentMediaTime();
    TGWalletPerfAdd(&_perfStars, perfStarsEnd - perfTransformEnd);
    double rimAngle = -M_PI * 0.65 + TGWalletRadians(rotationY * 3.6 - rotationX * 3.2);
    double dx = cos(rimAngle);
    double dy = sin(rimAngle);
    double span = (fabs(dx) * TGWalletMaterialWidth + fabs(dy) * TGWalletMaterialHeight) * 0.5;
    CGPoint rimStart = CGPointMake((CGFloat)((TGWalletMaterialWidth / 2.0 - dx * span) / TGWalletMaterialWidth), (CGFloat)((TGWalletMaterialHeight / 2.0 - dy * span) / TGWalletMaterialHeight));
    CGPoint rimEnd = CGPointMake((CGFloat)((TGWalletMaterialWidth / 2.0 + dx * span) / TGWalletMaterialWidth), (CGFloat)((TGWalletMaterialHeight / 2.0 + dy * span) / TGWalletMaterialHeight));
    for (CAGradientLayer *rim in _rimLayers)
    {
        rim.startPoint = rimStart;
        rim.endPoint = rimEnd;
    }

    if (isnan(_lastSilverYaw) || fabs(_lastSilverYaw - rotationY) > 0.05)
    {
        _lastSilverYaw = rotationY;
        double yawSin = sin(TGWalletRadians(rotationY));
        double right = TGWalletClamp01(yawSin * 1.7);
        double left = TGWalletClamp01(-yawSin * 1.7);
        _silverLayer.colors = @[
            (__bridge id)TGWalletCardBlend(_palette.rimLight, 0xffffff, 0.38, left * 0.8).CGColor,
            (__bridge id)TGWalletCardBlend(_palette.rimLight, 0xffffff, 0.38, left * 0.38).CGColor,
            (__bridge id)TGWalletCardBlend(_palette.rimLight, 0xffffff, 0.38, 0.0).CGColor,
            (__bridge id)TGWalletCardBlend(_palette.rimLight, 0xffffff, 0.38, 0.0).CGColor,
            (__bridge id)TGWalletCardBlend(_palette.rimLight, 0xffffff, 0.38, right * 0.38).CGColor,
            (__bridge id)TGWalletCardBlend(_palette.rimLight, 0xffffff, 0.38, right * 0.8).CGColor
        ];
    }

    [CATransaction commit];
    double perfRimEnd = CACurrentMediaTime();
    TGWalletPerfAdd(&_perfRim, perfRimEnd - perfStarsEnd);

    [_qrChipView setLighting:lighting unitSize:_qrUnitRect.size];
    double perfChipEnd = CACurrentMediaTime();
    TGWalletPerfAdd(&_perfChip, perfChipEnd - perfRimEnd);
    [self updateDepthWithLighting:lighting size:size];
    [self layoutStickersWithRotationX:rotationX y:rotationY size:size];
    double perfEnd = CACurrentMediaTime();
    TGWalletPerfAdd(&_perfDepth, perfEnd - perfChipEnd);
    TGWalletPerfAdd(&_perfApply, perfEnd - perfStart);
}

- (void)updateDepthWithLighting:(TGWalletCardLighting)lighting size:(CGSize)size
{
    bool visible = !(fabs(sin(TGWalletRadians(lighting.pitch))) < TGWalletCardFlatDepthSin && fabs(sin(TGWalletRadians(lighting.yaw))) < TGWalletCardFlatDepthSin);
    [_depthView setDepthVisible:visible];
    if (!visible)
        return;
    double radiusY = TGWalletMaterialHeight * 0.15 / (TGWalletCardModelTop - TGWalletCardModelBottom);
    CGPoint front[TGWalletCardDepthPoints];
    CGPoint back[TGWalletCardDepthPoints];
    double normals[TGWalletCardDepthPoints * 2];
    double depth[TGWalletCardDepthPoints];
    for (int corner = 0; corner < 4; corner++)
    {
        double cx = corner < 2 ? TGWalletMaterialWidth - TGWalletMaterialRadius : TGWalletMaterialRadius;
        double cy = (corner == 0 || corner == 3) ? radiusY : TGWalletMaterialHeight - radiusY;
        for (int step = 0; step <= 18; step++)
        {
            int index = corner * 19 + step;
            double angle = TGWalletRadians(-90.0 + corner * 90.0 + step * 5.0);
            double nx = cos(angle);
            double ny = sin(angle);
            double uvX = (cx + TGWalletMaterialRadius * nx) / TGWalletMaterialWidth;
            double uvY = (cy + radiusY * ny) / TGWalletMaterialHeight;
            double u = uvX * 2.0 - 1.0;
            double v = TGWalletCardModelTop + (TGWalletCardModelBottom - TGWalletCardModelTop) * uvY;
            double frontDepth = 0.0, backDepth = 0.0;
            front[index] = TGWalletCardProject(lighting.pitch, lighting.yaw, u, v, true, size, &frontDepth);
            back[index] = TGWalletCardProject(lighting.pitch, lighting.yaw, u, v, false, size, &backDepth);
            normals[index * 2] = nx;
            normals[index * 2 + 1] = ny;
            depth[index] = (frontDepth + backDepth) * 0.5;
        }
    }
    [_depthView updateWithFront:front back:back depth:depth normals:normals lighting:lighting lineScale:size.width / TGWalletMaterialWidth];
}

- (UIImage *)shadowImageWithSize:(CGSize)size cornerRadius:(CGFloat)cornerRadius radius:(CGFloat)radius padding:(CGFloat)padding
{
    static NSMutableDictionary *cache = nil;
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    NSString *key = [[NSString alloc] initWithFormat:@"%.2fx%.2f-%.2f-%.2f-%.2f", size.width, size.height, cornerRadius, radius, padding];
    UIImage *cached = [cache objectForKey:key];
    if (cached != nil)
        return cached;
    if (cache.count >= 4)
        [cache removeAllObjects];
    UIImage *image = [self renderShadowImageWithSize:size cornerRadius:cornerRadius radius:radius padding:padding];
    if (image != nil)
        [cache setObject:image forKey:key];
    return image;
}

- (UIImage *)renderShadowImageWithSize:(CGSize)size cornerRadius:(CGFloat)cornerRadius radius:(CGFloat)radius padding:(CGFloat)padding
{
    CGFloat cap = CGCeil(padding * 2.0f + cornerRadius);
    CGSize compactSize = CGSizeMake(cap * 2.0f + 2.0f - padding * 2.0f, cap * 2.0f + 2.0f - padding * 2.0f);
    if (size.width > compactSize.width && size.height > compactSize.height)
    {
        UIImage *compact = [self renderShadowImageWithExactSize:compactSize cornerRadius:cornerRadius radius:radius padding:padding];
        return [compact stretchableImageWithLeftCapWidth:(NSInteger)cap topCapHeight:(NSInteger)cap];
    }
    return [self renderShadowImageWithExactSize:size cornerRadius:cornerRadius radius:radius padding:padding];
}

- (UIImage *)renderShadowImageWithExactSize:(CGSize)size cornerRadius:(CGFloat)cornerRadius radius:(CGFloat)radius padding:(CGFloat)padding
{
    CGSize imageSize = CGSizeMake(size.width + padding * 2.0f, size.height + padding * 2.0f);
    UIGraphicsBeginImageContextWithOptions(imageSize, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat shift = imageSize.width + padding;
    CGContextSetShadowWithColor(context, CGSizeMake(shift, 0.0f), radius, [UIColor colorWithWhite:0.0f alpha:0.3f].CGColor);
    CGPathRef path = TGWalletCardCreateRoundedRectPath(CGRectMake(padding - shift, padding, size.width, size.height), cornerRadius);
    CGContextSetFillColorWithColor(context, [UIColor blackColor].CGColor);
    CGContextAddPath(context, path);
    CGContextFillPath(context);
    CGPathRelease(path);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (CGSize)textSize:(NSString *)text font:(UIFont *)font
{
    if (text.length == 0)
        return CGSizeZero;
    CGSize size = [text sizeWithFont:font];
    return CGSizeMake(CGCeil(size.width), CGCeil(size.height));
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    if (size.width < 1.0f || size.height < 1.0f)
        return;
    double perfStart = CACurrentMediaTime();
    CGFloat scale = size.width / TGWalletCardReferenceWidth;
    bool sizeChanged = !CGSizeEqualToSize(_layoutSize, size);
    _layoutSize = size;
    double perfShadow = 0.0;

    if (sizeChanged)
    {
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        CGAffineTransform contentTransform = _contentView.transform;
        _contentView.transform = CGAffineTransformIdentity;
        _contentView.frame = self.bounds;
        _contentView.transform = contentTransform;

        CGFloat cornerRadius = size.width * TGWalletMaterialRadius / TGWalletMaterialWidth;
        _faceView.layer.transform = CATransform3DIdentity;
        _faceView.bounds = CGRectMake(-TGWalletCardFacePadding, -TGWalletCardFacePadding, size.width + TGWalletCardFacePadding * 2.0f, size.height + TGWalletCardFacePadding * 2.0f);
        _faceView.layer.position = CGPointZero;
        _faceMaskLayer.frame = _faceView.layer.bounds;
        CGPathRef facePath = TGWalletCardCreateRoundedRectPath(CGRectMake(TGWalletCardFacePadding, TGWalletCardFacePadding, size.width, size.height), cornerRadius);
        _faceMaskLayer.path = facePath;
        CGPathRelease(facePath);

        CGFloat shadowRadius = 12.0f * scale;
        CGFloat shadowPadding = CGCeil(shadowRadius * 2.0f);
        _shadowFrame = CGRectMake(-shadowPadding, -shadowPadding + 7.0f * scale, size.width + shadowPadding * 2.0f, size.height + shadowPadding * 2.0f);
        _shadowView.layer.transform = CATransform3DIdentity;
        double perfShadowStart = CACurrentMediaTime();
        _shadowView.image = [self shadowImageWithSize:size cornerRadius:cornerRadius radius:shadowRadius padding:shadowPadding];
        perfShadow = CACurrentMediaTime() - perfShadowStart;
        _shadowView.bounds = CGRectMake(0.0f, 0.0f, _shadowFrame.size.width, _shadowFrame.size.height);
        _shadowView.layer.position = CGPointZero;

        _depthView.frame = self.bounds;

        _materialLayer.position = CGPointMake(size.width / 2.0f, size.height / 2.0f);
        _materialLayer.transform = CATransform3DMakeScale(size.width / TGWalletMaterialWidth, size.height / TGWalletMaterialHeight, 1.0f);
        CGRect faceBounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
        _stickersLayer.frame = faceBounds;
        _sheenLayer.frame = faceBounds;
        _sheenMaskLayer.frame = faceBounds;
        _patternDirty = true;
        _stickerLayoutDirty = true;
        [CATransaction commit];
    }
    if (_patternDirty)
        [self updatePatternImageForSize:size];

    _cardButton.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);

    CGSize qrSize = CGSizeMake(CGFloor(50.0f * scale), CGFloor(38.0f * scale));
    CGRect qrFrame = CGRectMake(size.width - qrSize.width - 47.0f * scale, 82.0f * scale, qrSize.width, qrSize.height);
    _qrButton.frame = qrFrame;
    _qrButton.hidden = _address.length == 0;
    _qrChipView.frame = qrFrame;
    _qrChipView.hidden = _address.length == 0;
    CGFloat unitX = TGWalletMaterialWidth / size.width;
    CGFloat unitY = TGWalletMaterialHeight / size.height;
    _qrUnitRect = _address.length == 0 ? CGRectZero : CGRectMake(qrFrame.origin.x * unitX, qrFrame.origin.y * unitY, qrFrame.size.width * unitX, qrFrame.size.height * unitY);

    NSString *formattedBalance = _hasBalance ? TGWalletFormatGramAmount(_balance, 2) : @"0";
    NSString *integralText = formattedBalance;
    NSString *fractionalText = @"";
    if (_hasBalance && _balance != 0)
    {
        NSRange separatorRange = [formattedBalance rangeOfString:TGWalletDecimalSeparator()];
        if (separatorRange.location != NSNotFound)
        {
            integralText = [formattedBalance substringToIndex:separatorRange.location];
            fractionalText = [formattedBalance substringFromIndex:separatorRange.location];
        }
    }

    CGFloat balanceRightEdge = qrFrame.origin.x - 10.0f * scale;
    CGFloat balanceOriginX = 20.0f * scale;
    UIFont *integralFont = TGSemiboldSystemFontOfSize(22.0f * scale);
    UIFont *fractionalFont = TGSemiboldSystemFontOfSize(18.0f * scale);
    UIFont *currencyFont = TGSemiboldSystemFontOfSize(22.0f * scale);
    CGSize integralSize = [self textSize:integralText font:integralFont];
    CGSize fractionalSize = [self textSize:fractionalText font:fractionalFont];
    CGSize currencySize = [self textSize:_currencyLabel.text font:currencyFont];
    CGFloat unscaledWidth = (33.25f + (fractionalText.length == 0 ? 0.0f : 1.0f) + 5.0f) * scale + integralSize.width + fractionalSize.width + currencySize.width;
    CGFloat balanceScale = MIN(1.0f, MAX(0.0f, balanceRightEdge - balanceOriginX) / MAX(1.0f, unscaledWidth));
    CGFloat contentScale = scale * balanceScale;
    if (balanceScale < 1.0f)
    {
        integralFont = TGSemiboldSystemFontOfSize(22.0f * contentScale);
        fractionalFont = TGSemiboldSystemFontOfSize(18.0f * contentScale);
        currencyFont = TGSemiboldSystemFontOfSize(22.0f * contentScale);
        integralSize = [self textSize:integralText font:integralFont];
        fractionalSize = [self textSize:fractionalText font:fractionalFont];
        currencySize = [self textSize:_currencyLabel.text font:currencyFont];
    }

    CGFloat iconSide = 30.0f * contentScale;
    CGFloat iconSpacing = iconSide + 3.25f * contentScale;
    CGFloat mainCenterY = 94.0f * scale;
    CGFloat integralHeight = MAX(iconSide, integralSize.height);
    CGFloat integralOriginY = CGFloor(mainCenterY - integralHeight * 0.5f);
    CGFloat baselineY = integralOriginY + CGFloor(integralFont.ascender);

    if (_gramIconBase == nil || ABS(_gramIconSide - iconSide) > 0.5f)
    {
        _gramIconBase = [TGWalletCardView gramIconWithSize:iconSide * TGWalletCardTextSupersampling color:[UIColor whiteColor] highlightColor:[self gramIconHighlightColor]];
        _gramIconSide = iconSide;
        _gramIconView.image = _gramIconBase;
    }
    CGRect iconRect = CGRectMake(balanceOriginX - contentScale, mainCenterY - iconSide * 0.5f - 3.0f * contentScale, iconSide, iconSide);
    _gramIconView.frame = iconRect;
    _iconTextRect = iconRect;
    CGRect balanceRect = iconRect;

    CGFloat x = balanceOriginX + iconSpacing;
    _integralLabel.font = integralFont;
    _integralLabel.text = integralText;
    CGRect integralRect = CGRectMake(x, baselineY - CGFloor(integralFont.ascender), integralSize.width, integralSize.height);
    _integralLabel.frame = integralRect;
    _integralTextRect = integralRect;
    balanceRect = CGRectUnion(balanceRect, integralRect);
    x += integralSize.width;

    _fractionalLabel.font = fractionalFont;
    _fractionalLabel.text = fractionalText;
    _fractionalLabel.hidden = fractionalText.length == 0;
    if (fractionalText.length != 0)
    {
        x += 1.0f * contentScale;
        CGRect fractionalRect = CGRectMake(x, baselineY - CGFloor(fractionalFont.ascender), fractionalSize.width, fractionalSize.height);
        _fractionalLabel.frame = fractionalRect;
        _fractionalTextRect = fractionalRect;
        balanceRect = CGRectUnion(balanceRect, fractionalRect);
        x += fractionalSize.width;
    }
    x += 5.0f * contentScale;
    _currencyLabel.font = currencyFont;
    CGRect currencyRect = CGRectMake(x, baselineY - CGFloor(currencyFont.ascender), currencySize.width, currencySize.height);
    _currencyLabel.frame = currencyRect;
    _currencyTextRect = currencyRect;
    _balanceTextRect = CGRectUnion(balanceRect, currencyRect);

    UIFont *fiatFont = TGSemiboldSystemFontOfSize(14.0f * scale);
    NSString *fiatText = _fiatText.length != 0 ? _fiatText : @"—";
    CGSize fiatSize = [self textSize:fiatText font:fiatFont];
    CGFloat fiatMaxWidth = MAX(0.0f, balanceRightEdge - 24.0f * scale);
    if (fiatSize.width > fiatMaxWidth && fiatSize.width > 0.0f)
    {
        fiatFont = TGSemiboldSystemFontOfSize(14.0f * scale * fiatMaxWidth / fiatSize.width);
        fiatSize = [self textSize:fiatText font:fiatFont];
    }
    _fiatLabel.font = fiatFont;
    _fiatLabel.text = fiatText;
    _fiatTextRect = CGRectMake(24.0f * scale, 114.0f * scale, MIN(fiatSize.width, fiatMaxWidth), fiatSize.height);
    _fiatLabel.frame = _fiatTextRect;

    UIFont *nameFont = TGWalletMonospaceFont(14.0f * scale, true);
    _nameLabel.font = nameFont;
    _nameLabel.text = _name;
    CGSize nameSize = [self textSize:_name font:nameFont];
    CGFloat nameMaxWidth = MAX(0.0f, size.width - 96.0f * scale);
    _nameTextRect = CGRectMake(24.0f * scale, size.height - nameSize.height - 19.0f * scale, MIN(nameSize.width, nameMaxWidth), nameSize.height);
    _nameLabel.frame = _nameTextRect;

    UIFont *addressFont = TGWalletMonospaceFont(11.0f * scale, false);
    NSString *addressText = [TGWalletFormattedCardAddress(_address) uppercaseString];
    _addressLabel.font = addressFont;
    _addressLabel.text = addressText;
    _addressLabel.hidden = addressText.length == 0;
    CGSize addressSize = CGSizeZero;
    if (addressText.length != 0)
    {
        CGSize measured = [addressText sizeWithFont:addressFont constrainedToSize:CGSizeMake(size.height, 200.0f) lineBreakMode:NSLineBreakByWordWrapping];
        addressSize = CGSizeMake(CGCeil(measured.width), CGCeil(measured.height));
    }
    _addressLabel.transform = CGAffineTransformIdentity;
    _addressLabel.bounds = CGRectMake(0.0f, 0.0f, addressSize.width, addressSize.height);
    CGPoint addressCenter = CGPointMake(size.width - addressSize.height * 0.5f - 7.0f * scale, size.height * 0.5f);
    _addressLabel.center = addressCenter;
    _addressLabel.transform = CGAffineTransformMakeRotation((CGFloat)M_PI_2);
    _addressTextRect = addressText.length == 0 ? CGRectZero : CGRectMake(addressCenter.x - addressSize.height * 0.5f, addressCenter.y - addressSize.width * 0.5f, addressSize.height, addressSize.width);

    _textShadowKeys[0] = [[NSString alloc] initWithFormat:@"%@|%@|%@|%@|%@|%@|%@|%@|%.2f|%.2f|%.2f", integralText, fractionalText, _currencyLabel.text, fiatText, NSStringFromCGRect(_iconTextRect), NSStringFromCGRect(_integralTextRect), NSStringFromCGRect(_currencyTextRect), NSStringFromCGRect(_fiatTextRect), integralFont.pointSize, currencyFont.pointSize, fiatFont.pointSize];
    if (fractionalText.length != 0)
        _textShadowKeys[0] = [_textShadowKeys[0] stringByAppendingFormat:@"|%@|%.2f", NSStringFromCGRect(_fractionalTextRect), fractionalFont.pointSize];
    _textShadowKeys[1] = [[NSString alloc] initWithFormat:@"%@|%@|%.2f", _name ?: @"", NSStringFromCGRect(_nameTextRect), nameFont.pointSize];
    _textShadowKeys[2] = [[NSString alloc] initWithFormat:@"%@|%@|%.2f", addressText ?: @"", NSStringFromCGRect(_addressTextRect), addressFont.pointSize];
    bool shadowNeeded[3] = {false, false, false};
    for (TGWalletCardSticker *sticker in _stickers)
    {
        CGFloat side = (CGFloat)(size.width * sticker.width / 100.0);
        CGPoint center = CGPointMake((CGFloat)(sticker.x / 100.0 * size.width), (CGFloat)(sticker.y / 100.0 * size.height));
        CGRect art = CGRectMake(center.x - side * 0.4f, center.y - side * 0.4f, side * 0.8f, side * 0.8f);
        shadowNeeded[0] = shadowNeeded[0] || TGWalletCardCoverage(art, _balanceTextRect) > 0.0f || TGWalletCardCoverage(art, _fiatTextRect) > 0.0f;
        shadowNeeded[1] = shadowNeeded[1] || TGWalletCardCoverage(art, _nameTextRect) > 0.0f;
        shadowNeeded[2] = shadowNeeded[2] || TGWalletCardCoverage(art, _addressTextRect) > 0.0f;
    }
    for (int group = 0; group < 3; group++)
    {
        if ((shadowNeeded[group] || _shadowCurrent[group] > 0.001f) && ![_textShadowRenderedKeys[group] isEqualToString:_textShadowKeys[group]])
            [self renderTextShadowGroup:group];
    }

    double perfRotationStart = CACurrentMediaTime();
    if (sizeChanged || _stickerLayoutDirty)
        [self applyRotationX:_hasRotation ? _renderedX : 0.0 y:_hasRotation ? _renderedY : 0.0 force:true];
    double perfEnd = CACurrentMediaTime();
    TGWalletPerfAdd(&_perfLayout, perfEnd - perfStart);
    if (sizeChanged)
        OGPlatformDiagnosticLog(@"[WalletPerf] card layout size=%.0fx%.0f took=%.2fms shadow=%.2fms content=%.2fms rotation=%.2fms", size.width, size.height, (perfEnd - perfStart) * 1000.0, perfShadow * 1000.0, (perfRotationStart - perfStart - perfShadow) * 1000.0, (perfEnd - perfRotationStart) * 1000.0);
}

@end
