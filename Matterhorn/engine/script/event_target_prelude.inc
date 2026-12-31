R"js(
const listenersFor = target => {
    let map = listeners.get(target);
    if (!map) {
        map = new Map();
        listeners.set(target, map);
    }
    return map;
};

const handlerEntry = () => ({ callback: null, handler: true, capture: false, once: false, passive: false, removed: false });
const isHandlerEntry = entry => entry.handler;
const appendEntry = (map, type, list, entry) => {
    const next = list.slice();
    next.push(entry);
    map.set(type, next);
};
const removeEntry = (map, type, list, index) => {
    list[index].removed = true;
    const next = list.slice();
    next.splice(index, 1);
    map.set(type, next);
};
const registerHandler = (target, type) => {
    const map = listenersFor(target);
    const list = map.get(type);
    if (!list?.some(isHandlerEntry))
        noteListener(target, type, false);
    if (!list)
        map.set(type, [handlerEntry()]);
    else if (!list.some(isHandlerEntry))
        appendEntry(map, type, list, handlerEntry());
    refreshListeners(target, type);
};
const unregisterHandler = (target, type) => {
    const map = listeners.get(target);
    const list = map?.get(type);
    const index = list ? list.findIndex(isHandlerEntry) : -1;
    if (index >= 0) {
        removeEntry(map, type, list, index);
        refreshListeners(target, type);
    }
};

const setHandler = (target, type, value) => {
    prepareHandler(target, type);
    const callback = typeof value === "function" || typeof value === "object" ? value : null;
    let map = handlers.get(target);
    if (!map) {
        map = new Map();
        handlers.set(target, map);
    }
    map.set(type, callback);
    if (callback)
        registerHandler(target, type);
    else
        unregisterHandler(target, type);
};

class EventTarget {
    addEventListener(type, callback, options) {
        const known = listeners.get(this);
        let target = this;
        if (known === undefined) {
            target = eventReceiver(target);
            const realm = foreignReceiver(target);
            if (realm)
                return realm.operateListeners(target, "addEventListener", [type, callback, options]);
            if (!isEventReceiver(target))
                throw illegalInvocation();
        }
        if (typeof type !== "string")
            type = String(type);
        if (typeof callback !== "function" && typeof callback !== "object" && callback !== undefined)
            throw new TypeError("The listener must be an object");
        let capture = false, once = false, signal, passive;
        if (options !== null && (typeof options === "object" || typeof options === "function")) {
            capture = !!options.capture;
            once = !!options.once;
            passive = options.passive;
            signal = options.signal;
            if (signal !== undefined)
                signal = localSignal(signal);
        } else
            capture = !!options;
        if (callback === null || callback === undefined || signal && abortStates.get(signal).aborted)
            return;
        prepareHandler(target, type);
        const map = known ?? listenersFor(target);
        const list = map.get(type);
        const entry = { callback, handler: false, capture, once, passive: passive === undefined ? passiveByDefault(target, type) : !!passive, removed: false };
        if (!list)
            map.set(type, noteListener(target, type, capture) ? [handlerEntry(), entry] : [entry]);
        else {
            if (!list.some(other => other.capture === capture))
                noteListener(target, type, capture);
            for (let index = 0; index < list.length; ++index) {
                if (list[index].callback === callback && list[index].capture === capture)
                    return;
            }
            appendEntry(map, type, list, entry);
        }
        refreshListeners(target, type);
        if (signal)
            followAbort(signal, () => listenerOperations.removeEventListener.call(target, type, callback, capture));
    }
    removeEventListener(type, callback, options) {
        const known = listeners.get(this);
        let target = this;
        if (known === undefined) {
            target = eventReceiver(target);
            const realm = foreignReceiver(target);
            if (realm)
                return realm.operateListeners(target, "removeEventListener", [type, callback, options]);
            if (!isEventReceiver(target))
                throw illegalInvocation();
        }
        const capture = options !== null && (typeof options === "object" || typeof options === "function") ? !!options.capture : !!options;
        const map = known ?? listeners.get(target);
        type = String(type);
        const list = map && map.get(type);
        if (!list || callback === null || callback === undefined)
            return;
        const index = list.findIndex((entry) => entry.callback === callback && entry.capture === capture);
        if (index >= 0) {
            removeEntry(map, type, list, index);
            refreshListeners(target, type);
        }
    }
    dispatchEvent(event) {
        let target = this;
        if (listeners.get(target) === undefined) {
            target = eventReceiver(target);
            const realm = foreignReceiver(target);
            if (realm)
                return realm.operateListeners(target, "dispatchEvent", [event]);
            if (!isEventReceiver(target))
                throw illegalInvocation();
        }
        const state = event?.[eventKey];
        if (!state)
            throw new TypeError("parameter 1 is not of type 'Event'");
        if (state.dispatching || state.uninitialized)
            throw domException("The event is already being dispatched or has not been initialized.", "InvalidStateError");
        state.trusted = false;
        return activateEventTarget(target, event) ?? dispatch(target, event);
    }
}
const listenerOperations = {
    __proto__: null,
    addEventListener: EventTarget.prototype.addEventListener,
    removeEventListener: EventTarget.prototype.removeEventListener,
    dispatchEvent: EventTarget.prototype.dispatchEvent,
};
)js"
