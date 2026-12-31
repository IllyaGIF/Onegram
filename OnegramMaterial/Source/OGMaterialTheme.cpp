#include "OGMaterialTheme.h"

#include <QtGui/QColor>

#include <cmath>

static const double OGMaterialTextContrast = 4.5;
static const double OGMaterialGraphicContrast = 3.0;
static const double OGMaterialAccentContrast = 2.0;
static const double OGMaterialSurfaceContrast = 1.08;

static QColor OGMaterialMix(const QColor &from, const QColor &to, double amount)
{
    return QColor::fromRgbF(float(from.redF() + (to.redF() - from.redF()) * amount),
        float(from.greenF() + (to.greenF() - from.greenF()) * amount),
        float(from.blueF() + (to.blueF() - from.blueF()) * amount));
}

static double OGMaterialLinear(double component)
{
    return component <= 0.04045 ? component / 12.92 : std::pow((component + 0.055) / 1.055, 2.4);
}

static double OGMaterialLuminance(const QColor &color)
{
    return 0.2126 * OGMaterialLinear(color.redF()) + 0.7152 * OGMaterialLinear(color.greenF()) + 0.0722 * OGMaterialLinear(color.blueF());
}

static double OGMaterialContrast(const QColor &first, const QColor &second)
{
    const double a = OGMaterialLuminance(first);
    const double b = OGMaterialLuminance(second);
    return (qMax(a, b) + 0.05) / (qMin(a, b) + 0.05);
}

static QColor OGMaterialStrongestOn(const QColor &background)
{
    return OGMaterialContrast(Qt::white, background) >= OGMaterialContrast(Qt::black, background) ? QColor(Qt::white) : QColor(Qt::black);
}

static QColor OGMaterialReadable(const QColor &color, const QColor &background, double contrast)
{
    const QColor strongest = OGMaterialStrongestOn(background);
    for (int step = 0; step < 10; ++step)
    {
        const QColor candidate = OGMaterialMix(color, strongest, step * 0.1);
        if (OGMaterialContrast(candidate, background) >= contrast)
            return candidate;
    }
    return strongest;
}

static QColor OGMaterialThemeColor(const QVariantMap &theme, const char *name, const QColor &fallback)
{
    const QColor color = theme.value(QLatin1StringView(name)).value<QColor>();
    if (!color.isValid())
        return fallback;
    return color.alpha() == 255 ? color.toRgb() : OGMaterialMix(fallback, color.toRgb(), color.alphaF());
}

OGMaterialTheme::OGMaterialTheme(QObject *parent)
    : QObject(parent)
{
}

QVariantMap OGMaterialTheme::roles(const QVariantMap &theme)
{
    const QColor accentColor = theme.value(QStringLiteral("accent")).value<QColor>();
    const QColor baseBackground = theme.value(QStringLiteral("background")).value<QColor>().toRgb();
    const QColor background = OGMaterialThemeColor(theme, "page", baseBackground);
    if (!accentColor.isValid() || !background.isValid())
        return QVariantMap();

    const bool dark = theme.value(QStringLiteral("dark")).toBool();
    const QColor text = OGMaterialThemeColor(theme, "text", OGMaterialStrongestOn(background));
    const QColor accent = OGMaterialReadable(accentColor.toRgb(), background, dark ? OGMaterialGraphicContrast : OGMaterialAccentContrast);
    const QColor onAccent = OGMaterialReadable(OGMaterialThemeColor(theme, "onAccent", OGMaterialStrongestOn(accent)), accent, OGMaterialAccentContrast);
    const QColor secondaryText = OGMaterialThemeColor(theme, "secondaryText", OGMaterialMix(background, text, 0.6));
    const QColor error = OGMaterialReadable(OGMaterialThemeColor(theme, "destructive", QColor(0xff, 0x3b, 0x30)), background, OGMaterialGraphicContrast);
    const QColor tertiary = OGMaterialReadable(OGMaterialThemeColor(theme, "encrypted", QColor(0x28, 0xb7, 0x72)), background, OGMaterialGraphicContrast);

    QColor container = OGMaterialMix(background, accent, 0.06);
    if (dark)
    {
        container = OGMaterialThemeColor(theme, "bar", background);
        if (OGMaterialContrast(container, background) < OGMaterialSurfaceContrast)
            container = OGMaterialMix(background, text, 0.09);
    }
    container = OGMaterialThemeColor(theme, "card", container);
    const QColor lift = dark ? text : accent;
    const QColor containerLowest = dark ? OGMaterialMix(background, Qt::black, 0.3) : background;
    const QColor containerLow = OGMaterialMix(background, container, 0.6);
    const QColor containerHigh = OGMaterialThemeColor(theme, "raised", OGMaterialMix(container, lift, 0.05));
    const QColor containerHighest = OGMaterialMix(container, lift, 0.1);
    const QColor onSurfaceVariant = OGMaterialReadable(secondaryText, containerHighest, OGMaterialGraphicContrast);

    const QColor primaryContainer = OGMaterialThemeColor(theme, "container", OGMaterialMix(container, accent, dark ? 0.32 : 0.2));
    const QColor secondaryContainer = OGMaterialThemeColor(theme, "secondaryContainer", OGMaterialMix(container, accent, dark ? 0.2 : 0.14));
    const QColor tertiaryContainer = OGMaterialMix(container, tertiary, dark ? 0.24 : 0.16);
    const QColor errorContainer = OGMaterialMix(container, error, dark ? 0.24 : 0.16);
    const QColor onPrimaryContainer = OGMaterialReadable(OGMaterialThemeColor(theme, "onContainer", OGMaterialMix(text, accent, 0.2)), primaryContainer, OGMaterialTextContrast);
    const QColor onSecondaryContainer = OGMaterialReadable(OGMaterialMix(accent, text, 0.25), secondaryContainer, OGMaterialTextContrast);
    const QColor onTertiaryContainer = OGMaterialReadable(OGMaterialMix(tertiary, text, 0.25), tertiaryContainer, OGMaterialTextContrast);
    const QColor onErrorContainer = OGMaterialReadable(OGMaterialMix(error, text, 0.25), errorContainer, OGMaterialTextContrast);

    QVariantMap roles;
    const auto set = [&roles](std::initializer_list<const char *> names, const QColor &color)
    {
        for (const char *name : names)
            roles.insert(QLatin1StringView(name), color);
    };
    set({ "primary" }, accent);
    set({ "on_primary" }, onAccent);
    set({ "primary_container", "primary_fixed", "primary_fixed_dim" }, primaryContainer);
    set({ "on_primary_container", "on_primary_fixed", "on_primary_fixed_variant" }, onPrimaryContainer);
    set({ "secondary" }, onSurfaceVariant);
    set({ "on_secondary" }, OGMaterialStrongestOn(onSurfaceVariant));
    set({ "secondary_container", "secondary_fixed", "secondary_fixed_dim" }, secondaryContainer);
    set({ "on_secondary_container", "on_secondary_fixed", "on_secondary_fixed_variant" }, onSecondaryContainer);
    set({ "tertiary" }, tertiary);
    set({ "on_tertiary" }, OGMaterialStrongestOn(tertiary));
    set({ "tertiary_container", "tertiary_fixed", "tertiary_fixed_dim" }, tertiaryContainer);
    set({ "on_tertiary_container", "on_tertiary_fixed", "on_tertiary_fixed_variant" }, onTertiaryContainer);
    set({ "error" }, error);
    set({ "on_error" }, OGMaterialReadable(Qt::white, error, OGMaterialGraphicContrast));
    set({ "error_container" }, errorContainer);
    set({ "on_error_container" }, onErrorContainer);
    set({ "background", "surface", "surface_bright", "surface_dim" }, background);
    set({ "on_background", "on_surface" }, text);
    set({ "on_surface_variant" }, onSurfaceVariant);
    set({ "outline" }, OGMaterialMix(onSurfaceVariant, background, 0.15));
    set({ "outline_variant" }, OGMaterialMix(background, text, dark ? 0.18 : 0.14));
    set({ "surface_container_lowest" }, containerLowest);
    set({ "surface_container_low", "surface_1" }, containerLow);
    set({ "surface_container", "surface_2" }, container);
    set({ "surface_container_high", "surface_3" }, containerHigh);
    set({ "surface_container_highest", "surface_variant", "surface_4", "surface_5" }, containerHighest);
    set({ "inverse_surface" }, OGMaterialMix(text, background, 0.1));
    set({ "inverse_on_surface" }, background);
    set({ "inverse_primary" }, OGMaterialReadable(accentColor.toRgb(), OGMaterialMix(text, background, 0.1), OGMaterialGraphicContrast));
    return roles;
}
