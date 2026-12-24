#pragma once

#include <QtCore/QObject>
#include <QtCore/QUrl>
#include <QtQml/qqmlregistration.h>

class OGMaterialImages : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(MaterialImages)
    QML_SINGLETON

public:
    explicit OGMaterialImages(QObject *parent = nullptr);

    Q_INVOKABLE QUrl avatar(const QString &uri) const;
    Q_INVOKABLE QUrl photo(const QString &uri, int topLeft, int topRight, int bottomRight, int bottomLeft) const;
};
