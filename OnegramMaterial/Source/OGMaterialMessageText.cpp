#include "OGMaterialMessageText.h"

#include <QtGui/QFontMetricsF>
#include <QtGui/QTextOption>
#include <QtQuick/QQuickWindow>
#include <QtQuick/QSGTextNode>

#include <cmath>

OGMaterialMessageText::OGMaterialMessageText(QQuickItem *parent)
    : QQuickItem(parent)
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

QColor OGMaterialMessageText::color() const
{
    return m_color;
}

void OGMaterialMessageText::setColor(const QColor &color)
{
    if (m_color == color)
        return;
    m_color = color;
    update();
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
