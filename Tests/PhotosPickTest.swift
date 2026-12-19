import Foundation
import CoreGraphics

// 「添加到相册」子菜单：每个选项对应哪些文件、哪些情况下该置灰。
// 菜单本身点不了，但选文件的逻辑是纯函数，可以直接测。

@main
struct PhotosPickTest {
    static var failures = 0

    static func check(_ ok: Bool, _ label: String, _ detail: String = "") {
        print("  \(ok ? "✅" : "❌") \(label)\(detail.isEmpty ? "" : "  — \(detail)")")
        if !ok { failures += 1 }
    }

    static func main() {
        let raf = URL(fileURLWithPath: "/tmp/lib/DSCF0001.RAF")
        let hif = URL(fileURLWithPath: "/tmp/lib/DSCF0001.HIF")
        let jpg = URL(fileURLWithPath: "/tmp/lib/DSCF0001.JPG")

        let both = PhotoPair(stem: "DSCF0001", folderName: "d", raf: raf, hif: hif, jpg: nil)
        let rafOnly = PhotoPair(stem: "DSCF0002", folderName: "d", raf: raf, hif: nil, jpg: nil)
        let hifOnly = PhotoPair(stem: "DSCF0003", folderName: "d", raf: nil, hif: hif, jpg: nil)
        let jpgOnly = PhotoPair(stem: "DSCF0004", folderName: "d", raf: nil, hif: nil, jpg: jpg)

        print("\n═══ 1. RAF + HIF 都有（正常情况）═══")
        check(PhotosPick.hif.urls(both) == [hif], "「添加 HIF」→ 只有 HIF 一个")
        check(PhotosPick.raf.urls(both) == [raf], "「添加 RAF」→ 只有 RAF 一个")
        check(PhotosPick.both.urls(both) == [raf, hif], "「两个都加」→ RAF + HIF 两个",
              "\(PhotosPick.both.urls(both).map { $0.lastPathComponent })")
        check(PhotosPick.hif.available(both) && PhotosPick.raf.available(both)
              && PhotosPick.both.available(both), "三个选项都可用")
        check(!PhotosPick.jpg.available(both), "没有 JPG 时「添加 JPG」不可用")

        print("\n═══ 2. 只有 RAF ═══")
        check(PhotosPick.raf.available(rafOnly), "「添加 RAF」可用")
        check(!PhotosPick.hif.available(rafOnly), "「添加 HIF」置灰")
        check(!PhotosPick.both.available(rafOnly), "「两个都加」置灰")
        check(PhotosPick.both.urls(rafOnly) == [raf], "「两个都加」实际只会拿到存在的那个")

        print("\n═══ 3. 只有 HIF ═══")
        check(PhotosPick.hif.available(hifOnly), "「添加 HIF」可用")
        check(!PhotosPick.raf.available(hifOnly), "「添加 RAF」置灰")
        check(!PhotosPick.both.available(hifOnly), "「两个都加」置灰")

        print("\n═══ 4. 只有 JPG ═══")
        check(PhotosPick.jpg.available(jpgOnly) && PhotosPick.jpg.urls(jpgOnly) == [jpg],
              "「添加 JPG」可用且只有 JPG")
        check(!PhotosPick.both.available(jpgOnly), "「两个都加」置灰")

        print("\n═══ 5. 三个都在（很少见）═══")
        let all = PhotoPair(stem: "DSCF0005", folderName: "d", raf: raf, hif: hif, jpg: jpg)
        check(PhotosPick.both.urls(all) == [raf, hif], "「两个都加」只加 RAF+HIF，不含 JPG")
        check(PhotosPick.jpg.available(all), "「添加 JPG」也可见")

        print("\n" + String(repeating: "─", count: 52))
        print(failures == 0 ? "✅ 全部通过" : "❌ 有 \(failures) 项失败")
        exit(failures == 0 ? 0 : 1)
    }
}
