.pragma library

function circle(cx, cy, r) {
    return "M" + (cx - r) + " " + cy + "a" + r + " " + r + " 0 1 0 " + (2 * r) + " 0a" + r + " " + r + " 0 1 0 " + (-2 * r) + " 0z"
}

function roundRect(x, y, w, h, r) {
    return "M" + (x + r) + " " + y + "h" + (w - 2 * r) + "a" + r + " " + r + " 0 0 1 " + r + " " + r
        + "v" + (h - 2 * r) + "a" + r + " " + r + " 0 0 1 " + (-r) + " " + r
        + "h" + (2 * r - w) + "a" + r + " " + r + " 0 0 1 " + (-r) + " " + (-r)
        + "v" + (2 * r - h) + "a" + r + " " + r + " 0 0 1 " + r + " " + (-r) + "z"
}

var chevronDown = "M6 9l6 6 6-6"
var more = circle(12, 5, 1.8) + circle(12, 12, 1.8) + circle(12, 19, 1.8)
var shuffle = "M16 4h4v4M4 20L20 4M20 16v4h-4M14.5 14.5L20 20M4 4l5 5"
var repeat = "M17 2l3 3-3 3M4 11V9a4 4 0 0 1 4-4h12M7 22l-3-3 3-3M20 13v2a4 4 0 0 1-4 4H4"
var reverse = "M7 4v16M3 16l4 4 4-4M13 6h8M13 11h6M13 16h4"
var previous = roundRect(5, 5.5, 2.6, 13, 1.2) + "M19 6.6v10.8a1 1 0 0 1-1.55.84l-8.1-5.4a1 1 0 0 1 0-1.68l8.1-5.4A1 1 0 0 1 19 6.6z"
var next = roundRect(16.4, 5.5, 2.6, 13, 1.2) + "M5 6.6v10.8a1 1 0 0 0 1.55.84l8.1-5.4a1 1 0 0 0 0-1.68l-8.1-5.4A1 1 0 0 0 5 6.6z"
var play = "M8 5.8v12.4a1 1 0 0 0 1.54.84l9.6-6.2a1 1 0 0 0 0-1.68l-9.6-6.2A1 1 0 0 0 8 5.8z"
var pause = roundRect(6, 5, 4.6, 14, 1.6) + roundRect(13.4, 5, 4.6, 14, 1.6)
var note = "M9 17V5l11-2v12" + circle(6.5, 17, 2.5) + circle(17.5, 15, 2.5)
