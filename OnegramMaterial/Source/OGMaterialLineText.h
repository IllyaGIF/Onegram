#pragma once

#include <QtGui/QColor>
#include <QtGui/QFont>
#include <QtGui/QTextLayout>
#include <QtQuick/QQuickItem>

class OGMaterialLineText : public QQuickItem
{
    Q_OBJECT
    QML_NAMED_ELEMENT(LineText)
    Q_PROPERTY(QString prefix READ prefix WRITE setPrefix NOTIFY prefixChanged FINAL)
    Q_PROPERTY(QString text READ text WRITE setText NOTIFY textChanged FINAL)
    Q_PROPERTY(QColor prefixColor READ prefixColor WRITE setPrefixColor NOTIFY prefixColorChanged FINAL)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged FINAL)
    Q_PROPERTY(QFont font READ font WRITE setFont NOTIFY fontChanged FINAL)
    Q_PROPERTY(qreal contentWidth READ contentWidth NOTIFY contentWidthChanged FINAL)
    Q_PROPERTY(bool truncated READ truncated NOTIFY truncatedChanged FINAL)

public:
    explicit OGMaterialLineText(QQuickItem *parent = nullptr);

    QString prefix() const;
    void setPrefix(const QString &prefix);
    QString text() const;
    void setText(const QString &text);
    QColor prefixColor() const;
    void setPrefixColor(const QColor &prefixColor);
    QColor color() const;
    void setColor(const QColor &color);
    QFont font() const;
    void setFont(const QFont &font);
    qreal contentWidth() const;
    bool truncated() const;

Q_SIGNALS:
    void prefixChanged();
    void textChanged();
    void prefixColorChanged();
    void colorChanged();
    void fontChanged();
    void contentWidthChanged();
    void truncatedChanged();

protected:
    void componentComplete() override;
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    void updatePolish() override;
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) override;

private:
    void invalidateLayout();
    void updateFontMetrics();
    QString visibleString(bool *shortened) const;

    QString m_prefix;
    QString m_text;
    QColor m_prefixColor;
    QColor m_color;
    QFont m_font;
    QTextLayout m_layout;
    QTextLayout m_ellipsis;
    qreal m_ascent;
    qreal m_textHeight;
    qreal m_ellipsisWidth;
    qreal m_narrowestCharacter;
    qreal m_lineWidth;
    qreal m_contentWidth;
    bool m_layoutValid;
    bool m_truncated;
    bool m_rightToLeft;
};
