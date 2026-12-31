R"js(
const mediaControls = new Map();
const mediaControlsTime = 3000;
const mediaShadow = element => mediaElementState(element).shadow ??= mh.attachShadow(element, 65);
const mediaIcon = path => `<svg viewBox="0 0 24 24" width="28" height="28" style="display:block;pointer-events:none"><path fill="#fff" d="${path}"/></svg>`;
const mediaIcons = {
    play: mediaIcon("M8 5v14l11-7z"),
    pause: mediaIcon("M6 5h4v14H6zM14 5h4v14h-4z"),
    sound: mediaIcon("M4 9v6h4l5 5V4L8 9zM16 8.5a4 4 0 0 1 0 7z"),
    muted: mediaIcon("M4 9v6h4l5 5V4L8 9zM16 9l1.2-1.2 5 5-1.2 1.2zM21 7.800l1.200 1.200-5 5L16 12.800z"),
    enter: mediaIcon("M5 5h6v2H7v4H5zM13 17h4v-4h2v6h-6z"),
    leave: mediaIcon("M9 5h2v6H5V9h4zM13 13h6v2h-4v4h-2z"),
};
const mediaButtonStyle = "display:block;flex:none;box-sizing:border-box;width:48px;height:48px;padding:10px;cursor:pointer;touch-action:manipulation";
const mediaControlsMarkup = `<div style="position:absolute;left:0;right:0;bottom:0;height:48px;display:flex;align-items:center;`
    + `background:linear-gradient(rgba(0,0,0,.45),rgba(0,0,0,.8));font:14px/48px sans-serif;color:#fff;white-space:nowrap;text-align:left;user-select:none">`
    + `<div role="button" aria-label="Play" style="${mediaButtonStyle}"></div>`
    + `<div style="flex:none;padding-right:10px"></div>`
    + `<div role="slider" aria-label="Seek" style="flex:1;min-width:20px;height:48px;position:relative;touch-action:none;cursor:pointer">`
    + `<div style="position:absolute;left:0;right:0;top:22px;height:4px;background:rgba(255,255,255,.35)"></div>`
    + `<div style="position:absolute;left:0;top:22px;height:4px;width:0;background:#fff"></div>`
    + `<div style="position:absolute;left:0;top:16px;width:16px;height:16px;margin-left:-8px;border-radius:8px;background:#fff"></div></div>`
    + `<div role="button" aria-label="Mute" style="${mediaButtonStyle}"></div>`
    + `<div role="button" aria-label="Fullscreen" style="${mediaButtonStyle}"></div></div>`;
const mediaClock = seconds => {
    if (!Number.isFinite(seconds))
        return "0:00";
    const whole = Math.floor(seconds);
    const parts = [Math.floor(whole / 60) % 60, whole % 60];
    if (whole >= 3600)
        parts.unshift(Math.floor(whole / 3600));
    return parts.map((part, index) => index ? String(part).padStart(2, "0") : part).join(":");
};
const mediaControlsWanted = element => element.localName === "video" && element.isConnected
    && (mh.getAttribute(element, "controls") !== null || currentFullscreen() === element);
const paintMediaIcon = (controls, button, icon) => {
    if (controls.icons.get(button) === icon)
        return;
    controls.icons.set(button, icon);
    mh.setInnerHtml(button, mediaIcons[icon]);
};
const paintMediaControls = (element, controls) => {
    if (!controls.shown)
        return;
    const { duration } = element;
    const time = controls.sought ?? element.currentTime;
    const share = duration > 0 && Number.isFinite(duration) ? Math.min(1, time / duration) * 100 : 0;
    paintMediaIcon(controls, controls.play, element.paused ? "play" : "pause");
    paintMediaIcon(controls, controls.sound, element.muted ? "muted" : "sound");
    paintMediaIcon(controls, controls.screen, currentFullscreen() === element ? "leave" : "enter");
    controls.clock.textContent = Number.isFinite(duration) ? `${mediaClock(time)} / ${mediaClock(duration)}` : mediaClock(time);
    controls.fill.style.width = controls.knob.style.left = `${share}%`;
};
const showMediaControls = (element, controls, shown) => {
    clearTimeout(controls.timer);
    controls.shown = shown;
    controls.panel.style.display = shown ? "flex" : "none";
    if (!shown)
        return;
    paintMediaControls(element, controls);
    controls.timer = setTimeout(() => {
        if (!element.paused && controls.sought === null)
            showMediaControls(element, controls, false);
    }, mediaControlsTime);
};
const pressMediaButton = (element, controls, button) => {
    if (button === controls.play)
        element.paused ? element.play().catch(() => {}) : element.pause();
    else if (button === controls.sound)
        element.muted = !element.muted;
    else if (currentFullscreen() === element)
        exitFullscreen(document).catch(() => {});
    else
        requestFullscreen(element).catch(() => {});
    showMediaControls(element, controls, true);
};
const seekMediaControls = (element, controls, event) => {
    const { left, width } = controls.track.getBoundingClientRect();
    controls.sought = Math.max(0, Math.min(1, (event.clientX - left) / width)) * element.duration;
    showMediaControls(element, controls, true);
};
const createMediaControls = element => {
    const layer = mh.createElement("div", document);
    mh.setAttribute(layer, "style", "position:absolute;left:0;top:0;right:0;bottom:0;overflow:hidden");
    mh.setInnerHtml(layer, mediaControlsMarkup);
    const [panel] = elementChildren(layer);
    const [play, clock, track, sound, screen] = elementChildren(panel);
    const [, fill, knob] = elementChildren(track);
    const controls = { layer, panel, play, clock, track, sound, screen, fill, knob, icons: new Map(), timer: 0, shown: false, sought: null };
    const listen = (target, type, listener) => EventTarget.prototype.addEventListener.call(target, type, listener);
    for (const type of ["click", "mousedown", "mouseup", "touchstart", "touchmove", "touchend", "pointerdown", "pointermove", "pointerup"])
        listen(panel, type, event => event.stopPropagation());
    for (const button of [play, sound, screen])
        listen(button, "click", () => pressMediaButton(element, controls, button));
    listen(track, "pointerdown", event => {
        if (Number.isFinite(element.duration))
            seekMediaControls(element, controls, event);
    });
    listen(track, "pointermove", event => {
        if (controls.sought !== null)
            seekMediaControls(element, controls, event);
    });
    listen(track, "pointerup", () => {
        if (controls.sought === null)
            return;
        element.currentTime = controls.sought;
        controls.sought = null;
        showMediaControls(element, controls, true);
    });
    listen(track, "pointercancel", () => {
        controls.sought = null;
        paintMediaControls(element, controls);
    });
    listen(layer, "click", () => showMediaControls(element, controls, !controls.shown));
    controls.update = event => event.type === "pause" ? showMediaControls(element, controls, true) : paintMediaControls(element, controls);
    for (const type of ["timeupdate", "play", "pause", "durationchange", "volumechange", "seeked", "ended"])
        listen(element, type, controls.update);
    insertNode(mediaShadow(element), layer);
    return controls;
};
const updateMediaControls = element => {
    const controls = mediaControls.get(element);
    if (mediaControlsWanted(element)) {
        if (controls) {
            showMediaControls(element, controls, true);
            return;
        }
        const created = createMediaControls(element);
        mediaControls.set(element, created);
        showMediaControls(element, created, true);
    } else if (controls) {
        clearTimeout(controls.timer);
        for (const type of ["timeupdate", "play", "pause", "durationchange", "volumechange", "seeked", "ended"])
            element.removeEventListener(type, controls.update);
        removeNode(controls.layer);
        mediaControls.delete(element);
    }
};
)js"
