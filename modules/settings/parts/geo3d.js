.pragma library

// 3D helpers for the control panel's coin and globe (NousToken.qml, GlobeBackdrop.qml).
// Rotations are row-major 3x3 arrays; +z points toward the viewer.

var ident3 = [1, 0, 0, 0, 1, 0, 0, 0, 1];
var mirrorX3 = [-1, 0, 0, 0, 1, 0, 0, 0, 1];

function mul3(a, b) {
    return [
        a[0] * b[0] + a[1] * b[3] + a[2] * b[6], a[0] * b[1] + a[1] * b[4] + a[2] * b[7], a[0] * b[2] + a[1] * b[5] + a[2] * b[8],
        a[3] * b[0] + a[4] * b[3] + a[5] * b[6], a[3] * b[1] + a[4] * b[4] + a[5] * b[7], a[3] * b[2] + a[4] * b[5] + a[5] * b[8],
        a[6] * b[0] + a[7] * b[3] + a[8] * b[6], a[6] * b[1] + a[7] * b[4] + a[8] * b[7], a[6] * b[2] + a[7] * b[5] + a[8] * b[8]
    ];
}

function rotX(deg) { var a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return [1, 0, 0, 0, c, -s, 0, s, c]; }
function rotY(deg) { var a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return [c, 0, s, 0, 1, 0, -s, 0, c]; }
function rotZ(deg) { var a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return [c, -s, 0, s, c, 0, 0, 0, 1]; }

// re-orthonormalise the rows so float drift never skews a long-running rotation
function ortho(m) {
    var lx = Math.hypot(m[0], m[1], m[2]) || 1;
    var x0 = m[0] / lx, x1 = m[1] / lx, x2 = m[2] / lx;
    var d = x0 * m[3] + x1 * m[4] + x2 * m[5];
    var y0 = m[3] - d * x0, y1 = m[4] - d * x1, y2 = m[5] - d * x2;
    var ly = Math.hypot(y0, y1, y2) || 1;
    y0 /= ly; y1 /= ly; y2 /= ly;
    return [x0, x1, x2, y0, y1, y2, x1 * y2 - x2 * y1, x2 * y0 - x0 * y2, x0 * y1 - x1 * y0];
}

// rotate m by ax degrees about the screen X axis and ay about screen Y (applied in screen space)
function turn(m, ax, ay) {
    if (ax === 0 && ay === 0) return m;
    return ortho(mul3(mul3(rotX(ax), rotY(ay)), m));
}

// Screen matrix for a size x size item drawn about its centre: inner (3x3) first, then the
// offset [x, y, z], then rotation R, perspective with focal length f, z flattened for the 2D
// renderer. Equivalent to back * flatten * persp * R * T(off) * inner * toCentre, but built
// as one matrix (this runs for every layer on every frame).
function proj(size, R, off, inner, f) {
    var h = size / 2;
    var L = inner === ident3 ? R : mul3(R, inner);
    var t0 = R[0] * off[0] + R[1] * off[1] + R[2] * off[2];
    var t1 = R[3] * off[0] + R[4] * off[1] + R[5] * off[2];
    var t2 = R[6] * off[0] + R[7] * off[1] + R[8] * off[2];
    // homogeneous w row: 1 - z/f, with the item centred on the origin
    var w0 = -L[6] / f, w1 = -L[7] / f, w2 = -L[8] / f;
    var w3 = 1 - (t2 - h * (L[6] + L[7])) / f;
    // x, y rows (centred), then shifted back by h (h * w, since x' / w + h = (x' + h w) / w)
    return Qt.matrix4x4(
        L[0] + h * w0, L[1] + h * w1, L[2] + h * w2, t0 - h * (L[0] + L[1]) + h * w3,
        L[3] + h * w0, L[4] + h * w1, L[5] + h * w2, t1 - h * (L[3] + L[4]) + h * w3,
        0, 0, 0, 0,
        w0, w1, w2, w3);
}
