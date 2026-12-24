#include "OGMaterialWavyLine.h"

#include <QtQuick/QQuickWindow>
#include <QtQuick/QSGGeometryNode>
#include <QtQuick/QSGVertexColorMaterial>

#include <cmath>

static const qreal OGMaterialWavyLineTau = 6.283185307179586;

OGMaterialWavyLine::OGMaterialWavyLine(QQuickItem *parent)
    : QQuickItem(parent)
    , m_color(Qt::black)
    , m_strokeWidth(4.0)
    , m_amplitude(0.0)
    , m_wavelength(34.0)
    , m_phase(0.0)
    , m_step(2.0)
    , m_startX(0.0)
    , m_endX(0.0)
{
    setFlag(ItemHasContents, true);
}

QColor OGMaterialWavyLine::color() const
{
    return m_color;
}

void OGMaterialWavyLine::setColor(const QColor &color)
{
    if (m_color == color)
        return;
    m_color = color;
    update();
    Q_EMIT colorChanged();
}

void OGMaterialWavyLine::setGeometryValue(qreal &field, qreal value, void (OGMaterialWavyLine::*signal)())
{
    if (qFuzzyCompare(field + 1.0, value + 1.0))
        return;
    field = value;
    update();
    Q_EMIT (this->*signal)();
}

qreal OGMaterialWavyLine::strokeWidth() const { return m_strokeWidth; }
void OGMaterialWavyLine::setStrokeWidth(qreal value) { setGeometryValue(m_strokeWidth, value, &OGMaterialWavyLine::strokeWidthChanged); }
qreal OGMaterialWavyLine::amplitude() const { return m_amplitude; }
void OGMaterialWavyLine::setAmplitude(qreal value) { setGeometryValue(m_amplitude, value, &OGMaterialWavyLine::amplitudeChanged); }
qreal OGMaterialWavyLine::wavelength() const { return m_wavelength; }
void OGMaterialWavyLine::setWavelength(qreal value) { setGeometryValue(m_wavelength, qMax<qreal>(1.0, value), &OGMaterialWavyLine::wavelengthChanged); }
qreal OGMaterialWavyLine::phase() const { return m_phase; }
void OGMaterialWavyLine::setPhase(qreal value) { setGeometryValue(m_phase, value, &OGMaterialWavyLine::phaseChanged); }
qreal OGMaterialWavyLine::step() const { return m_step; }
void OGMaterialWavyLine::setStep(qreal value) { setGeometryValue(m_step, qMax<qreal>(0.5, value), &OGMaterialWavyLine::stepChanged); }
qreal OGMaterialWavyLine::startX() const { return m_startX; }
void OGMaterialWavyLine::setStartX(qreal value) { setGeometryValue(m_startX, value, &OGMaterialWavyLine::startXChanged); }
qreal OGMaterialWavyLine::endX() const { return m_endX; }
void OGMaterialWavyLine::setEndX(qreal value) { setGeometryValue(m_endX, value, &OGMaterialWavyLine::endXChanged); }

QSGNode *OGMaterialWavyLine::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *)
{
    QSGGeometryNode *node = static_cast<QSGGeometryNode *>(oldNode);
    if (node == nullptr) {
        node = new QSGGeometryNode();
        QSGGeometry *geometry = new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(), 0, 0, QSGGeometry::UnsignedShortType);
        geometry->setDrawingMode(QSGGeometry::DrawTriangles);
        node->setGeometry(geometry);
        node->setFlag(QSGNode::OwnsGeometry);
        node->setMaterial(new QSGVertexColorMaterial());
        node->setFlag(QSGNode::OwnsMaterial);
    }

    QSGGeometry *geometry = node->geometry();
    qreal length = m_endX - m_startX;
    if (length <= 0.0 || m_strokeWidth <= 0.0 || m_color.alpha() == 0) {
        geometry->allocate(0, 0);
        node->markDirty(QSGNode::DirtyGeometry);
        return node;
    }

    int segments = qMin(16000, qMax(1, int(std::ceil(length / m_step))));
    int samples = segments + 1;
    geometry->allocate(samples * 4, segments * 18);

    qreal devicePixelRatio = window() != nullptr ? window()->effectiveDevicePixelRatio() : 1.0;
    qreal fringe = 1.0 / devicePixelRatio;
    qreal halfCore = qMax<qreal>(0.0, m_strokeWidth / 2.0 - fringe / 2.0);
    qreal halfOuter = halfCore + fringe;
    qreal centerY = height() / 2.0;
    qreal frequency = OGMaterialWavyLineTau / m_wavelength;

    QColor premultiplied = m_color.toRgb();
    uchar alpha = uchar(premultiplied.alpha());
    uchar red = uchar(premultiplied.red() * alpha / 255);
    uchar green = uchar(premultiplied.green() * alpha / 255);
    uchar blue = uchar(premultiplied.blue() * alpha / 255);

    QSGGeometry::ColoredPoint2D *vertices = geometry->vertexDataAsColoredPoint2D();
    for (int index = 0; index < samples; ++index) {
        qreal x = index == segments ? m_endX : m_startX + index * m_step;
        qreal angle = frequency * x + m_phase;
        qreal y = centerY + m_amplitude * std::sin(angle);
        qreal slope = m_amplitude * frequency * std::cos(angle);
        qreal norm = std::sqrt(1.0 + slope * slope);
        qreal normalX = -slope / norm;
        qreal normalY = 1.0 / norm;
        QSGGeometry::ColoredPoint2D *sample = vertices + index * 4;
        sample[0].set(float(x - normalX * halfOuter), float(y - normalY * halfOuter), 0, 0, 0, 0);
        sample[1].set(float(x - normalX * halfCore), float(y - normalY * halfCore), red, green, blue, alpha);
        sample[2].set(float(x + normalX * halfCore), float(y + normalY * halfCore), red, green, blue, alpha);
        sample[3].set(float(x + normalX * halfOuter), float(y + normalY * halfOuter), 0, 0, 0, 0);
    }

    quint16 *indices = geometry->indexDataAsUShort();
    for (int segment = 0; segment < segments; ++segment) {
        quint16 left = quint16(segment * 4);
        quint16 right = quint16(left + 4);
        for (quint16 band = 0; band < 3; ++band) {
            quint16 *quad = indices + segment * 18 + band * 6;
            quad[0] = quint16(left + band);
            quad[1] = quint16(right + band);
            quad[2] = quint16(left + band + 1);
            quad[3] = quint16(left + band + 1);
            quad[4] = quint16(right + band);
            quad[5] = quint16(right + band + 1);
        }
    }

    node->markDirty(QSGNode::DirtyGeometry);
    return node;
}
