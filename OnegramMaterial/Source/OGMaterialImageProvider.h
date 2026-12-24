#pragma once

#include <QtQuick/QQuickAsyncImageProvider>

class OGMaterialImageProvider : public QQuickAsyncImageProvider
{
public:
    QQuickImageResponse *requestImageResponse(const QString &identifier, const QSize &requestedSize) override;
};
