R"js(
class SensorErrorEvent extends Event {
    constructor(type, errorEventInitDict) {
        if (arguments.length < 2)
            throw new TypeError(`Failed to construct 'SensorErrorEvent': 2 arguments required, but only ${arguments.length} present.`);
        const options = eventOptions("SensorErrorEvent", 2, errorEventInitDict);
        if (!(options.error instanceof window.DOMException))
            throw new TypeError("Failed to construct 'SensorErrorEvent': Failed to read the 'error' property from 'SensorErrorEventInit': Failed to convert value to 'DOMException'.");
        super(type, options);
        eventInit(this, { error: options.error });
    }
}
eventFields(SensorErrorEvent, ["error"]);
defineTag(SensorErrorEvent, "SensorErrorEvent");

const sensorStates = new WeakMap();
const sensorObjects = new Set();
const sensorOf = receiver => {
    const state = sensorStates.get(receiver);
    if (!state)
        throw illegalInvocation();
    return state;
};
const kIdle = 0, kActivating = 1, kActivated = 2;
const endSensor = state => {
    state.status = kIdle;
    clearTimeout(state.timer);
    state.timer = 0;
    state.reading = null;
    state.pending = false;
    sensorObjects.delete(state);
    updateSensors(false);
};
const failSensor = (state, message, name) => {
    if (state.status === kIdle)
        return;
    endSensor(state);
    const error = exception(message, name);
    dispatch(state.sensor, trustEvent(new SensorErrorEvent("error", { error })));
};
const notifyReading = state => {
    clearTimeout(state.timer);
    state.timer = 0;
    if (state.status !== kActivated || !state.reading)
        return;
    if (!native.active() || !native.focused()) {
        state.pending = true;
        return;
    }
    state.pending = false;
    state.reported = state.reading.time;
    dispatch(state.sensor, trustEvent(new Event("reading")));
};
const offerReading = state => {
    if (state.status !== kActivated || !latestReadings[state.kind] || !native.focused())
        return;
    state.reading = latestReadings[state.kind];
    if (state.timer)
        return;
    const elapsed = state.reading.time - state.reported;
    const period = 1000 / state.frequency;
    if (state.reported === null || elapsed >= period - 4)
        notifyReading(state);
    else
        state.timer = setTimeout(() => notifyReading(state), period - elapsed);
};
const activateSensor = state => {
    state.status = kActivated;
    state.reading = native.focused() ? latestReadings[state.kind] : null;
    dispatch(state.sensor, trustEvent(new Event("activate")));
    queue(() => {
        if (state.reported === null)
            offerReading(state);
    });
};
const beginSensor = (state, attempt) => {
    const current = () => state.status === kActivating && state.attempt === attempt;
    if (!current())
        return;
    awaitDecision(state.features, topics.motion).then(granted => {
        if (!current())
            return;
        if (!granted) {
            failSensor(state, "Permissions to access sensor are not granted", "NotAllowedError");
            return;
        }
        sensorObjects.add(state);
        updateSensors(true);
    });
};
const sensorKey = {};
class Sensor extends EventTarget {
    constructor(key, name, kind, features, options) {
        if (key !== sensorKey)
            throw new TypeError("Illegal constructor");
        super();
        setupSensor(this, name, kind, features, options);
    }
}
Object.defineProperty(Sensor, "length", { value: 0, configurable: true });
defineMembers(Sensor.prototype, {
    get activated() { return sensorOf(this).status === kActivated; },
    get hasReading() { return !!visibleReading(sensorOf(this)); },
    get timestamp() { return visibleReading(sensorOf(this))?.time ?? null; },
    start() {
        const state = sensorOf(this);
        if (state.status !== kIdle || !attached())
            return;
        state.status = kActivating;
        state.reported = null;
        const attempt = ++state.attempt;
        queue(() => beginSensor(state, attempt));
    },
    stop() {
        const state = sensorOf(this);
        if (state.status === kIdle)
            return;
        endSensor(state);
    },
});
defineHandlers(Sensor.prototype, ["reading", "activate", "error"], sensorOf);
defineTag(Sensor, "Sensor");
const visibleReading = state => state.status === kActivated ? state.reading : null;
const rotatedAxes = ([x, y, z], angle) => {
    switch (angle) {
    case 90:
        return [-y, x, z];
    case 180:
        return [-x, -y, z];
    case 270:
        return [y, -x, z];
    }
    return [x, y, z];
};
const rotatedQuaternion = ([x, y, z, w], angle) => {
    if (!angle)
        return [x, y, z, w];
    const half = -angle / degrees / 2, s = Math.sin(half), c = Math.cos(half);
    return [x * c + y * s, y * c - x * s, z * c + w * s, w * c - z * s];
};
const radianStep = Math.PI / 1800;
const roundedQuaternion = ([x, y, z, w]) => {
    const length = Math.hypot(x, y, z);
    if (!length)
        return [x, y, z, w];
    const half = Math.round(2 * Math.atan2(length, w) / radianStep) * radianStep / 2;
    const scale = Math.sin(half) / length;
    return [x * scale, y * scale, z * scale, Math.cos(half)];
};
const roundings = {
    [kGyroscope]: value => Math.round(value / radianStep) * radianStep,
};
const axisRounding = kind => roundings[kind] ?? (value => nearest(value, 0.1));
const setupSensor = (sensor, name, kind, features, options) => {
    if (options !== undefined && options !== null && typeof options !== "object" && typeof options !== "function")
        throw new TypeError(`Failed to construct '${name}': The provided value is not of type 'SensorOptions'.`);
    let frequency = kSensorRate;
    if (options?.frequency !== undefined) {
        frequency = Number(options.frequency);
        if (!Number.isFinite(frequency))
            throw new TypeError(`Failed to construct '${name}': Failed to read the 'frequency' property from 'SensorOptions': The provided double value is non-finite.`);
    }
    const frame = options?.referenceFrame === undefined ? "device" : String(options.referenceFrame);
    if (frame !== "device" && frame !== "screen")
        throw new TypeError(`Failed to construct '${name}': The provided value '${frame}' is not a valid enum value.`);
    if (!allows(features))
        throw exception(`Failed to construct '${name}': Access to the feature "${features.find(feature => !allows([feature]))}" is disallowed by permissions policy.`, "SecurityError");
    sensorStates.set(sensor, {
        sensor, kind, features, frame, frequency: Math.min(kSensorRate, frequency > 0 ? frequency : 0.1),
        status: kIdle, attempt: 0, reading: null, pending: false, reported: null, timer: 0,
    });
};
const axisOf = (sensor, index) => {
    const state = sensorOf(sensor);
    const reading = visibleReading(state);
    if (!reading)
        return null;
    const values = state.frame === "screen" ? rotatedAxes(reading.values, screenAngle()) : reading.values;
    return axisRounding(state.kind)(values[index]) + 0;
};
const defineAxes = constructor => defineMembers(constructor.prototype, {
    get x() { return axisOf(this, 0); },
    get y() { return axisOf(this, 1); },
    get z() { return axisOf(this, 2); },
});
let derivedAccelerometer = null;
class Accelerometer extends Sensor {
    constructor(options = {}) {
        const { name, kind } = derivedAccelerometer ?? { name: "Accelerometer", kind: kAccelerometer };
        derivedAccelerometer = null;
        super(sensorKey, name, kind, ["accelerometer"], options);
    }
}
defineAxes(Accelerometer);
class LinearAccelerationSensor extends Accelerometer {
    constructor(options = {}) {
        derivedAccelerometer = { name: "LinearAccelerationSensor", kind: kLinearAcceleration };
        super(options);
    }
}
class GravitySensor extends Accelerometer {
    constructor(options = {}) {
        derivedAccelerometer = { name: "GravitySensor", kind: kGravity };
        super(options);
    }
}
class Gyroscope extends Sensor {
    constructor(options = {}) { super(sensorKey, "Gyroscope", kGyroscope, ["gyroscope"], options); }
}
defineAxes(Gyroscope);
class Magnetometer extends Sensor {
    constructor(options = {}) { super(sensorKey, "Magnetometer", kMagnetometer, ["magnetometer"], options); }
}
defineAxes(Magnetometer);
const currentQuaternion = state => {
    const reading = visibleReading(state);
    return reading ? roundedQuaternion(state.frame === "screen" ? rotatedQuaternion(reading.values, screenAngle()) : reading.values) : null;
};
class OrientationSensor extends Sensor {
    constructor(key, name, kind, features, options) { super(key, name, kind, features, options); }
}
Object.defineProperty(OrientationSensor, "length", { value: 0, configurable: true });
const isMatrixArray = value => ArrayBuffer.isView(value) && ["Float32Array", "Float64Array"].includes(value[Symbol.toStringTag]);
defineMembers(OrientationSensor.prototype, {
    get quaternion() {
        const state = sensorOf(this);
        const reading = visibleReading(state);
        const angle = state.frame === "screen" ? screenAngle() : 0;
        if (!reading)
            return null;
        if (state.quaternion?.reading !== reading || state.quaternion.angle !== angle)
            state.quaternion = { reading, angle, values: Object.freeze(currentQuaternion(state)) };
        return state.quaternion.values;
    },
    populateMatrix(targetMatrix) {
        const state = sensorOf(this);
        const prefix = "Failed to execute 'populateMatrix' on 'OrientationSensor': ";
        if (!arguments.length)
            throw new TypeError(prefix + "1 argument required, but only 0 present.");
        const isArray = isMatrixArray(targetMatrix);
        if (!isArray && !(targetMatrix instanceof DOMMatrix))
            throw new TypeError(prefix + "The provided value is not of type '(DOMMatrix or Float32Array or Float64Array)'.");
        if (isArray && Object.prototype.toString.call(targetMatrix.buffer) === "[object SharedArrayBuffer]")
            throw new TypeError(prefix + "The provided array must not be shared.");
        if (isArray && targetMatrix.length < 16)
            throw new TypeError(prefix + "Target buffer must have at least 16 elements.");
        const quaternion = currentQuaternion(state);
        if (!quaternion)
            throw exception(prefix + "Sensor data is not available.", "NotReadableError");
        const [x, y, z, w] = quaternion;
        const matrix = [
            1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 0,
            2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 0,
            2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), 0,
            0, 0, 0, 1,
        ];
        matrix.forEach((value, index) => {
            if (isArray)
                targetMatrix[index] = value;
            else
                targetMatrix[`m${(index >> 2) + 1}${(index & 3) + 1}`] = value;
        });
    },
});
class AbsoluteOrientationSensor extends OrientationSensor {
    constructor(options = {}) { super(sensorKey, "AbsoluteOrientationSensor", kAbsoluteOrientation, absoluteFeatures, options); }
}
class RelativeOrientationSensor extends OrientationSensor {
    constructor(options = {}) { super(sensorKey, "RelativeOrientationSensor", kRelativeOrientation, relativeFeatures, options); }
}
const sensorInterfaces = {
    Sensor, SensorErrorEvent, Accelerometer, LinearAccelerationSensor, GravitySensor, Gyroscope, Magnetometer,
    OrientationSensor, AbsoluteOrientationSensor, RelativeOrientationSensor,
};
for (const [name, constructor] of Object.entries(sensorInterfaces))
    defineTag(constructor, name);
sensorConsumers.push({
    demand(want) {
        for (const state of sensorObjects)
            want(state.kind, state.frequency);
    },
    receive(present) {
        for (const state of [...sensorObjects]) {
            if (!sensorObjects.has(state))
                continue;
            if (!isSupported(state.kind))
                failSensor(state, "Could not connect to a sensor", "NotReadableError");
            else if (state.status === kActivating)
                activateSensor(state);
            else if (present & (1 << state.kind))
                offerReading(state);
        }
    },
    refresh() {
        for (const state of [...sensorObjects]) {
            if (permissionFor(state.features) !== "granted")
                failSensor(state, "Permissions to access sensor are not granted", "NotAllowedError");
            else if (state.pending)
                notifyReading(state);
            else if (state.status === kActivated && latestReadings[state.kind] !== state.reading)
                offerReading(state);
        }
    },
});
)js"
