R"js(
const kAccelerometer = 0, kLinearAcceleration = 1, kGravity = 2, kGyroscope = 3, kMagnetometer = 4, kRelativeOrientation = 5, kAbsoluteOrientation = 6;
const kSensorCount = 7;
const kSensorRate = 60;
const kEventInterval = 16;
const latestReadings = new Array(kSensorCount).fill(null);
const sensorConsumers = [];
let supportedSensors = null;
let askedFrequencies = new Array(kSensorCount).fill(0);
const isSupported = kind => !!(supportedSensors & (1 << kind));
const nearest = (value, step) => Math.round(value / step) / Math.round(1 / step);
const degrees = 180 / Math.PI;
const updateSensors = announce => {
    const frequencies = new Array(kSensorCount).fill(0);
    for (const consumer of sensorConsumers)
        consumer.demand((kind, frequency) => { frequencies[kind] = Math.max(frequencies[kind], frequency); });
    const changed = frequencies.some((frequency, kind) => frequency !== askedFrequencies[kind]);
    frequencies.forEach((frequency, kind) => {
        if (!frequency)
            latestReadings[kind] = null;
    });
    if (!changed && !announce)
        return;
    if (frequencies.some((frequency, kind) => frequency && !askedFrequencies[kind]))
        supportedSensors = null;
    askedFrequencies = frequencies;
    native.sense(...frequencies);
};

const finite = name => value => {
    if (value === undefined || value === null)
        return null;
    value = Number(value);
    if (!Number.isFinite(value))
        throw new TypeError(`Failed to construct '${name}': The provided double value is non-finite.`);
    return value;
};
const eventOptions = (name, count, options) => {
    if (!count)
        throw new TypeError(`Failed to construct '${name}': 1 argument required, but only 0 present.`);
    if (options !== undefined && options !== null && typeof options !== "object" && typeof options !== "function")
        throw new TypeError(`Failed to construct '${name}': The provided value is not of type '${name}Init'.`);
    return options ?? {};
};
const motionInterfaces = {
    acceleration: recordInterface("DeviceMotionEventAcceleration", ["x", "y", "z"]),
    rotation: recordInterface("DeviceMotionEventRotationRate", ["alpha", "beta", "gamma"]),
};
const motionPart = (part, fields, value) => {
    if (value === undefined)
        return null;
    if (value !== null && typeof value !== "object" && typeof value !== "function")
        throw new TypeError("Failed to construct 'DeviceMotionEvent': The provided value is not of type 'DeviceMotionEventInit'.");
    const convert = finite("DeviceMotionEvent");
    return part.create(Object.fromEntries(fields.map(field => [field, convert(value?.[field])])));
};
class DeviceMotionEvent extends Event {
    constructor(type, eventInitDict = {}) {
        const options = eventOptions("DeviceMotionEvent", arguments.length, eventInitDict);
        super(type, options);
        const interval = options.interval === undefined ? 0 : finite("DeviceMotionEvent")(options.interval) ?? 0;
        eventInit(this, {
            acceleration: motionPart(motionInterfaces.acceleration, ["x", "y", "z"], options.acceleration),
            accelerationIncludingGravity: motionPart(motionInterfaces.acceleration, ["x", "y", "z"], options.accelerationIncludingGravity),
            rotationRate: motionPart(motionInterfaces.rotation, ["alpha", "beta", "gamma"], options.rotationRate),
            interval,
        });
    }
}
eventFields(DeviceMotionEvent, ["acceleration", "accelerationIncludingGravity", "rotationRate", "interval"]);
defineTag(DeviceMotionEvent, "DeviceMotionEvent");
class DeviceOrientationEvent extends Event {
    constructor(type, eventInitDict = {}) {
        const options = eventOptions("DeviceOrientationEvent", arguments.length, eventInitDict);
        super(type, options);
        const convert = finite("DeviceOrientationEvent");
        eventInit(this, { alpha: convert(options.alpha), beta: convert(options.beta), gamma: convert(options.gamma), absolute: !!options.absolute });
    }
}
eventFields(DeviceOrientationEvent, ["alpha", "beta", "gamma", "absolute"]);
defineTag(DeviceOrientationEvent, "DeviceOrientationEvent");

const requestMotion = names => {
    if (!attached())
        return Promise.reject(exception("The document is not fully active.", "InvalidStateError"));
    if (!allows(names))
        return Promise.resolve("denied");
    const state = permissionFor(names);
    if (state !== "prompt")
        return Promise.resolve(state);
    if (!activated())
        return Promise.reject(exception("Requesting device access requires a user gesture to prompt", "NotAllowedError"));
    return awaitDecision(names, topics.motion).then(granted => granted ? "granted" : "denied");
};
const relativeFeatures = ["accelerometer", "gyroscope"];
const absoluteFeatures = ["accelerometer", "gyroscope", "magnetometer"];
defineMembers(DeviceMotionEvent, { requestPermission() { return requestMotion(relativeFeatures); } });
defineMembers(DeviceOrientationEvent, { requestPermission(absolute = false) { return requestMotion(absolute ? absoluteFeatures : relativeFeatures); } });

const eulerAngles = ([x, y, z, w]) => {
    const beta = Math.asin(Math.max(-1, Math.min(1, 2 * (y * z + w * x))));
    const m11 = 1 - 2 * (y * y + z * z), m12 = 2 * (x * y - w * z), m22 = 1 - 2 * (x * x + z * z);
    const m21 = 2 * (x * y + w * z), m31 = 2 * (x * z - w * y), m33 = 1 - 2 * (x * x + y * y);
    let alpha, pitch = beta, gamma;
    if (Math.abs(Math.cos(beta)) < 1e-7) {
        alpha = Math.atan2(m21, m11);
        gamma = 0;
    } else {
        alpha = Math.atan2(-m12, m22);
        gamma = Math.atan2(-m31, m33);
        if (gamma >= Math.PI / 2 || gamma < -Math.PI / 2) {
            alpha += Math.PI;
            pitch = beta >= 0 ? Math.PI - beta : -Math.PI - beta;
            gamma += gamma < 0 ? Math.PI : -Math.PI;
        }
    }
    const normal = (value, low, span) => {
        const rounded = nearest(value * degrees, 0.1);
        return rounded >= low + span ? rounded - span : rounded < low ? rounded + span : rounded + 0;
    };
    return { alpha: normal(alpha, 0, 360), beta: normal(pitch, -180, 360), gamma: normal(gamma, -90, 180) };
};
const makeMotion = () => {
    const axes = (kind, scale) => {
        const reading = isSupported(kind) ? latestReadings[kind] : null;
        return reading ? reading.values.slice(0, 3).map(value => nearest(value * scale, 0.1)) : [null, null, null];
    };
    const xyz = ([x, y, z]) => ({ x, y, z });
    const [alpha, beta, gamma] = axes(kGyroscope, degrees);
    return new DeviceMotionEvent("devicemotion", {
        acceleration: xyz(axes(kLinearAcceleration, 1)),
        accelerationIncludingGravity: xyz(axes(kAccelerometer, 1)),
        rotationRate: { alpha, beta, gamma },
        interval: kEventInterval,
    });
};
const makeOrientation = source => {
    const reading = isSupported(source.chosen) ? latestReadings[source.chosen] : null;
    return new DeviceOrientationEvent(source.type, { ...(reading ? eulerAngles(reading.values) : {}),
        absolute: source.type === "deviceorientationabsolute" || !!reading && source.chosen === kAbsoluteOrientation });
};
const eventSource = (type, features, kinds, every, make) => ({
    type, features, kinds, every, make, chosen: kinds[0], listeners: null, running: false, silent: false, due: false, last: "", timer: 0,
});
const eventSources = new Map([
    eventSource("devicemotion", relativeFeatures, [kAccelerometer, kLinearAcceleration, kGyroscope], true, makeMotion),
    eventSource("deviceorientation", relativeFeatures, [kRelativeOrientation, kAbsoluteOrientation], false, makeOrientation),
    eventSource("deviceorientationabsolute", absoluteFeatures, [kAbsoluteOrientation], false, makeOrientation),
].map(source => [source.type, source]));
const activeKinds = source => source.every ? source.kinds : [source.chosen];
const isUsable = kind => isSupported(kind) && (kind !== kAbsoluteOrientation || allows(absoluteFeatures));
const wantsEvents = source => !!source.listeners?.length;
const fireSource = source => {
    source.due = false;
    const event = source.make(source);
    source.last = source.every ? "" : JSON.stringify([event.alpha, event.beta, event.gamma]);
    dispatch(window, trustEvent(event));
};
const serveSource = (source, present) => {
    if (!source.running || supportedSensors === null)
        return;
    const usable = source.kinds.filter(isUsable);
    if (!usable.length) {
        source.silent = true;
        source.running = false;
        updateSensors(false);
        fireSource(source);
        return;
    }
    if (!source.every && source.chosen !== usable[0]) {
        source.chosen = usable[0];
        updateSensors(false);
        return;
    }
    const kinds = source.every ? usable : [source.chosen];
    if (!kinds.every(kind => latestReadings[kind]) || !(source.due || kinds.some(kind => present & (1 << kind))))
        return;
    if (!source.every && !source.due) {
        const { alpha, beta, gamma } = eulerAngles(latestReadings[source.chosen].values);
        if (source.last === JSON.stringify([alpha, beta, gamma]))
            return;
    }
    fireSource(source);
};
const updateSource = source => {
    const state = wantsEvents(source) && allows(source.features) ? permissionFor(source.features) : "prompt";
    if (state === "denied" && !source.silent) {
        source.silent = true;
        source.running = false;
        queue(() => {
            if (!wantsEvents(source) || !source.silent)
                return;
            const event = source.type === "devicemotion"
                ? new DeviceMotionEvent(source.type, { acceleration: {}, accelerationIncludingGravity: {}, rotationRate: {}, interval: kEventInterval })
                : new DeviceOrientationEvent(source.type, { absolute: source.type === "deviceorientationabsolute" });
            dispatch(window, trustEvent(event));
        });
    } else if (state !== "denied") {
        source.running = state === "granted" && !source.silent;
    }
};
const listenersChanged = type => {
    const source = eventSources.get(type);
    const current = listenersOf(type) ?? null;
    if (source.listeners === current)
        return;
    const grown = (current?.length ?? 0) > (source.listeners?.length ?? 0);
    source.listeners = current;
    if (grown || !wantsEvents(source))
        source.silent = false;
    if (!wantsEvents(source)) {
        source.last = "";
        source.chosen = source.kinds[0];
        source.running = false;
        source.due = false;
        updateSensors(false);
        return;
    }
    const running = source.running;
    updateSource(source);
    source.due ||= grown;
    updateSensors(false);
    if (grown && running && !source.timer) {
        source.timer = setTimeout(() => {
            source.timer = 0;
            if (source.due && source.running && native.active())
                serveSource(source, 0);
        }, kEventInterval);
    }
};
sensorConsumers.push({
    demand(want) {
        for (const source of eventSources.values()) {
            if (source.running)
                activeKinds(source).forEach(kind => want(kind, kSensorRate));
        }
    },
    receive(present) {
        for (const source of eventSources.values())
            serveSource(source, present);
    },
    refresh() {
        for (const source of eventSources.values()) {
            if (wantsEvents(source))
                updateSource(source);
        }
    },
});

const receiveSensors = (supported, present, time, ...values) => {
    supportedSensors = supported;
    for (let kind = 0; kind < kSensorCount; ++kind) {
        if (present & (1 << kind) && askedFrequencies[kind])
            latestReadings[kind] = { time, values: values.slice(kind * 4, kind * 4 + 4) };
    }
    for (const consumer of sensorConsumers)
        consumer.receive(present);
};
const refreshSensorAccess = () => {
    for (const consumer of sensorConsumers)
        consumer.refresh();
    updateSensors(false);
};
)js"
