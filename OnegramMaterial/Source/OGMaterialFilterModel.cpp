#include "OGMaterialFilterModel.h"

OGMaterialFilterModel::OGMaterialFilterModel(QObject *parent)
    : QSortFilterProxyModel(parent)
{
}

QString OGMaterialFilterModel::query() const
{
    return m_query;
}

void OGMaterialFilterModel::setQuery(const QString &query)
{
    if (m_query == query)
        return;
    m_query = query;
    invalidateFilter();
    Q_EMIT queryChanged();
}

bool OGMaterialFilterModel::filterAcceptsRow(int row, const QModelIndex &parent) const
{
    if (m_query.isEmpty())
        return false;
    const QAbstractItemModel *source = sourceModel();
    const int titleRole = source->roleNames().key(QByteArrayLiteral("title"), -1);
    return source->index(row, 0, parent).data(titleRole).toString().contains(m_query, Qt::CaseInsensitive);
}
