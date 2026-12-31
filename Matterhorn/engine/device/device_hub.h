#pragma once

#include "device/permission_store.h"

namespace mh::device {

enum class PermissionTopic : u8 { Location, Motion, Notifications };

FeatureMask topicFeatures(PermissionTopic topic);

enum class LocationMode : u8 { Off, Coarse, Precise };

enum class LocationStatus : u8 { Found, Denied, Unavailable };

struct LocationReport {
    LocationStatus status { LocationStatus::Unavailable };
    double latitude { 0 };
    double longitude { 0 };
    double accuracy { 0 };
    double altitude { __builtin_nan("") };
    double altitudeAccuracy { __builtin_nan("") };
    double heading { __builtin_nan("") };
    double speed { __builtin_nan("") };
    double epochMilliseconds { 0 };
};

enum class SensorKind : u8 {
    Accelerometer,
    LinearAcceleration,
    Gravity,
    Gyroscope,
    Magnetometer,
    RelativeOrientation,
    AbsoluteOrientation,
};

inline constexpr u32 kSensorCount = 7;
inline constexpr float kMaximumSensorFrequency = 60;

struct SensorDemand {
    float frequencies[kSensorCount] {};

    bool isEmpty() const
    {
        for (const float frequency : frequencies) {
            if (frequency > 0)
                return false;
        }
        return true;
    }
    bool operator==(const SensorDemand&) const = default;
};

struct SensorReport {
    u8 supported { 0 };
    u8 present { 0 };
    u64 microseconds { 0 };
    double values[kSensorCount][4] {};

    static constexpr u8 bit(SensorKind kind) { return static_cast<u8>(1u << static_cast<u32>(kind)); }
    bool has(SensorKind kind) const { return present & bit(kind); }
    void set(SensorKind kind, double x, double y, double z, double w = 0)
    {
        double* const target = values[static_cast<u32>(kind)];
        target[0] = x;
        target[1] = y;
        target[2] = z;
        target[3] = w;
        present |= bit(kind);
    }
    void addMissing(const SensorReport& earlier)
    {
        for (u32 index = 0; index < kSensorCount; ++index) {
            const SensorKind kind = static_cast<SensorKind>(index);
            if (earlier.has(kind) && !has(kind))
                set(kind, earlier.values[index][0], earlier.values[index][1], earlier.values[index][2], earlier.values[index][3]);
        }
        microseconds = max(microseconds, earlier.microseconds);
    }
};

struct NotificationContent {
    u32 id { 0 };
    u32 tab { 0 };
    bool silent { false };
    bool persistent { false };
    Vector<char> origin;
    Vector<char> address;
    Vector<char> title;
    Vector<char> body;
    Vector<char> tag;
};

enum class NotificationEvent : u8 { Shown, Clicked, Closed, Failed };

struct Request {
    enum class Type : u8 { AskPermission, CancelPermission, Location, Sensors, ShowNotification, CloseNotification };

    Type type { Type::Location };
    u32 id { 0 };
    PermissionTopic topic { PermissionTopic::Location };
    Vector<char> origin;
    LocationMode location { LocationMode::Off };
    SensorDemand sensors;
    NotificationContent notification;
};

struct Report {
    enum class Type : u8 { Permission, Location, Sensors, Notification };

    Type type { Type::Location };
    u32 id { 0 };
    bool granted { false };
    LocationReport location;
    SensorReport sensors;
    NotificationEvent event { NotificationEvent::Shown };
};

class Platform {
public:
    virtual void deviceRequest(Request&& request) = 0;

protected:
    ~Platform() = default;
};

class Client {
public:
    virtual void permissionsChanged() = 0;
    virtual void locationReported(const LocationReport& report) = 0;
    virtual void sensorsReported(const SensorReport& report) = 0;
    virtual void notificationReported(u32 id, NotificationEvent event) = 0;

protected:
    ~Client() = default;
};

class Hub {
public:
    explicit Hub(Platform& platform)
        : m_platform(platform)
    {
    }

    Hub(const Hub&) = delete;
    Hub& operator=(const Hub&) = delete;

    void add(Client& client, PermissionStore& store, StringView origin);
    void remove(Client& client);
    void setActive(Client& client, bool active);
    void ask(Client& client, PermissionTopic topic);
    void demandLocation(Client& client, LocationMode mode);
    void demandSensors(Client& client, const SensorDemand& demand);
    u32 showNotification(Client& client, NotificationContent&& content);
    void closeNotification(u32 id);

    void setPermission(PermissionStore& store, StringView origin, FeatureMask features, PermissionState state);
    void clearPermissions(PermissionStore& store);
    void report(const Report& report);

private:
    struct Member {
        Client* client { nullptr };
        PermissionStore* store { nullptr };
        Vector<char> origin;
        bool active { false };
        u8 topics { 0 };
        LocationMode location { LocationMode::Off };
        SensorDemand sensors;

        bool belongsTo(const PermissionStore& other, StringView name) const { return store == &other && StringView(origin.data(), origin.size()) == name; }
    };

    struct Question {
        u32 id;
        PermissionStore* store;
        Vector<char> origin;
        PermissionTopic topic;
    };

    struct ShownNotification {
        u32 id;
        Client* client;
        Vector<char> origin;
        Vector<char> tag;
    };

    Member* find(const Client& client);
    template <typename Callback> void forEachClient(Callback callback);
    void updateQuestions();
    void updateLocation();
    void updateSensors(bool announce);
    void permissionsChanged();
    void answer(u32 id, bool granted);

    Platform& m_platform;
    Vector<Member> m_members;
    Vector<Question> m_questions;
    Vector<ShownNotification> m_notifications;
    LocationMode m_location { LocationMode::Off };
    SensorDemand m_sensors;
    LocationReport m_lastLocation;
    bool m_located { false };
    u32 m_lastId { 0 };
};

struct Access {
    Hub* hub { nullptr };
    PermissionStore* permissions { nullptr };
    u32 tab { 0 };
};

}
