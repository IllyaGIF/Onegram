#include "device/device_binding.h"

#include "base/memory.h"

namespace mh::device {

namespace {

const char kLibrary[] =
#include "device/device_prelude.inc"
#include "device/motion_prelude.inc"
#include "device/sensor_prelude.inc"
#include "device/notification_prelude.inc"
#include "device/library_prelude.inc"
    ;

constexpr FeatureMask kSensorFeatures[kSensorCount] = {
    maskOf(Feature::Accelerometer),
    maskOf(Feature::Accelerometer),
    maskOf(Feature::Accelerometer),
    maskOf(Feature::Gyroscope),
    maskOf(Feature::Magnetometer),
    maskOf(Feature::Accelerometer) | maskOf(Feature::Gyroscope),
    kMotionFeatures,
};

js::Value optionalNumber(js::Context* context, double value)
{
    return __builtin_isnan(value) ? js::kNull : js::newFloat64(context, value);
}

}

Binding::Resolver Binding::s_resolver { nullptr };

Binding* Binding::create(js::Context* context, BindingHost& host, Resolver resolver)
{
    return constructAt<Binding>(memory::allocate(Pool::Script, sizeof(Binding)), context, host, resolver);
}

void Binding::destroy(Binding* binding)
{
    destroyAt(binding);
    memory::deallocate(Pool::Script, binding, sizeof(Binding));
}

Binding::Binding(js::Context* context, BindingHost& host, Resolver resolver)
    : m_context(context)
    , m_host(host)
    , m_access(host.deviceAccess())
{
    s_resolver = resolver;
    host.deviceOrigin(m_origin);
    if (!m_access.hub)
        return;
    m_access.hub->add(*this, *m_access.permissions, StringView(m_origin.data(), m_origin.size()));
    m_access.hub->setActive(*this, host.deviceActive());
}

Binding::~Binding()
{
    m_host.deviceLoop().cancel(m_locationTimer);
    if (m_access.hub)
        m_access.hub->remove(*this);
}

void Binding::activityChanged()
{
    if (!m_access.hub)
        return;
    m_access.hub->setActive(*this, m_host.deviceActive());
    permissionsChanged();
}

PermissionState Binding::state(Feature feature) const
{
    if (!m_access.hub || !(m_host.deviceFeatures() & maskOf(feature)))
        return PermissionState::Denied;
    return m_access.permissions->state(StringView(m_origin.data(), m_origin.size()), feature);
}

js::Value Binding::createLibrary(js::Value platform)
{
    js::Value install = js::evaluate(m_context, kLibrary, sizeof(kLibrary) - 1, "matterhorn:device", true);
    if (js::isException(install))
        return install;
    js::Value native = js::newObject(m_context);
    for (int index = 0; index < static_cast<int>(sizeof(kOperationNames) / sizeof(kOperationNames[0])); ++index)
        js::setProperty(m_context, native, kOperationNames[index], js::newFunctionMagic(m_context, &nativeCall, kOperationNames[index], 0, index));
    js::Value arguments[] { native, platform };
    js::Value library = js::call(m_context, install, js::kUndefined, 2, arguments);
    if (!js::isException(library))
        m_receiver = js::property(m_context, library, "receive");
    return library;
}

js::Value Binding::nativeCall(js::Context* context, js::Value, int count, js::Value* arguments, int operation)
{
    Binding* const binding = s_resolver(context);
    return binding ? binding->perform(static_cast<Operation>(operation), count, arguments) : js::kUndefined;
}

js::Value Binding::perform(Operation operation, int count, js::Value* arguments)
{
    if (operation == Operation::Active)
        return js::newBool(m_context, m_host.deviceActive());
    if (operation == Operation::Focused)
        return js::newBool(m_context, m_host.deviceFocused());
    if (operation == Operation::Notify)
        return notify(count, arguments);
    double numbers[kSensorCount] {};
    for (int index = 0; index < count && index < static_cast<int>(kSensorCount); ++index) {
        if (js::toFloat64(m_context, &numbers[index], arguments[index]) < 0)
            return js::kException;
    }
    if (m_access.hub && (operation == Operation::Ask || operation == Operation::Locate || operation == Operation::Sense))
        m_access.hub->setActive(*this, m_host.deviceActive());
    const u32 choice = numbers[0] >= 0 && numbers[0] < 4294967296.0 ? static_cast<u32>(numbers[0]) : 0;
    switch (operation) {
    case Operation::Allows:
        return js::newBool(m_context, choice < kFeatureCount && m_host.deviceFeatures() & maskOf(static_cast<Feature>(choice)));
    case Operation::State:
        return js::newUint32(m_context, static_cast<u32>(choice < kFeatureCount ? state(static_cast<Feature>(choice)) : PermissionState::Denied));
    case Operation::Ask:
        if (m_access.hub && choice <= static_cast<u32>(PermissionTopic::Notifications))
            m_access.hub->ask(*this, static_cast<PermissionTopic>(choice));
        break;
    case Operation::Locate:
        if (!m_access.hub || choice > static_cast<u32>(LocationMode::Precise))
            break;
        m_locating = true;
        m_access.hub->demandLocation(*this, m_host.deviceFeatures() & maskOf(Feature::Geolocation) ? static_cast<LocationMode>(choice) : LocationMode::Off);
        m_locating = false;
        break;
    case Operation::Sense:
        for (u32 index = 0; index < kSensorCount; ++index) {
            const float frequency = static_cast<float>(numbers[index]);
            m_sensors.frequencies[index] = frequency > 0 ? frequency < kMaximumSensorFrequency ? frequency : kMaximumSensorFrequency : 0;
        }
        applySensors();
        break;
    case Operation::Dismiss:
        if (m_access.hub)
            m_access.hub->closeNotification(choice);
        break;
    case Operation::Active:
    case Operation::Focused:
    case Operation::Notify:
        break;
    }
    return js::kUndefined;
}

js::Value Binding::notify(int count, js::Value* arguments)
{
    if (!m_access.hub || count < 5 || state(Feature::Notifications) != PermissionState::Granted)
        return js::newUint32(m_context, 0);
    NotificationContent content;
    if (!js::appendText(m_context, arguments[0], content.title) || !js::appendText(m_context, arguments[1], content.body)
        || !js::appendText(m_context, arguments[2], content.tag))
        return js::kException;
    content.silent = js::toBool(m_context, arguments[3]) > 0;
    content.persistent = js::toBool(m_context, arguments[4]) > 0;
    content.tab = m_access.tab;
    content.origin.append(m_origin.data(), m_origin.size());
    if (!m_host.deviceIsPrivate()) {
        const StringView address = m_host.deviceAddress();
        content.address.append(address.data(), address.length());
    }
    return js::newUint32(m_context, m_access.hub->showNotification(*this, move(content)));
}

void Binding::applySensors()
{
    if (!m_access.hub)
        return;
    SensorDemand demand;
    for (u32 index = 0; index < kSensorCount; ++index) {
        bool granted = m_sensors.frequencies[index] > 0;
        for (u32 feature = 0; feature < kFeatureCount && granted; ++feature)
            granted = !(kSensorFeatures[index] & maskOf(static_cast<Feature>(feature))) || state(static_cast<Feature>(feature)) == PermissionState::Granted;
        if (granted)
            demand.frequencies[index] = m_sensors.frequencies[index];
    }
    m_access.hub->demandSensors(*this, demand);
}

void Binding::deliver(Event event, int count, js::Value* arguments)
{
    js::Value receiver = m_receiver;
    if (!js::isFunction(m_context, receiver))
        return;
    arguments[0] = js::newUint32(m_context, static_cast<u32>(event));
    m_host.deviceCall(receiver, count, arguments);
}

void Binding::permissionsChanged()
{
    js::Scope scope(m_context);
    applySensors();
    js::Value arguments[1];
    deliver(Event::Changed, 1, arguments);
}

void Binding::deliverHeldLocation(void* self)
{
    Binding& binding = *static_cast<Binding*>(self);
    binding.m_locationTimer = {};
    binding.locationReported(LocationReport(binding.m_heldLocation));
}

void Binding::locationReported(const LocationReport& report)
{
    if (m_locating || m_locationTimer.isValid()) {
        m_heldLocation = report;
        if (!m_locationTimer.isValid())
            m_locationTimer = m_host.deviceLoop().schedule(0, &deliverHeldLocation, this);
        return;
    }
    js::Scope scope(m_context);
    js::Value arguments[] { js::kUndefined, js::newUint32(m_context, static_cast<u32>(report.status)),
        js::newFloat64(m_context, report.latitude), js::newFloat64(m_context, report.longitude), js::newFloat64(m_context, report.accuracy),
        optionalNumber(m_context, report.altitude), optionalNumber(m_context, report.altitudeAccuracy),
        optionalNumber(m_context, report.heading), optionalNumber(m_context, report.speed), js::newFloat64(m_context, report.epochMilliseconds) };
    deliver(Event::Location, sizeof(arguments) / sizeof(arguments[0]), arguments);
}

void Binding::sensorsReported(const SensorReport& report)
{
    js::Scope scope(m_context);
    js::Value arguments[kMaximumArguments];
    int count = 1;
    arguments[count++] = js::newUint32(m_context, report.supported);
    arguments[count++] = js::newUint32(m_context, report.present);
    arguments[count++] = js::newFloat64(m_context, m_host.deviceTime(report.microseconds));
    for (const auto& reading : report.values) {
        for (const double value : reading)
            arguments[count++] = js::newFloat64(m_context, value);
    }
    deliver(Event::Sensors, count, arguments);
}

void Binding::notificationReported(u32 id, NotificationEvent event)
{
    js::Scope scope(m_context);
    if (event == NotificationEvent::Clicked)
        m_host.deviceActivated();
    js::Value arguments[] { js::kUndefined, js::newUint32(m_context, id), js::newUint32(m_context, static_cast<u32>(event)) };
    deliver(Event::Notification, 3, arguments);
}

}
