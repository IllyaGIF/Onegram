R"js(
const portKey = Symbol();
const portState = sharedState(mh.portKey);
const portRealm = {};
const schedulePort = (port, state) => {
    if (portState.get(port) !== state || !state.active || state.scheduled || !state.queue.length || !mh.portDocumentActive())
        return;
    state.scheduled = true;
    setTimeout(() => {
        if (portState.get(port) !== state)
            return;
        state.scheduled = false;
        if (!state.active || !state.queue.length)
            return;
        const packet = state.queue.shift();
        let event;
        try {
            const graph = packet.realm === portRealm ? packet.graph : mh.clonePortData(packet.graph);
            event = receivedMessage(unpackPortMessage(graph, packet.endpoints));
        } catch {
            event = new MessageEvent("messageerror");
        }
        trustEvent(event);
        dispatch(port, event);
        schedulePort(port, state);
    }, 0);
};
const attachPort = (port, state) => {
    portState.set(port, state);
    state.wake = () => schedulePort(port, state);
    state.acceptsMessages = mh.portDocumentActive;
};
const detachPort = (port, state) => {
    portState.set(port, { detached: true });
    state.active = false;
    state.scheduled = false;
    state.wake = null;
    state.acceptsMessages = null;
};
class MessagePort extends EventTarget {
    constructor(key) {
        super();
        if (key !== portKey)
            throw new TypeError("Illegal constructor");
        attachPort(this, { peer: null, active: false, closed: false, scheduled: false, queue: [], wake: null });
    }
    postMessage(message, options) {
        const source = portState.get(this);
        if (!source || !arguments.length)
            throw new TypeError("Invalid MessagePort or missing message.");
        const transfer = Array.isArray(options) ? Array.from(options) : options && options.transfer !== undefined ? Array.from(options.transfer) : [];
        if (transfer.includes(this))
            throw domException("A port cannot transfer itself in a message.", "DataCloneError");
        const packet = preparePortMessage(message, transfer, DOMException);
        const target = source.peer;
        const lost = packet.endpoints.includes(target);
        packet.commit();
        if (!target || target.closed || lost || (target.acceptsMessages && !target.acceptsMessages()))
            return;
        target.queue.push({ graph: packet.graph, endpoints: packet.endpoints, realm: portRealm });
        if (target.wake)
            target.wake();
    }
    start() {
        const state = portState.get(this);
        if (!state)
            throw new TypeError("The object is not a MessagePort.");
        if (state.closed || state.detached)
            return;
        state.active = true;
        schedulePort(this, state);
    }
    close() {
        const state = portState.get(this);
        if (!state)
            throw new TypeError("The object is not a MessagePort.");
        if (state.detached)
            return;
        if (state.peer)
            state.peer.peer = null;
        state.closed = true;
        state.active = false;
        state.peer = null;
        state.queue.length = 0;
    }
}
installHandlers(MessagePort.prototype, ["message", "messageerror", "close"]);
const portMessageHandler = Object.getOwnPropertyDescriptor(MessagePort.prototype, "onmessage");
Object.defineProperty(MessagePort.prototype, "onmessage", {
    configurable: true,
    enumerable: true,
    get: portMessageHandler.get,
    set(value) { portMessageHandler.set.call(this, value); if (typeof value === "function") this.start(); },
});
class MessageChannel {
    constructor() {
        const first = new MessagePort(portKey), second = new MessagePort(portKey);
        const left = portState.get(first), right = portState.get(second);
        left.peer = right;
        right.peer = left;
        Object.defineProperties(this, { port1: { value: first, enumerable: true }, port2: { value: second, enumerable: true } });
    }
}
Object.defineProperty(MessagePort.prototype, Symbol.toStringTag, { configurable: true, value: "MessagePort" });
Object.defineProperty(MessageChannel.prototype, Symbol.toStringTag, { configurable: true, value: "MessageChannel" });
)js"
