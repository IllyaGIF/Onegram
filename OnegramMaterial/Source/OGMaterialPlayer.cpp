#include "OGMaterialPlayer.h"
#include "OGMaterialPlayerCovers.h"
#include "OGMaterialPlayerPalette.h"

#include <QtGui/QColor>

static const QRgb OGMaterialPlayerDefaultSeed = 0xff3390ec;

OGMaterialPlayer::OGMaterialPlayer(QObject *parent)
    : QObject(parent)
    , m_state(new QQmlPropertyMap(this))
    , m_coverSeed(OGMaterialPlayerDefaultSeed)
    , m_hasCoverSeed(false)
{
    m_state->insert(QStringLiteral("title"), QString());
    m_state->insert(QStringLiteral("audioFormat"), QString());
    m_state->insert(QStringLiteral("trackDownload"), QString());
    m_state->insert(QStringLiteral("performer"), QString());
    m_state->insert(QStringLiteral("sourceLabel"), QString());
    m_state->insert(QStringLiteral("sourceTitle"), QString());
    m_state->insert(QStringLiteral("duration"), 0.0);
    m_state->insert(QStringLiteral("position"), 0.0);
    m_state->insert(QStringLiteral("positionTimestamp"), 0.0);
    m_state->insert(QStringLiteral("playing"), false);
    m_state->insert(QStringLiteral("rate"), 1.0);
    m_state->insert(QStringLiteral("shuffle"), false);
    m_state->insert(QStringLiteral("reversed"), false);
    m_state->insert(QStringLiteral("repeat"), false);
    m_state->insert(QStringLiteral("repeatOne"), false);
    m_state->insert(QStringLiteral("dark"), false);
    m_state->insert(QStringLiteral("fallbackSeed"), QColor::fromRgba(OGMaterialPlayerDefaultSeed));
    m_state->insert(QStringLiteral("insetTop"), 0.0);
    m_state->insert(QStringLiteral("insetBottom"), 0.0);
    m_state->insert(QStringLiteral("insetLeft"), 0.0);
    m_state->insert(QStringLiteral("insetRight"), 0.0);
    m_state->insert(QStringLiteral("presented"), false);
    updatePalette();
}

OGMaterialPlayer::~OGMaterialPlayer()
{
    OGMaterialPlayerCovers::withdraw(QString::number(quintptr(this), 16));
}

QQmlPropertyMap *OGMaterialPlayer::state() const
{
    return m_state;
}

QString OGMaterialPlayer::cover() const
{
    return m_cover;
}

QVariantMap OGMaterialPlayer::palette() const
{
    return m_palette;
}

void OGMaterialPlayer::setStateValue(const QString &key, const QVariant &value)
{
    if (m_state->value(key) == value)
        return;
    m_state->insert(key, value);
    if (key == QLatin1String("dark") || (key == QLatin1String("fallbackSeed") && !m_hasCoverSeed))
        updatePalette();
}

void OGMaterialPlayer::setCover(const QImage &image)
{
    QString owner = QString::number(quintptr(this), 16);
    QString cover;
    if (image.isNull())
        OGMaterialPlayerCovers::withdraw(owner);
    else
        cover = OGMaterialPlayerCovers::publish(owner, image);
    if (m_cover != cover) {
        m_cover = cover;
        Q_EMIT coverChanged();
    }
}

void OGMaterialPlayer::setCoverSeed(QRgb seed, bool hasSeed)
{
    if (m_hasCoverSeed == hasSeed && m_coverSeed == seed)
        return;
    m_hasCoverSeed = hasSeed;
    m_coverSeed = seed;
    updatePalette();
}

void OGMaterialPlayer::updatePalette()
{
    QRgb seed = m_hasCoverSeed ? m_coverSeed : m_state->value(QStringLiteral("fallbackSeed")).value<QColor>().rgba();
    QVariantMap palette = OGMaterialPlayerPaletteFromSeed(seed, m_state->value(QStringLiteral("dark")).toBool());
    if (palette != m_palette) {
        m_palette = palette;
        Q_EMIT paletteChanged();
    }
}

void OGMaterialPlayer::trigger(const QString &action, const QVariantMap &payload)
{
    Q_EMIT actionTriggered(action, payload);
}
