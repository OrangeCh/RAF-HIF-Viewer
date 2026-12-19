import AppKit
import CoreGraphics
import Foundation

// 验证查看旋转：
//   · displayedSize 的宽高互换
//   · 旋转后图层的实际几何（适应窗口 / 居中）
//   · 旋转方向（顺时针）
//   · 旋转之后锚点缩放仍然准
//   · 每张照片各自的旋转状态

@main
struct RotationTest {
    static var failures = 0

    static func check(_ ok: Bool, _ label: String, _ detail: String = "") {
        print("  \(ok ? "✅" : "❌") \(label)\(detail.isEmpty ? "" : "  — \(detail)")")
        if !ok { failures += 1 }
    }

    static func solidImage(_ w: Int, _ h: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }

    static func near(_ a: CGFloat, _ b: CGFloat, _ tol: CGFloat = 0.01) -> Bool {
        abs(a - b) < tol
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            runGeometry()
            await runModel()
            print("\n" + String(repeating: "─", count: 52))
            print(failures == 0 ? "✅ 全部通过" : "❌ 有 \(failures) 项失败")
            exit(failures == 0 ? 0 : 1)
        }
        app.run()
    }

    @MainActor
    static func runGeometry() {
        print("\n═══ 1. displayedSize：90° / 270° 宽高互换 ═══")
        let s = CGSize(width: 7728, height: 5152)
        check(CanvasNSView.displayedSize(s, rotation: 0) == s, "0° 不变")
        check(CanvasNSView.displayedSize(s, rotation: 180) == s, "180° 不变")
        check(CanvasNSView.displayedSize(s, rotation: 90) == CGSize(width: 5152, height: 7728), "90° 互换")
        check(CanvasNSView.displayedSize(s, rotation: 270) == CGSize(width: 5152, height: 7728), "270° 互换")

        print("\n═══ 2. 旋转后图层几何：仍正好适应窗口、居中 ═══")
        let view = CanvasNSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        view.imageA = solidImage(200, 100)      // 2:1 的横图
        view.zoom = 1
        guard let layer = view.layer?.sublayers?.first else {
            check(false, "取不到图层"); return
        }

        // 0°：200×100 → fit = min(800/200, 600/100) = 4 → 800×400，垂直居中
        view.rotation = 0
        view.layout()
        check(near(layer.frame.width, 800) && near(layer.frame.height, 400),
              "0° 显示尺寸 800×400", "\(layer.frame)")
        check(near(layer.frame.minX, 0) && near(layer.frame.minY, 100),
              "0° 居中", "\(layer.frame)")

        // 90°：显示尺寸变成 100×200 → fit = 3 → 300×600，水平居中
        view.rotation = 90
        view.layout()
        check(near(layer.frame.width, 300) && near(layer.frame.height, 600),
              "90° 显示尺寸 300×600", "\(layer.frame)")
        check(near(layer.frame.minX, 250) && near(layer.frame.minY, 0),
              "90° 居中", "\(layer.frame)")

        // 180° 与 270° 的包围盒应和 0° / 90° 相同
        view.rotation = 180; view.layout()
        check(near(layer.frame.width, 800) && near(layer.frame.height, 400), "180° 包围盒同 0°")
        view.rotation = 270; view.layout()
        check(near(layer.frame.width, 300) && near(layer.frame.height, 600), "270° 包围盒同 90°")

        print("\n═══ 3. 方向：向右转 90° 后，原图右上角应落到右下 ═══")
        view.rotation = 90
        view.layout()
        let w = layer.bounds.width, h = layer.bounds.height
        // 图层自身坐标：bounds 是未旋转的 200×100（乘上了缩放）
        let corner = layer.convert(CGPoint(x: w, y: h), to: layer.superlayer)
        let cx = layer.position.x, cy = layer.position.y
        // 右上角相对中心的向量是 (+w/2, +h/2)。顺时针 90° 之后 → (+h/2, −w/2)
        check(near(corner.x, cx + h / 2) && near(corner.y, cy - w / 2),
              "右上角 → 右下（顺时针）",
              "得 (\(Int(corner.x)), \(Int(corner.y)))  期望 (\(Int(cx + h/2)), \(Int(cy - w/2)))")

        view.rotation = 270
        view.layout()
        let corner2 = layer.convert(CGPoint(x: w, y: h), to: layer.superlayer)
        check(near(corner2.x, cx - h / 2) && near(corner2.y, cy + w / 2),
              "270° 时右上角 → 左上（逆时针）",
              "得 (\(Int(corner2.x)), \(Int(corner2.y)))")

        print("\n═══ 4. 旋转之后，锚点缩放仍然抓住光标下那个点 ═══")
        let vs = CGSize(width: 900, height: 600)
        let disp = CanvasNSView.displayedSize(s, rotation: 90)     // 5152×7728
        func imagePoint(at a: CGPoint, zoom: CGFloat, pan: CGSize) -> CGPoint {
            let fit = min(vs.width / disp.width, vs.height / disp.height)
            let ds = fit * zoom
            let lx = (vs.width - disp.width * ds) / 2 + pan.width
            let ly = (vs.height - disp.height * ds) / 2 - pan.height
            return CGPoint(x: (a.x - lx) / ds, y: (a.y - ly) / ds)
        }
        let anchors: [CGPoint] = [CGPoint(x: 450, y: 300), CGPoint(x: 120, y: 500),
                                  CGPoint(x: 860, y: 90), CGPoint(x: 700, y: 420)]
        let pairs: [(CGFloat, CGFloat)] = [(1, 1.4), (1, 2.5), (2.5, 1.2), (4, 7)]
        var worst = 0.0
        for a in anchors {
            for (z1, z2) in pairs {
                let p0 = CGSize(width: 30, height: -20)
                let before = imagePoint(at: a, zoom: z1, pan: p0)
                let p1 = CanvasNSView.anchoredPan(currentZoom: z1, newZoom: z2,
                                                  currentPan: p0, anchor: a,
                                                  viewSize: vs, imageSize: disp)
                let after = imagePoint(at: a, zoom: z2, pan: p1)
                worst = max(worst, max(abs(before.x - after.x), abs(before.y - after.y)))
            }
        }
        check(worst < 0.01, "旋转 90° 后 \(anchors.count * pairs.count) 组锚点误差 < 0.01 像素",
              String(format: "最大 %.4f px", worst))

        print("\n═══ 5. 旋转动画 ═══")
        // 注意：隐式动画只有在图层真的显示在屏幕上时 CA 才会建出来 ——
        // 没窗口的图层 animationKeys 永远是空的。所以这里要开一个窗口。
        let av = CanvasNSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let awin = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        awin.contentView = av
        av.imageA = solidImage(200, 100)
        av.zoom = 1
        awin.orderFront(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        av.layout()
        guard let al = av.layer?.sublayers?.first else { check(false, "取不到图层"); return }

        // 用户主动旋转（epoch 变了）→ 应该带动画
        av.rotationEpoch = 1
        av.rotation = 90
        av.layout()
        let keys = (al.animationKeys() ?? []).map { $0 }
        check(keys.contains(where: { $0.contains("transform") }),
              "旋转时 transform 有动画", "animationKeys: \(keys)")
        if let a = al.animation(forKey: "transform") {
            check(abs(a.duration - CanvasNSView.rotationDuration) < 0.001,
                  "时长 \(CanvasNSView.rotationDuration)s", "\(a.duration)")
        }

        // 再 layout 一次（几何没变，也没再转）→ 不能把动画取消掉
        av.layout()
        check((al.animationKeys() ?? []).contains(where: { $0.contains("transform") }),
              "重复 layout 不会打断正在播的动画")

        // 缩放引起的 layout 不该有动画（拖拽要跟手）—— 就用同一个窗口里的图层
        av.rotationEpoch = 2; av.rotation = 0
        av.layout()
        // 等这一段动画播完（0.22s），否则 animationKeys 里还挂着上一段
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        check((al.animationKeys() ?? []).isEmpty, "动画播完就清掉了",
              "animationKeys: \(al.animationKeys() ?? [])")
        av.zoom = 2
        av.layout()
        let zk = (al.animationKeys() ?? [])
        check(!zk.contains(where: { $0.contains("transform") }),
              "缩放不触发动画", "animationKeys: \(zk)")

        // 换照片时旋转角变化（epoch 没变）→ 不应该有动画
        let pv = CanvasNSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let pwin = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        pwin.contentView = pv
        pv.imageA = solidImage(200, 100)
        pwin.orderFront(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        pv.layout()
        pv.rotation = 90            // epoch 不变
        pv.layout()
        let pk = (pv.layer?.sublayers?.first?.animationKeys() ?? [])
        check(!pk.contains(where: { $0.contains("transform") }),
              "换照片导致的旋转变化不放动画", "animationKeys: \(pk)")

        awin.orderOut(nil); pwin.orderOut(nil)
    }

    @MainActor
    static func runModel() async {
        print("\n═══ 5. 每张照片各自的旋转状态 ═══")
        let m = AppModel()
        m.selectedPairID = "a"
        check(m.rotation == 0, "初始 0°")
        m.rotate(by: 90)
        check(m.rotation == 90, "转一次 90°", "\(m.rotation)")
        m.rotate(by: 90); m.rotate(by: 90); m.rotate(by: 90)
        check(m.rotation == 0, "转四次回到 0°", "\(m.rotation)")
        m.rotate(by: -90)
        check(m.rotation == 270, "向左转 → 270°", "\(m.rotation)")

        m.selectedPairID = "b"
        check(m.rotation == 0, "换一张照片：从 0° 开始", "\(m.rotation)")
        m.rotate(by: 90)
        check(m.rotation == 90, "b 转 90°")
        m.selectedPairID = "a"
        check(m.rotation == 270, "切回 a：还是 270°", "\(m.rotation)")

        print("\n═══ 6. fitScale 跟着旋转走 ═══")
        let m2 = AppModel()
        m2.layout.paneSize = CGSize(width: 900, height: 600)
        m2.nativeSize = CGSize(width: 7728, height: 5152)
        m2.selectedPairID = "x"
        let f0 = m2.fitScale()
        m2.rotate(by: 90)
        let f1 = m2.fitScale()
        check(near(f0, 900.0 / 7728.0, 0.0001), "0° 时按 7728 算", String(format: "%.5f", f0))
        check(near(f1, 600.0 / 7728.0, 0.0001), "90° 后按 7728 的高度算", String(format: "%.5f", f1))
        check(f1 < f0, "旋转后适应比例变小（竖图塞进横画布）")
    }
}
