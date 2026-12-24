#include "OGMaterialPlayerCovers.h"

#include <QtCore/QHash>
#include <QtCore/QMutex>
#include <QtCore/QMutexLocker>

namespace {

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
    if (size != nullptr)
        *size = image.size();
    if (!image.isNull() && requestedSize.isValid() && (requestedSize.width() < image.width() || requestedSize.height() < image.height()))
        image = image.scaled(requestedSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    return image;
}
