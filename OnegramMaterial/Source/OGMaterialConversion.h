#pragma once

#import <UIKit/UIKit.h>

#include <QtCore/QVariant>
#include <QtGui/QImage>

QVariant OGMaterialVariantFromObject(id object);
id OGMaterialObjectFromVariant(const QVariant &value);

struct OGMaterialImageCorners
{
    int topLeft = 0;
    int topRight = 0;
    int bottomRight = 0;
    int bottomLeft = 0;
};

QImage OGMaterialImageFromUIImage(UIImage *image, const QSize &requestedSize);
QImage OGMaterialPhotoFromUIImage(UIImage *image, const QSize &size, const OGMaterialImageCorners &corners);
