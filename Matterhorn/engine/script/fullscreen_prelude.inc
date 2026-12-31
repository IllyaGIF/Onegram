R"js(
const fullscreenElements = [];
let fullscreenRequests = [];
let fullscreenEvents = [];
let fullscreenExits = [];
let removedFullscreen = null;
const fullscreenNamespaces = { "http://www.w3.org/2000/svg": "svg", "http://www.w3.org/1998/Math/MathML": "math" };
const fullscreenEligible = element => mh.isHtml(element) ? mh.localName(element) !== "dialog"
    : fullscreenNamespaces[element.namespaceURI] === element.localName;
const fullscreenReady = element => nodeDocument(element) === document && isInDocument(element) && !openPopovers.has(element) && mh.fullscreen();
const currentFullscreen = () => fullscreenElements[fullscreenElements.length - 1] ?? null;
const queueFullscreenEvent = (type, element) => {
    fullscreenEvents.push([type, element]);
};
const dispatchFullscreenEvents = () => {
    const events = fullscreenEvents;
    fullscreenEvents = [];
    for (const [type, element] of events) {
        const target = isInDocument(element) && nodeDocument(element) === document ? element : document;
        for (const name of [type, "webkit" + type])
            dispatch(target, trustEvent(new Event(name, { bubbles: true, composed: true })));
    }
};
const refuseFullscreen = ({ element, reject }, reason) => {
    queueFullscreenEvent("fullscreenerror", element);
    ensureFrame();
    reject(new TypeError(reason));
};
const announceVideo = (element, shown) => {
    if (!(element instanceof htmlClasses.HTMLVideoElement))
        return;
    updateMediaControls(element);
    setTimeout(() => mediaDispatch(element, shown ? "webkitbeginfullscreen" : "webkitendfullscreen"), 0);
};
const showFullscreen = (element, requested) => {
    const shown = fullscreenElements.indexOf(element);
    if (shown >= 0) {
        fullscreenElements.splice(shown, 1);
        mh.setFullscreen(element, false, fullscreenElements.length);
    }
    const popovers = dismissiblePopovers();
    hidePopoversAbove(enclosingPopover(element, popovers), false, true);
    fullscreenElements.push(element);
    noteTopLayer();
    mh.setFullscreen(element, true, fullscreenElements.length, requested && mh.isHtml(element) && mh.localName(element) === "iframe");
    announceVideo(element, true);
};
const hideFullscreen = element => {
    fullscreenElements.splice(fullscreenElements.indexOf(element), 1);
    noteTopLayer();
    mh.setFullscreen(element, false, fullscreenElements.length);
    announceVideo(element, false);
};
const finishFullscreenExit = leaving => {
    const exits = fullscreenExits;
    const element = removedFullscreen ?? leaving[0];
    fullscreenExits = [];
    removedFullscreen = null;
    leaving.forEach(hideFullscreen);
    if (element)
        queueFullscreenEvent("fullscreenchange", element);
    exits.forEach(resolve => resolve());
};
const fullscreenActions = {
    finishFullscreenRequests() {
        const requests = fullscreenRequests;
        fullscreenRequests = [];
        let entered = false;
        for (const request of requests) {
            const { element, resolve } = request;
            if (!fullscreenReady(element)) {
                refuseFullscreen(request, "The element can no longer be shown in fullscreen.");
                continue;
            }
            entered = true;
            if (currentFullscreen() !== element) {
                showFullscreen(element, true);
                queueFullscreenEvent("fullscreenchange", element);
            }
            resolve();
        }
        return entered;
    },
    enterFullscreen(element) {
        if (currentFullscreen() === element)
            return;
        showFullscreen(element, false);
        queueFullscreenEvent("fullscreenchange", element);
    },
    leaveFullscreen() { finishFullscreenExit(fullscreenElements.slice(-1)); },
    leaveAllFullscreen() { finishFullscreenExit(fullscreenElements.toReversed()); },
    announceFullscreen() {
        if (fullscreenEvents.length)
            ensureFrame();
    },
};
const removeFullscreen = node => {
    const current = currentFullscreen();
    for (const element of fullscreenElements.slice()) {
        if (!isInDocument(element) || node === element || node && node.contains(element))
            hideFullscreen(element);
    }
    if (current === currentFullscreen())
        return;
    removedFullscreen ??= current;
    mh.fullscreen(false);
};
const fullscreenOption = (value, choices, fallback) => {
    if (value === undefined)
        return fallback;
    const text = `${value}`;
    if (!choices.includes(text))
        throw new TypeError(`'${text}' is not a valid fullscreen option.`);
    return text;
};
const requestFullscreen = async (element, options) => {
    if (!(element instanceof Element))
        throw new TypeError("Illegal invocation");
    if (options !== undefined && options !== null) {
        if (typeof options !== "object" && typeof options !== "function")
            throw new TypeError("Fullscreen options must be an object.");
        fullscreenOption(options.keyboardLock, ["browser", "none"], "none");
        fullscreenOption(options.navigationUI, ["auto", "show", "hide"], "auto");
    }
    return new Promise((resolve, reject) => {
        const request = { element, resolve, reject };
        if (!fullscreenEligible(element))
            return refuseFullscreen(request, "The element does not support fullscreen.");
        if (!fullscreenReady(element))
            return refuseFullscreen(request, "Fullscreen is not available for the element.");
        if (!mh.userActivated())
            return refuseFullscreen(request, "Fullscreen requires a user gesture.");
        fullscreenRequests.push(request);
        if (!mh.fullscreen(true)) {
            fullscreenRequests.splice(fullscreenRequests.indexOf(request), 1);
            refuseFullscreen(request, "Fullscreen was refused.");
        }
    });
};
const exitFullscreen = async page => {
    if (!(page instanceof Document))
        throw new TypeError("Illegal invocation");
    if (page !== document || !currentFullscreen())
        throw new TypeError("The document is not in fullscreen.");
    return new Promise(resolve => {
        fullscreenExits.push(resolve);
        mh.fullscreen(false);
    });
};
const fullscreenElementOf = tree => {
    const element = currentFullscreen();
    if (!element || (tree instanceof ShadowRoot ? !withinShadow(element, tree) : tree !== document))
        return null;
    return retarget(element, tree);
};
const lenientGetter = (target, name, read) => definePlatformMembers(target, Object.defineProperty({}, name, {
    get() {
        if (this === target)
            throw new TypeError("Illegal invocation");
        return read.call(this);
    },
    set(value) {},
}));
definePlatformMembers(Element.prototype, {
    requestFullscreen(options = {}) { return requestFullscreen(this, options); },
    webkitRequestFullscreen() { requestFullscreen(this).catch(() => {}); },
    webkitRequestFullScreen() { requestFullscreen(this).catch(() => {}); },
});
definePlatformMembers(htmlClasses.HTMLVideoElement.prototype, {
    get webkitSupportsFullscreen() { return this.readyState > 0 && mh.fullscreen(); },
    get webkitDisplayingFullscreen() { return this === currentFullscreen(); },
    webkitEnterFullscreen() {
        if (!this.readyState)
            throw domException("The video has no metadata yet.", "InvalidStateError");
        requestFullscreen(this).catch(() => {});
    },
    webkitExitFullscreen() {
        if (this === currentFullscreen())
            exitFullscreen(document).catch(() => {});
    },
});
definePlatformMembers(Document.prototype, {
    exitFullscreen() { return exitFullscreen(this); },
    webkitExitFullscreen() { exitFullscreen(this).catch(() => {}); },
    webkitCancelFullScreen() { exitFullscreen(this).catch(() => {}); },
});
lenientGetter(Document.prototype, "fullscreenEnabled", function () { return this === document && mh.fullscreen(); });
lenientGetter(Document.prototype, "webkitFullscreenEnabled", function () { return this.fullscreenEnabled; });
lenientGetter(Document.prototype, "fullscreen", function () { return this.fullscreenElement !== null; });
lenientGetter(Document.prototype, "webkitIsFullScreen", function () { return this.fullscreen; });
lenientGetter(Document.prototype, "webkitFullscreenElement", function () { return this.fullscreenElement; });
lenientGetter(Document.prototype, "webkitCurrentFullScreenElement", function () { return this.fullscreenElement; });
for (const tree of [Document.prototype, ShadowRoot.prototype])
    lenientGetter(tree, "fullscreenElement", function () { return fullscreenElementOf(this); });
Document.prototype[Symbol.unscopables].fullscreen = true;
for (const target of [Element.prototype, Document.prototype])
    installHandlers(target, ["fullscreenchange", "fullscreenerror", "webkitfullscreenchange", "webkitfullscreenerror"]);
)js"
