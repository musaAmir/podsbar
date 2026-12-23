import simd

/// Earbuds and their case, described as distance fields and turned into triangles on demand.
/// These are original models: Apple's own 3D assets can't be redistributed.
enum BudModel {
    enum Finish { case shell, silicone, mesh, metal, light }

    struct Part {
        let finish: Finish
        let mesh: Mesh
    }

    struct Mesh {
        var vertices: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        /// 1 in the open, darker in creases such as where the tip meets the shell.
        var light: [Float] = []
        var indices: [Int32] = []
    }

    typealias Field = (SIMD3<Float>) -> Float

    /// One left bud. One unit is a centimetre. `coarseness` above 1 trades detail for speed.
    static func bud(hasTips: Bool, coarseness: Float = 1) -> [Part] {
        // An egg that narrows and dips towards the ear.
        let ear = simd_normalize(SIMD3<Float>(0.80, -0.60, 0.48))
        let head = SIMD3<Float>(0, 0.72, 0)
        let front = head + ear * (hasTips ? 0.74 : 0.52)
        let stem = SIMD3<Float>(-0.38, 0, -0.08), stemEnd: Float = -1.26

        let body: Field = { p in
            let egg = roundCone(p, head, front, 0.80, hasTips ? 0.52 : 0.54)
            let across = ellipse(SIMD2(p.x - stem.x, p.z - stem.z), SIMD2(0.30, 0.33))
            let post = smoothMax(across, abs(p.y - (0.6 + stemEnd) / 2) - (0.6 - stemEnd) / 2, 0.14)
            return smoothUnion(egg, post, 0.11)
        }
        let slot: Field = { p in max(capsule(SIMD3(p.x, p.y, 0), [-0.36, 0.99, 0], [-0.32, 0.62, 0], 0.14), -p.z) }
        let shell: Field = { p in smoothMax(body(p), -max(slot(p), -(body(p) + 0.06)), 0.07) }
        let vent: Field = { p in max(body(p) + 0.03, slot(p) - 0.03) }
        // The metal end sits inside the stem and peeks out below it.
        let cap: Field = { p in
            let across = ellipse(SIMD2(p.x - stem.x, p.z - stem.z), SIMD2(0.25, 0.28))
            return smoothMax(across, abs(p.y - stemEnd) - 0.045, 0.05)
        }

        let base = head + ear * 1.10
        // A bell: flared at the skirt, narrowing to a wide sound opening.
        let tip: Field = { p in
            let along = simd_dot(p - base, ear)
            let across = simd_length(p - base - ear * along)
            let u = abs(along) / (along > 0 ? 0.48 : 0.75), v = across / (0.62 - 0.09 * along)
            let bell = (pow(pow(u, 2.5) + pow(v, 2.5), 0.4) - 1) * 0.5
            let hole = capsule(p, base + ear * 0.22, base + ear, 0.21)
            return smoothMax(smoothMax(bell, -hole, 0.12), -along - 0.30, 0.12)
        }
        let whole: Field = hasTips ? { min(body($0), tip($0)) } : body

        var parts = [
            Part(finish: .shell, mesh: surface(of: shell, from: [-0.95, -1.45, -0.95], to: [1.25, 1.65, 1.0],
                                               step: 0.028 * coarseness, shadedBy: whole)),
            Part(finish: .mesh, mesh: surface(of: vent, from: [-0.62, 0.38, 0.3], to: [-0.06, 1.24, 1.0], step: 0.018 * coarseness)),
            Part(finish: .metal, mesh: surface(of: cap, from: [-0.75, -1.42, -0.45], to: [0, -1.1, 0.3], step: 0.018 * coarseness)),
        ]
        if hasTips {
            let grille: Field = { p in max(capsule(p, base, base + ear * 0.3, 0.27), simd_dot(p - base, ear) - 0.33) }
            parts.append(Part(finish: .silicone, mesh: surface(of: tip, from: base - 0.85, to: base + 0.85,
                                                                  step: 0.036 * coarseness, shadedBy: whole)))
            parts.append(Part(finish: .mesh, mesh: surface(of: grille, from: base - 0.4, to: base + 0.5, step: 0.04 * coarseness)))
        } else {
            let end = front + ear * 0.54
            let grille: Field = { p in max(body(p) - 0.018, ellipsoid(p - end, along: ear, length: 0.35, radius: 0.25)) }
            parts.append(Part(finish: .mesh, mesh: surface(of: grille, from: end - 0.45, to: end + 0.45, step: 0.02 * coarseness)))
        }
        return parts
    }

    /// Height of the case's opening, and how far back its hinge sits.
    static let caseSeam: Float = 0.85, caseHinge: Float = -0.95

    static func chargingCase(coarseness: Float = 1) -> (base: [Part], lid: [Part]) {
        let pebble: Field = { p in
            let q = simd_abs(SIMD2(p.x, p.y)) - SIMD2(3.05, 2.32) + 1.75
            let outline = simd_length(simd_max(q, .zero)) + min(max(q.x, q.y), 0) - 1.75
            let r: Float = 0.85
            let d = SIMD2(outline + r, abs(p.z) - 1.08 + r)
            return simd_length(simd_max(d, .zero)) + min(max(d.x, d.y), 0) - r
        }
        let base: Field = { p in
            let wells = min(capsule(p, [-1.25, -0.8, 0], [-1.25, 2, 0], 0.72), capsule(p, [1.25, -0.8, 0], [1.25, 2, 0], 0.72))
            return smoothMax(smoothMax(pebble(p), p.y - caseSeam + 0.02, 0.06), -wells, 0.08)
        }
        let lid: Field = { p in
            smoothMax(smoothMax(pebble(p), caseSeam + 0.02 - p.y, 0.06), -(pebble(p) + 0.16), 0.06)
        }
        let light: Field = { p in simd_length(p - [0, 0.35, 1.08]) - 0.075 }
        let low = SIMD3<Float>(-3.2, -2.45, -1.2), high = SIMD3<Float>(3.2, 2.45, 1.2), step = 0.065 * coarseness
        return (base: [Part(finish: .shell, mesh: surface(of: base, from: low, to: [high.x, caseSeam + 0.15, high.z],
                                                                step: step, shadedBy: base)),
                       Part(finish: .light, mesh: surface(of: light, from: [-0.15, 0.2, 0.93], to: [0.15, 0.5, 1.23], step: 0.02))],
                lid: [Part(finish: .shell, mesh: surface(of: lid, from: [low.x, caseSeam - 0.15, low.z], to: high,
                                                               step: step, shadedBy: lid))])
    }

    // MARK: - Distance fields

    static func capsule(_ p: SIMD3<Float>, _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ radius: Float) -> Float {
        let axis = b - a
        let t = simd_clamp(simd_dot(p - a, axis) / simd_dot(axis, axis), 0, 1)
        return simd_length(p - a - axis * t) - radius
    }

    private static func ellipsoid(_ p: SIMD3<Float>, along axis: SIMD3<Float>, length: Float, radius: Float) -> Float {
        let along = simd_dot(p, axis)
        let across = simd_length(p - axis * along)
        let k = simd_length(SIMD2(along / length, across / radius))
        return (k - 1) * min(length, radius)
    }

    /// Two spheres of different sizes with a smooth cone between them.
    private static func roundCone(_ p: SIMD3<Float>, _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ ra: Float, _ rb: Float) -> Float {
        let length = simd_length(b - a), axis = (b - a) / length
        let y = simd_dot(p - a, axis), x = simd_length(p - a - axis * y)
        let slope = (ra - rb) / length, side = (1 - slope * slope).squareRoot()
        let k = side * y - slope * x
        if k < 0 { return simd_length(p - a) - ra }
        if k > side * length { return simd_length(p - b) - rb }
        return x * side + y * slope - ra
    }

    private static func ellipse(_ p: SIMD2<Float>, _ radii: SIMD2<Float>) -> Float {
        (simd_length(p / radii) - 1) * min(radii.x, radii.y)
    }

    private static func smoothUnion(_ a: Float, _ b: Float, _ k: Float) -> Float {
        let h = max(k - abs(a - b), 0) / k
        return min(a, b) - h * h * k / 4
    }

    private static func smoothMax(_ a: Float, _ b: Float, _ k: Float) -> Float { -smoothUnion(-a, -b, k) }

    // MARK: - Meshing

    /// Surface nets: one vertex in every grid cell the surface passes through, joined into quads.
    static func surface(of field: Field, from low: SIMD3<Float>, to high: SIMD3<Float>, step: Float,
                        shadedBy surroundings: Field? = nil) -> Mesh {
        let size = (high - low) / step
        let nx = Int(size.x.rounded(.up)) + 1, ny = Int(size.y.rounded(.up)) + 1, nz = Int(size.z.rounded(.up)) + 1
        func index(_ x: Int, _ y: Int, _ z: Int) -> Int { x + nx * (y + ny * z) }
        func point(_ x: Int, _ y: Int, _ z: Int) -> SIMD3<Float> { low + SIMD3(Float(x), Float(y), Float(z)) * step }

        var values = [Float](repeating: 0, count: nx * ny * nz)
        for z in 0..<nz { for y in 0..<ny { for x in 0..<nx { values[index(x, y, z)] = field(point(x, y, z)) } } }

        var mesh = Mesh()
        var vertexAt = [Int32](repeating: -1, count: values.count)
        for z in 0..<nz - 1 { for y in 0..<ny - 1 { for x in 0..<nx - 1 {
            var sum = SIMD3<Float>(repeating: 0), crossings: Float = 0
            for axis in 0..<3 { for i in 0..<2 { for j in 0..<2 {
                let a = axis == 0 ? (0, i, j) : axis == 1 ? (i, 0, j) : (i, j, 0)
                let b = axis == 0 ? (1, i, j) : axis == 1 ? (i, 1, j) : (i, j, 1)
                let va = values[index(x + a.0, y + a.1, z + a.2)], vb = values[index(x + b.0, y + b.1, z + b.2)]
                guard (va < 0) != (vb < 0) else { continue }
                sum += simd_mix(point(x + a.0, y + a.1, z + a.2), point(x + b.0, y + b.1, z + b.2),
                                SIMD3(repeating: va / (va - vb)))
                crossings += 1
            } } }
            guard crossings > 0 else { continue }
            let vertex = sum / crossings
            let e = step * 0.25
            let gradient = SIMD3(field(vertex + [e, 0, 0]) - field(vertex - [e, 0, 0]),
                                 field(vertex + [0, e, 0]) - field(vertex - [0, e, 0]),
                                 field(vertex + [0, 0, e]) - field(vertex - [0, 0, e]))
            vertexAt[index(x, y, z)] = Int32(mesh.vertices.count)
            mesh.vertices.append(vertex)
            let normal = simd_length(gradient) > 0 ? simd_normalize(gradient) : [0, 1, 0]
            mesh.normals.append(normal)
            // How far away is everything else, a short step out from the surface?
            let reach: Float = 0.3
            let clearance = surroundings.map { min(max($0(vertex + normal * reach) / reach, 0), 1) } ?? 1
            mesh.light.append(0.3 + 0.7 * clearance)
        } } }

        for z in 1..<nz - 1 { for y in 1..<ny - 1 { for x in 1..<nx - 1 {
            let inside = values[index(x, y, z)] < 0
            for axis in 0..<3 {
                let next = axis == 0 ? index(x + 1, y, z) : axis == 1 ? index(x, y + 1, z) : index(x, y, z + 1)
                guard inside != (values[next] < 0) else { continue }
                // The four cells around this edge, in order.
                let ring = axis == 0 ? [index(x, y - 1, z - 1), index(x, y, z - 1), index(x, y, z), index(x, y - 1, z)]
                    : axis == 1 ? [index(x - 1, y, z - 1), index(x - 1, y, z), index(x, y, z), index(x, y, z - 1)]
                    : [index(x - 1, y - 1, z), index(x, y - 1, z), index(x, y, z), index(x - 1, y, z)]
                let q = (inside ? ring : ring.reversed()).map { vertexAt[$0] }
                guard !q.contains(-1) else { continue }
                mesh.indices += [q[0], q[1], q[2], q[0], q[2], q[3]]
            }
        } } }
        return mesh
    }
}
