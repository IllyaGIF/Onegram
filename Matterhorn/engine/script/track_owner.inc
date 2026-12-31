R"js(
let textTracks = null;
const loadTextTracks = () => {
    if (!textTracks) {
        textTracks = mh.textTrackLibrary({
            document, Event, EventTarget, trustEvent, dispatch, eventInit, eventFields, installHandlers, illegalInvocation, exception: domException, setTimeout,
            collectionProxy, listenThroughProxy, childElements: elementChildren, fetchResource,
            createRequest: address => new Request(address),
            decodeUtf8: buffer => mh.decodeUtf8(buffer, 0, buffer.byteLength),
            decodeReferences(text) {
                const holder = mh.createElement("textarea", document);
                mh.setInnerHtml(holder, "x" + text.replaceAll("<", "&lt;"));
                return holder.textContent.slice(1);
            },
            mediaStateOf: mediaElementState,
            attachShadow: element => element instanceof htmlClasses.HTMLMediaElement ? mediaShadow(element) : mh.attachShadow(element, 65),
            boxGeometry: element => mh.resizeGeometry(element),
            createElement: (name, plain) => plain ? mh.createElementNS(name, null, null, document) : mh.createElement(name, document),
            append: insertNode,
            remove: removeNode,
            setAttribute: (element, name, value) => mh.setAttribute(element, name, value),
            createObserver: callback => new MutationObserver(callback),
            createResizeObserver: callback => new ResizeObserver(callback),
            playerTracks: element => mh.media(element, 10) ?? [],
            selectPlayerTrack(element, index, chosen) { mh.media(element, 11, index, +chosen); },
        });
    }
    return textTracks;
};
const textTrackInterfaces = ["TrackEvent", "TextTrack", "TextTrackCue", "TextTrackCueList", "TextTrackList", "VTTCue", "VTTRegion",
    "AudioTrack", "AudioTrackList", "VideoTrack", "VideoTrackList"];
const strayTracks = new Set();
const mediaParent = element => {
    const parent = element.parentNode;
    return parent instanceof htmlClasses.HTMLMediaElement ? parent : null;
};
const settleTracks = () => {
    queueMicrotask(() => {
        for (const element of strayTracks) {
            const parent = mediaParent(element);
            if (!parent)
                continue;
            strayTracks.delete(element);
            loadTextTracks().adopt(parent);
        }
        watchInsertion(insertionWatcher.tracks, strayTracks.size > 0);
    });
};
const adoptTextTracks = media => {
    if (media instanceof htmlClasses.HTMLMediaElement && !textTracks?.adopted(media) && elementChildren(media).some(child => child.localName === "track"))
        loadTextTracks().adopt(media);
};
const noteTrack = element => {
    const parent = mediaParent(element);
    if (parent) {
        adoptTextTracks(parent);
        return;
    }
    strayTracks.add(element);
    watchInsertion(insertionWatcher.tracks, true);
};
defineElementClass("HTMLTrackElement", ["track"], (base) => class extends base {
    get src() { return reflectedTrackSource.get.call(this); }
    set src(value) {
        noteTrack(this);
        loadTextTracks().sourceChanged(this, () => reflectedTrackSource.set.call(this, value));
    }
    get default() { return mh.getAttribute(this, "default") !== null; }
    set default(value) {
        noteTrack(this);
        this.toggleAttribute("default", !!value);
    }
    get readyState() { return textTracks ? textTracks.readyState(this) : 0; }
    get track() {
        noteTrack(this);
        return loadTextTracks().track(this);
    }
});
reflect(htmlClasses.HTMLTrackElement.prototype, "kind", "kind", "enumerated",
    { values: ["subtitles", "captions", "descriptions", "chapters", "metadata"], missing: "subtitles", invalid: "metadata" });
reflect(htmlClasses.HTMLTrackElement.prototype, "srclang");
reflect(htmlClasses.HTMLTrackElement.prototype, "label");
const reflectedTrackSource = (() => {
    const holder = {};
    reflect(holder, "src", "src", "url");
    return Object.getOwnPropertyDescriptor(holder, "src");
})();
for (const [name, value] of [["NONE", 0], ["LOADING", 1], ["LOADED", 2], ["ERROR", 3]]) {
    Object.defineProperty(htmlClasses.HTMLTrackElement, name, { value, enumerable: true });
    Object.defineProperty(htmlClasses.HTMLTrackElement.prototype, name, { value, enumerable: true });
}
Object.defineProperties(htmlClasses.HTMLMediaElement.prototype, Object.getOwnPropertyDescriptors({
    get textTracks() {
        mediaElementState(this);
        return loadTextTracks().textTracks(this);
    },
    get audioTracks() { return loadTextTracks().audioTracks(this); },
    get videoTracks() { return loadTextTracks().videoTracks(this); },
    removeTextTrack(track) {
        if (!arguments.length)
            throw new TypeError("Failed to execute 'removeTextTrack' on 'HTMLMediaElement': 1 argument required, but only 0 present.");
        loadTextTracks().removeTextTrack(this, track);
    },
    addTextTrack(kind, label = "", language = "") {
        if (!arguments.length)
            throw new TypeError("Failed to execute 'addTextTrack' on 'HTMLMediaElement': 1 argument required, but only 0 present.");
        return loadTextTracks().addTextTrack(this, kind, label, language);
    },
}));
)js"
