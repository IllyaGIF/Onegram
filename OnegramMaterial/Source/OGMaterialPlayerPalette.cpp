#include "OGMaterialPlayerPalette.h"

#include <QtGui/QColor>

#include "cpp/cam/hct.h"
#include "cpp/dynamiccolor/material_dynamic_colors.h"
#include "cpp/quantize/celebi.h"
#include "cpp/scheme/scheme_tonal_spot.h"
#include "cpp/score/score.h"

#include <utility>
#include <vector>

namespace md = material_color_utilities;

static const int OGMaterialPlayerSampleSide = 112;
static const int OGMaterialPlayerQuantizedColors = 128;

bool OGMaterialPlayerSeedFromImage(const QImage &image, QRgb *seed)
{
    if (image.isNull() || image.width() <= 0 || image.height() <= 0)
        return false;

    QImage sample = image;
    int longestSide = qMax(image.width(), image.height());
    if (longestSide > OGMaterialPlayerSampleSide)
        sample = image.scaled(image.size() * (double(OGMaterialPlayerSampleSide) / longestSide), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    sample = sample.convertToFormat(QImage::Format_ARGB32);

    std::vector<md::Argb> pixels;
    pixels.reserve(size_t(sample.width()) * size_t(sample.height()));
    for (int y = 0; y < sample.height(); ++y) {
        const QRgb *line = reinterpret_cast<const QRgb *>(sample.constScanLine(y));
        for (int x = 0; x < sample.width(); ++x)
            pixels.push_back(line[x]);
    }

    md::QuantizerResult quantized = md::QuantizeCelebi(pixels, OGMaterialPlayerQuantizedColors);
    if (quantized.color_to_count.empty())
        return false;

    md::ScoreOptions options;
    options.desired = 1;
    options.filter = true;
    options.fallback_color_argb = int(*seed);
    std::vector<md::Argb> ranked = md::RankedSuggestions(quantized.color_to_count, options);
    if (ranked.empty())
        return false;
    *seed = ranked.front();
    return true;
}

QVariantMap OGMaterialPlayerPaletteFromSeed(QRgb seed, bool dark)
{
    md::SchemeTonalSpot scheme(md::Hct(seed), dark, 0.0);
    const std::pair<const char *, md::DynamicColor> roles[] = {
        { "surface", md::MaterialDynamicColors::Surface() },
        { "surfaceLow", md::MaterialDynamicColors::SurfaceContainerLow() },
        { "surfaceContainer", md::MaterialDynamicColors::SurfaceContainer() },
        { "surfaceHigh", md::MaterialDynamicColors::SurfaceContainerHigh() },
        { "onSurface", md::MaterialDynamicColors::OnSurface() },
        { "onSurfaceVariant", md::MaterialDynamicColors::OnSurfaceVariant() },
        { "outlineVariant", md::MaterialDynamicColors::OutlineVariant() },
        { "primary", md::MaterialDynamicColors::Primary() },
        { "onPrimary", md::MaterialDynamicColors::OnPrimary() },
        { "primaryContainer", md::MaterialDynamicColors::PrimaryContainer() },
        { "onPrimaryContainer", md::MaterialDynamicColors::OnPrimaryContainer() },
        { "secondaryContainer", md::MaterialDynamicColors::SecondaryContainer() },
        { "onSecondaryContainer", md::MaterialDynamicColors::OnSecondaryContainer() }
    };

    QVariantMap palette;
    for (const auto &role : roles) {
        md::DynamicColor color = role.second;
        palette.insert(QLatin1String(role.first), QColor::fromRgba(color.GetArgb(scheme)));
    }
    palette.insert(QStringLiteral("dark"), dark);
    return palette;
}
