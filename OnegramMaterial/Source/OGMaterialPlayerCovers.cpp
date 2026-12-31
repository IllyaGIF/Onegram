#include "OGMaterialPlayerCovers.h"

#include <QtCore/QHash>
#include <QtCore/QMutex>
#include <QtCore/QMutexLocker>

#include <vector>

namespace {

const int OGMaterialPlayerBackdropSide = 48;
const int OGMaterialPlayerBackdropRadius = 4;
const int OGMaterialPlayerBackdropPasses = 3;

void OGMaterialPlayerBlurLine(QRgb *pixels, int count, int stride, std::vector<QRgb> &line)
{
    line.resize(size_t(count));
    for (int index = 0; index < count; ++index)
        line[size_t(index)] = pixels[index * stride];

    const int window = OGMaterialPlayerBackdropRadius * 2 + 1;
    for (int index = 0; index < count; ++index) {
        int red = 0;
        int green = 0;
        int blue = 0;
        for (int offset = -OGMaterialPlayerBackdropRadius; offset <= OGMaterialPlayerBackdropRadius; ++offset) {
            QRgb pixel = line[size_t(qBound(0, index + offset, count - 1))];
            red += qRed(pixel);
            green += qGreen(pixel);
            blue += qBlue(pixel);
        }
        pixels[index * stride] = qRgb(red / window, green / window, blue / window);
    }
}

QImage OGMaterialPlayerBackdrop(const QImage &image)
{
    QImage backdrop = image.scaled(OGMaterialPlayerBackdropSide, OGMaterialPlayerBackdropSide, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    QRgb *pixels = reinterpret_cast<QRgb *>(backdrop.bits());
    const int stride = int(backdrop.bytesPerLine() / qsizetype(sizeof(QRgb)));
    std::vector<QRgb> line;
    for (int pass = 0; pass < OGMaterialPlayerBackdropPasses; ++pass) {
        for (int row = 0; row < backdrop.height(); ++row)
            OGMaterialPlayerBlurLine(pixels + row * stride, backdrop.width(), 1, line);
        for (int column = 0; column < backdrop.width(); ++column)
            OGMaterialPlayerBlurLine(pixels + column, backdrop.height(), stride, line);
    }
    return backdrop;
}

struct OGMaterialPlayerCoverStore
{
    QMutex mutex;
    QHash<QString, QImage> images;
    quint64 revision = 0;
};

OGMaterialPlayerCoverStore &OGMaterialPlayerCoverStoreInstance()
{
    static OGMaterialPlayerCoverStore store;
    return store;
}

}

const QString &OGMaterialPlayerCovers::providerName()
{
    static const QString name = QStringLiteral("onegramplayer");
    return name;
}

QString OGMaterialPlayerCovers::publish(const QString &owner, const QImage &image)
{
    OGMaterialPlayerCoverStore &store = OGMaterialPlayerCoverStoreInstance();
    QMutexLocker locker(&store.mutex);
    store.images.insert(owner, image);
    ++store.revision;
    return QStringLiteral("image://%1/%2/%3").arg(providerName(), owner).arg(store.revision);
}

void OGMaterialPlayerCovers::withdraw(const QString &owner)
{
    OGMaterialPlayerCoverStore &store = OGMaterialPlayerCoverStoreInstance();
    QMutexLocker locker(&store.mutex);
    store.images.remove(owner);
}

OGMaterialPlayerCovers::OGMaterialPlayerCovers()
    : QQuickImageProvider(QQuickImageProvider::Image)
{
}

QImage OGMaterialPlayerCovers::requestImage(const QString &identifier, QSize *size, const QSize &requestedSize)
{
    QString owner = identifier.section(QLatin1Char('/'), 0, 0);
    QImage image;
    {
        OGMaterialPlayerCoverStore &store = OGMaterialPlayerCoverStoreInstance();
        QMutexLocker locker(&store.mutex);
        image = store.images.value(owner);
    }
    if (!image.isNull() && identifier.section(QLatin1Char('/'), 2, 2) == QLatin1String("backdrop"))
        image = OGMaterialPlayerBackdrop(image);
    if (size != nullptr)
        *size = image.size();
    if (!image.isNull() && requestedSize.isValid() && (requestedSize.width() < image.width() || requestedSize.height() < image.height()))
        image = image.scaled(requestedSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    return image;
}
