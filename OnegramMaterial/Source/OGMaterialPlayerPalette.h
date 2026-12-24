#pragma once

#include <QtCore/QVariantMap>
#include <QtGui/QImage>

bool OGMaterialPlayerSeedFromImage(const QImage &image, QRgb *seed);
QVariantMap OGMaterialPlayerPaletteFromSeed(QRgb seed, bool dark);
