import Foundation

// Original procedural set dressing, in metres. Kept separate from interactive meshes.
private struct EnvironmentBuilder {
    typealias V = SIMD3<Float>
    typealias C = SIMD4<Float>
    var vertices: [DistrictVertex] = []
    var material = C(0.85, 1, 0, 0)
    mutating func quad(_ a: V, _ b: V, _ c: V, _ d: V, _ color: C, _ normal: V) {
        for p in [a,b,c,a,c,d] { vertices.append(DistrictVertex(position: p, normal: normal, color: color, material: material)) }
    }
    mutating func box(_ center: V, _ size: V, _ color: C) {
        let p = center-size/2, q = center+size/2
        quad(V(p.x,q.y,p.z),V(q.x,q.y,p.z),V(q.x,q.y,q.z),V(p.x,q.y,q.z),color,V(0,1,0))
        quad(V(p.x,p.y,p.z),V(q.x,p.y,p.z),V(q.x,q.y,p.z),V(p.x,q.y,p.z),color,V(0,0,-1))
        quad(V(q.x,p.y,q.z),V(p.x,p.y,q.z),V(p.x,q.y,q.z),V(q.x,q.y,q.z),color,V(0,0,1))
        quad(V(p.x,p.y,q.z),V(p.x,p.y,p.z),V(p.x,q.y,p.z),V(p.x,q.y,q.z),color,V(-1,0,0))
        quad(V(q.x,p.y,p.z),V(q.x,p.y,q.z),V(q.x,q.y,q.z),V(q.x,q.y,p.z),color,V(1,0,0))
    }
    mutating func quay(_ cell: Int) {
        let z = Float(cell)*24
        let water = C(0.22,0.39,0.42,1), shore = C(0.43,0.45,0.41,1)
        // Continuous per-cell sea and service ground stop the world ending at the curb.
        material = C(0.34,1,2,0)
        box(V(-48,-0.34,z+12),V(74,0.10,24),water)
        material = C(0.92,1,0,0)
        box(V(26,-0.15,z+12),V(29,0.12,24),shore)
        // Thin distant harbor silhouettes are beyond the playable boundary.
        let haze = C(0.35,0.45,0.43,1), dark = C(0.27,0.34,0.32,1)
        for n in 0..<3 {
            let zz = z+Float(n)*8+3
            let h: Float = [3.2,5.0,2.4][n]
            box(V(-70,h/2-0.1,zz),V(5,h,7.7),haze)
            box(V(-67.3,h+0.3,zz),V(0.18,0.6,0.18),dark)
        }
        // Shore-edge coping, cleats, ladders and mooring bands, not painted shadows.
        box(V(-11.3,0.09,z+12),V(0.55,0.25,24),C(0.54,0.52,0.45,1))
        for n in 0..<4 {
            let zz = z+Float(n)*6+2
            box(V(-10.85,0.22,zz),V(0.60,0.15,0.24),dark)
            box(V(-10.85,0.34,zz),V(0.30,0.12,0.14),dark)
        }
        // Windows and a roof cap make the existing collision-aligned warehouse read as architecture.
        let trim = C(0.15,0.22,0.21,1), glass = C(0.37,0.52,0.51,1)
        box(V(8.95,3.2,z+9),V(5.2,0.20,8.25),trim)
        for n in 0..<3 {
            let zz = z+6.1+Float(n)*2.45
            box(V(6.43,2.15,zz),V(0.08,0.76,1.50),trim)
            box(V(6.37,2.15,zz),V(0.04,0.60,1.32),glass)
            box(V(6.34,2.15,zz),V(0.04,0.60,0.045),trim)
        }
        // Service yard depth and a varied industrial roofline, outside collision space.
        material = C(0.85,1,3,0)
        box(V(17,2.0,z+11),V(7,4,13),C(0.48,0.43,0.35,1))
        material = C(0.92,1,0,0)
        box(V(17,4.15,z+11),V(7.3,0.3,13.2),trim)
        box(V(19.5,5.2,z+8),V(0.7,2.0,0.7),C(0.39,0.35,0.29,1))
        for n in 0..<4 {
            let zz=z+6+Float(n)*3.3
            box(V(13.45,2.3,zz),V(0.10,1.1,2.0),glass)
            box(V(13.38,2.3,zz),V(0.08,1.2,0.08),trim)
        }
    }
    mutating func workshop() {
        let dark = C(0.16,0.24,0.22,1), brass = C(0.74,0.57,0.30,1)
        let cream = C(0.72,0.67,0.54,1), glass = C(0.31,0.46,0.45,1)
        // Interior details sit just in front of the original wall, visible on entry.
        box(V(8.55,1.65,14.77),V(4.7,1.6,0.06),dark)
        box(V(8.55,1.65,14.72),V(4.45,1.36,0.04),glass)
        for x: Float in [6.4,7.45,8.55,9.65,10.7] {
            box(V(x,1.65,14.68),V(0.06,1.40,0.06),cream)
        }
        box(V(8.55,1.68,14.67),V(4.5,0.06,0.05),cream)
        // Workboard, tool silhouettes and colored stock make the interior legible at eye level.
        box(V(11.24,2.05,5),V(0.06,1.35,3.4),cream)
        for n in 0..<9 {
            let zz: Float = 3.55+Float(n)*0.36
            box(V(11.19,2.0+Float(n%3)*0.12,zz),V(0.08,0.50,0.055),dark)
            box(V(11.14,1.80+Float(n%3)*0.12,zz),V(0.10,0.08,0.16),brass)
        }
        for z: Float in [2,7,12] {
            box(V(8.5,3.48,z),V(5.6,0.12,0.12),dark)
        }
        // Exterior fascia and painted window mullions, distinct from the quay sheds.
        box(V(5.33,3.17,7.5),V(0.16,0.46,5.0),dark)
        for n in 0..<12 {
            box(V(5.22,3.18,5.3+Float(n)*0.4),V(0.06,0.12,0.20),brass)
        }
        for z: Float in [2.8,12] {
            for dz: Float in [-1,0,1] { box(V(5.32,1.85,z+dz),V(0.08,1.35,0.055),cream) }
            box(V(5.31,1.85,z),V(0.08,0.055,3.0),cream)
        }
        // Pavement continues around the workshop rather than ending in sky.
        box(V(25,-0.12,12),V(27,0.10,24),C(0.43,0.44,0.39,1))
        box(V(-48,-0.34,12),V(74,0.10,24),C(0.22,0.39,0.42,1))
        box(V(-8.8,0,12),V(5,0.2,24),C(0.36,0.39,0.36,1))
        box(V(-11.3,0.09,12),V(0.55,0.25,24),C(0.54,0.52,0.45,1))
    }
}

func districtEnvironmentVertices(cell: Int) -> [DistrictVertex] {
    var environment = EnvironmentBuilder()
    if cell == 0 { environment.workshop() } else { environment.quay(cell) }
    return environment.vertices
}
