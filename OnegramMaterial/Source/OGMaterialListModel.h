#pragma once

#include <QtCore/QAbstractListModel>
#include <QtCore/QHash>
#include <QtCore/QList>
#include <QtCore/QStringList>
#include <QtCore/QVariantMap>
#include <QtQml/qqmlregistration.h>

class OGMaterialListModel : public QAbstractListModel
{
    Q_OBJECT
    QML_NAMED_ELEMENT(MaterialListModel)
    QML_UNCREATABLE("Created by the host application")
    Q_PROPERTY(int count READ count NOTIFY countChanged FINAL)

public:
    OGMaterialListModel(const QString &keyRole, const QStringList &roles, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const;
    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE int indexOfKey(const QString &key) const;

    void setRows(const QVariantList &rows);

Q_SIGNALS:
    void countChanged();

private:
    QString keyOf(const QVariantMap &row) const;
    int indexOfKeyFrom(const QString &key, int from) const;
    QList<int> changedRoles(const QVariantMap &previous, const QVariantMap &next) const;

    QString m_keyRole;
    QStringList m_roles;
    QHash<int, QByteArray> m_roleNames;
    QList<QVariantMap> m_rows;
};
