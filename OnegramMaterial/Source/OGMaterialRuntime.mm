#import "OGMaterial.h"

#include "OGMaterialConversion.h"
#include "OGMaterialEngine.h"
#include "OGMaterialPlayerPalette.h"

#include <QtGui/QColor>

#import "OGMaterialPlayerView.h"
#import "OGMaterialShellView.h"


@interface OGMaterialRuntime : NSObject <OGMaterialRuntime>
@end

@implementation OGMaterialRuntime

+ (void)setImageSource:(id<OGMaterialImageSource>)imageSource
{
    OGMaterialEngine::setImageSource(imageSource);
}

+ (void)prepareTextRendering
{
    OGMaterialEngine::prepareTextRendering();
}

+ (UIView<OGMaterialShell> *)shellViewWithFrame:(CGRect)frame
{
    return [[OGMaterialShellView alloc] initWithFrame:frame];
}

+ (UIView<OGMaterialShell> *)pageViewWithFrame:(CGRect)frame component:(NSString *)component lists:(NSDictionary *)lists
{
    return [[OGMaterialShellView alloc] initWithFrame:frame component:component lists:lists];
}

+ (UIView<OGMaterialPlayer> *)playerViewWithFrame:(CGRect)frame
{
    return [[OGMaterialPlayerView alloc] initWithFrame:frame];
}

+ (void)preparePlayerWithCompletion:(void (^)(void))completion
{
    OGMaterialEngine::instance()->prepareComponent(QStringLiteral("Player"), completion);
}

+ (NSDictionary *)playerPaletteWithSeed:(UIColor *)seed dark:(BOOL)dark
{
    QColor color = OGMaterialVariantFromObject(seed).value<QColor>();
    QRgb rgb = color.isValid() ? color.rgba() : 0xff3390ec;
    QVariantMap palette = OGMaterialPlayerPaletteFromSeed(rgb, dark);
    NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
    for (auto entry = palette.constBegin(); entry != palette.constEnd(); ++entry)
    {
        id value = OGMaterialObjectFromVariant(entry.value());
        if (value != nil)
            [result setObject:value forKey:entry.key().toNSString()];
    }
    return result;
}

+ (UIColor *)playerSeedForImage:(UIImage *)image
{
    QImage sample = OGMaterialImageFromUIImage(image, QSize(112, 112));
    QRgb seed = 0;
    if (!OGMaterialPlayerSeedFromImage(sample, &seed))
        return nil;
    return OGMaterialObjectFromVariant(QVariant::fromValue(QColor::fromRgba(seed)));
}

+ (NSArray *)seedsForImage:(UIImage *)image count:(NSUInteger)count
{
    QImage sample = OGMaterialImageFromUIImage(image, QSize(112, 112));
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (QRgb seed : OGMaterialSeedsFromImage(sample, int(count), 0xff4285f4)) {
        id color = OGMaterialObjectFromVariant(QVariant::fromValue(QColor::fromRgba(seed)));
        if (color != nil)
            [result addObject:color];
    }
    return result;
}

@end
