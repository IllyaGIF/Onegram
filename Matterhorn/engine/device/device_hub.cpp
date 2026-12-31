#include "device/device_hub.h"

namespace mh::device {

namespace {

constexpr PermissionTopic kTopics[] = { PermissionTopic::Location, PermissionTopic::Motion, PermissionTopic::Notifications };

constexpr usize kMaximumNotifications = 50;

constexpr u8 topicBit(PermissionTopic topic) { return static_cast<u8>(1u << static_cast<u32>(topic)); }

StringView view(const Vector<char>& text) { return StringView(text.data(), text.size()); }

bool isSettled(const PermissionStore& store, StringView origin, PermissionTopic topic)
{
    const FeatureMask features = topicFeatures(topic);
    for (u32 index = 0; index < kFeatureCount; ++index) {
        const Feature feature = static_cast<Feature>(index);
        if (features & maskOf(feature) && store.state(origin, feature) == PermissionState::Prompt)
            return false;
    }
    return true;
}

}

FeatureMask topicFeatures(PermissionTopic topic)
{
    switch (topic) {
    case PermissionTopic::Location:
        return maskOf(Feature::Geolocation);
    case PermissionTopic::Motion:
        return kMotionFeatures;
    case PermissionTopic::Notifications:
        return maskOf(Feature::Notifications);
    }
    return 0;
}

Hub::Member* Hub::find(const Client& client)
{
    for (Member& member : m_members) {
        if (member.client == &client)
            return &member;
    }
    return nullptr;
}

template <typename Callback> void Hub::forEachClient(Callback callback)
{
    Vector<Client*> clients;
    for (const Member& member : m_members)
        clients.push(member.client);
    for (Client* client : clients) {
        if (Member* member = find(*client))
            callback(*member);
    }
}

void Hub::add(Client& client, PermissionStore& store, StringView origin)
{
    Member member;
    member.client = &client;
    member.store = &store;
    member.origin.append(origin.data(), origin.length());
    m_members.push(move(member));
}

void Hub::remove(Client& client)
{
    for (usize index = 0; index < m_members.size(); ++index) {
        if (m_members[index].client == &client) {
            m_members.remove(index);
            break;
        }
    }
    for (usize index = m_notifications.size(); index; --index) {
        if (m_notifications[index - 1].client == &client)
            m_notifications.remove(index - 1);
    }
    updateQuestions();
    updateLocation();
    updateSensors(false);
}

void Hub::setActive(Client& client, bool active)
{
    Member* member = find(client);
    if (!member || member->active == active)
        return;
    member->active = active;
    updateQuestions();
    updateLocation();
    updateSensors(active && !member->sensors.isEmpty());
    if (active && m_located && member->location != LocationMode::Off)
        client.locationReported(LocationReport(m_lastLocation));
}

void Hub::ask(Client& client, PermissionTopic topic)
{
    Member* member = find(client);
    if (!member || isSettled(*member->store, view(member->origin), topic))
        return;
    member->topics |= topicBit(topic);
    updateQuestions();
}

void Hub::updateQuestions()
{
    const auto isWanted = [&](const PermissionStore& store, StringView origin, PermissionTopic topic) {
        for (const Member& member : m_members) {
            if (member.active && member.topics & topicBit(topic) && member.belongsTo(store, origin))
                return true;
        }
        return false;
    };
    for (usize index = m_questions.size(); index; --index) {
        const Question& question = m_questions[index - 1];
        if (isWanted(*question.store, view(question.origin), question.topic))
            continue;
        Request request;
        request.type = Request::Type::CancelPermission;
        request.id = question.id;
        m_questions.remove(index - 1);
        m_platform.deviceRequest(move(request));
    }
    for (const Member& member : m_members) {
        if (!member.active)
            continue;
        for (const PermissionTopic topic : kTopics) {
            if (!(member.topics & topicBit(topic)))
                continue;
            bool asked = false;
            for (const Question& question : m_questions)
                asked |= question.topic == topic && member.belongsTo(*question.store, view(question.origin));
            if (asked)
                continue;
            Request request;
            request.type = Request::Type::AskPermission;
            request.id = ++m_lastId;
            request.topic = topic;
            request.origin.append(member.origin.data(), member.origin.size());
            Question question { request.id, member.store, {}, topic };
            question.origin.append(member.origin.data(), member.origin.size());
            m_questions.push(move(question));
            m_platform.deviceRequest(move(request));
        }
    }
}

void Hub::answer(u32 id, bool granted)
{
    for (usize index = 0; index < m_questions.size(); ++index) {
        if (m_questions[index].id != id)
            continue;
        const Question question = move(m_questions[index]);
        m_questions.remove(index);
        FeatureMask unanswered = 0;
        for (u32 feature = 0; feature < kFeatureCount; ++feature) {
            const FeatureMask bit = maskOf(static_cast<Feature>(feature));
            if (topicFeatures(question.topic) & bit && question.store->state(view(question.origin), static_cast<Feature>(feature)) == PermissionState::Prompt)
                unanswered |= bit;
        }
        setPermission(*question.store, view(question.origin), unanswered, granted ? PermissionState::Granted : PermissionState::Denied);
        return;
    }
}

void Hub::setPermission(PermissionStore& store, StringView origin, FeatureMask features, PermissionState state)
{
    store.set(origin, features, state);
    permissionsChanged();
}

void Hub::clearPermissions(PermissionStore& store)
{
    store.clear();
    permissionsChanged();
}

void Hub::permissionsChanged()
{
    for (Member& member : m_members) {
        for (const PermissionTopic topic : kTopics) {
            if (isSettled(*member.store, view(member.origin), topic))
                member.topics &= static_cast<u8>(~topicBit(topic));
        }
    }
    updateQuestions();
    updateLocation();
    updateSensors(false);
    forEachClient([](Member& member) { member.client->permissionsChanged(); });
}

void Hub::demandLocation(Client& client, LocationMode mode)
{
    Member* member = find(client);
    if (!member || member->location == mode)
        return;
    const bool starts = member->location == LocationMode::Off;
    member->location = mode;
    const bool located = m_located;
    updateLocation();
    if (starts && located && m_located && member->active)
        client.locationReported(LocationReport(m_lastLocation));
}

void Hub::updateLocation()
{
    LocationMode mode = LocationMode::Off;
    for (const Member& member : m_members) {
        if (member.active && member.location > mode && member.store->state(view(member.origin), Feature::Geolocation) == PermissionState::Granted)
            mode = member.location;
    }
    if (mode == m_location)
        return;
    if (mode == LocationMode::Off || mode > m_location)
        m_located = false;
    m_location = mode;
    Request request;
    request.type = Request::Type::Location;
    request.location = mode;
    m_platform.deviceRequest(move(request));
}

void Hub::demandSensors(Client& client, const SensorDemand& demand)
{
    Member* member = find(client);
    if (!member || (member->sensors == demand && demand.isEmpty()))
        return;
    member->sensors = demand;
    updateSensors(!demand.isEmpty());
}

void Hub::updateSensors(bool announce)
{
    SensorDemand demand;
    for (const Member& member : m_members) {
        if (!member.active)
            continue;
        for (u32 index = 0; index < kSensorCount; ++index) {
            if (member.sensors.frequencies[index] > demand.frequencies[index])
                demand.frequencies[index] = member.sensors.frequencies[index];
        }
    }
    if (demand == m_sensors && (!announce || demand.isEmpty()))
        return;
    m_sensors = demand;
    Request request;
    request.type = Request::Type::Sensors;
    request.sensors = demand;
    m_platform.deviceRequest(move(request));
}

u32 Hub::showNotification(Client& client, NotificationContent&& content)
{
    const u32 id = ++m_lastId;
    content.id = id;
    const StringView tag = view(content.tag);
    for (const ShownNotification& shown : m_notifications) {
        if (!tag.isEmpty() && view(shown.tag) == tag && view(shown.origin) == view(content.origin))
            closeNotification(shown.id);
    }
    if (m_notifications.size() >= kMaximumNotifications)
        closeNotification(m_notifications.first().id);
    ShownNotification shown { id, &client, {}, {} };
    shown.origin.append(content.origin.data(), content.origin.size());
    shown.tag.append(tag.data(), tag.length());
    m_notifications.push(move(shown));
    Request request;
    request.type = Request::Type::ShowNotification;
    request.id = id;
    request.notification = move(content);
    m_platform.deviceRequest(move(request));
    return id;
}

void Hub::closeNotification(u32 id)
{
    Request request;
    request.type = Request::Type::CloseNotification;
    request.id = id;
    m_platform.deviceRequest(move(request));
}

void Hub::report(const Report& report)
{
    switch (report.type) {
    case Report::Type::Permission:
        answer(report.id, report.granted);
        break;
    case Report::Type::Location:
        if (m_location == LocationMode::Off)
            break;
        m_located = report.location.status == LocationStatus::Found;
        if (m_located)
            m_lastLocation = report.location;
        forEachClient([&](Member& member) {
            if (member.active && member.location != LocationMode::Off)
                member.client->locationReported(report.location);
        });
        break;
    case Report::Type::Sensors:
        forEachClient([&](Member& member) {
            if (member.active && !member.sensors.isEmpty())
                member.client->sensorsReported(report.sensors);
        });
        break;
    case Report::Type::Notification:
        for (usize index = 0; index < m_notifications.size(); ++index) {
            const ShownNotification& shown = m_notifications[index];
            if (shown.id != report.id)
                continue;
            Client& client = *shown.client;
            if (report.event == NotificationEvent::Closed || report.event == NotificationEvent::Failed)
                m_notifications.remove(index);
            client.notificationReported(report.id, report.event);
            break;
        }
        break;
    }
}

}
