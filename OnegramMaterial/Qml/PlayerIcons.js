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
var once = "M9 2h6M12 9v4l3 2M20 13a8 8 0 1 1-16 0a8 8 0 1 1 16 0"
var reverse = "M7 4v16M3 16l4 4 4-4M13 6h8M13 11h6M13 16h4"
var previous = roundRect(5, 5.5, 2.6, 13, 1.2) + "M19 6.6v10.8a1 1 0 0 1-1.55.84l-8.1-5.4a1 1 0 0 1 0-1.68l8.1-5.4A1 1 0 0 1 19 6.6z"
var next = roundRect(16.4, 5.5, 2.6, 13, 1.2) + "M5 6.6v10.8a1 1 0 0 0 1.55.84l8.1-5.4a1 1 0 0 0 0-1.68l-8.1-5.4A1 1 0 0 0 5 6.6z"
var play = "M8 5.8v12.4a1 1 0 0 0 1.54.84l9.6-6.2a1 1 0 0 0 0-1.68l-9.6-6.2A1 1 0 0 0 8 5.8z"
var pause = roundRect(6, 5, 4.6, 14, 1.6) + roundRect(13.4, 5, 4.6, 14, 1.6)
var note = "M9 17V5l11-2v12" + circle(6.5, 17, 2.5) + circle(17.5, 15, 2.5)
var heart = "M12 20.2C7.2 16.9 3.8 13.6 3.8 9.4A4.5 4.5 0 0 1 12 6.9a4.5 4.5 0 0 1 8.2 2.5c0 4.2-3.4 7.5-8.2 10.8z"
var lyrics = "M4 6h16M4 11h9M4 16h6M18.5 18.5v-7l2.5 1.2" + circle(16.5, 18.5, 2)
var queue = "M4 6h16M4 12h9M4 18h9M16.5 13.5v6.5l4.5-3.25z"
var share = "M12 15V3.5M7.5 8L12 3.5L16.5 8M5 12.5v5.5a2.5 2.5 0 0 0 2.5 2.5h9a2.5 2.5 0 0 0 2.5-2.5v-5.5"
var speed = "M5.9 18.6a8.7 8.7 0 1 1 12.2 0M12 13.2l3.6-4.4"
