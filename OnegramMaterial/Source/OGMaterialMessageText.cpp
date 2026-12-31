#include "OGMaterialMessageText.h"

#include <QtCore/QVariantMap>
#include <QtGui/QFontMetricsF>
#include <QtGui/QTextOption>
#include <QtQuick/QQuickWindow>
#include <QtQuick/QSGTextNode>

#include <algorithm>
#include <cmath>

static QList<QTextLayout::FormatRange> OGMaterialDisjointRanges(const QList<QTextLayout::FormatRange> &ranges)
{
    QList<int> bounds;
    for (const QTextLayout::FormatRange &range : ranges)
        bounds << range.start << range.start + range.length;
    std::sort(bounds.begin(), bounds.end());
    bounds.erase(std::unique(bounds.begin(), bounds.end()), bounds.end());

    QList<QTextLayout::FormatRange> result;
    for (int index = 0; index + 1 < bounds.size(); ++index)
    {
        QTextLayout::FormatRange segment;
        segment.start = bounds.at(index);
        segment.length = bounds.at(index + 1) - segment.start;
        for (const QTextLayout::FormatRange &range : ranges)
        {
            if (range.start <= segment.start && range.start + range.length >= segment.start + segment.length)
                segment.format.merge(range.format);
        }
        if (!segment.format.isEmpty())
            result.append(segment);
    }
    return result;
}

OGMaterialMessageText::OGMaterialMessageText(QQuickItem *parent)
    : QQuickItem(parent)
    , m_linkColor(Qt::blue)
    , m_spoilersRevealed(false)
    , m_color(Qt::black)
    , m_lineHeight(20.0)
    , m_maximumWidth(0.0)
    , m_trailingWidth(0.0)
    , m_trailingHeight(0.0)
    , m_contentWidth(0.0)
    , m_lastLineWidth(0.0)
    , m_rightToLeft(false)
{
    setFlag(ItemHasContents, true);
    m_layout.setCacheEnabled(true);
}

QString OGMaterialMessageText::text() const
{
    return m_text;
}

void OGMaterialMessageText::setText(const QString &text)
{
    if (m_text == text)
        return;
    m_text = text;
    layoutText();
    Q_EMIT textChanged();
}

QVariantList OGMaterialMessageText::formats() const
{
    return m_formats;
}

void OGMaterialMessageText::setFormats(const QVariantList &formats)
{
    if (m_formats == formats)
        return;
    m_formats = formats;
    layoutText();
    Q_EMIT formatsChanged();
}

QColor OGMaterialMessageText::linkColor() const
{
    return m_linkColor;
}

void OGMaterialMessageText::setLinkColor(const QColor &linkColor)
{
    if (m_linkColor == linkColor)
        return;
    m_linkColor = linkColor;
    if (!m_formats.isEmpty())
        layoutText();
    Q_EMIT linkColorChanged();
}

bool OGMaterialMessageText::spoilersRevealed() const
{
    return m_spoilersRevealed;
}

void OGMaterialMessageText::setSpoilersRevealed(bool spoilersRevealed)
{
    if (m_spoilersRevealed == spoilersRevealed)
        return;
    m_spoilersRevealed = spoilersRevealed;
    if (!m_formats.isEmpty())
        layoutText();
    Q_EMIT spoilersRevealedChanged();
}

QColor OGMaterialMessageText::color() const
{
    return m_color;
}

void OGMaterialMessageText::setColor(const QColor &color)
{
    if (m_color == color)
        return;
    m_color = color;
    if (m_formats.isEmpty())
        update();
    else
        layoutText();
    Q_EMIT colorChanged();
}

QFont OGMaterialMessageText::font() const
{
    return m_font;
}

void OGMaterialMessageText::setFont(const QFont &font)
{
    if (m_font == font)
        return;
    m_font = font;
    layoutText();
    Q_EMIT fontChanged();
}

qreal OGMaterialMessageText::lineHeight() const
{
    return m_lineHeight;
}

void OGMaterialMessageText::setLineHeight(qreal lineHeight)
{
    if (m_lineHeight == lineHeight)
        return;
    m_lineHeight = lineHeight;
    layoutText();
    Q_EMIT lineHeightChanged();
}

qreal OGMaterialMessageText::maximumWidth() const
{
    return m_maximumWidth;
}

void OGMaterialMessageText::setMaximumWidth(qreal maximumWidth)
{
    if (m_maximumWidth == maximumWidth)
        return;
    m_maximumWidth = maximumWidth;
    layoutText();
    Q_EMIT maximumWidthChanged();
}

qreal OGMaterialMessageText::trailingWidth() const
{
    return m_trailingWidth;
}

void OGMaterialMessageText::setTrailingWidth(qreal trailingWidth)
{
    if (m_trailingWidth == trailingWidth)
        return;
    m_trailingWidth = trailingWidth;
    updateImplicitSize();
    Q_EMIT trailingWidthChanged();
}

qreal OGMaterialMessageText::trailingHeight() const
{
    return m_trailingHeight;
}

void OGMaterialMessageText::setTrailingHeight(qreal trailingHeight)
{
    if (m_trailingHeight == trailingHeight)
        return;
    m_trailingHeight = trailingHeight;
    updateImplicitSize();
    Q_EMIT trailingHeightChanged();
}

void OGMaterialMessageText::componentComplete()
{
    QQuickItem::componentComplete();
    layoutText();
}

void OGMaterialMessageText::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    if (m_rightToLeft && newGeometry.width() != oldGeometry.width())
    {
        alignLines();
        update();
    }
}

int OGMaterialMessageText::positionAt(qreal x, qreal y) const
{
    if (y < 0.0 || m_lineHeight <= 0.0)
        return -1;
    const int index = int(y / m_lineHeight);
    if (index >= m_layout.lineCount())
        return -1;
    const QTextLine line = m_layout.lineAt(index);
    const QRectF bounds = line.naturalTextRect();
    if (x < bounds.left() || x > bounds.right())
        return -1;
    return line.xToCursor(x, QTextLine::CursorOnCharacter);
}

QString OGMaterialMessageText::linkAt(qreal x, qreal y) const
{
    const int position = positionAt(x, y);
    if (position < 0)
        return QString();
    for (const QVariant &value : m_formats)
    {
        const QVariantMap format = value.toMap();
        const QString link = format.value(QStringLiteral("link")).toString();
        const int start = format.value(QStringLiteral("start")).toInt();
        if (!link.isEmpty() && position >= start && position < start + format.value(QStringLiteral("length")).toInt())
            return link;
    }
    return QString();
}

bool OGMaterialMessageText::hiddenSpoilerAt(qreal x, qreal y) const
{
    const int position = m_spoilersRevealed ? -1 : positionAt(x, y);
    if (position < 0)
        return false;
    for (const QVariant &value : m_formats)
    {
        const QVariantMap format = value.toMap();
        const int start = format.value(QStringLiteral("start")).toInt();
        if (format.value(QStringLiteral("style")).toString() == QLatin1String("spoiler") && position >= start && position < start + format.value(QStringLiteral("length")).toInt())
            return true;
    }
    return false;
}

QList<QTextLayout::FormatRange> OGMaterialMessageText::formatRanges() const
{
    QList<QTextLayout::FormatRange> ranges;
    QList<QTextLayout::FormatRange> spoilers;
    for (const QVariant &value : m_formats)
    {
        const QVariantMap format = value.toMap();
        const QString style = format.value(QStringLiteral("style")).toString();
        QTextLayout::FormatRange range;
        range.start = format.value(QStringLiteral("start")).toInt();
        range.length = format.value(QStringLiteral("length")).toInt();
        if (range.start < 0 || range.length <= 0 || range.start + range.length > m_text.size())
            continue;
        if (style == QLatin1String("bold"))
            range.format.setFontWeight(QFont::Bold);
        else if (style == QLatin1String("italic"))
            range.format.setFontItalic(true);
        else if (style == QLatin1String("underline"))
            range.format.setFontUnderline(true);
        else if (style == QLatin1String("strikethrough"))
            range.format.setFontStrikeOut(true);
        else if (style == QLatin1String("code"))
            range.format.setFontFamilies(QStringList{ QStringLiteral("Menlo"), QStringLiteral("Courier New"), QStringLiteral("Courier") });
        else if (style == QLatin1String("link"))
            range.format.setForeground(m_linkColor);
        else if (style == QLatin1String("spoiler") && !m_spoilersRevealed)
        {
            QColor cover = m_color;
            cover.setAlphaF(0.25f);
            range.format.setForeground(QColor(Qt::transparent));
            range.format.setBackground(cover);
            spoilers.append(range);
            continue;
        }
        else
            continue;
        ranges.append(range);
    }
    return OGMaterialDisjointRanges(ranges + spoilers);
}

void OGMaterialMessageText::layoutText()
{
    if (!isComponentComplete())
        return;

    QString text = m_text;
    text.replace(QLatin1Char('\n'), QChar::LineSeparator);
    m_rightToLeft = text.isRightToLeft();

    QTextOption option;
    option.setWrapMode(QTextOption::WrapAtWordBoundaryOrAnywhere);
    option.setAlignment(Qt::AlignLeft | Qt::AlignAbsolute);
    option.setTextDirection(m_rightToLeft ? Qt::RightToLeft : Qt::LeftToRight);
    m_layout.clearLayout();
    m_layout.setTextOption(option);
    m_layout.setFont(m_font);
    m_layout.setText(text);
    m_layout.setFormats(formatRanges());

    m_contentWidth = 0.0;
    m_lastLineWidth = 0.0;
    if (!text.isEmpty() && m_maximumWidth > 0.0)
    {
        const QFontMetricsF metrics(m_font);
        const qreal baseline = std::round((m_lineHeight - metrics.ascent() - metrics.descent()) / 2.0 + metrics.ascent());
        m_layout.beginLayout();
        for (QTextLine line = m_layout.createLine(); line.isValid(); line = m_layout.createLine())
        {
            line.setLineWidth(m_maximumWidth);
            line.setPosition(QPointF(0.0, line.lineNumber() * m_lineHeight + baseline - line.ascent()));
            m_lastLineWidth = std::ceil(line.naturalTextWidth());
            m_contentWidth = qMax(m_contentWidth, m_lastLineWidth);
        }
        m_layout.endLayout();
    }

    updateImplicitSize();
    alignLines();
    update();
}

void OGMaterialMessageText::alignLines()
{
    if (!m_rightToLeft)
        return;
    for (int index = 0; index < m_layout.lineCount(); ++index)
    {
        QTextLine line = m_layout.lineAt(index);
        line.setPosition(QPointF(qMax<qreal>(0.0, std::floor(width() - line.naturalTextWidth())), line.y()));
    }
}

void OGMaterialMessageText::updateImplicitSize()
{
    if (!isComponentComplete())
        return;
    const qreal textHeight = m_layout.lineCount() * m_lineHeight;
    const qreal inlineWidth = m_lastLineWidth + m_trailingWidth;
    if (m_trailingWidth <= 0.0)
        setImplicitSize(m_contentWidth, textHeight);
    else if (!m_rightToLeft && m_layout.lineCount() > 0 && inlineWidth <= m_maximumWidth)
        setImplicitSize(qMax(m_contentWidth, inlineWidth), textHeight);
    else
        setImplicitSize(qMax(m_contentWidth, m_trailingWidth), textHeight + m_trailingHeight);
}

QSGNode *OGMaterialMessageText::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *)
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
    node->addTextLayout(QPointF(), &m_layout);
    return node;
}
