R"js(
const notificationStates = new WeakMap();
const liveNotifications = new Map();
const notificationEvents = ["show", "click", "close", "error"];
const notificationDirections = ["auto", "ltr", "rtl"];
const notificationPermission = () => {
    const state = permissionOf("notifications");
    return state === "prompt" ? "default" : state;
};
const notificationOf = receiver => {
    const state = notificationStates.get(receiver);
    if (!state)
        throw illegalInvocation();
    return state;
};
const readNotificationOptions = options => {
    const prefix = "Failed to construct 'Notification': ";
    if (options !== undefined && options !== null && typeof options !== "object" && typeof options !== "function")
        throw new TypeError(prefix + "The provided value is not of type 'NotificationOptions'.");
    const { actions = [], body = "", data = null, dir = "auto", icon, lang = "", renotify = false, requireInteraction = false, silent = null, tag = "", timestamp } = options ?? {};
    if (actions === null || typeof actions[Symbol.iterator] !== "function")
        throw new TypeError(prefix + "The provided value cannot be converted to a sequence.");
    if ([...actions].length)
        throw new TypeError(prefix + "Actions are only supported for persistent notifications shown using ServiceWorkerRegistration.showNotification().");
    const values = { body: String(body), dir: String(dir), lang: String(lang), tag: String(tag), renotify: !!renotify,
        requireInteraction: !!requireInteraction, silent: silent === null ? null : !!silent };
    if (!notificationDirections.includes(values.dir))
        throw new TypeError(prefix + `The provided value '${values.dir}' is not a valid enum value of type NotificationDirection.`);
    if (values.silent && options.vibrate !== undefined)
        throw new TypeError(prefix + "Silent notifications must not specify vibration patterns.");
    if (values.renotify && !values.tag)
        throw new TypeError(prefix + "Notifications which set the renotify flag must specify a non-empty tag.");
    values.icon = icon === undefined ? "" : resolveAddress(String(icon)) ?? "";
    values.timestamp = timestamp === undefined ? Date.now() : Math.trunc(Number(timestamp)) || 0;
    values.data = data === null ? null : clone(data);
    values.actions = Object.freeze([]);
    return values;
};
class Notification extends EventTarget {
    constructor(title, options = {}) {
        if (!arguments.length)
            throw new TypeError("Failed to construct 'Notification': 1 argument required, but only 0 present.");
        super();
        const state = { title: String(title), ...readNotificationOptions(options), id: 0 };
        notificationStates.set(this, state);
        if (permissionOf("notifications") === "granted")
            state.id = native.notify(state.title, state.body, state.tag, !!state.silent, state.requireInteraction);
        if (state.id)
            liveNotifications.set(state.id, this);
        else
            queue(() => dispatch(this, trustEvent(new Event("error"))));
    }
    static get permission() { return notificationPermission(); }
    static get maxActions() { return 0; }
    static requestPermission(deprecatedCallback = undefined) {
        if (deprecatedCallback !== undefined && typeof deprecatedCallback !== "function")
            return Promise.reject(new TypeError("Failed to execute 'requestPermission' on 'Notification': parameter 1 is not of type 'Function'."));
        return awaitDecision(["notifications"], topics.notifications).then(() => {
            const permission = notificationPermission();
            if (deprecatedCallback)
                invoke(deprecatedCallback, permission);
            return permission;
        });
    }
    close() {
        const { id } = notificationOf(this);
        if (liveNotifications.has(id))
            native.dismiss(id);
    }
}
for (const name of ["title", "dir", "lang", "body", "tag", "icon", "timestamp", "renotify", "silent", "requireInteraction", "data", "actions"])
    Object.defineProperty(Notification.prototype, name, Object.assign(
        Object.getOwnPropertyDescriptor({ get [name]() { return notificationOf(this)[name]; } }, name), { enumerable: true, configurable: true }));
for (const [target, names] of [[Notification, ["permission", "maxActions", "requestPermission"]], [Notification.prototype, ["close"]]]) {
    for (const name of names)
        Object.defineProperty(target, name, { enumerable: true });
}
defineHandlers(Notification.prototype, notificationEvents, notificationOf);
defineTag(Notification, "Notification");
const receiveNotification = (id, event) => {
    const notification = liveNotifications.get(id);
    if (!notification)
        return;
    const type = notificationEvents[event];
    if (type === "close" || type === "error")
        liveNotifications.delete(id);
    dispatch(notification, trustEvent(new Event(type, { cancelable: type === "click" })));
};
)js"
