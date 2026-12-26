// One camera, four beats. All lettering and artwork are drawn locally with AppKit.
// This renderer is separate from the app. See docs/brand/README.md for the build command.
import AppKit
import Foundation
import ImageIO

private let w = 1600, h = 352, beat = 80, transition = 24
private let tau = 2 * Double.pi
private typealias Ink = NSColor
private let navy = rgb(0x132D46), mint = rgb(0x70D7C7), paper = rgb(0xF3F5EE)
private let slate = rgb(0x4F647B), blue = rgb(0x2163D0), teal = rgb(0x087A72)

private func rgb(_ hex: Int, _ opacity: Double = 1) -> Ink {
    Ink(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
        blue: Double(hex & 255) / 255, alpha: opacity)
}
private func smooth(_ x: Double) -> Double {
    let t = min(max(x, 0), 1)
    return t * t * t * (10 + t * (-15 + 6 * t))
}
private func ramp(_ x: Double, _ a: Double, _ b: Double) -> Double { smooth((x-a)/(b-a)) }
private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ r: Double) -> NSBezierPath {
    NSBezierPath(roundedRect: .init(x:x,y:y,width:width,height:height),xRadius:r,yRadius:r)
}
private func dot(_ x: Double, _ y: Double, _ radius: Double) -> NSBezierPath {
    NSBezierPath(ovalIn: .init(x:x-radius, y:y-radius, width:2*radius, height:2*radius))
}
private func draw(_ path: NSBezierPath, _ ink: Ink, _ thickness: Double = 0) {
    ink.set()
    if thickness > 0 {
        path.lineWidth = thickness
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        path.stroke()
    } else { path.fill() }
}
private func stroke(_ points: [(Double, Double)], _ ink: Ink, _ t: Double = 2) {
    let p = NSBezierPath()
    for (i, v) in points.enumerated() {
        let pt = NSPoint(x: v.0, y: v.1)
        if i == 0 { p.move(to: pt) } else { p.line(to: pt) }
    }
    if t == 0 { p.close() }
    draw(p, ink, t)
}
private func saved(_ action: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    action()
    NSGraphicsContext.restoreGraphicsState()
}
private func at(_ x: Double, _ y: Double, angle: Double = 0, scale: Double = 1, _ action: () -> Void) {
    saved {
        let transform = NSAffineTransform()
        transform.translateX(by:x, yBy:y)
        transform.rotate(byRadians:angle)
        transform.scale(by:scale)
        transform.concat()
        action()
    }
}
private func gradient(_ path: NSBezierPath, _ colors: [Int], _ angle: Double) {
    NSGradient(colors: colors.map { rgb($0) })!.draw(in:path, angle:angle)
}
@discardableResult
private func type(_ str: String, _ x: Double, _ y: Double, _ size: Double, _ weight: NSFont.Weight,
                  _ color: Ink, _ tracking: Double = 0, mono: Bool = false) -> Double {
    let font = mono ? NSFont.monospacedSystemFont(ofSize:size,weight:weight) : NSFont.systemFont(ofSize:size,weight:weight)
    let attrs: [NSAttributedString.Key: Any] = [.font:font,.foregroundColor:color,.kern:tracking]
    (str as NSString).draw(at: .init(x:x,y:y), withAttributes:attrs)
    return (str as NSString).size(withAttributes:attrs).width
}
private func panel(_ shape: NSBezierPath, _ ink: Ink) {
    saved {
        let shadow = NSShadow()
        shadow.shadowColor = rgb(0x001528,0.50)
        shadow.shadowOffset = .init(width:0,height:10)
        shadow.shadowBlurRadius = 16
        shadow.set()
        draw(shape,ink)
    }
    draw(shape, rgb(0xffffff,0.40),1.6)
}
private func spark(_ x: Double,_ y: Double,_ size: Double,_ ink: Ink) {
    at(x,y,scale:size) {
        let p = NSBezierPath()
        p.move(to:.init(x:0,y:-1))
        for v in [(0.80,0.0),(0.0,1.0),(-0.80,0.0),(0.0,-1.0)] {
            p.curve(to:.init(x:v.0,y:v.1),controlPoint1:.zero,controlPoint2:.zero)
        }
        draw(p,ink)
    }
}
private func check(_ x: Double,_ y: Double,_ r: Double,_ c: Ink) {
    stroke([(x-r,y-0.03*r),(x-r*0.27,y+0.68*r),(x+r,y-0.72*r)],c,r*0.36)
}
private func mark(_ x: Double,_ y: Double) {
    at(x,y) {
        draw(rect(0,0,53,53,13),rgb(0x214763))
        draw(rect(0,0,53,53,13),rgb(0x6596AF,0.55),1.4)
        stroke([(13,19),(26.5,33),(40,19)],mint,2.6)
        draw(rect(7,10,13,17,2.7),paper)
        draw(rect(33,10,13,17,2.7),paper)
        for dx in [0.0,26] {
            stroke([(10+dx,15),(17+dx,15)],navy,1.4)
            stroke([(10+dx,19),(15+dx,19)],navy,1.4)
        }
        draw(rect(19,26,15,13.5,2.6),mint)
        check(26.5,32.6,3.8,navy)
        stroke([(12,44),(41,44)],paper,1.6)
    }
}

private func sky() {
    let bounds = rect(0,0,Double(w),Double(h),0)
    gradient(bounds,[0x0A2039,0x102D49,0x154562,0x175C69],-10)
    for i in 0...46 {
        for j in 0...11 {
            let x = 366 + Double(i)*27, y = 21 + Double(j)*28
            draw(dot(x,y,1.42),rgb(0x9BE7DA, 0.18*ramp(x,375,660)))
        }
    }
    // Faint celestial arcs behind the canvas, with deliberately clear space for the copy.
    for i in 0..<4 {
        let r = 499.0 + 52 * Double(i)
        draw(NSBezierPath(ovalIn:.init(x:1048-r,y:538-r*0.83,width:2*r,height:1.66*r)),
             rgb(0x80E2DB,0.115),1.6)
    }
    for (x,y,s) in [(510.0,60.0,6.0),(552,296,7),(975,60,7),(1457,58,10),(1563,194,5),(1029,288,5),(749,28,4)] {
        spark(x,y,s,rgb(0xA1EEE4,0.73))
    }
}

private func landscape() {
    let sky = rect(0,0,310,174,12)
    saved {
        sky.addClip()
        gradient(sky,[0x254776,0x5573AB,0xDB92A5,0xFFC58F],90)
        for i in 0..<38 {
            let x = Double((i*137+27)%308)
            let y = Double((i*i*7+i*19+3)%87)
            draw(dot(x,y,i%6==0 ? 1.45:0.83),rgb(0xFFF2CF,0.86))
        }
        for point in [(46.0,36.0,4.0),(163,23,4.6),(286,58,3.8)] {
            spark(point.0,point.1,point.2,paper)
        }
        draw(dot(233,48,38),rgb(0xFFF1D6,0.09))
        draw(dot(233,48,30),rgb(0xFFF5DC,0.15))
        draw(dot(233,48,23),rgb(0xFFE6B5))
        // Distinct distant ridges, snow, reflected moonlight and close pines.
        stroke([(-4,92),(30,76),(55,94),(146,58),(208,110),(250,84),(282,94),(320,73),(320,158),(-4,158)],rgb(0x807599),0)
        stroke([(-8,103),(37,90),(59,94),(108,45),(124,65),(137,57),(196,119),(233,109),(267,87),(324,112),(324,172),(-8,172)],rgb(0x354C7A),0)
        stroke([(65,88),(108,45),(124,65),(137,57),(164,84),(144,74),(139,81),(123,73),(113,78),(104,62),(96,74),(91,70)],rgb(0xF5D5C8),0)
        stroke([(108,45),(124,65),(137,57),(164,84),(144,74),(139,81),(123,73),(113,78)],rgb(0xC3B6D6),0)
        stroke([(-8,96),(24,106),(63,88),(151,122),(207,125),(259,100),(314,92),(314,157),(-8,157)],rgb(0x182F55),0)
        gradient(rect(0,128,310,49,0),[0xDF91A6,0x6984AB,0x305479],90)
        for (x,y,width) in [(226.0,131.0,18.0),(215,134,35),(228,138,21),(218,142,31),(229,148,15),(224,153,22)] {
            draw(rect(x,y,width,1.8,1),rgb(0xFFE2AB,0.92))
        }
        stroke([(-1,116),(26,125),(50,131),(124,141),(87,147),(157,155),(136,163),(175,177),(-1,176)],rgb(0x102745),0)
        stroke([(310,125),(274,132),(232,134),(275,137),(271,144),(321,151)],rgb(0x122948),0)
        for (x,base,height) in [(6.0,140.0,58.0),(22,141,49),(45,141,30),(62,147,18),(87,155,24),(101,150,13),(296,141,40),(282,139,22),(308,142,49)] {
            for y in 0...2 {
                let py = base-height + Double(y)*height*0.23
                let d = height*(0.115+Double(y)*0.036)
                stroke([(x-d,py+height*0.53),(x,py),(x+d,py+height*0.53)],rgb(0x0F2544),0)
            }
        }
    }
}
private func photoGlyph(_ x: Double,_ y: Double, _ color: Ink) {
    at(x,y) {
        draw(rect(0,0,28,23,5),color,2.3)
        draw(dot(20,7,2.6),color)
        stroke([(1,17),(9,9),(18,18),(22,14),(27,18)],color,2.3)
    }
}
private func documentGlyph(_ x: Double,_ y: Double, _ color: Ink) {
    at(x,y) {
        let outline = [(0.0,0.0),(21,0),(31,10),(31,39),(0,39),(0,0)]
        stroke(outline,color,2.5)
        stroke([(21,0),(21,10),(31,10)],color,2.5)
        stroke([(7,20),(24,20)],color,2.4)
        stroke([(7,27),(18,27)],color,2.4)
    }
}
private func photo(_ phase: Double) {
    at(758,178,angle:-0.052) {
        draw(rect(-161,-116,342,248,21),rgb(0x081B30,0.38))
        panel(rect(-171,-124,342,248,21),rgb(0xFEFDF6))
        at(-155,-109) {
            landscape()
            for (x,y,delta) in [(76.0,27.0,0.0),(185,66,1.4),(271,21,2.65)] {
                let intensity = 0.5+0.5*sin(tau*phase*3+delta)
                spark(x,y,2.7+4.3*intensity,rgb(0xFFF5DB,0.45+0.5*intensity))
            }
            let progress = ramp(phase,0.02,0.18)
            let alpha = ramp(progress,0.01,0.30) * (1-ramp(progress,0.7,1))
            if alpha>0 {
                let x = 267 - 144*progress, y = 10 + 66*progress
                stroke([(x+32,y-15),(x,y)],rgb(0xFFEFCD,0.75*alpha),1.6)
                spark(x,y,4.5,rgb(0xffffff,alpha))
            }
        }
        photoGlyph(-144,81,blue)
        type("Ridge.jpg",-102,74,26,.semibold,navy,-0.6)
        for x in [115.0,124,133] { draw(dot(x,93,2.5),slate) }
    }
}
private func wire(_ a: CGPoint, _ b: CGPoint, _ phase: Double, _ tone: Ink, _ alpha: Double = 1) {
    let c = CGPoint(x:a.x+(b.x-a.x)*0.52,y:a.y)
    let d = CGPoint(x:b.x-(b.x-a.x)*0.52,y:b.y)
    let p = NSBezierPath()
    p.move(to:a);p.curve(to:b,controlPoint1:c,controlPoint2:d)
    draw(p,tone.withAlphaComponent(0.65*alpha),3.1)
    let t = phase - floor(phase)
    let u = 1-t
    let x = u*u*u*a.x+3*u*u*t*c.x+3*u*t*t*d.x+t*t*t*b.x
    let y = u*u*u*a.y+3*u*u*t*c.y+3*u*t*t*d.y+t*t*t*b.y
    draw(dot(x,y,9),tone.withAlphaComponent(0.18*alpha))
    draw(dot(x,y,4.6),tone.withAlphaComponent(alpha))
    stroke([(b.x-10,b.y-7),(b.x,b.y),(b.x-10,b.y+7)],tone.withAlphaComponent(alpha),3)
}

private func canvas(_ t: Double) {
    wire(.init(x:917,y:165),.init(x:1046,y:107),0.14+t/70,mint)
    wire(.init(x:917,y:165),.init(x:1183,y:268),0.45+t/69,rgb(0xA9CFF7))
    at(1217,112,angle:0.026) {
        panel(rect(-157,-77,314,154,18),rgb(0xFFEAAC))
        stroke([(-134,-13),(129,-13)],rgb(0xC09A41,0.45),1.5)
        draw(rect(-132,-51,24,25,4),rgb(0xA07720),2.5)
        for i in [0.0,1] { stroke([(-126,-44+i*7),(-114,-44+i*7)],rgb(0xA07720),2) }
        type("Shoot plan",-93,-58,28,.bold,rgb(0x503B15),-0.8)
        type("Moonrise at 21:15",-132,8,26,.medium,rgb(0x584722),-0.25)
        stroke([(-132,53),(-44,53)],rgb(0xD1AE52),3.4)
        stroke([(-28,53),(21,53)],rgb(0xD1AE52),3.4)
    }
    at(1369,268,angle:-0.016) {
        panel(rect(-170,-46,340,92,18),rgb(0xE1F7F3))
        draw(rect(-149,-30,60,60,13),rgb(0xB5E9E1))
        documentGlyph(-135,-20,teal)
        type("Sky map.pdf",-66,-19,29,.semibold,navy,-0.7)
    }
}
private func pointer(_ x: Double,_ y: Double,_ t: Double, _ press: Double = 0) {
    let k = 1-0.2*press
    if press>0 {
        draw(dot(x,y,12+21*(1-press)),rgb(0x166FBC,0.45*press),3.2)
    }
    at(x,y,angle:t,scale:k) {
        let p = [(0.0,0.0),(4,35),(12,26),(19,40),(26,36),(18,23),(30,22),(0,0)]
        stroke(p,rgb(0x0B263E),0)
        stroke(p,.white,2.5)
    }
}
private func note(_ t: Double) {
    wire(.init(x:917,y:165),.init(x:1001,y:165),0.11+t/62,mint)
    at(1015,27) {
        panel(rect(0,0,522,296,22),rgb(0xFBFDFF))
        draw(rect(29,25,27,27,6),navy,2.6)
        stroke([(42,39),(57,24)],navy,3.8)
        type("Quick note",72,18,29,.bold,navy,-0.8)
        draw(rect(24,76,474,130,13),rgb(0xFFF1C3))
        type("East ridge",45,90,27,.semibold,rgb(0x544015),-0.4)
        let text = "Pack a tripod."
        let count = min(text.count,max(0,Int((t-3)*0.51)))
        let end = type(String(text.prefix(count)),45,133,26,.regular,rgb(0x5D4926))
        if t < 38 && (count < text.count || Int(t)%12<7) {
            draw(rect(47+end,136,2.5,27,1.2),teal)
        }
        let press = sin(.pi * ramp(t,43,52))
        draw(rect(271,225+press*2,228,48-press*3,13),press>0.42 ? rgb(0x1550B0) : blue)
        type("Save to canvas",301,234+press,23,.semibold,.white,-0.4)
        type("⌘ ↵",202,232,23,.medium,slate)
        let move = ramp(t,26,46)
        if t > 26 {
            at(511-58*move,273-21*move,scale:ramp(t,26,33)) { pointer(0,0,-0.19,press) }
        }
    }
}
private func tasks(_ t: Double) {
    wire(.init(x:917,y:165),.init(x:1001,y:165),0.29+t/60,mint)
    at(1015,27) {
        panel(rect(0,0,522,296,22),rgb(0xFBFDFF))
        type("Tasks",30,18,30,.bold,navy,-0.7)
        type("Night shoot",347,23,23,.medium,slate,-0.25)
        let value = ramp(t,29,40)
        draw(rect(31,72,459,7,3.5),rgb(0xD8E5EA))
        draw(rect(31,72,153*(1+value),7,3.5),teal)
        for (i,title) in ["Check moonrise", "Pack a tripod", "Charge the camera"].enumerated() {
            let y = 119+Double(i)*65
            let checked = i==0 ? 1.0 : (i==1 ? value:0.0)
            draw(dot(52,y,14),rgb(0x93A8B8),2.6)
            if checked>0 {
                draw(dot(52,y,15.5*checked),teal)
                if checked>0.36 { check(52,y,7.9*checked,.white) }
            }
            let length = type(title,89,y-17,27,.medium,checked>0.8 ? slate : navy,-0.35)
            if checked>0 { stroke([(88,y+1),(88+length*checked,y+1)],slate,2) }
            if i<2 { stroke([(89,y+32),(491,y+32)],rgb(0xD9E4EC),1.5) }
        }
        let move = ramp(t,1,28)
        let press = sin(.pi*ramp(t,25,34))
        pointer(449-393*move,221-31*move,-0.14,press)
    }
}
private func search(_ t: Double) {
    wire(.init(x:917,y:165),.init(x:1001,y:165),0.46+t/65,mint)
    at(1015,38) {
        panel(rect(0,0,522,274,23),rgb(0xFBFDFF))
        draw(dot(48,46,11.8),slate,3.4)
        stroke([(57,55),(66,64)],slate,3.4)
        let text = "ridge"
        let count = min(5,max(0,Int((t-3)/4.0)))
        let span = type(String(text.prefix(count)),86,27,31,.medium,navy)
        if t < 38 { draw(rect(88+span,31,2.5,30,1),blue) }
        draw(rect(423,27,70,38,10),rgb(0xE4EBF1))
        type("⌘ K",435,32,22,.semibold,slate)
        stroke([(0,94),(522,94)],rgb(0xD7E2E9),1.5)
        let position = ramp(t,22,33)
        draw(rect(15,184-76*position,492,74,13),rgb(0xCFEBE8))
        photoGlyph(38,134,teal)
        type("Ridge.jpg",86,126,27,.semibold,navy,-0.6)
        type("Resource",337,132,22,.medium,slate,-0.3)
        draw(rect(40,203,22,26,4),slate,2.1)
        stroke([(45,211),(56,211)],slate,2)
        stroke([(45,219),(53,219)],slate,2)
        type("Ridge notes",86,201,27,.semibold,navy,-0.6)
        type("Snippet",353,207,22,.medium,slate,-0.3)
        if t>33 {
            let enter = ramp(t,33,44)
            draw(rect(457,134,22*enter,22*enter,11*enter),teal)
            check(457+11*enter,134+11*enter,5.6*enter,.white)
        }
    }
}

private let english = [
    ("Connect ", "ideas.", "Keep notes next to local files."),
    ("Take a ", "note.", "Save it to the canvas with ⌘ Return."),
    ("Track ", "tasks.", "Check off the next step."),
    ("Jump ", "back in.", "Find a file or workspace with ⌘ K.")
]
private let chinese = [
    ("串起", "思路", "把笔记放在相关文件旁。"),
    ("记下", "灵感", "按 ⌘ Return 保存到画布。"),
    ("跟进", "任务", "做完一项，勾掉一项。"),
    ("快速", "找回", "按 ⌘ K 找回文件或工作区。")
]
private func caption(_ index: Int, _ blend: Double, zh: Bool) {
    mark(64,46)
    type("MindDesk",132,50,34,.semibold,.white,-1.1)
    let following = (index+1)%4
    func title(_ i: Int, alpha: Double, dy: Double) {
        guard alpha>0.001 else { return }
        let copy = (zh ? chinese : english)[i]
        let size = zh ? 62.0 : 63.0
        let kerning = zh ? 1.2 : -1.6
        let lead = type(copy.0,61,123+dy,size,.bold,rgb(0xF8FAFE,alpha),kerning)
        type(copy.1,61+lead+(zh ? 0:5),123+dy,size,.bold,mint.withAlphaComponent(alpha),kerning)
        type(copy.2,65,213+dy,zh ? 28:26,.medium,rgb(0xC3DBE7,alpha),zh ? 0 : -0.34)
    }
    title(index,alpha:1-ramp(blend,0,0.55),dy:-13*blend)
    title(following,alpha:ramp(blend,0.45,1),dy:13*(1-blend))
    for j in 0..<4 {
        let x = 65.0+Double(j)*64
        let level = j == index ? 1-blend : j==following ? blend : 0
        draw(rect(x,292,51,6,3),rgb(0x355670))
        draw(rect(x,292,51,6,3),mint.withAlphaComponent(level))
    }
}

private func stage(_ index: Int,_ time: Double) {
    switch index {
    case 0: canvas(time)
    case 1: note(time)
    case 2: tasks(time)
    default: search(time)
    }
}
private func paint(_ n: Int, zh: Bool) {
    let index = (n / beat)%4
    let t = Double(n % beat)
    let phase = Double(n % (beat*4))/Double(beat*4)
    let sweep = ramp(t,Double(beat-transition),Double(beat))
    // Resolve the final subpixel of title motion before the seam. AppKit can
    // otherwise round a fractional baseline to another pixel on the last frame.
    let blend = sweep < 0.017 ? 0.0 : sweep > 0.983 ? 1.0 : sweep
    sky()
    caption(index, blend, zh:zh)
    let phaseWave = 0.5 + 0.5*sin(tau*phase*2)
    spark(1495,104,6.5+2.0*phaseWave,rgb(0xA0FBEB,0.4+0.38*phaseWave))
    if blend <= 0 {
        stage(index,t)
    } else {
        // The same curved edge reveals each successive panel, including the return
        // to the opener. Sample both scenes at the same point on the cyclic clock.
        let x = 852+816*blend
        let edge = NSBezierPath()
        edge.move(to:.init(x:x+37,y:-3))
        edge.curve(to:.init(x:x-37,y:355),controlPoint1:.init(x:x+40,y:114),controlPoint2:.init(x:x-39,y:215))
        saved {
            let right = edge.copy() as! NSBezierPath
            right.line(to:.init(x:1680,y:355));right.line(to:.init(x:1680,y:-3));right.close()
            right.addClip()
            stage(index,t)
        }
        saved {
            let left = edge.copy() as! NSBezierPath
            left.line(to:.init(x:0,y:355));left.line(to:.init(x:0,y:-3));left.close()
            left.addClip()
            stage((index+1)%4,t-Double(beat))
        }
        let a = min(1.0,min(blend,1-blend)*6)
        draw(edge,rgb(0x67D4CE,0.21*a),15)
        draw(edge,rgb(0x88F7DE,0.95*a),3.5)
        spark(x,166,15,mint.withAlphaComponent(a))
    }
    photo(phase)
    draw(dot(928,165,9),navy)
    draw(dot(928,165,6),mint)
}

private func buffer(_ width: Int,_ height: Int) -> CGContext {
    let space = CGColorSpace(name:CGColorSpace.sRGB)!
    return CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,
                     bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
}
private func frame(_ index: Int, zh: Bool) -> CGContext {
    // Supersample to keep the type, stars, and one-pixel connection lines clean.
    let hi = buffer(w*2,h*2)
    hi.translateBy(x:0,y:CGFloat(h*2))
    hi.scaleBy(x:2,y:-2)
    saved {
        NSGraphicsContext.current = NSGraphicsContext(cgContext:hi,flipped:true)
        paint(index, zh:zh)
    }
    let image = buffer(w,h)
    image.interpolationQuality = .high
    image.draw(hi.makeImage()!,in:.init(x:0,y:0,width:w,height:h))
    return image
}
private func writePNG(_ image: CGContext,_ path: URL) throws {
    let target = CGImageDestinationCreateWithURL(path as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(target,image.makeImage()!,nil)
    guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
}

private struct Palette {
    let colors: [UInt8]
    // Only colors used by the artwork are matched, at full precision, once per run.
    private var cache = [UInt8](repeating:255,count:1<<24)
    init(path: URL) throws {
        var table = [UInt8](try Data(contentsOf:path))
        guard table.count.isMultiple(of:3), (3...732).contains(table.count) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for c in [0x132D46,0x70D7C7,0xF3F5EE,0x4F647B,0x2163D0,0x087A72,0xFBFDFF,0xFFEAAC,0xFFF1C3,0xFFFFFF,0xC3DBE7] {
            table += [UInt8(c>>16),UInt8((c>>8)&255),UInt8(c&255)]
        }
        self.colors = table
    }

    mutating func match(_ image: CGContext, into indexed: inout [UInt8]) {
        let source = image.data!.assumingMemoryBound(to:UInt8.self)
        for i in 0..<(w*h) {
            let r = Int(source[4*i]), g = Int(source[4*i+1]), b = Int(source[4*i+2])
            let key = (r<<16)|(g<<8)|b
            var value = cache[key]
            if value == 255 {
                var error = Int.max
                for j in stride(from:0,to:colors.count,by:3) {
                    let dr = r-Int(colors[j]), dg = g-Int(colors[j+1]), db = b-Int(colors[j+2])
                    let d = 3*dr*dr+4*dg*dg+2*db*db
                    if d < error { error = d; value = UInt8(j/3) }
                }
                cache[key] = value
            }
            indexed[i] = value
        }
    }
}

private func encode(_ dir: URL, zh: Bool) throws {
    var lut = try Palette(path:dir.appendingPathComponent("palette.rgb"))
    var table = lut.colors
    let destination = dir.appendingPathComponent("tour.gif")
    try table.withUnsafeMutableBufferPointer { cmap in
        try destination.path.withCString { path in
            var config = CGIF_Config()
            config.path = path
            config.width = UInt16(w)
            config.height = UInt16(h)
            config.pGlobalPalette = cmap.baseAddress
            config.numGlobalPaletteEntries = UInt16(cmap.count/3)
            config.attrFlags = UInt32(CGIF_ATTR_IS_ANIMATED)
            config.genFlags = UInt32(CGIF_GEN_KEEP_IDENT_FRAMES)
            config.numLoops = 0
            guard let gif = cgif_newgif(&config) else { throw CocoaError(.fileWriteUnknown) }
            var indices = [UInt8](repeating:0,count:w*h)
            for n in 0..<(beat*4) {
                let success = autoreleasepool {
                    let ctx = frame(n,zh:zh)
                    lut.match(ctx,into:&indices)
                    return indices.withUnsafeMutableBufferPointer { pixels in
                        var f = CGIF_FrameConfig()
                        f.pImageData = pixels.baseAddress
                        f.delay = 4
                        f.genFlags = UInt32(CGIF_FRAME_GEN_USE_TRANSPARENCY | CGIF_FRAME_GEN_USE_DIFF_WINDOW)
                        return cgif_addframe(gif,&f)==0
                    }
                }
                if !success {
                    cgif_close(gif)
                    throw CocoaError(.fileWriteUnknown)
                }
            }
            guard cgif_close(gif)==0 else { throw CocoaError(.fileWriteUnknown) }
        }
    }
}

@main private enum Tour {
    static func main() throws {
        guard CommandLine.arguments.count == 4 else { throw CocoaError(.fileReadInvalidFileName) }
        let mode = CommandLine.arguments[1]
        let dir = URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
        let zh = CommandLine.arguments[3]=="zh"
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        switch mode {
        case "samples":
            for i in 0...4 {
                for f in (i==4 ? [0] : [0,18,41,52,65,69,73,79]) {
                    try autoreleasepool {
                        let n = i*beat+f
                        try writePNG(frame(n,zh:zh),dir.appendingPathComponent(String(format:"%03d.png",n)))
                    }
                }
            }
        case "gif": try encode(dir,zh:zh)
        default: throw CocoaError(.fileReadInvalidFileName)
        }
    }
}
