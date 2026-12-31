R"js(
const broadcastFinalizers = new FinalizationRegistry(id => mh.broadcastClose(id));
const broadcastBrand = target => {
    const state = broadcastState.get(target);
    if (!state)
        throw new TypeError("The object is not a BroadcastChannel.");
    return state;
};
const broadcastReceiver = weak => (failed, graph, origin) => {
    const target = weak.deref();
    if (!target || broadcastState.get(target).closed)
        return;
    let data = null;
    if (!failed) {
        try { data = unpackPortMessage(graph, []).data; }
        catch { failed = true; }
    }
    const event = new MessageEvent(failed ? "messageerror" : "message", { data, origin });
    trustEvent(event);
    dispatch(target, event);
};
class BroadcastChannel extends EventTarget {
    constructor(name) {
        super();
        if (!arguments.length)
            throw new TypeError("BroadcastChannel requires a name.");
        name = `${name}`;
        const state = { name, closed: false, id: 0 };
        broadcastState.set(this, state);
        state.id = mh.broadcastOpen(name, broadcastReceiver(new WeakRef(this)));
        if (state.id)
            broadcastFinalizers.register(this, state.id, this);
    }
    get name() { return broadcastBrand(this).name; }
    postMessage(message) {
        const state = broadcastBrand(this);
        if (!arguments.length)
            throw new TypeError("BroadcastChannel.postMessage requires a message.");
        if (!mh.broadcastActive())
            return;
        if (state.closed)
            throw domException("The broadcast channel is closed.", "InvalidStateError");
        const id = state.id;
        const packet = preparePortMessage(message, [], DOMException);
        if (mh.broadcastActive())
            mh.broadcastPost(id, state.name, packet.graph);
    }
    close() {
        const state = broadcastBrand(this);
        if (state.closed)
            return;
        state.closed = true;
        if (state.id) {
            broadcastFinalizers.unregister(this);
            mh.broadcastClose(state.id);
        }
        state.id = 0;
        refreshBroadcastRetention(this);
    }
}
Object.defineProperty(BroadcastChannel.prototype, Symbol.toStringTag, { configurable: true, value: "BroadcastChannel" });
for (const type of ["message", "messageerror"]) {
    getter(BroadcastChannel.prototype, "on" + type, function () {
        broadcastBrand(this);
        return handlers.get(this)?.get(type) || null;
    }, function (value) {
        broadcastBrand(this);
        setHandler(this, type, value);
    });
}
)js"
