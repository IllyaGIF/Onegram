#pragma once

#include <QtCore/QObject>
#include <QtCore/QVariantMap>
#include <QtQml/qqmlregistration.h>

class OGMaterialTheme : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(MaterialTheme)
    QML_SINGLETON

public:
    explicit OGMaterialTheme(QObject *parent = nullptr);

    Q_INVOKABLE static QVariantMap roles(const QVariantMap &theme);
};
