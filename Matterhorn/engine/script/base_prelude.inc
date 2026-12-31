R"js(
const define = (target, name, descriptor) => Object.defineProperty(target, name, Object.assign({ configurable: true, enumerable: true }, descriptor));
const getter = (target, name, get, set) => define(target, name, set ? { get, set } : { get });
const method = (target, name, value) => Object.defineProperty(target, name, { configurable: true, writable: true, enumerable: false, value });
const mixin = (target, source) => Object.defineProperties(target, Object.getOwnPropertyDescriptors(source));
const illegalInvocation = () => new TypeError("Illegal invocation");

const eventKey = mh.eventKey;
const sharedState = key => ({
    get: holder => holder?.[key],
    has: holder => holder?.[key] !== undefined,
    set(holder, state) { holder[key] = state; },
});
const eventSlot = event => {
    const state = event?.[eventKey];
    if (!state)
        throw new TypeError("Illegal invocation");
    return state;
};
const trustedAccessor = Object.getOwnPropertyDescriptor({ get isTrusted() { return eventSlot(this).trusted; } }, "isTrusted").get;
const trustEvent = (event, timeStamp) => {
    const state = eventSlot(event);
    state.trusted = true;
    if (timeStamp !== undefined)
        state.timeStamp = timeStamp;
    return event;
};
const eventFields = (constructor, names) => {
    for (const name of names) {
        const get = Object.getOwnPropertyDescriptor({ get [name]() {
            const state = eventSlot(this);
            if (!(name in state))
                throw new TypeError("Illegal invocation");
            return state[name];
        } }, name).get;
        Object.defineProperty(constructor.prototype, name, { get, enumerable: true, configurable: true });
    }
};
const eventInit = (event, values) => Object.assign(eventSlot(event), values);

class QuotaExceededError extends DOMException {
    #quota = null;
    #requested = null;
    constructor(message = "", options = undefined) {
        super(message, "QuotaExceededError");
        const amount = name => {
            const value = options?.[name];
            if (value === undefined)
                return null;
            const number = +value;
            if (!Number.isFinite(number))
                throw new TypeError(`The ${name} must be a finite number.`);
            if (number < 0)
                throw new RangeError(`The ${name} cannot be negative.`);
            return number;
        };
        this.#quota = amount("quota");
        this.#requested = amount("requested");
        if (this.#quota !== null && this.#requested !== null && this.#requested < this.#quota)
            throw new RangeError("The requested amount cannot be smaller than the quota.");
    }
    get quota() { return this.#quota; }
    get requested() { return this.#requested; }
}
const domException = (message, name) => name === "QuotaExceededError" ? new QuotaExceededError(message) : new DOMException(message, name);

const interfaceObject = (name, base) => {
    const constructor = {
        [name]: function () { throw new TypeError("Illegal constructor"); }
    }[name];
    if (base) {
        Object.setPrototypeOf(constructor, base);
        Object.setPrototypeOf(constructor.prototype, base.prototype);
    }
    Object.defineProperty(constructor, "prototype", { writable: false, enumerable: false, configurable: false });
    return constructor;
};

const evaluate = global.eval;
const evaluatedLater = source => () => { evaluate(source); };
const timer = (repeat, throttled) => function (callback, delay, ...args) {
    const fn = typeof callback === "function" ? () => callback.apply(global, args) : evaluatedLater(String(callback));
    return mh.setTimer(fn, Math.max(0, Number(delay) || 0), repeat, throttled);
};
const setTimeout = timer(false, false);
const setInterval = timer(true, false);
const clearTimeout = (id) => { if (id) mh.clearTimer(id); };
const broadcastState = new WeakMap();
const broadcastRetained = new Set();
const refreshBroadcastRetention = target => {
    const state = broadcastState.get(target);
    if (!state)
        return;
    const listening = !state.closed && state.id && ["message", "messageerror"].some(type => listeners.get(target)?.get(type)?.length);
    if (listening)
        broadcastRetained.add(target);
    else
        broadcastRetained.delete(target);
};
)js"
