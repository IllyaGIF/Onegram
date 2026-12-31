#pragma once

#include <QtCore/QHash>
#include <QtCore/QObject>
#include <QtCore/QStringList>
#include <QtCore/QVariantMap>
#include <QtQml/QQmlPropertyMap>
#include <QtQml/qqmlregistration.h>

#include "OGMaterialListModel.h"

class OGMaterialShell : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(MaterialShell)
    QML_UNCREATABLE("Created by the host application")
    Q_PROPERTY(QQmlPropertyMap *state READ state CONSTANT FINAL)
    Q_PROPERTY(OGMaterialListModel *dialogs READ dialogs CONSTANT FINAL)
    Q_PROPERTY(OGMaterialListModel *contacts READ contacts CONSTANT FINAL)
    Q_PROPERTY(bool moving READ isMoving WRITE setMoving NOTIFY movingChanged FINAL)

public:
    explicit OGMaterialShell(QObject *parent = nullptr);

    QQmlPropertyMap *state() const;
    OGMaterialListModel *dialogs() const;
    OGMaterialListModel *contacts() const;
    OGMaterialListModel *listNamed(const QString &name) const;
    void addList(const QString &name, const QStringList &roles);
    Q_INVOKABLE OGMaterialListModel *list(const QString &name) const;

    void setStateValue(const QString &key, const QVariant &value);

    bool isMoving() const;
    void setMoving(bool moving);

    Q_INVOKABLE void trigger(const QString &action, const QVariantMap &payload = QVariantMap());

Q_SIGNALS:
    void movingChanged(bool moving);
    void actionTriggered(const QString &action, const QVariantMap &payload);

private:
    QQmlPropertyMap *m_state;
    OGMaterialListModel *m_dialogs;
    OGMaterialListModel *m_contacts;
    QHash<QString, OGMaterialListModel *> m_lists;
    bool m_moving;
};
