.pragma library

/****************************************************************************
 *
 * Follow me offset maths, shared by the Follow setup page (APMFollowComponent.qml)
 * and the fly view follow rail (FlyViewFollowRail.qml) so both move the vehicle
 * the same way and respect the same FOLL_DIST_MAX safety limits.
 *
 * Angle is a heading around the target: 0 = in front, 90 = right, 180 = behind,
 * 270 = left, relative to the target heading (FOLL_OFS_TYPE = 1).
 * Offsets are FOLL_OFS_X (forward) and FOLL_OFS_Y (right), in metres.
 * Height is above the target; FOLL_OFS_Z is NED, so FOLL_OFS_Z = -height.
 *
 ****************************************************************************/

// ArduPilot marks the follow target invalid when the 3D distance (horizontal + height)
// between vehicle and target exceeds FOLL_DIST_MAX, so distance and height are limited
// so that sqrt(distance^2 + height^2) stays below a fraction of it.
var distMaxSafetyFactor = 0.8      // use at most 80% of FOLL_DIST_MAX
var noDistMaxFallback   = 100      // FOLL_DIST_MAX = 0 means "no maximum"

var angleStep       = 15
var distanceStep    = 10
var heightStep      = 10
var heightMin       = 20

function safeSlantDistance(distMaxParam) {
    return distMaxParam > 0 ? distMaxParam * distMaxSafetyFactor : noDistMaxFallback
}

// Largest value for one leg so that the 3D distance stays within safeSlant
function safeHorizontal(safeSlant, otherLeg) {
    return Math.sqrt(Math.max(0, safeSlant * safeSlant - otherLeg * otherLeg))
}

// Largest horizontal distance (multiple of distanceStep) allowed at this height
function distanceMax(safeSlant, height) {
    return Math.floor(safeHorizontal(safeSlant, height) / distanceStep) * distanceStep
}

// Largest height (heightMin + multiple of heightStep) allowed at this distance,
// also limited by the "Maximum Height" setting
function heightMax(safeSlant, distance, maxHeightSetting) {
    return Math.max(heightMin, Math.min(maxHeightSetting,
                    heightMin + Math.floor((safeHorizontal(safeSlant, distance) - heightMin) / heightStep) * heightStep))
}

function normalizeHeading(heading) {
    var h = heading % 360
    return h < 0 ? h + 360 : h
}

function headingToRadians(heading) {
    var geometricAngle = -(heading - 90)
    return geometricAngle * Math.PI / 180
}

function radiansToHeading(radians) {
    var headingAngle = 90 - (radians * 180 / Math.PI)
    if (headingAngle < 0) {
        headingAngle += 360
    } else if (headingAngle > 360) {
        headingAngle -= 360
    }
    return headingAngle
}

// heading + horizontal distance -> { x: FOLL_OFS_X, y: FOLL_OFS_Y }
function offsetsFromPolar(heading, distance) {
    if (distance == 0) {
        return { x: 0, y: 0 }
    }
    var angleRadians = headingToRadians(heading)
    var x = Math.sin(angleRadians) * distance
    var y = Math.cos(angleRadians) * distance
    if (Math.abs(x) < 0.0001) { x = 0 }
    if (Math.abs(y) < 0.0001) { y = 0 }
    return { x: x, y: y }
}

// FOLL_OFS_X / FOLL_OFS_Y -> { angle, distance }, rounded to whole numbers.
// Offsets are stored on the vehicle as float32, so they come back slightly off (44.99999).
function polarFromOffsets(x, y) {
    var distance = Math.sqrt(x * x + y * y)
    if (distance < 0.0001) {
        return { angle: 0, distance: 0 }
    }
    var heading = Math.round(radiansToHeading(Math.atan2(x, y)))
    return { angle: heading >= 360 ? heading - 360 : heading, distance: Math.round(distance) }
}
