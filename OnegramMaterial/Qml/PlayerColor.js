.pragma library

function mix(from, to, t) {
    var k = Math.max(0, Math.min(1, t))
    return Qt.rgba(from.r + (to.r - from.r) * k, from.g + (to.g - from.g) * k, from.b + (to.b - from.b) * k, from.a + (to.a - from.a) * k)
}

function alpha(color, value) {
    return Qt.rgba(color.r, color.g, color.b, color.a * value)
}
