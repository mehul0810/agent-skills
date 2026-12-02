import Foundation

// CPU-generated, world-space triangle list. SIMD3 has a 16-byte stride in Swift.
struct DistrictVertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
    var color: SIMD4<Float>
    var material: SIMD4<Float>
}

private typealias V3 = SIMD3<Float>
private typealias C4 = SIMD4<Float>
private func vector(_ point: DistrictPoint) -> V3 { V3(point.x, point.y, point.z) }

// Shared, editable dimensions used by both streets. Units are metres.
private enum DistrictKit {
    static let lampHeight: Float = 4.8
    static let lampArm: Float = 1.05
    static let curbHeight: Float = 0.16
    static let wheelRadius: Float = 0.39
}

private struct DistrictBuilder {
    var vertices: [DistrictVertex] = []
    // roughness, wettable exposure, material ID (1 = asphalt), reserved
    var material = C4(0.78, 1, 0, 0)
    mutating func tri(_ a: V3, _ b: V3, _ c: V3, _ color: C4, _ normal: V3) {
        vertices.append(DistrictVertex(position: a, normal: normal, color: color, material: material))
        vertices.append(DistrictVertex(position: b, normal: normal, color: color, material: material))
        vertices.append(DistrictVertex(position: c, normal: normal, color: color, material: material))
    }
    mutating func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3, _ color: C4, _ normal: V3) {
        tri(a,b,c,color,normal); tri(a,c,d,color,normal)
    }
    func shade(_ c: C4, _ f: Float) -> C4 { C4(c.x*f,c.y*f,c.z*f,c.w) }
    mutating func box(_ center: V3, _ size: V3, _ color: C4) {
        let p = center - size / 2, q = center + size / 2
        quad(V3(p.x,q.y,p.z),V3(q.x,q.y,p.z),V3(q.x,q.y,q.z),V3(p.x,q.y,q.z),shade(color,1.08),V3(0,1,0))
        quad(V3(p.x,p.y,p.z),V3(q.x,p.y,p.z),V3(q.x,q.y,p.z),V3(p.x,q.y,p.z),shade(color,0.82),V3(0,0,-1))
        quad(V3(q.x,p.y,q.z),V3(p.x,p.y,q.z),V3(p.x,q.y,q.z),V3(q.x,q.y,q.z),shade(color,0.90),V3(0,0,1))
        quad(V3(p.x,p.y,q.z),V3(p.x,p.y,p.z),V3(p.x,q.y,p.z),V3(p.x,q.y,q.z),shade(color,0.72),V3(-1,0,0))
        quad(V3(q.x,p.y,p.z),V3(q.x,p.y,q.z),V3(q.x,q.y,q.z),V3(q.x,q.y,p.z),shade(color,0.95),V3(1,0,0))
    }
    // Faceted cylinders give wheels, bollards and poles connected, non-box silhouettes.
    mutating func cylinder(_ center: V3, _ radius: Float, _ length: Float, _ color: C4, horizontal: Bool = false) {
        let sides = 12
        for i in 0..<sides {
            let a = Float(i) * 2 * .pi / Float(sides), b = Float(i+1) * 2 * .pi / Float(sides)
            let ca = cos(a)*radius, sa = sin(a)*radius, cb = cos(b)*radius, sb = sin(b)*radius
            let p: V3, q: V3, r: V3, s: V3, end1: V3, end2: V3
            if horizontal {
                p=center+V3(-length/2,ca,sa); q=center+V3(-length/2,cb,sb)
                r=center+V3(length/2,cb,sb); s=center+V3(length/2,ca,sa)
                end1=center+V3(-length/2,0,0); end2=center+V3(length/2,0,0)
            } else {
                p=center+V3(ca,-length/2,sa); q=center+V3(cb,-length/2,sb)
                r=center+V3(cb,length/2,sb); s=center+V3(ca,length/2,sa)
                end1=center+V3(0,-length/2,0); end2=center+V3(0,length/2,0)
            }
            let mid = (a+b)/2
            let radial = horizontal ? V3(0,cos(mid),sin(mid)) : V3(cos(mid),0,sin(mid))
            let axis = horizontal ? V3(1,0,0) : V3(0,1,0)
            quad(p,q,r,s,shade(color,0.78+0.2*max(0,cos(a))),radial)
            tri(end1,q,p,shade(color,0.78),-axis); tri(end2,s,r,shade(color,1.05),axis)
        }
    }
    mutating func lamp(_ x: Float, _ z: Float) {
        let steel = C4(0.20,0.23,0.22,1), h = DistrictKit.lampHeight
        cylinder(V3(x,h/2,z),0.09,h,steel)
        for vertex in districtLampVertices {
            var placed = vertex
            placed.position += V3(x,h,z)
            vertices.append(placed)
        }
    }
    mutating func oval(_ center: V3, _ radius: V3, _ color: C4) {
        func point(_ latitude: Float, _ longitude: Float) -> V3 {
            V3(cos(latitude)*cos(longitude),sin(latitude),cos(latitude)*sin(longitude))
        }
        for row in 0..<8 {
            let a = -Float.pi/2 + Float(row)*Float.pi/8, b = -Float.pi/2 + Float(row+1)*Float.pi/8
            for col in 0..<12 {
                let c = Float(col)*2*Float.pi/12, d = Float(col+1)*2*Float.pi/12
                let mid = point((a+b)/2,(c+d)/2)
                let raw = V3(mid.x/radius.x,mid.y/radius.y,mid.z/radius.z)
                let n = raw / max(0.001,sqrt(raw.x*raw.x+raw.y*raw.y+raw.z*raw.z))
                quad(center+point(a,c)*radius,center+point(a,d)*radius,center+point(b,d)*radius,center+point(b,c)*radius,color,n)
            }
        }
    }
    // Crowned cross-sections and a lower nose give the car a sloped hood.
    mutating func hood(_ color: C4) {
        let z0: Float = 0.55, z1: Float = 1.77
        func height(_ x: Float, _ front: Bool) -> Float {
            (front ? 0.78 : 1.00) - 0.12 * (x*x)/(0.85*0.85)
        }
        for i in 0..<8 {
            let x0 = -0.85+Float(i)*1.7/8, x1 = -0.85+Float(i+1)*1.7/8
            let n = V3((x0+x1)*0.15,1,0.18)
            quad(V3(x0,height(x0,false),z0),V3(x1,height(x1,false),z0),V3(x1,height(x1,true),z1),V3(x0,height(x0,true),z1),color,n)
            quad(V3(x0,0.55,z1),V3(x1,0.55,z1),V3(x1,height(x1,true),z1),V3(x0,height(x0,true),z1),shade(color,0.83),V3(0,0,1))
        }
        for side: Float in [-1,1] {
            quad(V3(side*0.85,0.55,z0),V3(side*0.85,0.55,z1),V3(side*0.85,height(0.85,true),z1),V3(side*0.85,height(0.85,false),z0),shade(color,0.9),V3(side,0,0))
        }
    }
    mutating func fender(_ side: Float, _ axle: Float, _ color: C4) {
        for i in 0..<10 {
            let a = Float(i)*Float.pi/10, b = Float(i+1)*Float.pi/10
            let outer: Float = 0.53, inner: Float = 0.44, x = side*1.015
            let p = V3(x,0.39+sin(a)*outer,axle+cos(a)*outer)
            let q = V3(x,0.39+sin(b)*outer,axle+cos(b)*outer)
            let r = V3(x,0.39+sin(b)*inner,axle+cos(b)*inner)
            let s = V3(x,0.39+sin(a)*inner,axle+cos(a)*inner)
            quad(p,q,r,s,shade(color,0.88),V3(side,0,0))
        }
    }
    mutating func car(_ x: Float, _ z: Float, _ heading: Float, _ body: C4, pose: DistrictInteractionPose? = nil) {
        // Construct local geometry, then rotate about the car's vertical axis.
        let start = vertices.count
        box(V3(0,0.48,0),V3(1.75,0.18,3.55),body)
        hood(body)
        box(V3(0,0.69,-1.40),V3(1.75,0.48,0.76),body)
        box(V3(-0.82,0.69,-0.25),V3(0.11,0.48,2.1),body)
        // Driver door is separate from the body, rotating about the front hinge.
        let doorStart = vertices.count
        box(V3(0.87,0.73,-0.20),V3(0.12,0.50,1.5),body)
        box(vector(DistrictAnchors.handle),V3(0.04,0.06,0.18),C4(0.68,0.66,0.55,1))
        let doorAngle = pose?.doorAngle ?? 0
        let ds = sin(doorAngle), dc = cos(doorAngle), hinge = vector(DistrictAnchors.hinge)
        for i in doorStart..<vertices.count {
            let p = vertices[i].position - hinge, n = vertices[i].normal
            vertices[i].position = hinge + V3(p.x*dc+p.z*ds,p.y,-p.x*ds+p.z*dc)
            vertices[i].normal = V3(n.x*dc+n.z*ds,n.y,-n.x*ds+n.z*dc)
        }
        // Open side windows expose seats and the driver rather than an opaque cabin block.
        box(V3(0,1.70,-0.18),V3(1.42,0.09,1.55),body)
        for side: Float in [-1,1] {
            for dz: Float in [-0.9,0.57] {
                box(V3(side*0.68,1.32,dz),V3(0.09,0.76,0.09),body)
            }
            box(V3(side*DistrictAnchors.seat.x,DistrictAnchors.seat.y-0.15,DistrictAnchors.seat.z-0.03),V3(0.50,0.48,0.22),C4(0.20,0.17,0.14,1))
        }
        box(V3(0,1.05,0.55),V3(1.35,0.18,0.32),C4(0.17,0.20,0.19,1))
        // Steering rim is a connected twelve-sided ring in front of the driver's seat.
        let wheelCenter = vector(DistrictAnchors.wheelCenter), wheelColor = C4(0.10,0.11,0.10,1)
        for i in 0..<12 {
            let a = Float(i)*2*Float.pi/12, b = Float(i+1)*2*Float.pi/12
            let p = wheelCenter + V3(cos(a)*0.22,sin(a)*0.22,0)
            let q = wheelCenter + V3(cos(b)*0.22,sin(b)*0.22,0)
            let r = wheelCenter + V3(cos(b)*0.17,sin(b)*0.17,0)
            let s = wheelCenter + V3(cos(a)*0.17,sin(a)*0.17,0)
            quad(p,q,r,s,wheelColor,V3(0,0,-1))
        }
        if let pose = pose, pose.phase != .idle {
            let torso = vector(pose.body)
            let hands = [vector(pose.leftHand), vector(pose.rightHand)]
            let seated = max(0,min(1,(DistrictAnchors.standing.x-torso.x)/(DistrictAnchors.standing.x-DistrictAnchors.seat.x)))
            let p = max(0,min(1,pose.progress))
            let grips: SIMD2<Float>
            switch pose.phase {
            case .approach: grips = SIMD2(0,max(0,(p-0.7)/0.3))
            case .opening: grips = SIMD2(0,1)
            case .boarding: grips = SIMD2(p,1)
            case .closing, .seated, .exitOpening: grips = SIMD2(1,1)
            case .exiting: grips = SIMD2(1-p,1)
            case .exitClosing: grips = SIMD2(0,1-max(0,(p-0.75)/0.25))
            case .idle: grips = SIMD2(0,0)
            }
            posedPerson(torso,hands,seated,grips)
        }
        box(V3(0,0.47,1.79),V3(1.68,0.12,0.08),C4(0.57,0.59,0.55,1))
        box(V3(0,0.47,-1.79),V3(1.68,0.12,0.08),C4(0.40,0.42,0.40,1))
        for side: Float in [-1,1] {
            for axle: Float in [-1.12,1.12] {
                cylinder(V3(side*0.86,0.39,axle),DistrictKit.wheelRadius,0.26,C4(0.055,0.065,0.064,1),horizontal:true)
                cylinder(V3(side*1.0,0.39,axle),0.19,0.025,C4(0.52,0.53,0.48,1),horizontal:true)
                fender(side,axle,body)
            }
            box(V3(side*0.58,0.72,1.79),V3(0.38,0.18,0.04),C4(1,0.88,0.58,1))
            box(V3(side*0.58,0.72,-1.79),V3(0.38,0.17,0.04),C4(0.65,0.10,0.08,1))
        }
        let s = sin(heading), c = cos(heading)
        for i in start..<vertices.count {
            let p = vertices[i].position
            vertices[i].position = V3(x+p.x*c+p.z*s,p.y,z-p.x*s+p.z*c)
            let n = vertices[i].normal
            vertices[i].normal = V3(n.x*c+n.z*s,n.y,-n.x*s+n.z*c)
        }
    }
    mutating func posedPerson(_ torso: V3, _ hands: [V3], _ seated: Float, _ grips: SIMD2<Float> = SIMD2(0,0)) {
        let coat = C4(0.20,0.31,0.30,1), skin = C4(0.67,0.49,0.37,1)
        oval(torso,V3(0.21,0.27,0.13),coat)
        oval(torso+V3(0,0.34,0.02),V3(0.13,0.17,0.12),skin)
        for (index, hand) in hands.enumerated() {
            let shoulder = torso + V3(index == 0 ? -0.18 : 0.18,0.10,0)
            let elbow = (shoulder+hand)/2 + V3(0,-0.09,-0.035)
            oval(shoulder,V3(0.07,0.08,0.07),coat)
            link(shoulder,elbow,0.075,coat); link(elbow,hand,0.055,coat)
            oval(hand,V3(0.045,0.055,0.026),skin)
            let grip = grips[index]
            for finger in 0..<4 {
                let start = hand + V3((Float(finger)-1.5)*0.021,0.035,0)
                let joint = start + V3(0,-0.045+0.070*grip,0.035*grip)
                let tip = joint + V3(0,-0.035+0.010*grip,0.025*grip)
                link(start,joint,0.008,skin); link(joint,tip,0.007,skin)
            }
            let thumb = hand + V3(index == 0 ? -0.045 : 0.045,-0.01,0)
            let tip = thumb + V3(0,-0.03+0.055*grip,0.015+0.040*grip)
            link(thumb,tip,0.011,skin)
        }
        for side: Float in [-1,1] {
            let hip = torso + V3(side*0.12,-0.20,0)
            let knee = hip + V3(0,-0.55+seated*0.40,seated*0.35)
            let foot = knee + V3(0,-0.55+seated*0.26,0.04)
            link(hip,knee,0.075,C4(0.12,0.15,0.16,1))
            link(knee,foot,0.065,C4(0.12,0.15,0.16,1))
            oval(foot,V3(0.075,0.055,0.14),C4(0.08,0.09,0.09,1))
        }
    }
    mutating func link(_ a: V3, _ b: V3, _ radius: Float, _ color: C4) {
        let d = b-a, length = sqrt(d.x*d.x+d.y*d.y+d.z*d.z)
        guard length > 0.001 else { return }
        let horizontal = sqrt(d.x*d.x+d.z*d.z)
        let side = horizontal > 0.001 ? V3(-d.z/horizontal,0,d.x/horizontal) : V3(1,0,0)
        let axis = d / length
        let up = V3(axis.y*side.z-axis.z*side.y,axis.z*side.x-axis.x*side.z,axis.x*side.y-axis.y*side.x)
        for i in 0..<8 {
            let a0 = Float(i)*2*Float.pi/8, a1 = Float(i+1)*2*Float.pi/8
            let n0 = side*cos(a0)+up*sin(a0), n1 = side*cos(a1)+up*sin(a1)
            quad(a+n0*radius,b+n0*radius*0.72,b+n1*radius*0.72,a+n1*radius,color,(n0+n1)*0.5)
        }
    }
    mutating func person(_ x: Float, _ z: Float, _ coat: C4) {
        cylinder(V3(x,1.60,z),0.16,0.28,C4(0.67,0.49,0.37,1))
        box(V3(x,1.05,z),V3(0.46,0.78,0.26),coat)
        for side: Float in [-1,1] {
            box(V3(x+side*0.14,0.41,z),V3(0.16,0.70,0.20),C4(0.12,0.15,0.16,1))
            box(V3(x+side*0.31,1.05,z),V3(0.13,0.65,0.16),coat)
        }
    }
    mutating func street(_ cell: Int) {
        let z = Float(cell)*24
        material = C4(0.92,1,1,0)
        let road = C4(0.19,0.22,0.22,1)
        box(V3(0,-0.12,z+12),V3(10,0.22,24),road)
        material = C4(0.85,1,0,0)
        for side: Float in [-1,1] {
            box(V3(side*5.55,0,z+12),V3(1.1,DistrictKit.curbHeight,24),C4(0.43,0.43,0.39,1))
            for n in 0..<12 {
                box(V3(side*5.55,0.086,z+Float(n)*2),V3(1.1,0.012,0.025),C4(0.30,0.30,0.27,1))
            }
        }
        for n in 0..<5 { box(V3(0,0.005,z+Float(n)*5+1),V3(0.11,0.012,2),C4(0.64,0.58,0.39,1)) }
        for n in 0..<7 { box(V3(Float(n)*1.25-3.75,0.012,z+18),V3(0.65,0.015,2.4),C4(0.74,0.74,0.66,1)) }
        // Fine seams and muted patches suggest aggregate and repairs without a texture dependency.
        for n in 0..<10 {
            let dx = Float((n*37+cell*11)%85)/10-4.2
            let dz = Float((n*71+cell*17)%220)/10+1
            box(V3(dx,0.007,z+dz),V3(0.48+Float(n%3)*0.22,0.008,0.035),C4(0.25,0.27,0.25,1))
        }
        lamp(5.45,z+4); lamp(-5.45,z+16)
    }
    mutating func workshop() {
        material = C4(0.8,0,0,0)
        let wall=C4(0.56,0.48,0.37,1), trim=C4(0.16,0.27,0.25,1)
        box(V3(8.5,0.04,7.5),V3(6,0.08,15),C4(0.38,0.35,0.30,1))
        material = C4(0.8,0,3,0)
        box(V3(11.4,1.8,7.5),V3(0.25,3.6,15),wall)
        box(V3(8.5,1.8,0.1),V3(6,3.6,0.2),wall)
        box(V3(8.5,1.8,14.9),V3(6,3.6,0.2),wall)
        // Segmented street wall leaves a genuine walk-through opening at z 6...9.
        box(V3(5.6,1.8,3),V3(0.2,3.6,6),wall)
        box(V3(5.6,1.8,12),V3(0.2,3.6,6),wall)
        box(V3(5.6,3.15,7.5),V3(0.2,0.9,3),wall)
        material = C4(0.8,1,0,0)
        box(V3(8.5,3.65,7.5),V3(6.2,0.20,15.2),C4(0.25,0.27,0.24,1))
        material = C4(0.8,0,0,0)
        box(V3(5.35,2.85,7.5),V3(0.12,0.38,4.5),trim)
        for dz: Float in [5.9,9.1] { box(V3(5.55,1.2,dz),V3(0.28,2.4,0.12),trim) }
        // Storefront glazing, workbench, tools and warm ceiling fixtures.
        for dz: Float in [2.8,12.0] {
            box(V3(5.47,1.85,dz),V3(0.08,1.35,3.0),C4(0.30,0.43,0.42,1))
            box(V3(5.39,1.85,dz),V3(0.10,1.5,0.08),trim)
            box(V3(5.39,1.15,dz),V3(0.10,0.08,3.1),trim)
        }
        box(V3(10.45,0.9,4),V3(1.5,0.12,3),C4(0.47,0.29,0.17,1))
        for dz: Float in [2.8,5.2] { box(V3(10.45,0.43,dz),V3(1.35,0.86,0.10),trim) }
        for dz: Float in [3.0,5.0,10.0,12.0] { box(V3(8.4,3.48,dz),V3(1,0.04,0.20),C4(1,0.81,0.48,1)) }
        box(V3(10.9,1.4,10),V3(0.5,2.5,3.8),C4(0.34,0.25,0.16,1))
        for dz: Float in [8.6,9.4,10.2,11.0] { box(V3(10.58,1.6,dz),V3(0.28,0.25,0.35),C4(0.70,0.48,0.22,1)) }
    }
    mutating func quay(_ cell: Int) {
        let z=Float(cell)*24
        let rust=C4(0.43,0.27,0.19,1), blue=C4(0.23,0.34,0.36,1)
        box(V3(8.7,0.02,z+12),V3(5.3,0.18,24),C4(0.37,0.38,0.34,1))
        box(V3(9.0,1.55,z+9),V3(5,3.1,8),cell%2 == 0 ? rust : blue)
        for n in 0..<12 { box(V3(6.46,1.55,z+5+Float(n)*0.72),V3(0.05,3,0.055),C4(0.27,0.28,0.25,1)) }
        box(V3(8.8,0.85,z+19),V3(3.0,1.7,2.7),C4(0.48,0.36,0.23,1))
        for dz: Float in [17.8,20.2] { box(V3(8.8,0.85,z+dz),V3(3.05,0.12,0.1),C4(0.22,0.20,0.17,1)) }
        for dz: Float in [1,14,22] { cylinder(V3(6.2,0.45,z+dz),0.17,0.9,C4(0.31,0.30,0.25,1)) }
        box(V3(-8.8,0,z+12),V3(5,0.2,24),C4(0.31,0.35,0.33,1))
        box(V3(-10.8,0.65,z+12),V3(0.15,1.3,24),C4(0.29,0.30,0.27,1))
    }
}

func districtStaticVertices(cell: Int) -> [DistrictVertex] {
    var b = DistrictBuilder()
    b.street(cell)
    if cell == 0 { b.workshop() } else { b.quay(cell) }
    return b.vertices + districtEnvironmentVertices(cell: cell)
}

func districtDynamicVertices(world: DistrictWorld) -> [DistrictVertex] {
    var b = DistrictBuilder()
    b.material = C4(0.42,1,0,0)
    b.car(world.car.x,world.car.z,world.car.heading,C4(0.68,0.32,0.16,1),pose: world.interactionPose)
    for car in world.traffic { b.car(car.x,car.z,car.heading,C4(0.22,0.38,0.40,1)) }
    b.material = C4(0.8,1,0,0)
    for p in world.pedestrians { b.person(p.x,p.z,C4(0.49,0.30,0.19,1)) }
    if world.interactionPose.phase == .idle {
        let torso = V3(world.playerX,DistrictAnchors.standing.y,world.playerZ)
        b.posedPerson(torso,[torso+V3(-0.32,-0.15,0),torso+V3(0.32,-0.15,0)],0)
    }
    return b.vertices
}

// OBJ is embedded at build time so an installed executable has no working-directory dependency.
private let districtLampVertices: [DistrictVertex] = {
    var points: [V3] = [], normals: [V3] = [], result: [DistrictVertex] = []
    var color = C4(0.12,0.28,0.26,1), roughness: Float = 0.35
    for line in districtLampOBJ.split(separator: "\n") {
        let fields = line.split(separator: " ")
        guard let tag = fields.first else { continue }
        if (tag == "v" || tag == "vn") && fields.count >= 4,
           let x = Float(fields[1]), let y = Float(fields[2]), let z = Float(fields[3]) {
            if tag == "v" { points.append(V3(x,y,z)) } else { normals.append(V3(x,y,z)) }
        } else if tag == "usemtl", fields.count > 1 {
            switch fields[1] {
            case "brass": color = C4(0.55,0.41,0.20,1); roughness = 0.38
            case "glass": color = C4(1,0.79,0.40,1); roughness = 0.20
            default: color = C4(0.12,0.28,0.26,1); roughness = 0.35
            }
        } else if tag == "f", fields.count == 4 {
            for ref in fields.dropFirst() {
                let indices = ref.split(separator: "/", omittingEmptySubsequences: false)
                guard indices.count == 3, let vi = Int(indices[0]), let ni = Int(indices[2]),
                      vi > 0, vi <= points.count, ni > 0, ni <= normals.count else { continue }
                result.append(DistrictVertex(position: points[vi-1], normal: normals[ni-1], color: color, material: C4(roughness,1,0,0)))
            }
        }
    }
    return result
}()
