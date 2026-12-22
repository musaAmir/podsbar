import simd

/// The earbud shape, described as distance fields and turned into triangles on demand.
/// It is an original model: Apple's own 3D assets can't be redistributed.
enum BudModel {
    enum Finish { case shell, silicone, mesh, metal }

    struct Part {
        let finish: Finish
        let mesh: Mesh
    }

    struct Mesh {
        var vertices: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [Int32] = []
    }

    typealias Field = (SIMD3<Float>) -> Float

    /// One left bud, about 3 units tall.
    static func parts(hasTips: Bool) -> [Part] {
        let head = SIMD3<Float>(0.18, 0.72, 0.05)
        // The way the bud points into the ear.
        let ear = simd_normalize(SIMD3<Float>(0.80, 0.16, 0.58))
        let stemTop = SIMD3<Float>(-0.36, 0.72, -0.12), stemEnd = SIMD3<Float>(-0.36, -1.32, -0.12)

        let shell: Field = { p in
            let bulb = ellipsoid(p - head, along: ear, length: 0.74, radius: 0.70)
            let stem = capsule(p, stemTop, stemEnd, 0.275)
            let nozzle = capsule(p, head, head + ear * (hasTips ? 0.80 : 0.52), hasTips ? 0.36 : 0.46)
            return smoothUnion(smoothUnion(bulb, stem, 0.30), nozzle, 0.22)
        }
        /// A thin dark or metal inlay that follows the shell's surface.
        func inlay(_ region: @escaping Field, lift: Float = 0.008) -> Field {
            { p in max(shell(p) - lift, region(p)) }
        }
        let vent = inlay { capsule($0, SIMD3(-0.42, 0.95, 0.62), SIMD3(-0.12, 1.22, 0.52), 0.115) }
        let contact = inlay { $0.y - stemEnd.y + 0.10 }

        var parts = [
            Part(finish: .shell, mesh: surface(of: shell, from: [-0.8, -1.7, -0.9], to: [1.25, 1.6, 1.15], step: 0.045)),
            Part(finish: .mesh, mesh: surface(of: vent, from: [-0.7, 0.7, 0.2], to: [0.2, 1.5, 0.95], step: 0.014)),
            Part(finish: .metal, mesh: surface(of: contact, from: [-0.75, -1.7, -0.5], to: [0.05, -1.3, 0.3], step: 0.025)),
        ]
        if hasTips {
            let base = head + ear * 0.98
            let tip: Field = { p in
                let dome = ellipsoid(p - base, along: ear, length: 0.40, radius: 0.60)
                let hole = capsule(p, base, base + ear, 0.20)
                let skirt = simd_dot(p - base, ear) + 0.16
                return smoothMax(smoothMax(dome, -hole, 0.08), -skirt, 0.10)
            }
            let grille: Field = { capsule($0, base, base + ear * 0.12, 0.215) }
            parts.append(Part(finish: .silicone, mesh: surface(of: tip, from: base - 0.8, to: base + 0.8, step: 0.04)))
            parts.append(Part(finish: .mesh, mesh: surface(of: grille, from: base - 0.35, to: base + 0.45, step: 0.04)))
        } else {
            let end = head + ear * 0.98
            let grille = inlay { ellipsoid($0 - end, along: ear, length: 0.30, radius: 0.27) }
            parts.append(Part(finish: .mesh, mesh: surface(of: grille, from: end - 0.5, to: end + 0.5, step: 0.025)))
        }
        return parts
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

    private static func smoothUnion(_ a: Float, _ b: Float, _ k: Float) -> Float {
        let h = max(k - abs(a - b), 0) / k
        return min(a, b) - h * h * k / 4
    }

    private static func smoothMax(_ a: Float, _ b: Float, _ k: Float) -> Float { -smoothUnion(-a, -b, k) }

    // MARK: - Meshing

    /// Surface nets: one vertex in every grid cell the surface passes through, joined into quads.
    static func surface(of field: Field, from low: SIMD3<Float>, to high: SIMD3<Float>, step: Float) -> Mesh {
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
            mesh.normals.append(simd_length(gradient) > 0 ? simd_normalize(gradient) : [0, 1, 0])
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
