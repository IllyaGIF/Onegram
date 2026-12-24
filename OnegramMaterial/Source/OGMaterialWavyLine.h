#pragma once

#include <QtGui/QColor>
#include <QtQuick/QQuickItem>

class OGMaterialWavyLine : public QQuickItem
{
    Q_OBJECT
    QML_NAMED_ELEMENT(WavyLine)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged FINAL)
    Q_PROPERTY(qreal strokeWidth READ strokeWidth WRITE setStrokeWidth NOTIFY strokeWidthChanged FINAL)
    Q_PROPERTY(qreal amplitude READ amplitude WRITE setAmplitude NOTIFY amplitudeChanged FINAL)
    Q_PROPERTY(qreal wavelength READ wavelength WRITE setWavelength NOTIFY wavelengthChanged FINAL)
    Q_PROPERTY(qreal phase READ phase WRITE setPhase NOTIFY phaseChanged FINAL)
    Q_PROPERTY(qreal step READ step WRITE setStep NOTIFY stepChanged FINAL)
    Q_PROPERTY(qreal startX READ startX WRITE setStartX NOTIFY startXChanged FINAL)
    Q_PROPERTY(qreal endX READ endX WRITE setEndX NOTIFY endXChanged FINAL)

public:
    explicit OGMaterialWavyLine(QQuickItem *parent = nullptr);

    QColor color() const;
    void setColor(const QColor &color);
    qreal strokeWidth() const;
    void setStrokeWidth(qreal strokeWidth);
    qreal amplitude() const;
    void setAmplitude(qreal amplitude);
    qreal wavelength() const;
    void setWavelength(qreal wavelength);
    qreal phase() const;
    void setPhase(qreal phase);
    qreal step() const;
    void setStep(qreal step);
    qreal startX() const;
    void setStartX(qreal startX);
    qreal endX() const;
    void setEndX(qreal endX);


Q_SIGNALS:
    void colorChanged();
    void strokeWidthChanged();
    void amplitudeChanged();
    void wavelengthChanged();
    void phaseChanged();
    void stepChanged();
    void startXChanged();
    void endXChanged();

protected:
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) override;

private:
    void setGeometryValue(qreal &field, qreal value, void (OGMaterialWavyLine::*signal)());

    QColor m_color;
    qreal m_strokeWidth;
    qreal m_amplitude;
    qreal m_wavelength;
    qreal m_phase;
    qreal m_step;
    qreal m_startX;
    qreal m_endX;
};
