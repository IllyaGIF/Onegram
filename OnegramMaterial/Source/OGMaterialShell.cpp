#include "OGMaterialShell.h"
#include "OGMaterialListModel.h"

#include <QtGui/QColor>
#include <QtQml/QQmlEngine>

static QStringList OGMaterialDialogRoles()
{
    return {
        QStringLiteral("key"),
        QStringLiteral("peerId"),
        QStringLiteral("kind"),
        QStringLiteral("title"),
        QStringLiteral("preview"),
        QStringLiteral("author"),
        QStringLiteral("date"),
        QStringLiteral("unread"),
        QStringLiteral("mentions"),
        QStringLiteral("unreadMark"),
        QStringLiteral("muted"),
        QStringLiteral("pinned"),
        QStringLiteral("verified"),
        QStringLiteral("delivery"),
        QStringLiteral("avatar"),
        QStringLiteral("initials"),
        QStringLiteral("colorIndex"),
        QStringLiteral("online"),
        QStringLiteral("typing"),
        QStringLiteral("draft"),
        QStringLiteral("secret")
    };
}

static QStringList OGMaterialContactRoles()
{
    return {
        QStringLiteral("key"),
        QStringLiteral("userId"),
        QStringLiteral("title"),
        QStringLiteral("status"),
        QStringLiteral("online"),
        QStringLiteral("avatar"),
        QStringLiteral("initials"),
        QStringLiteral("colorIndex"),
        QStringLiteral("section")
    };
}

OGMaterialShell::OGMaterialShell(QObject *parent)
    : QObject(parent)
    , m_state(new QQmlPropertyMap(this))
    , m_dialogs(new OGMaterialListModel(QStringLiteral("key"), OGMaterialDialogRoles(), this))
    , m_contacts(new OGMaterialListModel(QStringLiteral("key"), OGMaterialContactRoles(), this))
    , m_moving(false)
{
    m_state->insert(QStringLiteral("theme"), QVariantMap());
    m_state->insert(QStringLiteral("seedColor"), QVariant());
    m_state->insert(QStringLiteral("dark"), false);
    m_state->insert(QStringLiteral("active"), false);
    m_state->insert(QStringLiteral("avatarRotation"), false);
    m_state->insert(QStringLiteral("insetTop"), 0.0);
    m_state->insert(QStringLiteral("insetBottom"), 0.0);
    m_state->insert(QStringLiteral("insetLeft"), 0.0);
    m_state->insert(QStringLiteral("insetRight"), 0.0);
    m_state->insert(QStringLiteral("strings"), QVariantMap());
    m_state->insert(QStringLiteral("account"), QVariantMap());
    m_state->insert(QStringLiteral("profileMusic"), QString());
    m_state->insert(QStringLiteral("connectionTitle"), QString());
    m_state->insert(QStringLiteral("sessionReview"), QVariantMap());
    m_state->insert(QStringLiteral("folders"), QVariantList());
    m_state->insert(QStringLiteral("selectedFolder"), 0);
    m_state->insert(QStringLiteral("unreadOnly"), false);
    m_state->insert(QStringLiteral("settings"), QVariantList());
    m_state->insert(QStringLiteral("currentTab"), 0);
    m_state->insert(QStringLiteral("dialogsLoading"), true);
    m_state->insert(QStringLiteral("contactsLoading"), true);
    m_state->insert(QStringLiteral("searching"), false);
    m_state->insert(QStringLiteral("archiveShown"), false);
    m_state->insert(QStringLiteral("unreadCount"), 0);
    addList(QStringLiteral("search"), OGMaterialDialogRoles() + QStringList(QStringLiteral("section")));
}

QQmlPropertyMap *OGMaterialShell::state() const
{
    return m_state;
}

OGMaterialListModel *OGMaterialShell::dialogs() const
{
    return m_dialogs;
}

OGMaterialListModel *OGMaterialShell::contacts() const
{
    return m_contacts;
}

OGMaterialListModel *OGMaterialShell::listNamed(const QString &name) const
{
    if (name == QLatin1String("dialogs"))
        return m_dialogs;
    if (name == QLatin1String("contacts"))
        return m_contacts;
    return m_lists.value(name, nullptr);
}

void OGMaterialShell::addList(const QString &name, const QStringList &roles)
{
    if (name.isEmpty() || roles.isEmpty() || listNamed(name) != nullptr)
        return;
    QStringList modelRoles = roles;
    if (!modelRoles.contains(QStringLiteral("key")))
        modelRoles.prepend(QStringLiteral("key"));
    OGMaterialListModel *model = new OGMaterialListModel(QStringLiteral("key"), modelRoles, this);
    QQmlEngine::setObjectOwnership(model, QQmlEngine::CppOwnership);
    m_lists.insert(name, model);
}

OGMaterialListModel *OGMaterialShell::list(const QString &name) const
{
    return listNamed(name);
}

void OGMaterialShell::setStateValue(const QString &key, const QVariant &value)
{
    if (m_state->value(key) != value)
        m_state->insert(key, value);
}

bool OGMaterialShell::isMoving() const
{
    return m_moving;
}

void OGMaterialShell::setMoving(bool moving)
{
    if (m_moving == moving)
        return;
    m_moving = moving;
    Q_EMIT movingChanged(moving);
}

void OGMaterialShell::trigger(const QString &action, const QVariantMap &payload)
{
    if (action == QLatin1String("selectTab"))
        setStateValue(QStringLiteral("currentTab"), payload.value(QStringLiteral("index")).toInt());
    Q_EMIT actionTriggered(action, payload);
}
