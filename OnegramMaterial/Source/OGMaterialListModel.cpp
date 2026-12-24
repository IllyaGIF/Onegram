#include "OGMaterialListModel.h"

#include <QtCore/QSet>

#include <utility>

OGMaterialListModel::OGMaterialListModel(const QString &keyRole, const QStringList &roles, QObject *parent)
    : QAbstractListModel(parent)
    , m_keyRole(keyRole)
    , m_roles(roles)
{
    if (!m_roles.contains(m_keyRole))
        m_roles.prepend(m_keyRole);
    for (int i = 0; i < m_roles.size(); ++i)
        m_roleNames.insert(Qt::UserRole + 1 + i, m_roles.at(i).toUtf8());
}

int OGMaterialListModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant OGMaterialListModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_rows.size())
        return QVariant();
    const int roleIndex = role - Qt::UserRole - 1;
    if (roleIndex < 0 || roleIndex >= m_roles.size())
        return QVariant();
    return m_rows.at(index.row()).value(m_roles.at(roleIndex));
}

QHash<int, QByteArray> OGMaterialListModel::roleNames() const
{
    return m_roleNames;
}

int OGMaterialListModel::count() const
{
    return int(m_rows.size());
}

QVariantMap OGMaterialListModel::get(int row) const
{
    if (row < 0 || row >= m_rows.size())
        return QVariantMap();
    return m_rows.at(row);
}

int OGMaterialListModel::indexOfKey(const QString &key) const
{
    return indexOfKeyFrom(key, 0);
}

QString OGMaterialListModel::keyOf(const QVariantMap &row) const
{
    return row.value(m_keyRole).toString();
}

int OGMaterialListModel::indexOfKeyFrom(const QString &key, int from) const
{
    for (int i = qMax(0, from); i < m_rows.size(); ++i)
    {
        if (keyOf(m_rows.at(i)) == key)
            return i;
    }
    return -1;
}

QList<int> OGMaterialListModel::changedRoles(const QVariantMap &previous, const QVariantMap &next) const
{
    QList<int> roles;
    for (int i = 0; i < m_roles.size(); ++i)
    {
        const QString &name = m_roles.at(i);
        if (previous.value(name) != next.value(name))
            roles.append(Qt::UserRole + 1 + i);
    }
    return roles;
}

void OGMaterialListModel::setRows(const QVariantList &rows)
{
    QList<QVariantMap> next;
    next.reserve(rows.size());
    QSet<QString> seenKeys;
    for (const QVariant &value : rows)
    {
        QVariantMap row = value.toMap();
        QString key = keyOf(row);
        if (key.isEmpty() || seenKeys.contains(key))
            continue;
        seenKeys.insert(key);
        next.append(row);
    }

    const int previousCount = int(m_rows.size());

    for (int last = previousCount - 1; last >= 0; --last)
    {
        if (seenKeys.contains(keyOf(m_rows.at(last))))
            continue;
        int first = last;
        while (first > 0 && !seenKeys.contains(keyOf(m_rows.at(first - 1))))
            --first;
        beginRemoveRows(QModelIndex(), first, last);
        m_rows.erase(m_rows.begin() + first, m_rows.begin() + last + 1);
        endRemoveRows();
        last = first;
    }

    QSet<QString> remainingKeys;
    remainingKeys.reserve(m_rows.size());
    for (const QVariantMap &row : std::as_const(m_rows))
        remainingKeys.insert(keyOf(row));

    for (int i = 0; i < next.size(); ++i)
    {
        const QVariantMap &target = next.at(i);
        const QString key = keyOf(target);

        if (i >= m_rows.size() || keyOf(m_rows.at(i)) != key)
        {
            if (!remainingKeys.contains(key))
            {
                int last = i;
                while (last + 1 < next.size() && !remainingKeys.contains(keyOf(next.at(last + 1))))
                    ++last;
                beginInsertRows(QModelIndex(), i, last);
                for (int row = i; row <= last; ++row)
                    m_rows.insert(row, next.at(row));
                endInsertRows();
                i = last;
                continue;
            }
            const int existing = indexOfKeyFrom(key, i + 1);
            beginMoveRows(QModelIndex(), existing, existing, QModelIndex(), i);
            m_rows.move(existing, i);
            endMoveRows();
        }

        const QList<int> roles = changedRoles(m_rows.at(i), target);
        if (!roles.isEmpty())
        {
            m_rows[i] = target;
            const QModelIndex changed = index(i);
            Q_EMIT dataChanged(changed, changed, roles);
        }
    }

    if (previousCount != m_rows.size())
        Q_EMIT countChanged();
}
