#include "OGMaterialImages.h"

OGMaterialImages::OGMaterialImages(QObject *parent)
    : QObject(parent)
{
}

QUrl OGMaterialImages::avatar(const QString &uri) const
{
    if (uri.isEmpty())
        return QUrl();
    return QUrl(QStringLiteral("image://onegram/avatar/") + QString::fromLatin1(uri.toUtf8().toBase64()));
}

QUrl OGMaterialImages::photo(const QString &uri, int topLeft, int topRight, int bottomRight, int bottomLeft) const
{
    if (uri.isEmpty())
        return QUrl();
    return QUrl(QStringLiteral("image://onegram/photo-%1-%2-%3-%4/").arg(topLeft).arg(topRight).arg(bottomRight).arg(bottomLeft)
                + QString::fromLatin1(uri.toUtf8().toBase64()));
}
