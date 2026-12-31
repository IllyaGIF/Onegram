R"js((function (native, platform) {
"use strict";
const { window, Event, EventTarget, DOMMatrix, trustEvent, dispatch, eventInit, eventFields, installHandlers, interfaceObject, illegalInvocation,
    exception, setTimeout, clearTimeout, report, listenersOf, attached, now, screenAngle, activated, resolveAddress, clone, permissionsChanged } = platform;
const features = { geolocation: 0, accelerometer: 1, gyroscope: 2, magnetometer: 3, notifications: 4 };
const topics = { location: 0, motion: 1, notifications: 2 };
const permissionStates = ["prompt", "granted", "denied"];
const permissionOf = name => permissionStates[native.state(features[name])];
const permissionFor = names => {
    const states = names.map(permissionOf);
    return states.includes("denied") ? "denied" : states.includes("prompt") ? "prompt" : "granted";
};
const allows = names => names.every(name => native.allows(features[name]));
const decisions = new Set();
const awaitDecision = (names, topic) => new Promise(resolve => {
    const settled = () => {
        const state = permissionFor(names);
        if (state !== "prompt")
            resolve(state === "granted");
        return state !== "prompt";
    };
    if (settled())
        return;
    decisions.add(settled);
    native.ask(topic);
});
const invoke = (callback, value) => {
    try { callback.call(undefined, value); }
    catch (error) { report(error); }
};
const defineTag = (constructor, name) => Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: name });
const defineMembers = (target, members) => {
    for (const [name, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(members)))
        Object.defineProperty(target, name, Object.assign(descriptor, { enumerable: true, configurable: true }));
};
const defineHandlers = (prototype, names, check) => {
    installHandlers(prototype, names);
    for (const name of names) {
        const { get, set } = Object.getOwnPropertyDescriptor(prototype, "on" + name);
        defineMembers(prototype, {
            get ["on" + name]() { check(this); return get.call(this); },
            set ["on" + name](value) { check(this); set.call(this, value); },
        });
    }
};
const recordInterface = (name, fields) => {
    const constructor = interfaceObject(name);
    const records = new WeakMap();
    const read = receiver => {
        const record = records.get(receiver);
        if (!record)
            throw illegalInvocation();
        return record;
    };
    for (const field of fields)
        Object.defineProperty(constructor.prototype, field, Object.assign(
            Object.getOwnPropertyDescriptor({ get [field]() { return read(this)[field]; } }, field), { enumerable: true, configurable: true }));
    defineTag(constructor, name);
    return {
        constructor,
        read,
        create(values) {
            const instance = Object.create(constructor.prototype);
            records.set(instance, values);
            return instance;
        },
    };
};
const queue = action => { setTimeout(action, 0); };

const coordinateFields = ["accuracy", "latitude", "longitude", "altitude", "altitudeAccuracy", "heading", "speed"];
const Coordinates = recordInterface("GeolocationCoordinates", coordinateFields);
defineMembers(Coordinates.constructor.prototype, { toJSON() { return { ...Coordinates.read(this) }; } });
const Position = recordInterface("GeolocationPosition", ["coords", "timestamp"]);
defineMembers(Position.constructor.prototype, {
    toJSON() {
        const { coords, timestamp } = Position.read(this);
        return { coords: coords.toJSON(), timestamp };
    },
});
const PositionError = recordInterface("GeolocationPositionError", ["code", "message"]);
const positionErrors = { PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 };
for (const [name, value] of Object.entries(positionErrors)) {
    for (const target of [PositionError.constructor, PositionError.constructor.prototype])
        Object.defineProperty(target, name, { value, enumerable: true });
}
const errorMessages = {
    1: "User denied Geolocation",
    2: "The position could not be determined.",
    3: "Timeout expired",
};
const kNoTimeout = 0xFFFFFFFF;
const locationRequests = new Map();
let nextLocationRequest = 1;
let cachedPosition = null;
const updateLocationDemand = () => {
    let mode = 0;
    for (const request of locationRequests.values()) {
        if (request.running)
            mode = Math.max(mode, request.highAccuracy ? 2 : 1);
    }
    native.locate(mode);
};
const dropLocationRequest = request => {
    clearTimeout(request.timer);
    locationRequests.delete(request.id);
    updateLocationDemand();
};
const failLocation = (request, code) => {
    if (!locationRequests.has(request.id))
        return;
    clearTimeout(request.timer);
    request.timer = 0;
    if (!request.watch || code === positionErrors.PERMISSION_DENIED)
        dropLocationRequest(request);
    if (request.failure)
        invoke(request.failure, PositionError.create({ code, message: errorMessages[code] }));
};
const deliverPosition = (request, position) => {
    if (!locationRequests.has(request.id))
        return;
    clearTimeout(request.timer);
    request.timer = 0;
    if (!request.watch)
        dropLocationRequest(request);
    invoke(request.success, position);
};
const acquireLocation = request => {
    if (!locationRequests.has(request.id) || request.running)
        return;
    if (!native.active()) {
        request.suspended = true;
        return;
    }
    request.suspended = false;
    const reusable = cachedPosition && request.maximumAge > 0 && Date.now() - cachedPosition.position.timestamp <= request.maximumAge
        && (cachedPosition.highAccuracy || !request.highAccuracy);
    if (reusable) {
        if (request.watch) {
            request.running = true;
            updateLocationDemand();
        }
        deliverPosition(request, cachedPosition.position);
        return;
    }
    request.running = request.watch || request.timeout > 0;
    if (request.timeout === 0) {
        failLocation(request, positionErrors.TIMEOUT);
        if (locationRequests.has(request.id))
            updateLocationDemand();
        return;
    }
    if (request.timeout < kNoTimeout)
        request.timer = setTimeout(() => failLocation(request, positionErrors.TIMEOUT), request.timeout);
    updateLocationDemand();
};
const beginLocation = request => {
    if (!locationRequests.has(request.id))
        return;
    if (!allows(["geolocation"])) {
        failLocation(request, positionErrors.PERMISSION_DENIED);
        return;
    }
    awaitDecision(["geolocation"], topics.location).then(granted => {
        if (granted)
            acquireLocation(request);
        else
            failLocation(request, positionErrors.PERMISSION_DENIED);
    });
};
const receiveLocation = (status, latitude, longitude, accuracy, altitude, altitudeAccuracy, heading, speed, timestamp) => {
    const requests = [...locationRequests.values()].filter(request => request.running);
    if (status !== 0) {
        for (const request of requests)
            failLocation(request, status === 1 ? positionErrors.PERMISSION_DENIED : positionErrors.POSITION_UNAVAILABLE);
        return;
    }
    const highAccuracy = requests.some(request => request.highAccuracy);
    const values = { accuracy, latitude, longitude, altitude, altitudeAccuracy: altitude === null ? null : altitudeAccuracy,
        heading: speed ? heading : null, speed };
    const position = Position.create({ coords: Coordinates.create(values), timestamp });
    cachedPosition = { position, highAccuracy };
    for (const request of requests)
        deliverPosition(request, position);
};
const clampedMilliseconds = (value, fallback) => {
    if (value === undefined)
        return fallback;
    value = Number(value);
    return value > 0 ? Math.min(kNoTimeout, Math.round(value)) : 0;
};
const Geolocation = interfaceObject("Geolocation");
defineTag(Geolocation, "Geolocation");
const geolocation = Object.create(Geolocation.prototype);
const requestLocation = (operation, receiver, watch, args) => {
    if (receiver !== geolocation)
        throw illegalInvocation();
    const prefix = `Failed to execute '${operation}' on 'Geolocation': `;
    if (!args.length)
        throw new TypeError(prefix + "1 argument required, but only 0 present.");
    const [success, failure = null, options] = args;
    if (typeof success !== "function")
        throw new TypeError(prefix + "parameter 1 is not of type 'Function'.");
    if (failure !== null && typeof failure !== "function")
        throw new TypeError(prefix + "parameter 2 is not of type 'Function'.");
    if (options !== undefined && options !== null && typeof options !== "object" && typeof options !== "function")
        throw new TypeError(prefix + "The provided value is not of type 'PositionOptions'.");
    const request = {
        id: 0, watch, success, failure, timer: 0, running: false, suspended: false,
        highAccuracy: !!options?.enableHighAccuracy,
        maximumAge: clampedMilliseconds(options?.maximumAge, 0),
        timeout: clampedMilliseconds(options?.timeout, kNoTimeout),
    };
    if (!attached()) {
        if (failure)
            Promise.resolve().then(() => invoke(failure, PositionError.create({ code: positionErrors.POSITION_UNAVAILABLE, message: errorMessages[2] })));
        return 0;
    }
    request.id = nextLocationRequest++;
    locationRequests.set(request.id, request);
    queue(() => beginLocation(request));
    return request.id;
};
defineMembers(Geolocation.prototype, {
    getCurrentPosition(successCallback) { requestLocation("getCurrentPosition", this, false, arguments); },
    watchPosition(successCallback) { return requestLocation("watchPosition", this, true, arguments); },
    clearWatch(watchId) {
        if (this !== geolocation)
            throw illegalInvocation();
        if (!arguments.length)
            throw new TypeError("Failed to execute 'clearWatch' on 'Geolocation': 1 argument required, but only 0 present.");
        const request = locationRequests.get(watchId | 0);
        if (request?.watch)
            dropLocationRequest(request);
    },
});
)js"
