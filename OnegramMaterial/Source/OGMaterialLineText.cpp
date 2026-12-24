#include "OGMaterialLineText.h"

#include <QtGui/QFontInfo>
#include <QtGui/QFontMetricsF>
#include <QtGui/QTextOption>
#include <QtQuick/QQuickWindow>
#include <QtQuick/QSGTextNode>

#include <cmath>

static const qreal OGMaterialNarrowestCharacterRatio = 0.2;

OGMaterialLineText::OGMaterialLineText(QQuickItem *parent)
    : QQuickItem(parent)
    , m_prefixColor(Qt::black)
    , m_color(Qt::black)
    , m_ascent(0.0)
    , m_textHeight(0.0)
    , m_ellipsisWidth(0.0)
    , m_narrowestCharacter(1.0)
    , m_lineWidth(0.0)
    , m_contentWidth(0.0)
    , m_layoutValid(false)
    , m_truncated(false)
    , m_rightToLeft(false)
{
    setFlag(ItemHasContents, true);
    m_layout.setCacheEnabled(true);
    m_ellipsis.setCacheEnabled(true);
}

QString OGMaterialLineText::prefix() const
{
    return m_prefix;
}

void OGMaterialLineText::setPrefix(const QString &prefix)
{
    if (m_prefix == prefix)
        return;
    m_prefix = prefix;
    invalidateLayout();
    Q_EMIT prefixChanged();
}

QString OGMaterialLineText::text() const
{
    return m_text;
}

void OGMaterialLineText::setText(const QString &text)
{
    if (m_text == text)
        return;
    m_text = text;
    invalidateLayout();
    Q_EMIT textChanged();
}

QColor OGMaterialLineText::prefixColor() const
{
    return m_prefixColor;
}

void OGMaterialLineText::setPrefixColor(const QColor &prefixColor)
{
    if (m_prefixColor == prefixColor)
        return;
    m_prefixColor = prefixColor;
    if (!m_prefix.isEmpty())
        invalidateLayout();
    Q_EMIT prefixColorChanged();
}

QColor OGMaterialLineText::color() const
{
    return m_color;
}

void OGMaterialLineText::setColor(const QColor &color)
{
    if (m_color == color)
        return;
    m_color = color;
    update();
    Q_EMIT colorChanged();
}

QFont OGMaterialLineText::font() const
{
    return m_font;
}

void OGMaterialLineText::setFont(const QFont &font)
{
    if (m_font == font)
        return;
    m_font = font;
    if (isComponentComplete())
        updateFontMetrics();
    invalidateLayout();
    Q_EMIT fontChanged();
}

qreal OGMaterialLineText::contentWidth() const
{
    return m_contentWidth;
}

bool OGMaterialLineText::truncated() const
{
    return m_truncated;
}

void OGMaterialLineText::componentComplete()
{
    QQuickItem::componentComplete();
    updateFontMetrics();
    invalidateLayout();
}

void OGMaterialLineText::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    if (newGeometry.width() != oldGeometry.width() && (m_truncated || m_rightToLeft || newGeometry.width() < m_contentWidth))
        invalidateLayout();
    else if (newGeometry.height() != oldGeometry.height())
        update();
}

void OGMaterialLineText::invalidateLayout()
{
    m_layoutValid = false;
    if (isComponentComplete())
        polish();
}

void OGMaterialLineText::updateFontMetrics()
{
    const QFontMetricsF metrics(m_font);
    m_ascent = metrics.ascent();
    m_textHeight = metrics.ascent() + metrics.descent();
    m_narrowestCharacter = qMax<qreal>(1.0, QFontInfo(m_font).pixelSize() * OGMaterialNarrowestCharacterRatio);
    setImplicitHeight(std::ceil(m_textHeight));

    m_ellipsis.setFont(m_font);
    m_ellipsis.setText(QString(QChar(0x2026)));
    m_ellipsis.beginLayout();
    QTextLine line = m_ellipsis.createLine();
    line.setLineWidth(m_textHeight * 4.0);
    line.setPosition(QPointF(0.0, m_ascent - line.ascent()));
    m_ellipsisWidth = line.naturalTextWidth();
    m_ellipsis.endLayout();
}

QString OGMaterialLineText::visibleString(bool *shortened) const
{
    QString string = m_prefix + m_text;
    qsizetype limit = qsizetype(std::ceil(width() / m_narrowestCharacter)) + 1;
    *shortened = string.size() > limit;
    if (*shortened)
    {
        if (string.at(limit - 1).isHighSurrogate())
            --limit;
        string.truncate(limit);
    }
    string.replace(QLatin1Char('\n'), QLatin1Char(' '));
    return string;
}

void OGMaterialLineText::updatePolish()
{
    if (m_layoutValid)
        return;
    m_layoutValid = true;

    bool truncated = false;
    qreal contentWidth = 0.0;
    m_layout.clearLayout();
    const QString string = visibleString(&truncated);
    m_rightToLeft = string.isRightToLeft();

    if (!string.isEmpty() && width() > 0.0)
    {
        QTextOption option;
        option.setWrapMode(QTextOption::WrapAnywhere);
        option.setAlignment(Qt::AlignLeft | Qt::AlignAbsolute);
        option.setTextDirection(m_rightToLeft ? Qt::RightToLeft : Qt::LeftToRight);
        m_layout.setTextOption(option);
        m_layout.setFont(m_font);
        m_layout.setText(string);

        QList<QTextLayout::FormatRange> formats;
        if (!m_prefix.isEmpty())
        {
            QTextLayout::FormatRange range;
            range.start = 0;
            range.length = int(qMin(m_prefix.size(), string.size()));
            range.format.setForeground(m_prefixColor);
            formats.append(range);
        }
        m_layout.setFormats(formats);

        m_layout.beginLayout();
        QTextLine line = m_layout.createLine();
        line.setLineWidth(width());
        truncated = truncated || line.textLength() < string.size();
        if (truncated)
            line.setLineWidth(qMax<qreal>(0.0, width() - m_ellipsisWidth));
        m_lineWidth = line.naturalTextWidth();
        contentWidth = qMin(width(), std::ceil(m_lineWidth + (truncated ? m_ellipsisWidth : 0.0)));
        const qreal start = m_rightToLeft ? std::floor(width() - m_lineWidth) : 0.0;
        line.setPosition(QPointF(start, m_ascent - line.ascent()));
        m_layout.endLayout();
    }

    update();
    if (m_truncated != truncated)
    {
        m_truncated = truncated;
        Q_EMIT truncatedChanged();
    }
    if (m_contentWidth != contentWidth)
    {
        m_contentWidth = contentWidth;
        Q_EMIT contentWidthChanged();
    }
}

QSGNode *OGMaterialLineText::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *)
{
    QSGTextNode *node = static_cast<QSGTextNode *>(oldNode);
    if (m_layout.lineCount() == 0)
    {
        delete node;
        return nullptr;
    }
    if (node == nullptr)
    {
        node = window()->createTextNode();
        node->setRenderType(QSGTextNode::NativeRendering);
    }
    node->clear();
    node->setColor(m_color);
    const qreal top = std::round((height() - m_textHeight) / 2.0);
    node->addTextLayout(QPointF(0.0, top), &m_layout, -1, -1, 0, 1);
    if (m_truncated)
    {
        const qreal start = m_rightToLeft ? std::floor(width() - m_lineWidth) - m_ellipsisWidth : m_lineWidth;
        node->addTextLayout(QPointF(start, top), &m_ellipsis);
    }
    return node;
}
