R"js(
const lockStates = new WeakMap();
const lockRequests = new Map();
let nextLockRequest = 1;
let lockClient = null;
const lockClientId = () => {
    if (lockClient === null) {
        const entropy = new Uint8Array(16);
        mh.randomValues(entropy.buffer, 0, entropy.byteLength);
        lockClient = Array.from(entropy, value => value.toString(16).padStart(2, "0")).join("");
    }
    return lockClient;
};
class Lock {
    constructor(key, name, mode) {
        if (key !== lockStates)
            throw new TypeError("Illegal constructor");
        lockStates.set(this, { name, mode });
    }
    get name() { return lockState(this).name; }
    get mode() { return lockState(this).mode; }
}
const lockState = lock => {
    const state = lockStates.get(lock);
    if (!state)
        throw new TypeError("Illegal invocation");
    return state;
};
const finishLockRequest = (id, entry) => {
    lockRequests.delete(id);
    if (entry.signal)
        unfollowAbort(entry.signal, entry.abort);
    entry.signal = null;
};
const receiveLock = (id, status) => {
    const entry = lockRequests.get(id);
    if (!entry)
        return;
    if (status === 2) {
        finishLockRequest(id, entry);
        entry.reject(domException("The lock was stolen by another request.", "AbortError"));
        return;
    }
    if (entry.signal)
        unfollowAbort(entry.signal, entry.abort);
    entry.signal = null;
    if (status === 0)
        lockRequests.delete(id);
    const settle = () => {
        lockRequests.delete(id);
        if (status === 1)
            lockOperations.release(id);
    };
    const waiting = new Promise(resolve => resolve(entry.callback(status === 1 ? new Lock(lockStates, entry.name, entry.mode) : null)));
    waiting.then(value => {
        settle();
        entry.resolve(value);
    }, error => {
        settle();
        entry.reject(error);
    });
};
const requestLock = (name, options, callback, resolve, reject) => {
    name = `${name}`;
    if (options !== undefined && options !== null && typeof options !== "object" && typeof options !== "function")
        throw new TypeError("The lock options must be an object.");
    const ifAvailable = !!options?.ifAvailable, requestedMode = options?.mode, requestedSignal = options?.signal, steal = !!options?.steal;
    const mode = requestedMode === undefined ? "exclusive" : `${requestedMode}`;
    if (mode !== "exclusive" && mode !== "shared")
        throw new TypeError(`The provided value '${mode}' is not a valid enum value of type LockMode.`);
    const signal = requestedSignal === undefined ? null : localSignal(requestedSignal);
    if (typeof callback !== "function")
        throw new TypeError("The lock callback must be a function.");
    lockOperations.check();
    if (name[0] === "-")
        throw domException("Names that start with '-' are reserved.", "NotSupportedError");
    if (steal && ifAvailable)
        throw domException("The 'steal' and 'ifAvailable' options cannot be used together.", "NotSupportedError");
    if (steal && mode !== "exclusive")
        throw domException("The 'steal' option can only be used with exclusive locks.", "NotSupportedError");
    if (signal && (steal || ifAvailable))
        throw domException("The 'signal' option cannot be used with 'steal' or 'ifAvailable'.", "NotSupportedError");
    if (signal?.aborted)
        throw signal.reason;
    const id = nextLockRequest++;
    const entry = { name, mode, callback, resolve, reject, signal, abort: null };
    lockRequests.set(id, entry);
    if (signal) {
        entry.abort = () => {
            const { reason } = signal;
            finishLockRequest(id, entry);
            lockOperations.release(id);
            reject(reason);
        };
        followAbort(signal, entry.abort);
    }
    lockOperations.request(id, name, (mode === "exclusive" ? 1 : 0) | (ifAvailable ? 2 : 0) | (steal ? 4 : 0), lockClientId());
};
class LockManager {
    constructor(key) {
        if (key !== lockStates)
            throw new TypeError("Illegal constructor");
        lockStates.set(this, null);
    }
    request(name, options, callback = undefined) {
        return new Promise((resolve, reject) => {
            if (!lockStates.has(this) || lockStates.get(this))
                throw new TypeError("Illegal invocation");
            if (arguments.length < 2)
                throw new TypeError(`Failed to execute 'request' on 'LockManager': 2 arguments required, but only ${arguments.length} present.`);
            if (arguments.length === 2)
                requestLock(name, undefined, options, resolve, reject);
            else
                requestLock(name, options, callback, resolve, reject);
        });
    }
    query() {
        return new Promise(resolve => {
            if (!lockStates.has(this) || lockStates.get(this))
                throw new TypeError("Illegal invocation");
            lockOperations.check();
            lockOperations.query(snapshot => {
                const held = [], pending = [];
                for (const [name, exclusive, clientId, isHeld] of snapshot)
                    (isHeld ? held : pending).push({ clientId, mode: exclusive ? "exclusive" : "shared", name });
                resolve({ held, pending });
            });
        });
    }
}
Object.defineProperty(LockManager.prototype.request, "length", { value: 2 });
for (const type of [Lock, LockManager])
    Object.defineProperty(type.prototype, Symbol.toStringTag, { value: type.name, configurable: true });
const lockManager = new LockManager(lockStates);
)js"
