#pragma once

#include "device/device_hub.h"
#include "js/js.h"
#include "net/event_loop.h"

namespace mh::device {

class BindingHost {
public:
    virtual Access deviceAccess() = 0;
    virtual net::EventLoop& deviceLoop() = 0;
    virtual FeatureMask deviceFeatures() const = 0;
    virtual void deviceOrigin(Vector<char>& output) const = 0;
    virtual StringView deviceAddress() const = 0;
    virtual bool deviceActive() const = 0;
    virtual bool deviceFocused() const = 0;
    virtual bool deviceIsPrivate() const = 0;
    virtual double deviceTime(u64 microseconds) const = 0;
    virtual void deviceActivated() = 0;
    virtual void deviceCall(js::Value function, int count, js::Value* arguments) = 0;

protected:
    ~BindingHost() = default;
};

class Binding final : private Client {
public:
    using Resolver = Binding* (*)(js::Context* context);

    static Binding* create(js::Context* context, BindingHost& host, Resolver resolver);
    static void destroy(Binding* binding);

    js::Value createLibrary(js::Value platform);
    void activityChanged();

private:
    enum class Operation : u8 { Allows, State, Ask, Active, Focused, Locate, Sense, Notify, Dismiss };

    enum class Event : u8 { Changed, Location, Sensors, Notification };

    static Resolver s_resolver;
    static constexpr int kMaximumArguments = 34;
    static constexpr const char* kOperationNames[] = { "allows", "state", "ask", "active", "focused", "locate", "sense", "notify", "dismiss" };

    template <typename T, typename... Arguments> friend T* mh::constructAt(void*, Arguments&&...);
    template <typename T> friend void mh::destroyAt(T*);

    Binding(js::Context* context, BindingHost& host, Resolver resolver);
    ~Binding();

    static js::Value nativeCall(js::Context* context, js::Value self, int count, js::Value* arguments, int operation);
    js::Value perform(Operation operation, int count, js::Value* arguments);
    js::Value notify(int count, js::Value* arguments);
    PermissionState state(Feature feature) const;
    void applySensors();
    void deliver(Event event, int count, js::Value* arguments);
    static void deliverHeldLocation(void* self);

    void permissionsChanged() override;
    void locationReported(const LocationReport& report) override;
    void sensorsReported(const SensorReport& report) override;
    void notificationReported(u32 id, NotificationEvent event) override;

    js::Context* m_context;
    BindingHost& m_host;
    Access m_access;
    Vector<char> m_origin;
    js::Global m_receiver;
    SensorDemand m_sensors;
    LocationReport m_heldLocation;
    net::TimerId m_locationTimer;
    bool m_locating { false };
};

}
