R"js(
const receivePermissions = () => {
    for (const settled of decisions) {
        if (settled())
            decisions.delete(settled);
    }
    for (const request of [...locationRequests.values()]) {
        if (permissionOf("geolocation") === "denied" && request.running)
            failLocation(request, positionErrors.PERMISSION_DENIED);
        else if (request.suspended)
            acquireLocation(request);
    }
    refreshSensorAccess();
    permissionsChanged();
};
const receive = (event, ...values) => {
    switch (event) {
    case 0:
        receivePermissions();
        break;
    case 1:
        receiveLocation(...values);
        break;
    case 2:
        receiveSensors(...values);
        break;
    case 3:
        receiveNotification(...values);
        break;
    }
};

return {
    receive,
    permissionOf,
    geolocation,
    listenersChanged,
    interfaces: {
        Geolocation,
        GeolocationCoordinates: Coordinates.constructor,
        GeolocationPosition: Position.constructor,
        GeolocationPositionError: PositionError.constructor,
        DeviceMotionEvent,
        DeviceMotionEventAcceleration: motionInterfaces.acceleration.constructor,
        DeviceMotionEventRotationRate: motionInterfaces.rotation.constructor,
        DeviceOrientationEvent,
        ...sensorInterfaces,
        Notification,
    },
};
})
)js"
