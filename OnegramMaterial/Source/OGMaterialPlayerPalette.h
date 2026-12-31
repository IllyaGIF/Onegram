#pragma once

#include <QtCore/QList>
#include <QtCore/QVariantMap>
#include <QtGui/QImage>

QList<QRgb> OGMaterialSeedsFromImage(const QImage &image, int count, QRgb fallback);
bool OGMaterialPlayerSeedFromImage(const QImage &image, QRgb *seed);
QVariantMap OGMaterialPlayerPaletteFromSeed(QRgb seed, bool dark);
