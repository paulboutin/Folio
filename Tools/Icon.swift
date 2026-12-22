import AppKit

let folder = URL(fileURLWithPath: "Folio/Assets.xcassets/AppIcon.appiconset")
func color(_ rgb: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
func fill(_ shape: NSBezierPath, _ top: Int, _ bottom: Int) {
    NSGradient(starting: color(top), ending: color(bottom))!.draw(in: shape, angle: -75)
}
func paint(mac: Bool, size: Int, filename: String) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(size)/1024, y: CGFloat(size)/1024)
    if mac {
        c.translateBy(x: 100, y: 100)
        c.scaleBy(x: 824/1024, y: 824/1024)
        c.setShadow(offset: CGSize(width: 0, height: -12), blur: 22, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    }
    let background = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 1024, height: 1024),
                                   xRadius: mac ? 225 : 0, yRadius: mac ? 225 : 0)
    color(0x128a84).setFill()
    background.fill()
    c.setShadow(offset: .zero, blur: 0, color: nil)
    fill(background, 0x36ccbe, 0x00556c)
    background.addClip()
    for i in 0...2 {
        c.saveGState()
        c.translateBy(x: 512, y: 512)
        c.rotate(by: CGFloat(1-i) * 0.21)
        c.translateBy(x: CGFloat(i-1)*24, y: CGFloat(i-1)*5)
        let page = NSBezierPath(roundedRect: NSRect(x: -237, y: -301, width: 474, height: 602), xRadius: 59, yRadius: 59)
        c.setShadow(offset: CGSize(width: 1, height: -12), blur: 23, color: color(0x002e41).withAlphaComponent(0.4).cgColor)
        NSColor.white.setFill()
        page.fill()
        c.setShadow(offset: .zero, blur: 0, color: nil)
        fill(page, [0x8eece2,0xb5f6ed,0xffffff][i], [0x399599,0x73cfc6,0xe0f3f2][i])
        if i == 2 {
            let nib = NSBezierPath()
            nib.move(to: .init(x: -9,y: 203))
            nib.line(to: .init(x: -139,y: -21))
            nib.curve(to: .init(x:-76,y:-137),controlPoint1:.init(x:-100,y:-54),controlPoint2:.init(x:-79,y:-95))
            nib.line(to:.init(x:76,y:-137))
            nib.curve(to: .init(x:139,y:-21),controlPoint1:.init(x:79,y:-95),controlPoint2:.init(x:100,y:-54))
            nib.line(to:.init(x:9,y:203))
            nib.line(to:.init(x:9,y:29))
            nib.appendArc(withCenter: .zero, radius: 31, startAngle: 73, endAngle: 107, clockwise: true)
            nib.close()
            fill(nib,0x26b4a9,0x00576b)
            color(0x00576b).setFill()
            NSBezierPath(roundedRect:NSRect(x:-79,y:-197,width:158,height:39),xRadius:14,yRadius:14).fill()
        }
        c.restoreGState()
    }
    NSGraphicsContext.restoreGraphicsState()
    try! bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(filename))
}
var images = [["idiom":"universal","platform":"ios","size":"1024x1024","filename":"iOS.png"]]
paint(mac:false, size:1024, filename:"iOS.png")
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let name = "Mac-\(size)@\(scale)x.png"
        paint(mac:true, size:size*scale, filename:name)
        images.append(["idiom":"mac","size":"\(size)x\(size)","scale":"\(scale)x","filename":name])
    }
}
let catalog: [String:Any] = ["images":images,"info":["author":"xcode","version":1]]
try JSONSerialization.data(withJSONObject:catalog,options:[.prettyPrinted,.sortedKeys]).write(to:folder.appendingPathComponent("Contents.json"))
