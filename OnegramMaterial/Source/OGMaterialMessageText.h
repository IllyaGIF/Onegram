#pragma once

#include <QtGui/QColor>
#include <QtGui/QFont>
#include <QtGui/QTextLayout>
#include <QtQuick/QQuickItem>

class OGMaterialMessageText : public QQuickItem
{
    Q_OBJECT
    QML_NAMED_ELEMENT(MessageText)
    Q_PROPERTY(QString text READ text WRITE setText NOTIFY textChanged FINAL)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged FINAL)
    Q_PROPERTY(QFont font READ font WRITE setFont NOTIFY fontChanged FINAL)
    Q_PROPERTY(qreal lineHeight READ lineHeight WRITE setLineHeight NOTIFY lineHeightChanged FINAL)
    Q_PROPERTY(qreal maximumWidth READ maximumWidth WRITE setMaximumWidth NOTIFY maximumWidthChanged FINAL)
    Q_PROPERTY(qreal trailingWidth READ trailingWidth WRITE setTrailingWidth NOTIFY trailingWidthChanged FINAL)
    Q_PROPERTY(qreal trailingHeight READ trailingHeight WRITE setTrailingHeight NOTIFY trailingHeightChanged FINAL)

public:
    explicit OGMaterialMessageText(QQuickItem *parent = nullptr);

    QString text() const;
    void setText(const QString &text);
    QColor color() const;
    void setColor(const QColor &color);
    QFont font() const;
    void setFont(const QFont &font);
    qreal lineHeight() const;
    void setLineHeight(qreal lineHeight);
    qreal maximumWidth() const;
    void setMaximumWidth(qreal maximumWidth);
    qreal trailingWidth() const;
    void setTrailingWidth(qreal trailingWidth);
    qreal trailingHeight() const;
    void setTrailingHeight(qreal trailingHeight);

Q_SIGNALS:
    void textChanged();
    void colorChanged();
    void fontChanged();
    void lineHeightChanged();
    void maximumWidthChanged();
    void trailingWidthChanged();
    void trailingHeightChanged();

protected:
    void componentComplete() override;
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) override;

private:
    void layoutText();
    void alignLines();
    void updateImplicitSize();

    QString m_text;
    QColor m_color;
    QFont m_font;
    QTextLayout m_layout;
    qreal m_lineHeight;
    qreal m_maximumWidth;
    qreal m_trailingWidth;
    qreal m_trailingHeight;
    qreal m_contentWidth;
    qreal m_lastLineWidth;
    bool m_rightToLeft;
};
