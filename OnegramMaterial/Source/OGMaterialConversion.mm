#include "OGMaterialConversion.h"

#include <QtCore/QDateTime>
#include <QtGui/QColor>

#include <cmath>

static QVariant OGMaterialVariantFromNumber(NSNumber *number)
{
    if (CFGetTypeID((__bridge CFTypeRef)number) == CFBooleanGetTypeID())
        return QVariant(static_cast<bool>(number.boolValue));
    if (CFNumberIsFloatType((__bridge CFNumberRef)number))
        return QVariant(number.doubleValue);
    return QVariant(static_cast<qlonglong>(number.longLongValue));
}

static QColor OGMaterialColorFromUIColor(UIColor *color)
{
    CGColorRef cgColor = color.CGColor;
    const CGFloat *components = CGColorGetComponents(cgColor);
    const float alpha = float(CGColorGetAlpha(cgColor));
    switch (CGColorSpaceGetModel(CGColorGetColorSpace(cgColor)))
    {
        case kCGColorSpaceModelRGB:
            return QColor::fromRgbF(float(components[0]), float(components[1]), float(components[2]), alpha);
        case kCGColorSpaceModelMonochrome:
            return QColor::fromRgbF(float(components[0]), float(components[0]), float(components[0]), alpha);
        default:
            return QColor();
    }
}

QVariant OGMaterialVariantFromObject(id object)
{
    if (object == nil || object == [NSNull null])
        return QVariant();
    if ([object isKindOfClass:[NSString class]])
        return QVariant(QString::fromNSString((NSString *)object));
    if ([object isKindOfClass:[NSNumber class]])
        return OGMaterialVariantFromNumber((NSNumber *)object);
    if ([object isKindOfClass:[UIColor class]])
        return QVariant(OGMaterialColorFromUIColor((UIColor *)object));
    if ([object isKindOfClass:[NSDate class]])
        return QVariant(QDateTime::fromNSDate((NSDate *)object));
    if ([object isKindOfClass:[NSArray class]])
    {
        QVariantList list;
        list.reserve(int(((NSArray *)object).count));
        for (id item in (NSArray *)object)
            list.append(OGMaterialVariantFromObject(item));
        return QVariant(list);
    }
    if ([object isKindOfClass:[NSDictionary class]])
    {
        QVariantMap map;
        NSDictionary *dictionary = (NSDictionary *)object;
        for (id key in dictionary)
        {
            if ([key isKindOfClass:[NSString class]])
                map.insert(QString::fromNSString((NSString *)key), OGMaterialVariantFromObject([dictionary objectForKey:key]));
        }
        return QVariant(map);
    }
    return QVariant();
}

id OGMaterialObjectFromVariant(const QVariant &value)
{
    switch (value.typeId())
    {
        case QMetaType::UnknownType:
        case QMetaType::Nullptr:
            return nil;
        case QMetaType::Bool:
            return @(value.toBool());
        case QMetaType::Int:
        case QMetaType::UInt:
        case QMetaType::Long:
        case QMetaType::LongLong:
        case QMetaType::ULong:
        case QMetaType::ULongLong:
        case QMetaType::Short:
        case QMetaType::UShort:
            return @(value.toLongLong());
        case QMetaType::Float:
        case QMetaType::Double:
            return @(value.toDouble());
        case QMetaType::QString:
            return value.toString().toNSString();
        case QMetaType::QColor:
        {
            QColor color = value.value<QColor>().toRgb();
            return [UIColor colorWithRed:CGFloat(color.redF()) green:CGFloat(color.greenF()) blue:CGFloat(color.blueF()) alpha:CGFloat(color.alphaF())];
        }
        case QMetaType::QVariantList:
        {
            NSMutableArray *array = [[NSMutableArray alloc] init];
            for (const QVariant &item : value.toList())
            {
                id converted = OGMaterialObjectFromVariant(item);
                [array addObject:converted != nil ? converted : [NSNull null]];
            }
            return array;
        }
        case QMetaType::QVariantMap:
        {
            NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] init];
            const QVariantMap map = value.toMap();
            for (auto it = map.cbegin(); it != map.cend(); ++it)
            {
                id converted = OGMaterialObjectFromVariant(it.value());
                if (converted != nil)
                    [dictionary setObject:converted forKey:it.key().toNSString()];
            }
            return dictionary;
        }
        default:
            break;
    }
    if (value.canConvert<QVariantMap>())
        return OGMaterialObjectFromVariant(QVariant(value.toMap()));
    if (value.canConvert<QVariantList>())
        return OGMaterialObjectFromVariant(QVariant(value.toList()));
    if (value.canConvert<QString>())
        return value.toString().toNSString();
    return nil;
}

static QSize OGMaterialImagePixels(UIImage *image)
{
    CGSize pointSize = image.size;
    CGFloat scale = image.scale > 0.0f ? image.scale : 1.0f;
    return QSize(int(std::ceil(pointSize.width * scale)), int(std::ceil(pointSize.height * scale)));
}

static void OGMaterialClipToCorners(CGContextRef context, CGFloat width, CGFloat height, const OGMaterialImageCorners &corners)
{
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, corners.topLeft, 0.0f);
    CGContextAddArcToPoint(context, width, 0.0f, width, height, corners.topRight);
    CGContextAddArcToPoint(context, width, height, 0.0f, height, corners.bottomRight);
    CGContextAddArcToPoint(context, 0.0f, height, 0.0f, 0.0f, corners.bottomLeft);
    CGContextAddArcToPoint(context, 0.0f, 0.0f, width, 0.0f, corners.topLeft);
    CGContextClosePath(context);
    CGContextClip(context);
}

static QImage OGMaterialDrawImage(UIImage *image, const QSize &size, CGRect imageRect, const OGMaterialImageCorners &corners)
{
    QImage result(size, QImage::Format_ARGB32_Premultiplied);
    result.fill(Qt::transparent);

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(result.bits(), size_t(result.width()), size_t(result.height()), 8, size_t(result.bytesPerLine()), colorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL)
        return QImage();

    CGContextTranslateCTM(context, 0.0f, CGFloat(result.height()));
    CGContextScaleCTM(context, 1.0f, -1.0f);
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    OGMaterialClipToCorners(context, CGFloat(result.width()), CGFloat(result.height()), corners);
    UIGraphicsPushContext(context);
    [image drawInRect:imageRect];
    UIGraphicsPopContext();
    CGContextRelease(context);

    return result;
}

QImage OGMaterialImageFromUIImage(UIImage *image, const QSize &requestedSize)
{
    if (image == nil)
        return QImage();

    QSize sourcePixels = OGMaterialImagePixels(image);
    if (sourcePixels.isEmpty())
        return QImage();

    QSize targetPixels = sourcePixels;
    if (requestedSize.width() > 0 && requestedSize.height() > 0)
        targetPixels = sourcePixels.scaled(requestedSize, Qt::KeepAspectRatioByExpanding);
    else if (requestedSize.width() > 0)
        targetPixels = QSize(requestedSize.width(), qMax(1, int(std::lround(double(sourcePixels.height()) * requestedSize.width() / sourcePixels.width()))));
    else if (requestedSize.height() > 0)
        targetPixels = QSize(qMax(1, int(std::lround(double(sourcePixels.width()) * requestedSize.height() / sourcePixels.height()))), requestedSize.height());

    return OGMaterialDrawImage(image, targetPixels, CGRectMake(0.0f, 0.0f, CGFloat(targetPixels.width()), CGFloat(targetPixels.height())), OGMaterialImageCorners());
}

QImage OGMaterialPhotoFromUIImage(UIImage *image, const QSize &size, const OGMaterialImageCorners &corners)
{
    if (image == nil || size.isEmpty())
        return QImage();

    QSize sourcePixels = OGMaterialImagePixels(image);
    if (sourcePixels.isEmpty())
        return QImage();

    QSize fill = sourcePixels.scaled(size, Qt::KeepAspectRatioByExpanding);
    CGRect imageRect = CGRectMake(CGFloat(size.width() - fill.width()) / 2.0f, CGFloat(size.height() - fill.height()) / 2.0f, CGFloat(fill.width()), CGFloat(fill.height()));
    return OGMaterialDrawImage(image, size, imageRect, corners);
}
