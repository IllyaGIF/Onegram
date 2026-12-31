R"js(
let deviceLibrary = null;
const observedPermissions = new Set();
const notifyPermissions = () => {
    for (const reference of observedPermissions) {
        const status = reference.deref();
        if (!status) {
            observedPermissions.delete(reference);
            continue;
        }
        const state = permissionStatusState.get(status);
        const current = deviceLibrary.permissionOf(state.name);
        if (state.state === current)
            continue;
        state.state = current;
        dispatch(status, trustEvent(new Event("change")));
    }
};
const loadDevices = () => deviceLibrary ??= mh.deviceLibrary({
    window: global, Event, EventTarget, DOMMatrix, trustEvent, dispatch, eventInit, eventFields, installHandlers, interfaceObject, illegalInvocation,
    exception: domException, setTimeout, clearTimeout, report: reportError,
    listenersOf: type => listeners.get(global)?.get(type),
    attached: mh.broadcastActive,
    now: mh.now,
    screenAngle: () => screenOrientation.angle,
    activated: mh.userActivated,
    resolveAddress,
    clone: value => cloneStructured(value),
    permissionsChanged: notifyPermissions,
});
const devicePermissions = new Set(["geolocation", "accelerometer", "gyroscope", "magnetometer", "notifications"]);
const queryDevicePermission = name => {
    const status = platformInstance(PermissionStatus);
    permissionStatusState.set(status, { name, state: loadDevices().permissionOf(name), handler: null });
    observedPermissions.add(new WeakRef(status));
    return status;
};
definePlatformMembers(Navigator.prototype, { get geolocation() { platformReceiver(this); return loadDevices().geolocation; } });
const createDeviceEvent = name => windowSecureContext ? new (loadDevices().interfaces[name])("") : null;
const deviceInterfaces = ["Geolocation", "GeolocationPositionError", "Notification", ...(windowSecureContext ? ["GeolocationCoordinates", "GeolocationPosition",
    "DeviceMotionEvent", "DeviceMotionEventAcceleration", "DeviceMotionEventRotationRate", "DeviceOrientationEvent",
    "Sensor", "SensorErrorEvent", "Accelerometer", "LinearAccelerationSensor", "GravitySensor", "Gyroscope", "Magnetometer",
    "OrientationSensor", "AbsoluteOrientationSensor", "RelativeOrientationSensor"] : [])];
)js"
