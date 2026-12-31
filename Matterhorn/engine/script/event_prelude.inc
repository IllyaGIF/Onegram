R"js(
const eventTemplates = new WeakMap();
let preparedState = null;
const eventState = (type, init) => ({
    type: String(type), bubbles: !!init.bubbles, cancelable: !!init.cancelable, composed: !!init.composed,
    defaultPrevented: false, target: null, currentTarget: null, eventPhase: 0, trusted: false,
    timeStamp: mh.now(), stopped: false, immediate: false,
    dispatching: false, uninitialized: false, passive: false, path: null,
});

class Event {
    constructor(type, init, state = null) {
        if (arguments.length === 0)
            throw new TypeError("Failed to construct 'Event': 1 argument required");
        if (state !== null && state === preparedState)
            preparedState = null;
        else
            state = eventState(type, init || {});
        const prototype = new.target.prototype;
        const template = eventTemplates.get(new.target);
        if (template !== undefined && template.prototype === prototype) {
            const event = mh.copyEvent(template.event);
            event[eventKey] = state;
            return event;
        }
        this[eventKey] = null;
        mh.defineTrusted(this, trustedAccessor);
        if (Object.getPrototypeOf(this) === prototype)
            eventTemplates.set(new.target, { prototype, event: mh.copyEvent(this) });
        this[eventKey] = state;
    }
    get type() { return eventSlot(this).type; }
    get target() { return eventSlot(this).target; }
    get currentTarget() { return eventSlot(this).currentTarget; }
    get eventPhase() { return eventSlot(this).eventPhase; }
    get bubbles() { return eventSlot(this).bubbles; }
    get cancelable() { return eventSlot(this).cancelable; }
    get defaultPrevented() { return eventSlot(this).defaultPrevented; }
    get composed() { return eventSlot(this).composed; }
    get timeStamp() { return eventSlot(this).timeStamp; }
    get srcElement() { return eventSlot(this).target; }
    get returnValue() { return !eventSlot(this).defaultPrevented; }
    set returnValue(value) { if (!value) this.preventDefault(); }
    get cancelBubble() { return eventSlot(this).stopped; }
    set cancelBubble(value) { if (value) eventSlot(this).stopped = true; }
    preventDefault() {
        const state = eventSlot(this);
        if (state.cancelable && !state.passive)
            state.defaultPrevented = true;
    }
    stopPropagation() { eventSlot(this).stopped = true; }
    stopImmediatePropagation() {
        const state = eventSlot(this);
        state.stopped = true;
        state.immediate = true;
    }
    composedPath() {
        const { path, currentTarget: current } = eventSlot(this);
        return path ? visiblePath(path, current) : [];
    }
    initEvent(type, bubbles, cancelable) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        const name = String(type);
        if (!eventSlot(this).dispatching)
            initializeEvent(this, name, bubbles, cancelable);
    }
}
for (const [name, value] of [["NONE", 0], ["CAPTURING_PHASE", 1], ["AT_TARGET", 2], ["BUBBLING_PHASE", 3]]) {
    const descriptor = { value, enumerable: true };
    Object.defineProperty(Event, name, descriptor);
    Object.defineProperty(Event.prototype, name, descriptor);
}

const initializeEvent = (event, type, bubbles, cancelable) => {
    eventInit(event, {
        uninitialized: false, type, bubbles: !!bubbles, cancelable: !!cancelable, defaultPrevented: false, trusted: false,
        target: null, stopped: false, immediate: false,
    });
};

class CustomEvent extends Event {
    constructor(type, init) {
        super(type, init);
        this[eventKey].detail = init && init.detail !== undefined ? init.detail : null;
    }
    initCustomEvent(type, bubbles, cancelable, detail = null) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        const name = String(type);
        if (eventSlot(this).dispatching)
            return;
        initializeEvent(this, name, bubbles, cancelable);
        eventSlot(this).detail = detail;
    }
}
eventFields(CustomEvent, ["detail"]);
class MessageEvent extends Event {
    constructor(type, init) {
        super(type, init);
        init = init || {};
        eventInit(this, {
            data: init.data === undefined ? null : init.data,
            origin: init.origin === undefined ? "" : String(init.origin),
            lastEventId: init.lastEventId === undefined ? "" : String(init.lastEventId),
            source: init.source || null,
            ports: Object.freeze(init.ports === undefined ? [] : Array.from(init.ports)),
        });
    }
    initMessageEvent(type, bubbles = false, cancelable = false, data = null, origin = "", lastEventId = "", source = null, ports = []) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        if (eventSlot(this).dispatching)
            return;
        initializeEvent(this, String(type), bubbles, cancelable);
        eventInit(this, { data, origin: `${origin}`, lastEventId: `${lastEventId}`, source, ports: Object.freeze(Array.from(ports)) });
    }
}
const receivedMessage = ({ data, ports }) => {
    const event = new MessageEvent("message", { ports });
    eventInit(event, { data });
    return event;
};
eventFields(MessageEvent, ["data", "origin", "lastEventId", "source", "ports"]);

class ProgressEvent extends Event {
    constructor(type, init = undefined) {
        super(type, init);
        init = init || {};
        eventInit(this, { lengthComputable: !!init.lengthComputable, loaded: Number(init.loaded) || 0, total: Number(init.total) || 0 });
    }
}
eventFields(ProgressEvent, ["lengthComputable", "loaded", "total"]);

class PromiseRejectionEvent extends Event {
    constructor(type, init) {
        super(type, init);
        if (!init || !init.promise || typeof init.promise.then !== "function")
            throw new TypeError("Expected a promise.");
        eventInit(this, { promise: init.promise, reason: init.reason });
    }
}
eventFields(PromiseRejectionEvent, ["promise", "reason"]);

class ErrorEvent extends Event {
    constructor(type, init) {
        super(type, init);
        init = init || {};
        eventInit(this, {
            message: init.message === undefined ? "" : `${init.message}`,
            filename: init.filename === undefined ? "" : `${init.filename}`,
            lineno: init.lineno >>> 0, colno: init.colno >>> 0,
            error: init.error === undefined ? null : init.error,
        });
    }
}
eventFields(ErrorEvent, ["message", "filename", "lineno", "colno", "error"]);
)js"
