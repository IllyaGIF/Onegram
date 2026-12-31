R"js((function (platform) {
"use strict";
const { document, Event, EventTarget, trustEvent, dispatch, eventInit, eventFields, installHandlers, illegalInvocation, exception, setTimeout,
    collectionProxy, listenThroughProxy, childElements, fetchResource, createRequest, decodeUtf8, decodeReferences, mediaStateOf, attachShadow, boxGeometry, createElement, append, remove, setAttribute,
    createObserver, createResizeObserver, playerTracks, selectPlayerTrack } = platform;
const trackKinds = ["subtitles", "captions", "descriptions", "chapters", "metadata"];
const trackModes = ["disabled", "hidden", "showing"];
const readiness = { NONE: 0, LOADING: 1, LOADED: 2, ERROR: 3 };
const defineMembers = (target, members) => {
    for (const [name, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(members)))
        Object.defineProperty(target, name, Object.assign(descriptor, { enumerable: true, configurable: true }));
};
const defineTag = (constructor, name) => {
    for (const member of Object.getOwnPropertyNames(constructor.prototype)) {
        if (member !== "constructor")
            Object.defineProperty(constructor.prototype, member, { enumerable: true });
    }
    Object.defineProperty(constructor.prototype, Symbol.toStringTag, { configurable: true, value: name });
};
const defineHandlers = (prototype, names, check) => {
    installHandlers(prototype, names);
    for (const name of names) {
        const { get, set } = Object.getOwnPropertyDescriptor(prototype, "on" + name);
        defineMembers(prototype, {
            get ["on" + name]() { check(this); return get.call(this); },
            set ["on" + name](value) { check(this); set.call(this, value); },
        });
    }
};
const slots = () => {
    const values = new WeakMap();
    const read = receiver => {
        const value = values.get(receiver);
        if (!value)
            throw illegalInvocation();
        return value;
    };
    return { values, read };
};
const queue = action => { setTimeout(action, 0); };
const required = (count, needed, operation) => {
    if (count < needed)
        throw new TypeError(`Failed to execute ${operation}: ${needed} argument${needed > 1 ? "s" : ""} required, but only ${count} present.`);
};
const finite = value => {
    const number = +value;
    if (!Number.isFinite(number))
        throw new TypeError("The provided double value is non-finite.");
    return number;
};
const token = {};

class TrackEvent extends Event {
    constructor(type, init = {}) {
        super(type, init);
        eventInit(this, { track: init?.track ?? null });
    }
}
eventFields(TrackEvent, ["track"]);
defineTag(TrackEvent, "TrackEvent");

const cueSlots = slots(), regionSlots = slots(), listSlots = slots(), trackSlots = slots(), mediaTracks = new WeakMap(), elementTracks = new WeakMap();
const cueOf = cueSlots.read, trackOf = trackSlots.read;

const indexedList = (constructor, items) => {
    const target = Object.create(constructor.prototype);
    const list = collectionProxy(target, () => items);
    listSlots.values.set(list, items);
    listSlots.values.set(target, items);
    return list;
};
const defineListInterface = (name, base, lookup) => {
    const constructor = { [name]: class extends (base ?? Object) {
        constructor(key) {
            if (key !== token)
                throw new TypeError("Illegal constructor");
            super();
        }
    } }[name];
    if (!base) {
        Object.setPrototypeOf(constructor, Function.prototype);
        Object.setPrototypeOf(constructor.prototype, Object.prototype);
    }
    defineMembers(constructor.prototype, {
        get length() { return listSlots.read(this).length; },
        [lookup](id) {
            required(arguments.length, 1, `'${lookup}' on '${name}'`);
            const items = listSlots.read(this), key = String(id);
            return key === "" && lookup === "getCueById" ? null : items.find(item => item.id === key) ?? null;
        },
    });
    Object.defineProperty(constructor.prototype, Symbol.iterator, { configurable: true, writable: true, value: Array.prototype[Symbol.iterator] });
    defineTag(constructor, name);
    return constructor;
};
const TextTrackCueList = defineListInterface("TextTrackCueList", null, "getCueById");
const TextTrackList = defineListInterface("TextTrackList", EventTarget, "getTrackById");
const AudioTrackList = defineListInterface("AudioTrackList", EventTarget, "getTrackById");
const VideoTrackList = defineListInterface("VideoTrackList", EventTarget, "getTrackById");
for (const constructor of [TextTrackList, AudioTrackList, VideoTrackList])
    defineHandlers(constructor.prototype, ["change", "addtrack", "removetrack"], listSlots.read);
const eventList = (constructor, items) => {
    const target = new constructor(token);
    const list = collectionProxy(target, () => items);
    listenThroughProxy(list);
    listSlots.values.set(list, items);
    listSlots.values.set(target, items);
    return list;
};
const announceTrack = (list, type, track) => queue(() => dispatch(list, trustEvent(new TrackEvent(type, { track }))));

const beforeCue = (first, second) => {
    const a = cueOf(first), b = cueOf(second);
    return a.start - b.start || b.end - a.end || a.order - b.order;
};
const placeCue = (items, cue) => {
    let low = 0, high = items.length;
    while (low < high) {
        const middle = low + high >> 1;
        if (beforeCue(items[middle], cue) <= 0)
            low = middle + 1;
        else
            high = middle;
    }
    items.splice(low, 0, cue);
};
let cueOrder = 0;
const mediaOf = state => state.media ? mediaTracks.get(state.media) ?? null : null;
const cueChanged = (cue, state, timed = false) => {
    dropBox(state);
    if (!state.track)
        return;
    const track = trackOf(state.track);
    if (timed) {
        track.items.splice(track.items.indexOf(cue), 1);
        placeCue(track.items, cue);
    }
    const entry = mediaOf(track);
    if (entry && track.mode !== "disabled")
        scheduleUpdate(entry);
};

class TextTrackCue extends EventTarget {
    constructor(key, start, end) {
        if (key !== token)
            throw new TypeError("Illegal constructor");
        super();
        cueSlots.values.set(this, { id: "", start, end, pauseOnExit: false, track: null, active: false, missed: false, order: 0, box: null });
    }
    get track() { return cueOf(this).track; }
    get id() { return cueOf(this).id; }
    set id(value) { const state = cueOf(this); state.id = String(value); cueChanged(this, state); }
    get startTime() { return cueOf(this).start; }
    set startTime(value) { const state = cueOf(this); state.start = finite(value); cueChanged(this, state, true); }
    get endTime() { return cueOf(this).end; }
    set endTime(value) { const state = cueOf(this); state.end = endingTime(value); cueChanged(this, state, true); }
    get pauseOnExit() { return cueOf(this).pauseOnExit; }
    set pauseOnExit(value) { cueOf(this).pauseOnExit = !!value; }
}
const endingTime = value => {
    const number = +value;
    if (Number.isNaN(number) || number === -Infinity)
        throw new TypeError("The provided value is not a valid end time.");
    return number;
};
defineHandlers(TextTrackCue.prototype, ["enter", "exit"], cueOf);
defineTag(TextTrackCue, "TextTrackCue");

const percentage = value => {
    const number = finite(value);
    if (number < 0 || number > 100)
        throw exception("The value provided is outside the range [0, 100].", "IndexSizeError");
    return number;
};
const enumeration = values => (value, former) => { const text = String(value); return values.includes(text) ? text : former; };
const orAuto = convert => value => value === "auto" ? value : typeof value === "string" && value.trim() === "" ? convert(value) : convert(value);
const cueSettings = {
    region: [null, value => {
        if (value === null || value === undefined)
            return null;
        regionSlots.read(value);
        return value;
    }],
    vertical: ["", enumeration(["", "rl", "lr"])],
    snapToLines: [true, Boolean],
    line: ["auto", orAuto(finite)],
    lineAlign: ["start", enumeration(["start", "center", "end"])],
    position: ["auto", orAuto(percentage)],
    positionAlign: ["auto", enumeration(["line-left", "center", "line-right", "auto"])],
    size: [100, percentage],
    align: ["center", enumeration(["start", "center", "end", "left", "right"])],
};
class VTTCue extends TextTrackCue {
    constructor(startTime, endTime, text) {
        required(arguments.length, 3, "constructor 'VTTCue'");
        super(token, finite(startTime), endingTime(endTime));
        const state = cueOf(this);
        state.settings = {};
        for (const name in cueSettings)
            state.settings[name] = cueSettings[name][0];
        state.text = String(text);
    }
    get text() { return settingsOf(this).text; }
    set text(value) { const state = settingsOf(this); state.text = String(value); cueChanged(this, state); }
    getCueAsHTML() {
        const fragment = document.createDocumentFragment();
        if (settingsOf(this).text === "")
            append(fragment, document.createTextNode(""));
        buildCueNodes(parseCueText(settingsOf(this).text), fragment, false);
        return fragment;
    }
}
const settingsOf = cue => {
    const state = cueOf(cue);
    if (!state.settings)
        throw illegalInvocation();
    return state;
};
for (const [name, [, convert]] of Object.entries(cueSettings)) {
    defineMembers(VTTCue.prototype, {
        get [name]() { return settingsOf(this).settings[name]; },
        set [name](value) {
            const state = settingsOf(this);
            state.settings[name] = convert(value, state.settings[name]);
            cueChanged(this, state);
        },
    });
}
defineTag(VTTCue, "VTTCue");

const regionSettings = {
    id: ["", String],
    width: [100, percentage],
    lines: [3, value => +value >>> 0],
    regionAnchorX: [0, percentage],
    regionAnchorY: [100, percentage],
    viewportAnchorX: [0, percentage],
    viewportAnchorY: [100, percentage],
    scroll: ["", enumeration(["", "up"])],
};
class VTTRegion {
    constructor() {
        const values = {};
        for (const name in regionSettings)
            values[name] = regionSettings[name][0];
        regionSlots.values.set(this, values);
    }
}
for (const [name, [, convert]] of Object.entries(regionSettings)) {
    defineMembers(VTTRegion.prototype, {
        get [name]() { return regionSlots.read(this)[name]; },
        set [name](value) { const values = regionSlots.read(this); values[name] = convert(value, values[name]); },
    });
}
defineTag(VTTRegion, "VTTRegion");
)js"
R"js(
const timestampPattern = "(?:(\\d+):)?([0-5]\\d):([0-5]\\d)\\.(\\d{3})(?!\\d)";
const timingLine = new RegExp(`^[ \\t\\f]*${timestampPattern}[ \\t\\f]*-->[ \\t\\f]*${timestampPattern}(.*)$`);
const loneTimestamp = new RegExp(`^${timestampPattern}$`);
const seconds = (hours, minutes, whole, fraction) => (hours === undefined ? 0 : +hours * 3600) + +minutes * 60 + +whole + +fraction / 1000;
const parsePercentage = text => {
    const match = /^(\d+(?:\.\d+)?)%$/.exec(text);
    return match && +match[1] <= 100 ? +match[1] : null;
};
const parseAnchor = text => {
    const comma = text.indexOf(",");
    const x = parsePercentage(text.slice(0, comma)), y = parsePercentage(text.slice(comma + 1));
    return comma < 0 || x === null || y === null ? null : [x, y];
};
const eachSetting = (text, apply) => {
    for (const setting of text.split(/[ \t\n\f\r]+/)) {
        const colon = setting.indexOf(":");
        if (colon > 0 && colon < setting.length - 1)
            apply(setting.slice(0, colon), setting.slice(colon + 1));
    }
};
const splitAlignment = (value, names) => {
    const comma = value.indexOf(",");
    if (comma < 0)
        return [value, undefined];
    const alignment = value.slice(comma + 1);
    return names.includes(alignment) ? [value.slice(0, comma), alignment] : null;
};
const applyCueSetting = (settings, regions, name, value) => {
    if (name === "region") {
        settings.region = regions.findLast(region => region.id === value) ?? null;
    } else if (name === "vertical") {
        if (value === "rl" || value === "lr")
            settings.vertical = value;
    } else if (name === "line") {
        const parts = splitAlignment(value, ["start", "center", "end"]);
        if (!parts)
            return;
        const percent = parsePercentage(parts[0]);
        if (percent === null && (!/^-?\d+(?:\.\d+)?$/.test(parts[0]) || !Number.isFinite(+parts[0])))
            return;
        settings.line = percent ?? +parts[0] + 0;
        settings.snapToLines = percent === null;
        if (parts[1])
            settings.lineAlign = parts[1];
    } else if (name === "position") {
        const parts = splitAlignment(value, ["line-left", "center", "line-right"]);
        const percent = parts && parsePercentage(parts[0]);
        if (!parts || percent === null)
            return;
        settings.position = percent;
        if (parts[1])
            settings.positionAlign = parts[1];
    } else if (name === "size") {
        settings.size = parsePercentage(value) ?? settings.size;
    } else if (name === "align") {
        settings.align = cueSettings.align[1](value, settings.align);
    }
};
const parseTimings = (line, id, regions) => {
    const match = timingLine.exec(line);
    if (!match)
        return null;
    const cue = new VTTCue(seconds(...match.slice(1, 5)), seconds(...match.slice(5, 9)), "");
    const state = cueOf(cue), { settings } = state;
    state.id = id;
    eachSetting(match[9], (name, value) => applyCueSetting(settings, regions, name, value));
    if (settings.region && (settings.line !== "auto" || settings.size !== 100 || settings.vertical))
        settings.region = null;
    return cue;
};
const parseRegion = text => {
    const region = new VTTRegion(), values = regionSlots.read(region);
    eachSetting(text, (name, value) => {
        const anchor = name === "regionanchor" || name === "viewportanchor" ? parseAnchor(value) : null;
        if (name === "id")
            values.id = value;
        else if (name === "width")
            values.width = parsePercentage(value) ?? values.width;
        else if (name === "lines" && /^\d+$/.test(value))
            values.lines = +value;
        else if (name === "scroll" && value === "up")
            values.scroll = value;
        else if (anchor && name === "regionanchor")
            [values.regionAnchorX, values.regionAnchorY] = anchor;
        else if (anchor)
            [values.viewportAnchorX, values.viewportAnchorY] = anchor;
    });
    return region;
};
const parseFile = source => {
    const lines = source.replace(/\0/g, "\uFFFD").replace(/\r\n?/g, "\n").split("\n");
    if (!/^WEBVTT(?:[ \t]|$)/.test(lines[0]))
        return null;
    const cues = [], regions = [], styles = [];
    let position = 1, seenCue = false;
    const collectBlock = inHeader => {
        let count = 0, buffer = "", seenArrow = false, cue = null, kind = null, former = "", previous = position;
        while (position < lines.length) {
            const line = lines[position++];
            ++count;
            if (line.includes("-->")) {
                if (inHeader || !(count === 1 || (count === 2 && !seenArrow))) {
                    position = previous;
                    break;
                }
                seenArrow = true;
                previous = position;
                cue = parseTimings(line, buffer, regions);
                if (cue) {
                    buffer = "";
                    seenCue = true;
                }
            } else if (line === "") {
                break;
            } else {
                if (!kind && !seenCue && (inHeader || count === 2) && /^(?:STYLE|REGION)[ \t\f]*$/.test(former)) {
                    kind = former.trim();
                    buffer = "";
                }
                former = line;
                buffer += buffer === "" ? line : "\n" + line;
                previous = position;
            }
        }
        if (cue) {
            cueOf(cue).text = buffer;
            cues.push(cue);
        } else if (kind === "STYLE") {
            styles.push(buffer);
        } else if (kind === "REGION") {
            regions.push(parseRegion(buffer));
        }
    };
    if (lines[position] !== "" && position < lines.length)
        collectBlock(true);
    while (position < lines.length) {
        if (lines[position] === "")
            ++position;
        else
            collectBlock(false);
    }
    return { cues, styles };
};

const cueTags = ["c", "i", "b", "u", "ruby", "rt", "v", "lang"];
const parseCueText = text => {
    const root = { name: "", children: [] }, languages = [];
    const pattern = /<([^>]*)>?|[^<]+/g;
    const path = [root];
    for (const match of text.matchAll(pattern)) {
        const current = path[path.length - 1];
        if (match[1] === undefined) {
            current.children.push({ text: match[0].includes("&") ? decodeReferences(match[0]) : match[0] });
            continue;
        }
        const [, body] = match;
        if (body[0] === "/") {
            const name = body.slice(1);
            if (name === current.name && path.length > 1) {
                path.pop();
            } else if (name === "ruby" && current.name === "rt") {
                path.length -= 2;
            } else {
                continue;
            }
            if (name === "lang")
                languages.pop();
            continue;
        }
        if (/^\d/.test(body)) {
            const time = loneTimestamp.exec(body);
            if (time)
                current.children.push({ time: seconds(...time.slice(1)) });
            continue;
        }
        const [, head, rest] = /^([^ \t\n\f\r]*)([^]*)$/.exec(body);
        const [name, ...classes] = head.split(".");
        if (!cueTags.includes(name) || (name === "rt" && current.name !== "ruby"))
            continue;
        const node = { name, classes: classes.filter(Boolean), children: [] };
        if (name === "v" || name === "lang") {
            const annotation = (rest.includes("&") ? decodeReferences(rest) : rest).trim().replace(/[ \t\n\f\r]+/g, " ");
            node.annotation = annotation;
            if (name === "lang")
                languages.push(annotation);
        }
        current.children.push(node);
        path.push(node);
    }
    return root;
};
const timestampText = time => {
    const milliseconds = Math.round(time * 1000);
    const part = (value, size) => String(value).padStart(size, "0");
    return `${part(Math.floor(milliseconds / 3600000), 2)}:${part(Math.floor(milliseconds / 60000) % 60, 2)}:${part(Math.floor(milliseconds / 1000) % 60, 2)}.${part(milliseconds % 1000, 3)}`;
};
const elementNames = { c: "span", v: "span", lang: "span" };
const buildCueNodes = (tree, parent, rendered, moment = null) => {
    for (const node of tree.children) {
        if (node.text !== undefined) {
            append(parent, document.createTextNode(node.text));
        } else if (node.time !== undefined) {
            if (rendered)
                moment.after = node.time > moment.now;
            else
                append(parent, document.createProcessingInstruction("timestamp", timestampText(node.time)));
        } else {
            const plain = rendered && elementNames[node.name] !== undefined;
            const element = createElement(rendered ? node.name : elementNames[node.name] ?? node.name, plain);
            if (node.classes.length)
                element.setAttribute("class", node.classes.join(" "));
            if (node.annotation !== undefined)
                element.setAttribute(node.name === "lang" ? "lang" : rendered ? "voice" : "title", node.annotation);
            if (rendered && moment.timed)
                element.setAttribute("timing", moment.after ? "future" : "past");
            buildCueNodes(node, element, rendered, moment);
            append(parent, element);
        }
    }
};
)js"
R"js(
class TextTrack extends EventTarget {
    constructor(key, state) {
        if (key !== token)
            throw new TypeError("Illegal constructor");
        super();
        const items = [], active = [];
        trackSlots.values.set(this, Object.assign(state, { mode: "disabled", items, active, cues: indexedList(TextTrackCueList, items),
            activeCues: indexedList(TextTrackCueList, active), media: null, styles: [], configured: false }));
    }
    get kind() { const { element, kind } = trackOf(this); return element ? element.kind : kind; }
    get label() { const { element, label } = trackOf(this); return element ? element.label : label; }
    get language() { const { element, language } = trackOf(this); return element ? element.srclang : language; }
    get id() { const { element, id } = trackOf(this); return element ? element.id : id ?? ""; }
    get inBandMetadataTrackDispatchType() { trackOf(this); return ""; }
    get mode() { return trackOf(this).mode; }
    set mode(value) {
        const state = trackOf(this), mode = String(value);
        if (!trackModes.includes(mode))
            return;
        state.configured = true;
        changeMode(this, state, mode);
    }
    get cues() { const { mode, cues } = trackOf(this); return mode === "disabled" ? null : cues; }
    get activeCues() { const { mode, activeCues } = trackOf(this); return mode === "disabled" ? null : activeCues; }
    addCue(cue) {
        required(arguments.length, 1, "'addCue' on 'TextTrack'");
        const state = trackOf(this), added = cueOf(cue);
        if (added.track)
            trackOf(added.track).items.splice(trackOf(added.track).items.indexOf(cue), 1);
        const former = added.track && added.track !== this ? trackOf(added.track) : null;
        added.track = this;
        added.order = ++cueOrder;
        added.active = false;
        dropBox(added);
        placeCue(state.items, cue);
        if (former)
            refreshActive(former);
        const entry = mediaOf(state);
        if (!entry || state.mode === "disabled")
            return;
        const { time } = mediaStateOf(entry.media);
        if (added.start <= time && time < added.end)
            march(entry, false);
        else
            entry.boundary = Math.min(entry.boundary, added.start > time ? added.start : Infinity);
    }
    removeCue(cue) {
        required(arguments.length, 1, "'removeCue' on 'TextTrack'");
        const state = trackOf(this), removed = cueOf(cue);
        if (removed.track !== this)
            throw exception("The specified cue is not listed in the TextTrack's list of cues.", "NotFoundError");
        state.items.splice(state.items.indexOf(cue), 1);
        releaseCue(removed);
        refreshActive(state);
        cuesChanged(state);
    }
}
defineHandlers(TextTrack.prototype, ["cuechange"], trackOf);
defineTag(TextTrack, "TextTrack");
const releaseCue = state => {
    state.track = null;
    state.active = false;
    dropBox(state);
};
const deactivate = state => {
    for (const cue of state.items) {
        cueOf(cue).active = false;
        dropBox(cueOf(cue));
    }
    state.active.length = 0;
};
const refreshActive = state => {
    state.active.length = 0;
    for (const cue of state.items) {
        if (cueOf(cue).active)
            state.active.push(cue);
    }
};
const cuesChanged = state => {
    const entry = mediaOf(state);
    if (entry && state.mode !== "disabled")
        scheduleUpdate(entry);
};
const changeMode = (track, state, mode) => {
    if (state.mode === mode)
        return;
    state.mode = mode;
    if (mode === "disabled")
        deactivate(state);
    const entry = mediaOf(state);
    if (entry) {
        if (!entry.changeQueued) {
            entry.changeQueued = true;
            queue(() => {
                entry.changeQueued = false;
                dispatch(entry.list, trustEvent(new Event("change")));
            });
        }
        scheduleUpdate(entry);
    }
    if (state.element)
        loadTrack(state.element);
};

const elementState = element => {
    let state = elementTracks.get(element);
    if (!state) {
        const track = new TextTrack(token, { element });
        elementTracks.set(element, state = { track, ready: readiness.NONE, generation: 0, queued: false, source: undefined, captured: null });
    }
    return state;
};
const clearCues = state => {
    for (const cue of state.items)
        releaseCue(cueOf(cue));
    state.items.length = state.active.length = 0;
    state.styles = [];
    cuesChanged(state);
};
const loadTrack = element => {
    const state = elementState(element), track = trackOf(state.track);
    if (state.queued || state.ready !== readiness.NONE || track.mode === "disabled" || !track.media)
        return;
    state.queued = true;
    const generation = state.generation;
    queueMicrotask(() => {
        state.queued = false;
        if (state.generation !== generation) {
            loadTrack(element);
            return;
        }
        if (track.mode === "disabled" || !track.media)
            return;
        state.ready = readiness.LOADING;
        state.source = element.getAttribute("src");
        const finish = parsed => queue(() => {
            if (state.generation !== generation)
                return;
            if (parsed) {
                for (const cue of parsed.cues) {
                    const added = cueOf(cue);
                    added.track = state.track;
                    added.order = ++cueOrder;
                    placeCue(track.items, cue);
                }
                track.styles = parsed.styles;
                cuesChanged(track);
            }
            state.ready = parsed ? readiness.LOADED : readiness.ERROR;
            dispatch(element, trustEvent(new Event(parsed ? "load" : "error")));
        });
        const address = element.src;
        if (!element.getAttribute("src") || !address) {
            finish(null);
            return;
        }
        const access = track.media.crossOrigin;
        fetchResource(state.captured ?? address, { mode: access === null ? "same-origin" : "cors", credentials: access === "use-credentials" ? "include" : "same-origin" }, "track")
            .then(response => response.ok ? response.arrayBuffer() : null)
            .then(buffer => finish(buffer && parseFile(decodeUtf8(buffer))), () => finish(null));
    });
};
const sourceChanged = element => {
    const state = elementState(element), track = trackOf(state.track);
    const generation = ++state.generation, aborted = state.ready === readiness.LOADING && track.mode !== "disabled";
    const address = element.src;
    state.source = element.getAttribute("src");
    state.captured = address.startsWith("blob:") ? createRequest(address) : null;
    clearCues(track);
    if (!aborted) {
        state.ready = readiness.NONE;
        loadTrack(element);
        return;
    }
    queue(() => {
        state.ready = readiness.ERROR;
        dispatch(element, trustEvent(new Event("error")));
        if (state.generation !== generation)
            return;
        state.ready = readiness.NONE;
        loadTrack(element);
    });
};

const entryOf = media => {
    let entry = mediaTracks.get(media);
    if (!entry) {
        const items = [];
        entry = { media, items, list: eventList(TextTrackList, items), added: [], elements: [], last: 0, queued: false,
            changeQueued: false, shown: false, boundary: 0, origin: null, root: null, boxes: new Map(), size: null, resize: null, audio: null, video: null };
        mediaTracks.set(media, entry);
        createObserver(() => syncTracks(entry)).observe(media, { childList: true, subtree: true, attributes: true, attributeFilter: ["src", "default"] });
        syncTracks(entry);
    }
    return entry;
};
const syncTracks = entry => {
    const { media, items } = entry;
    const present = childElements(media).filter(child => child.localName === "track" && child.track !== undefined);
    const former = entry.elements;
    if (present.length !== former.length || present.some((element, index) => element !== former[index])) {
        entry.elements = present;
        items.splice(0, items.length, ...present.map(element => elementState(element).track), ...entry.added);
        for (const element of former) {
            if (present.includes(element))
                continue;
            const { track } = elementState(element), state = trackOf(track);
            if (state.media === media)
                state.media = null;
            deactivate(state);
            announceTrack(entry.list, "removetrack", track);
        }
        for (const element of present) {
            if (former.includes(element))
                continue;
            const { track } = elementState(element);
            trackOf(track).media = media;
            announceTrack(entry.list, "addtrack", track);
        }
        scheduleUpdate(entry);
    }
    if (!entry.selecting && present.some(element => !trackOf(elementState(element).track).configured)) {
        entry.selecting = true;
        queue(() => {
            entry.selecting = false;
            selectTracks(entry);
        });
    }
    for (const element of present) {
        const { source } = elementState(element);
        if (source !== undefined && source !== element.getAttribute("src"))
            sourceChanged(element);
        else
            loadTrack(element);
    }
};
const selectTracks = entry => {
    const fresh = entry.elements.map(element => elementState(element).track).filter(track => !trackOf(track).configured && trackOf(track).element.default);
    for (const kinds of [["subtitles", "captions"], ["descriptions"]]) {
        if (entry.items.some(track => kinds.includes(track.kind) && track.mode === "showing"))
            continue;
        const chosen = fresh.find(track => kinds.includes(track.kind));
        if (chosen)
            configure(chosen, "showing");
    }
    for (const track of fresh) {
        if (track.kind === "chapters" || track.kind === "metadata")
            configure(track, "hidden");
    }
};
const configure = (track, mode) => {
    const state = trackOf(track);
    state.configured = true;
    if (state.mode === "disabled")
        changeMode(track, state, mode);
};

const scheduleUpdate = entry => {
    if (entry.queued)
        return;
    entry.queued = true;
    queueMicrotask(() => {
        entry.queued = false;
        march(entry, false);
    });
};
const march = (entry, playing, immediately = false) => {
    const { media } = entry;
    const player = mediaStateOf(media);
    const now = player.time, last = entry.last;
    playing &&= now >= last;
    const shown = !!player.started && player.ready > 0;
    entry.last = now;
    entry.shown = shown;
    const events = [], affected = new Set();
    let pauses = false, changed = false;
    for (const track of entry.items) {
        const state = trackOf(track);
        if (state.mode === "disabled")
            continue;
        let altered = false;
        for (const cue of state.items) {
            const data = cueOf(cue);
            const current = shown && data.start <= now && now < data.end;
            const missed = shown && playing && !current && !data.active && !data.missed && data.start >= last && data.start <= now && data.end <= now;
            data.missed = playing && (data.missed || missed);
            if (current === data.active && !missed)
                continue;
            affected.add(track);
            if (current || missed)
                events.push({ time: data.start, cue, data, type: "enter" });
            if (!current) {
                events.push({ time: Math.max(data.start, data.end), cue, data, type: "exit" });
                pauses ||= playing && data.pauseOnExit;
            }
            data.active = current;
            altered = true;
        }
        if (altered) {
            refreshActive(state);
            changed = true;
        }
    }
    if (pauses)
        media.pause();
    if (events.length) {
        const order = new Map();
        entry.items.forEach(track => trackOf(track).items.forEach(cue => order.set(cue, order.size)));
        events.sort((a, b) => a.time - b.time || order.get(a.cue) - order.get(b.cue) || (a.type === b.type ? 0 : a.type === "enter" ? -1 : 1));
        const tracks = entry.items.filter(track => affected.has(track));
        const announce = () => {
            for (const { cue, type } of events)
                dispatch(cue, trustEvent(new Event(type)));
            for (const track of tracks) {
                dispatch(track, trustEvent(new Event("cuechange")));
                const { element } = trackOf(track);
                if (element)
                    dispatch(element, trustEvent(new Event("cuechange")));
            }
        };
        if (immediately)
            announce();
        else
            queue(announce);
    }
    render(entry, now);
    entry.boundary = nextBoundary(entry, now);
};
const nextBoundary = (entry, now) => {
    let boundary = Infinity;
    for (const track of entry.items) {
        const state = trackOf(track);
        if (state.mode === "disabled")
            continue;
        for (const cue of state.items) {
            const { start, end } = cueOf(cue);
            if (start > now) {
                boundary = Math.min(boundary, start);
                break;
            }
            if (end > now)
                boundary = Math.min(boundary, end);
        }
    }
    for (const box of entry.boxes.keys())
        boundary = Math.min(boundary, box.next);
    return boundary;
};
)js"
R"js(
const dropBox = state => {
    if (!state.box)
        return;
    const { entry, element } = state.box;
    entry.resize.unobserve(element);
    remove(element);
    entry.boxes.delete(state.box);
    state.box = null;
};
const pixels = value => `${+value.toFixed(4)}px`;
const setStyle = (element, values) => setAttribute(element, "style", Object.entries(values).map(([name, value]) => `${name}:${value}`).join(";"));
const rightToLeft = text => {
    const strong = /[A-Za-z\u00AA\u00B5\u00BA\u00C0-\u02B8\u0370-\u058F\u0900-\u1FFF\u2C00-\uD7FF]|([\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFC])/.exec(text);
    return !!strong?.[1];
};
const redraw = entry => {
    for (const box of [...entry.boxes.values()])
        dropBox(box);
    entry.layers.forEach(({ element }) => remove(element));
    entry.layers.clear();
    render(entry, mediaStateOf(entry.media).time);
};
const captionLayer = entry => {
    if (!entry.root) {
        entry.root = attachShadow(entry.media);
        entry.layers = new Map();
        entry.resize = createResizeObserver(() => {
            const size = captionSize(entry);
            let stale = size[0] !== entry.size[0] || size[1] !== entry.size[1];
            for (const { element, extent } of entry.boxes.keys()) {
                const geometry = extent && boxGeometry(element);
                stale ||= !!extent && (Math.abs(geometry[2] - extent[0]) > .01 || Math.abs(geometry[3] - extent[1]) > .01);
            }
            if (stale)
                redraw(entry);
        });
        entry.resize.observe(entry.media);
    }
    return entry.root;
};
const captionSize = entry => {
    const geometry = boxGeometry(entry.media);
    entry.origin = [geometry[0], geometry[1]];
    return [geometry[2], geometry[3]];
};
const trackLayer = (entry, track) => {
    let layer = entry.layers.get(track);
    const { styles } = trackOf(track);
    if (layer && layer.styles === styles)
        return layer;
    if (layer) {
        for (const box of [...entry.boxes.values()]) {
            if (box.box.layer === layer)
                dropBox(box);
        }
        remove(layer.element);
    }
    const element = createElement("captions", true);
    const [width, height] = entry.size;
    const text = Math.min(width, height) * .05;
    setStyle(element, { display: "block", position: "absolute", left: pixels(entry.origin[0]), top: pixels(entry.origin[1]),
        width: pixels(width), height: pixels(height), overflow: "hidden", "pointer-events": "none", font: `${pixels(text)}/0 sans-serif`,
        color: "#fff", "text-align": "center", "white-space": "pre-line", "text-indent": 0, "text-transform": "none", "letter-spacing": "normal",
        "word-spacing": "normal", "text-shadow": "none", "text-decoration": "none", visibility: "inherit", direction: "ltr", "writing-mode": "horizontal-tb",
        "overflow-wrap": "break-word", cursor: "inherit" });
    append(captionLayer(entry), element);
    const root = attachShadow(element);
    for (const source of styles) {
        const style = createElement("style", false);
        append(style, document.createTextNode(source.replace(/@import[^;]*;?/gi, "")));
        append(root, style);
    }
    layer = { element, root, styles, regions: new Map(), text };
    entry.layers.set(track, layer);
    return layer;
};
const cuePlacement = ({ settings, text }) => {
    const { align } = settings;
    const reversed = rightToLeft(text);
    const position = settings.position !== "auto" ? settings.position : align === "left" ? 0 : align === "right" ? 100 : 50;
    const leading = align === "left" || (align === "start" && !reversed) || (align === "end" && reversed);
    const trailing = align === "right" || (align === "end" && !reversed) || (align === "start" && reversed);
    const anchor = settings.positionAlign !== "auto" ? settings.positionAlign : leading ? "line-left" : trailing ? "line-right" : "center";
    const widest = anchor === "line-left" ? 100 - position : anchor === "line-right" ? position : Math.min(position, 100 - position) * 2;
    const size = Math.min(settings.size, widest);
    return { size, offset: anchor === "line-left" ? position : anchor === "line-right" ? position - size : position - size / 2, reversed };
};
const createCueBox = (entry, layer, data, now) => {
    const tree = data.tree?.source === data.text ? data.tree.root : (data.tree = { source: data.text, root: parseCueText(data.text) }).root;
    const element = createElement("box", true), content = createElement("cue", true);
    const language = data.track.language;
    if (data.id)
        setAttribute(content, "id", data.id);
    if (language)
        setAttribute(content, "lang", language);
    const times = [];
    const visit = node => node.children?.forEach(child => { if (child.time !== undefined) times.push(child.time); else visit(child); });
    visit(tree);
    buildCueNodes(tree, content, true, { now, after: false, timed: times.length > 0 });
    append(element, content);
    const box = { entry, element, content, layer, next: times.filter(time => time > now).sort((a, b) => a - b)[0] ?? Infinity };
    data.box = box;
    entry.boxes.set(box, data);
    return box;
};
const lineCount = (content, vertical) => {
    const tops = new Set();
    for (const { top, left } of content.getClientRects())
        tops.add(vertical ? left : top);
    return Math.max(1, tops.size);
};
const overlaps = (a, b) => a.left < b.left + b.width - .01 && b.left < a.left + a.width - .01 && a.top < b.top + b.height - .01 && b.top < a.top + a.height - .01;
const occupied = (entry, box) => {
    const areas = [];
    for (const other of entry.boxes.keys()) {
        if (other !== box && other.area)
            areas.push(other.area);
    }
    return areas;
};
const snapToLines = (entry, box, data, area, vertical, trackIndex) => {
    const [width, height] = entry.size;
    const extent = vertical ? width : height, own = vertical ? area.width : area.height;
    const side = vertical ? "left" : "top";
    let step = own / lineCount(box.content, vertical);
    if (!step)
        return true;
    const { line: chosen } = data.settings;
    const line = chosen === "auto" ? -(trackIndex + 1) : Math.round(chosen);
    const reversed = data.settings.vertical === "rl";
    let start = line < 0 ? extent + (line + 1) * step - own : line * step;
    if (line < 0)
        step = -step;
    if (reversed) {
        start = extent - own - start;
        step = -step;
    }
    const others = occupied(entry, box);
    const fits = () => area[side] >= -.01 && area[side] + own <= extent + .01;
    area[side] = start;
    for (let turned = false;;) {
        if (fits() && !others.some(other => overlaps(area, other)))
            return true;
        area[side] += step;
        if (step < 0 ? area[side] < -.01 : area[side] + own > extent + .01) {
            if (turned)
                return false;
            turned = true;
            step = -step;
            area[side] = start;
        }
    }
};
const avoidOverlap = (entry, box, area) => {
    const [width, height] = entry.size;
    const others = occupied(entry, box);
    const inside = place => place.left >= -.01 && place.top >= -.01 && place.left + place.width <= width + .01 && place.top + place.height <= height + .01;
    if (inside(area) && !others.some(other => overlaps(area, other)))
        return;
    const columns = [area.left, 0, width - area.width], rows = [area.top, 0, height - area.height];
    for (const other of others) {
        columns.push(other.left - area.width, other.left + other.width);
        rows.push(other.top - area.height, other.top + other.height);
    }
    let best = null, distance = Infinity;
    for (const left of columns) {
        for (const top of rows) {
            const place = { left, top, width: area.width, height: area.height };
            const moved = Math.hypot(left - area.left, top - area.top);
            if (moved < distance && inside(place) && !others.some(other => overlaps(place, other))) {
                best = place;
                distance = moved;
            }
        }
    }
    if (best)
        Object.assign(area, best);
};
const watchExtent = (entry, box) => {
    const geometry = boxGeometry(box.element);
    box.extent = [geometry[2], geometry[3]];
    entry.resize.observe(box.element);
};
const showCue = (entry, layer, data, trackIndex, now) => {
    const { settings } = data;
    const box = createCueBox(entry, layer, data, now);
    const { element } = box;
    const { size, offset, reversed } = cuePlacement(data);
    const align = settings.align;
    const values = { display: "block", "unicode-bidi": "plaintext", "text-align": align, "text-wrap": "balance" };
    if (settings.region) {
        showInRegion(entry, layer, settings.region, element, { ...values, position: "relative", width: `${size}%`, "margin-left": `${offset}%` });
        watchExtent(entry, box);
        return;
    }
    const [width, height] = entry.size;
    const vertical = settings.vertical !== "";
    Object.assign(values, { position: "absolute", "writing-mode": vertical ? `vertical-${settings.vertical}` : "horizontal-tb",
        [vertical ? "height" : "width"]: `${size}%`, [vertical ? "top" : "left"]: `${offset}%` });
    setStyle(element, { ...values, [vertical ? "left" : "top"]: 0 });
    append(layer.root, element);
    const geometry = boxGeometry(element);
    const area = { left: vertical ? 0 : offset / 100 * width, top: vertical ? offset / 100 * height : 0, width: geometry[2], height: geometry[3] };
    let placed = true;
    if (settings.snapToLines) {
        placed = snapToLines(entry, box, data, area, vertical, trackIndex);
    } else {
        const share = (settings.line >= 0 && settings.line <= 100 ? settings.line : 100) / 100;
        const shift = settings.lineAlign === "center" ? .5 : settings.lineAlign === "end" ? 1 : 0;
        if (vertical)
            area.left = share * width - shift * area.width;
        else
            area.top = share * height - shift * area.height;
        avoidOverlap(entry, box, area);
    }
    if (!placed) {
        setStyle(element, { display: "none" });
        return;
    }
    box.area = area;
    watchExtent(entry, box);
    setStyle(element, { ...values, left: vertical ? pixels(area.left) : `${offset / 100 * width}px`, top: pixels(area.top) });
};
const showInRegion = (entry, layer, region, element, values) => {
    const settings = regionSlots.read(region);
    let shown = layer.regions.get(region);
    const [width, height] = entry.size;
    const line = height * .0533;
    if (!shown) {
        const frame = createElement("region", true), column = createElement("column", true);
        const own = settings.width / 100 * width, tall = settings.lines * line;
        setStyle(frame, { display: "block", position: "absolute", overflow: "hidden", width: pixels(own), height: pixels(tall), "line-height": pixels(line),
            left: pixels(settings.viewportAnchorX / 100 * width - settings.regionAnchorX / 100 * own),
            top: pixels(settings.viewportAnchorY / 100 * height - settings.regionAnchorY / 100 * tall) });
        setStyle(column, columnStyle);
        append(frame, column);
        append(layer.root, frame);
        layer.regions.set(region, shown = { frame, column, tall, offset: tall });
    }
    setStyle(element, values);
    append(shown.column, element);
    settleRegion(shown, settings.scroll === "up");
};
const columnStyle = { display: "block", position: "absolute", left: 0, right: 0, top: 0 };
const settleRegion = (shown, scrolls) => {
    const offset = shown.tall - boxGeometry(shown.column)[3];
    const former = shown.offset;
    shown.offset = offset;
    setStyle(shown.column, { ...columnStyle, transform: `translateY(${pixels(scrolls ? former : offset)})` });
    if (scrolls && former !== offset) {
        boxGeometry(shown.column);
        setStyle(shown.column, { ...columnStyle, transform: `translateY(${pixels(offset)})`, transition: "transform .433s linear" });
    }
};
const render = (entry, now) => {
    const { media } = entry;
    if (media.localName !== "video" || !media.isConnected)
        return;
    const showing = entry.items.filter(track => trackOf(track).mode === "showing" && ["subtitles", "captions"].includes(track.kind));
    if (!entry.root && !showing.some(track => trackOf(track).active.length))
        return;
    entry.size = captionSize(entry);
    if (!entry.size[0] || !entry.size[1])
        return;
    captionLayer(entry);
    const wanted = new Set();
    for (const track of showing) {
        for (const cue of trackOf(track).active)
            wanted.add(cueOf(cue));
    }
    const settled = new Set();
    for (const [box, data] of [...entry.boxes]) {
        if (!wanted.has(data) || now >= box.next || box.layer.styles !== trackOf(data.track).styles) {
            if (data.settings.region)
                settled.add(box.layer.regions.get(data.settings.region));
            dropBox(data);
        }
    }
    showing.forEach((track, index) => {
        for (const cue of trackOf(track).active) {
            const data = cueOf(cue);
            if (data.settings && !data.box && data.text !== "")
                showCue(entry, trackLayer(entry, track), data, index, now);
        }
    });
    for (const [track, layer] of entry.layers) {
        for (const [region, shown] of layer.regions) {
            if (!shown.column.firstChild) {
                remove(shown.frame);
                layer.regions.delete(region);
            } else if (settled.has(shown)) {
                settleRegion(shown, false);
            }
        }
        if (!showing.includes(track)) {
            remove(layer.element);
            entry.layers.delete(track);
        }
    }
};

const playerTrackState = slots();
const definePlayerTrack = (name, selection) => {
    const constructor = { [name]: class {
        constructor(key) {
            if (key !== token)
                throw new TypeError("Illegal constructor");
        }
    } }[name];
    for (const field of ["id", "kind", "label", "language"])
        defineMembers(constructor.prototype, { get [field]() { return playerTrackState.read(this)[field]; } });
    defineMembers(constructor.prototype, {
        get [selection]() { return playerTrackState.read(this).chosen; },
        set [selection](value) { choosePlayerTrack(this, playerTrackState.read(this), !!value); },
    });
    defineTag(constructor, name);
    return constructor;
};
const choosePlayerTrack = (track, state, chosen) => {
    if (state.chosen === chosen || !state.entry)
        return;
    const list = state.entry[state.audio ? "audio" : "video"];
    if (chosen && !state.audio) {
        for (const other of list.items) {
            const former = playerTrackState.read(other);
            if (former.chosen) {
                former.chosen = false;
                selectPlayerTrack(state.entry.media, former.index, false);
            }
        }
    }
    state.chosen = chosen;
    selectPlayerTrack(state.entry.media, state.index, chosen);
    queue(() => dispatch(list.list, trustEvent(new Event("change"))));
};
const AudioTrack = definePlayerTrack("AudioTrack", "enabled");
const VideoTrack = definePlayerTrack("VideoTrack", "selected");
const playerList = (media, audio) => {
    const entry = entryOf(media), name = audio ? "audio" : "video";
    if (!entry[name]) {
        const items = [];
        entry[name] = { items, list: eventList(audio ? AudioTrackList : VideoTrackList, items) };
        fillPlayerTracks(entry, name, false);
    }
    return entry[name].list;
};
const fillPlayerTracks = (entry, name, announced) => {
    const owned = entry[name];
    if (!owned || owned.items.length || mediaStateOf(entry.media).ready < 1)
        return;
    const audio = name === "audio";
    playerTracks(entry.media).forEach(([isAudio, id, language, chosen], index) => {
        if (isAudio !== audio)
            return;
        const track = new (audio ? AudioTrack : VideoTrack)(token);
        playerTrackState.values.set(track, { id, kind: owned.items.length ? "alternative" : "main", label: "", language, chosen, index, audio, entry });
        owned.items.push(track);
        if (announced)
            announceTrack(owned.list, "addtrack", track);
    });
};

return {
    adopted: media => mediaTracks.has(media),
    adopt(media) { syncTracks(entryOf(media)); },
    textTracks(media) { const entry = entryOf(media); syncTracks(entry); return entry.list; },
    audioTracks: media => playerList(media, true),
    videoTracks: media => playerList(media, false),
    addTextTrack(media, kind, label, language) {
        const name = String(kind);
        if (!trackKinds.includes(name))
            throw new TypeError(`Failed to execute 'addTextTrack' on 'HTMLMediaElement': The provided value '${name}' is not a valid enum value of type TextTrackKind.`);
        const entry = entryOf(media);
        const track = new TextTrack(token, { element: null, kind: name, label: String(label), language: String(language) });
        syncTracks(entry);
        Object.assign(trackOf(track), { media, mode: "hidden", configured: true });
        entry.added.push(track);
        entry.items.push(track);
        announceTrack(entry.list, "addtrack", track);
        return track;
    },
    removeTextTrack(media, track) {
        const state = trackOf(track), entry = mediaTracks.get(media);
        const place = entry ? entry.added.indexOf(track) : -1;
        if (place < 0)
            throw exception("The text track was not added to this media element by addTextTrack().", "NotFoundError");
        entry.added.splice(place, 1);
        entry.items.splice(entry.items.indexOf(track), 1);
        deactivate(state);
        state.media = null;
        announceTrack(entry.list, "removetrack", track);
        scheduleUpdate(entry);
    },
    track: element => elementState(element).track,
    readyState: element => elementState(element).ready,
    sourceChanged(element, change) {
        const former = element.getAttribute("src");
        change();
        if (former !== element.getAttribute("src"))
            sourceChanged(element);
    },
    moved(media, playing) {
        const entry = mediaTracks.get(media);
        if (!entry || !entry.items.length)
            return;
        const { time, ready, started } = mediaStateOf(media);
        if (time >= entry.last && time < entry.boundary && entry.shown === (!!started && ready > 0))
            entry.last = time;
        else
            march(entry, playing, true);
    },
    metadata(media) {
        const entry = mediaTracks.get(media);
        if (!entry)
            return;
        fillPlayerTracks(entry, "audio", true);
        fillPlayerTracks(entry, "video", true);
    },
    delay(media, now, rate) {
        const entry = mediaTracks.get(media);
        return entry && entry.items.length ? Math.max(0, (entry.boundary - now) * 1000 / rate) : Infinity;
    },
    loading(media) {
        const entry = mediaTracks.get(media);
        return !!entry && entry.elements.some(element => {
            const { ready, track } = elementState(element);
            return ready < readiness.LOADED && track.mode !== "disabled";
        });
    },
    reset(media) {
        const entry = mediaTracks.get(media);
        if (!entry)
            return;
        entry.last = 0;
        for (const name of ["audio", "video"]) {
            const owned = entry[name];
            for (const track of owned?.items.splice(0) ?? []) {
                playerTrackState.read(track).entry = null;
                announceTrack(owned.list, "removetrack", track);
            }
        }
        scheduleUpdate(entry);
    },
    interfaces: { TrackEvent, TextTrack, TextTrackCue, TextTrackCueList, TextTrackList, VTTCue, VTTRegion, AudioTrack, AudioTrackList, VideoTrack, VideoTrackList },
};
})
)js"
