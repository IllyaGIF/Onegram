#pragma once

#include <QtQuick/QQuickImageProvider>

class OGMaterialPlayerCovers : public QQuickImageProvider
{
public:
    static const QString &providerName();

    static QString publish(const QString &owner, const QImage &image);
    static void withdraw(const QString &owner);

    OGMaterialPlayerCovers();

    QImage requestImage(const QString &identifier, QSize *size, const QSize &requestedSize) override;
};
