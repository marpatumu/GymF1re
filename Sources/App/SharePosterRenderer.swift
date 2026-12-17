import CoreGraphics
import CoreText
import Foundation
import UIKit

/// Native CoreGraphics + CoreText port of the 训记 FIRE 3:4 share poster system (`posters.js`).
/// Design space is 1080 × 1440; default output is 1440 × 1920 lossless PNG (`scale = 1`).
enum SharePosterRenderer {
    static let exportWidth: Int = 1440
    static let exportHeight: Int = 1920
    static let designWidth: CGFloat = 1080
    static let designHeight: CGFloat = 1440

    private static let artCache = NSCache<NSString, UIImage>()

    static func loadArt(_ name: String) -> UIImage? {
        let key = name as NSString
        if let cached = artCache.object(forKey: key) { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let img = UIImage(contentsOfFile: url.path) else {
            return nil
        }
        artCache.setObject(img, forKey: key)
        return img
    }

    static func hasRequiredAssets(for style: SharePosterStyle) -> Bool {
        if loadArt(style.artAssetName) == nil { return false }
        if style == .atlas && loadArt("plates") == nil { return false }
        return true
    }

    static func renderImage(
        style: SharePosterStyle,
        record: SharePosterRecord,
        width: Int = exportWidth
    ) -> UIImage? {
        guard hasRequiredAssets(for: style) else { return nil }
        let outW = max(60, width)
        let outH = Int((Double(outW) * 4.0 / 3.0).rounded())

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: outW, height: outH), format: format)
        return renderer.image { rendererContext in
            let ctx = rendererContext.cgContext
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)
            ctx.interpolationQuality = .high
            ctx.scaleBy(x: CGFloat(outW) / designWidth, y: CGFloat(outH) / designHeight)

            let drawer = PosterCanvas(ctx: ctx, record: record)
            switch style {
            case .titan: drawer.drawTitan()
            case .noir: drawer.drawNoir()
            case .club: drawer.drawClub()
            case .summit: drawer.drawSummit()
            case .atlas: drawer.drawAtlas()
            case .dusk: drawer.drawDusk()
            }
        }
    }

    static func renderPNGData(
        style: SharePosterStyle,
        record: SharePosterRecord,
        width: Int = exportWidth
    ) -> (image: UIImage, pngData: Data)? {
        guard let image = renderImage(style: style, record: record, width: width),
              let data = image.pngData() else {
            return nil
        }
        return (image, data)
    }
}

// MARK: - Low-Level Canvas Matching `posters.js`

private struct PosterCanvas {
    let ctx: CGContext
    let record: SharePosterRecord

    private let w: CGFloat = 1080
    private let h: CGFloat = 1440
    private let fonts = SharePosterFontLibrary.shared

    enum Align {
        case left, center, right
    }

    struct LabelOptions {
        var align: Align = .left
        var track: CGFloat = 0
        var stroke: CGFloat = 0
        var slant: CGFloat = 0
        var stretch: CGFloat = 1
        var fixedWidth: CGFloat? = nil
        var maxWidth: CGFloat? = nil
        var rotateDeg: CGFloat = 0
        /// Minimum horizontal scale ratio before reducing height proportionally for extra-long names.
        var minAspectRatio: CGFloat? = nil
    }

    // MARK: Primitives

    private func state(_ body: () -> Void) {
        ctx.saveGState()
        body()
        ctx.restoreGState()
    }

    private func hex(_ value: String) -> UIColor {
        let clean = value.hasPrefix("#") ? String(value.dropFirst()) : value
        let chars = Array(clean)
        guard chars.count == 6 || chars.count == 8 else { return .black }
        func byte(_ i: Int) -> CGFloat {
            let sub = String(chars[i..<(i + 2)])
            return CGFloat(UInt8(sub, radix: 16) ?? 0) / 255.0
        }
        let r = byte(0), g = byte(2), b = byte(4)
        let a = chars.count == 8 ? byte(6) : 1.0
        return UIColor(red: r, green: g, blue: b, alpha: a)
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat, fill: UIColor, radius: CGFloat = 0) {
        let rect = CGRect(x: x, y: y, width: a, height: b).standardized
        ctx.setFillColor(fill.cgColor)
        if radius <= 0 {
            ctx.fill(rect)
        } else {
            let p = UIBezierPath(roundedRect: rect, cornerRadius: radius).cgPath
            ctx.addPath(p)
            ctx.fillPath()
        }
    }

    private func gradientBox(
        _ x: CGFloat,
        _ y: CGFloat,
        _ a: CGFloat,
        _ b: CGFloat,
        from p1: CGPoint,
        to p2: CGPoint,
        stops: [(CGFloat, String)]
    ) {
        let rect = CGRect(x: x, y: y, width: a, height: b).standardized
        let colors = stops.map { hex($0.1).cgColor } as CFArray
        let locations = stops.map { $0.0 }
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors,
            locations: locations
        ) else { return }
        state {
            ctx.clip(to: rect)
            ctx.drawLinearGradient(gradient, start: p1, end: p2, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    private func strokePath(_ path: CGPath, color: UIColor, width: CGFloat, cap: CGLineCap = .butt, join: CGLineJoin = .miter) {
        state {
            ctx.setLineCap(cap)
            ctx.setLineJoin(join)
            ctx.setLineWidth(width)
            ctx.setStrokeColor(color.cgColor)
            ctx.addPath(path)
            ctx.strokePath()
        }
    }

    private func fillPath(_ path: CGPath, color: UIColor) {
        ctx.setFillColor(color.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, fill: UIColor) {
        ctx.setFillColor(fill.cgColor)
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, color: UIColor, weight: CGFloat = 1, dash: [CGFloat] = []) {
        state {
            if !dash.isEmpty {
                ctx.setLineDash(phase: 0, lengths: dash)
            }
            ctx.setLineWidth(weight)
            ctx.setStrokeColor(color.cgColor)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x1, y: y1))
            ctx.addLine(to: CGPoint(x: x2, y: y2))
            ctx.strokePath()
        }
    }

    private func art(_ name: String, x: CGFloat = 0, y: CGFloat = 0, a: CGFloat = 1080, b: CGFloat = 1440) {
        guard let image = SharePosterRenderer.loadArt(name) else { return }
        image.draw(in: CGRect(x: x, y: y, width: a, height: b))
    }

    private func artCropped(_ name: String, src: CGRect, dst: CGRect) {
        guard let image = SharePosterRenderer.loadArt(name),
              let cg = image.cgImage,
              let cropped = cg.cropping(to: src) else { return }
        UIImage(cgImage: cropped).draw(in: dst)
    }

    private func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, color: UIColor, points n: Int = 5, rot: CGFloat = -.pi / 2, r2: CGFloat? = nil) {
        let innerR = r2 ?? (r * 0.45)
        let p = CGMutablePath()
        for j in 0..<(2 * n) {
            let a = rot + CGFloat(j) * .pi / CGFloat(n)
            let k = (j % 2 == 1) ? innerR : r
            let pt = CGPoint(x: x + k * cos(a), y: y + k * sin(a))
            if j == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        fillPath(p, color: color)
    }

    private func pad(_ n: Int) -> String {
        String(format: "%02d", n)
    }

    private func isASCIILetter(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
    }

    private func typographicWidth(_ string: String, font: CTFont) -> CGFloat {
        let attr = NSAttributedString(string: string, attributes: [
            kCTFontAttributeName as NSAttributedString.Key: font
        ])
        let ctLine = CTLineCreateWithAttributedString(attr)
        return CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil))
    }

    /// Faithful port of `posters.js` `label(s, x, y, H, col, font, opt)` using exact visible glyph bounds.
    @discardableResult
    private func label(
        _ text: String,
        x: CGFloat,
        y: CGFloat,
        height H: CGFloat,
        color: UIColor,
        font fontID: SharePosterFontID = .hanB,
        opt: LabelOptions = LabelOptions()
    ) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let em = SharePosterFontLibrary.measureEm
        let chars = Array(text)
        let track = opt.track * em

        struct GlyphPlacement {
            let path: CGPath?
            let offsetX: CGFloat
        }

        var pen: CGFloat = 0
        var begin: CGFloat = 1e6
        var end: CGFloat = -1e6
        var cap: CGFloat = -1e6
        var down: CGFloat = -1e6
        var placements: [GlyphPlacement] = []
        placements.reserveCapacity(chars.count)

        var prevChar: Character?
        var prevFont: CTFont?

        for (i, ch) in chars.enumerated() {
            guard let resolved = fonts.resolveGlyph(for: ch, fontID: fontID) else {
                prevChar = ch
                prevFont = nil
                continue
            }
            let f = resolved.font
            var glyph = resolved.glyph
            var advance = CGSize.zero
            CTFontGetAdvancesForGlyphs(f, .horizontal, &glyph, &advance, 1)

            if i > 0 {
                if let prev = prevChar, let pf = prevFont, CFEqual(pf, f),
                   isASCIILetter(prev), isASCIILetter(ch) {
                    let pairW = typographicWidth(String([prev, ch]), font: f)
                    let prevW = typographicWidth(String(prev), font: f)
                    let curW = typographicWidth(String(ch), font: f)
                    pen += pairW - prevW - curW
                }
                pen += track
            }

            let gPath = CTFontCreatePathForGlyph(f, glyph, nil)
            let isVisible = !ch.isWhitespace
            if isVisible, let gPath {
                let bbox = gPath.boundingBoxOfPath
                if !bbox.isNull && !bbox.isEmpty {
                    begin = min(begin, pen + bbox.minX)
                    end = max(end, pen + bbox.maxX)
                    cap = max(cap, bbox.maxY)
                    down = max(down, -bbox.minY)
                }
            }

            placements.append(GlyphPlacement(path: isVisible ? gPath : nil, offsetX: pen))
            pen += advance.width
            prevChar = ch
            prevFont = f
        }

        guard begin < end, cap + down > 0 else { return 0 }
        let gh = cap + down
        let gw = end - begin
        let slant = opt.slant

        var effH = H
        var yAdjust: CGFloat = 0
        let syInitial = H / max(gh, 1)
        let naturalW = gw * syInitial * opt.stretch
        var targetW: CGFloat

        if let fixed = opt.fixedWidth {
            targetW = fixed
        } else if let maxW = opt.maxWidth, naturalW > maxW {
            if let minRatio = opt.minAspectRatio, (maxW / naturalW) < minRatio {
                // Keep long exercise names crisp instead of over-squishing horizontally
                let hScale = max(0.62, maxW / (naturalW * minRatio))
                effH = H * hScale
                yAdjust = (H - effH) * 0.5
                targetW = min(maxW, gw * (effH / max(gh, 1)) * opt.stretch * minRatio)
            } else {
                targetW = maxW
            }
        } else {
            targetW = naturalW
        }

        let sy = effH / max(gh, 1)
        let sx = targetW / max(1, gw)
        let result = targetW + slant * effH

        let alignOffset: CGFloat = switch opt.align {
        case .left: 0
        case .center: result / 2.0
        case .right: result
        }

        let combined = CGMutablePath()
        for item in placements {
            guard let gPath = item.path else { continue }
            let t = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: item.offsetX - begin, ty: cap)
            combined.addPath(gPath, transform: t)
        }

        state {
            ctx.translateBy(x: x - alignOffset, y: y + yAdjust)
            if opt.rotateDeg != 0 {
                ctx.rotate(by: opt.rotateDeg * .pi / 180.0)
            }
            ctx.concatenate(CGAffineTransform(a: sx, b: 0, c: -slant * sy, d: sy, tx: slant * effH, ty: 0))

            if opt.stroke > 0 {
                ctx.setLineJoin(.round)
                ctx.setLineWidth(opt.stroke / sy)
                ctx.setStrokeColor(color.cgColor)
                ctx.addPath(combined)
                ctx.strokePath()
            }
            ctx.setFillColor(color.cgColor)
            ctx.addPath(combined)
            ctx.fillPath()
        }

        return result
    }

    /// Faithful port of `posters.js` `vtype(s, x, y, H, gap, color, font)`.
    private func vtype(_ text: String, x: CGFloat, y: CGFloat, height H: CGFloat, gap: CGFloat, color: UIColor, font fontID: SharePosterFontID = .song) {
        let scale = H / 186.0
        for (i, ch) in Array(text).enumerated() {
            guard let resolved = fonts.resolveGlyph(for: ch, fontID: fontID),
                  let gPath = CTFontCreatePathForGlyph(resolved.font, resolved.glyph, nil) else {
                continue
            }
            let bbox = gPath.boundingBoxOfPath
            guard !bbox.isNull && !bbox.isEmpty else { continue }
            let tx = -(bbox.minX + bbox.maxX) * 0.5
            let ty = (bbox.maxY + bbox.minY) * 0.5
            state {
                ctx.translateBy(x: x, y: y + CGFloat(i) * (H + gap) + H * 0.5)
                ctx.scaleBy(x: scale, y: scale)
                var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: tx, ty: ty)
                if let centered = gPath.copy(using: &flip) {
                    ctx.setFillColor(color.cgColor)
                    ctx.addPath(centered)
                    ctx.fillPath()
                }
            }
        }
    }

    /// 训记 FIRE brand mark matching `posters.js` `symbol()` & `brand()`.
    private func symbol(x: CGFloat, y: CGFloat, height: CGFloat, color: UIColor) {
        state {
            ctx.translateBy(x: x, y: y)
            let sc = height / 34.0
            ctx.scaleBy(x: sc, y: sc)
            let p = CGMutablePath()
            // M0 25 10 3H22L12 25Z
            p.move(to: CGPoint(x: 0, y: 25))
            p.addLine(to: CGPoint(x: 10, y: 3))
            p.addLine(to: CGPoint(x: 22, y: 3))
            p.addLine(to: CGPoint(x: 12, y: 25))
            p.closeSubpath()
            // M12 34 27 0H39L24 34Z
            p.move(to: CGPoint(x: 12, y: 34))
            p.addLine(to: CGPoint(x: 27, y: 0))
            p.addLine(to: CGPoint(x: 39, y: 0))
            p.addLine(to: CGPoint(x: 24, y: 34))
            p.closeSubpath()
            // M30 25 35 14H47L42 25Z
            p.move(to: CGPoint(x: 30, y: 25))
            p.addLine(to: CGPoint(x: 35, y: 14))
            p.addLine(to: CGPoint(x: 47, y: 14))
            p.addLine(to: CGPoint(x: 42, y: 25))
            p.closeSubpath()
            fillPath(p, color: color)
        }
    }

    private func brand(x: CGFloat, y: CGFloat, height: CGFloat, color: UIColor, accent: UIColor? = nil, align: Align = .left) {
        let acc = accent ?? color
        state {
            let sc = height / 34.0
            let dx: CGFloat = switch align {
            case .left: 0
            case .center: 99.5 * sc
            case .right: 199.0 * sc
            }
            ctx.translateBy(x: x - dx, y: y)
            ctx.scaleBy(x: sc, y: sc)
            symbol(x: 0, y: 0, height: 34, color: acc)
            label("训记", x: 56, y: 2.1, height: 29, color: color, font: .hanB, opt: LabelOptions(track: -0.001, stroke: 1.25, fixedWidth: 61))
            label("FIRE", x: 122.8, y: 4.4, height: 24.3, color: color, font: .interI, opt: LabelOptions(track: -0.019, stroke: 1.4, fixedWidth: 76.2))
        }
    }

    private func setsLabel(_ count: Int, x: CGFloat, y: CGFloat, size: CGFloat, color: UIColor, font: SharePosterFontID = .hanB, maxWidth: CGFloat? = nil) {
        label("\(count) 组", x: x, y: y, height: size, color: color, font: font, opt: LabelOptions(align: .right, track: 0.01, maxWidth: maxWidth))
    }

    // MARK: - 01 · 液钛 (titan)

    func drawTitan() {
        let black = hex("#101113")
        let orange = hex("#ff5100")
        art("titan")
        brand(x: 62, y: 55, height: 36, color: black, accent: orange)
        label(record.dateDot, x: 1018, y: 61, height: 25, color: black, font: .mono, opt: LabelOptions(align: .right, track: 0.015, stroke: 0.65))
        line(62, 119, 1018, 119, color: black, weight: 2.6)
        label(record.title, x: 60, y: 155, height: 133, color: black, font: .hanB, opt: LabelOptions(track: -0.001, stroke: 4.4, slant: 0.12, maxWidth: 490))

        func metric(_ x: CGFloat, _ num: String, _ title: String) {
            label(num, x: x, y: 157, height: 78, color: black, font: .space, opt: LabelOptions(align: .center, track: -0.008, stroke: 2.2, maxWidth: 166))
            label(title, x: x, y: 255, height: 28, color: black, font: .hanB, opt: LabelOptions(align: .center, track: 0.075))
        }
        metric(708, pad(record.totalExercises), "动作数")
        metric(941, pad(record.totalSets), "总组数")
        line(852, 155, 797, 281, color: orange, weight: 8)

        let items = record.visibleExercises(maxRows: 8)
        let metrics = SharePosterLayout.titanRows(visibleCount: items.count)
        let sc = CGFloat(metrics.scale)
        let gap = CGFloat(metrics.gap)
        let idxH = 21 * sc
        let nameH = 36 * sc
        let setsH = 34 * sc

        let slashPath = CGMutablePath()
        slashPath.move(to: CGPoint(x: -13, y: 15))
        slashPath.addLine(to: CGPoint(x: -2, y: -15))
        slashPath.addLine(to: CGPoint(x: 10, y: -15))
        slashPath.addLine(to: CGPoint(x: -1, y: 15))
        slashPath.closeSubpath()

        for (i, ex) in items.enumerated() {
            let y = CGFloat(metrics.rowY(index: i, count: items.count))
            line(62, y - gap / 2.0, 1018, y - gap / 2.0, color: i > 0 ? hex("#17181946") : hex("#131416"), weight: i > 0 ? 1.5 : 3)
            label(ex.isSummary ? "··" : pad(i + 1), x: 62, y: y - idxH * 0.476, height: idxH, color: hex("#5c5d60"), font: .mono, opt: LabelOptions(stroke: 0.6 * sc))
            label(ex.name, x: 150, y: y - nameH * 0.5, height: nameH, color: black, font: .hanB, opt: LabelOptions(track: 0.015, maxWidth: 498, minAspectRatio: 0.84))

            if !ex.isSummary {
                let n = ex.sets
                let step = min(19.0, 192.0 / CGFloat(max(n - 1, 1)))
                let barScaleX = min(1.0, 10.0 / CGFloat(max(n, 1)))
                for j in 0..<n {
                    let bx = 869 - CGFloat(n - 1 - j) * step
                    state {
                        ctx.translateBy(x: bx, y: y)
                        ctx.scaleBy(x: barScaleX, y: sc)
                        fillPath(slashPath, color: orange)
                    }
                }
            }
            setsLabel(ex.sets, x: 1018, y: y - setsH * 0.5, size: setsH, color: black, font: .hanB, maxWidth: 118)
        }
    }

    // MARK: - 02 · 暗房 (noir)

    func drawNoir() {
        let ivory = hex("#faf9f4")
        let red = hex("#ff4228")
        art("noir")
        gradientBox(
            0, 842, 1080, 598,
            from: CGPoint(x: 0, y: 842),
            to: CGPoint(x: 0, y: 1440),
            stops: [(0, "#00000000"), (0.42, "#00000099"), (1, "#000000ba")]
        )
        brand(x: 52, y: 48, height: 34, color: ivory)
        label("\(record.weekdayEnglish)  /  \(record.dateDot)", x: 1026, y: 51, height: 25, color: ivory, font: .barlowI, opt: LabelOptions(align: .right, track: 0.047))
        label(record.noirMasthead, x: 53, y: 119, height: 222, color: red, font: .oswald, opt: LabelOptions(track: -0.018, stroke: 3.5, fixedWidth: 975))
        label(record.title, x: 54, y: 1025, height: 99, color: ivory, font: .hanB, opt: LabelOptions(track: -0.008, stroke: 3, slant: 0.11, maxWidth: 404))

        func stat(_ x: CGFloat, _ num: String, _ word: String) {
            label(num, x: x, y: 1209, height: 113, color: red, font: .barlowI, opt: LabelOptions(track: 0.017, stroke: 1.5, maxWidth: 177))
            label(word, x: x + 3, y: 1345, height: 26, color: ivory, font: .hanB, opt: LabelOptions(track: 0.04))
        }
        stat(52, pad(record.totalExercises), "动作数")
        stat(272, pad(record.totalSets), "总组数")

        let items = record.visibleExercises(maxRows: 8)
        let metrics = SharePosterLayout.noirRows(visibleCount: items.count)
        let sc = CGFloat(metrics.scale)
        let gap = CGFloat(metrics.gap)
        let rowH = 34 * sc
        let left: CGFloat = 494

        for (i, ex) in items.enumerated() {
            let y = CGFloat(metrics.rowY(index: i, count: items.count))
            let ruleOffset = items.count <= 4 ? 44.0 : (gap / 2.0)
            line(left, y - ruleOffset, 1026, y - ruleOffset, color: i > 0 ? hex("#ffffff55") : ivory, weight: i > 0 ? 1.5 : 2.3)
            label(ex.name, x: left, y: y - rowH * 0.5, height: rowH, color: ivory, font: .hanB, opt: LabelOptions(maxWidth: 395, minAspectRatio: 0.84))
            setsLabel(ex.sets, x: 1026, y: y - rowH * 0.5, size: rowH, color: ivory, font: .hanB, maxWidth: 118)
        }
        let bottomY = CGFloat(metrics.centerY) + gap * CGFloat(items.count) / 2.0
        line(left, bottomY, 1026, bottomY, color: ivory, weight: 2)
    }

    // MARK: - 03 · 火苗社 (club)

    func drawClub() {
        let paper = hex("#fef4df")
        let ink = hex("#08199d")
        box(0, 0, w, h, fill: paper)
        brand(x: 62, y: 53, height: 35, color: ink)
        label(record.dateDot, x: 1017, y: 57, height: 26, color: ink, font: .dmi, opt: LabelOptions(align: .right, track: 0.03, stroke: 0.45))
        for j in -1...1 {
            star(540 + 47 * CGFloat(j), 71, 20 - CGFloat(abs(j)) * 6, color: ink)
        }
        let aw: CGFloat = 848
        art("club", x: 540 - aw / 2, y: 132, a: aw, b: aw * 1122.0 / 1402.0)

        let bandY: CGFloat = 935
        line(69, 860, 1011, 860, color: ink, weight: 4)
        line(69, 1010, 1011, 1010, color: ink, weight: 4)
        label(record.title, x: 540, y: bandY - 43, height: 86, color: ink, font: .hanB, opt: LabelOptions(align: .center, track: 0.01, stroke: 3, slant: 0.1, maxWidth: 330))

        func metric(_ x: CGFloat, _ num: Int, _ unit: String, maxNumW: CGFloat = 113) {
            let len = label("\(num)", x: x, y: bandY - 32, height: 64, color: ink, font: .dmi, opt: LabelOptions(track: -0.01, stroke: 1.5, maxWidth: maxNumW))
            label(unit, x: x + len + 17, y: bandY - 13, height: 37, color: ink, font: .hanB, opt: LabelOptions(track: 0.005, stroke: 0.4, slant: 0.085))
        }
        metric(84, record.totalExercises, "个动作")
        let totalX: CGFloat = record.totalSets < 10 ? 880 : (record.totalSets < 100 ? 840 : 804)
        metric(totalX, record.totalSets, "组", maxNumW: record.totalSets >= 100 ? 132 : 113)
        for sx in [CGFloat(330), CGFloat(750)] {
            star(sx, bandY, 17, color: ink, points: 4, rot: -.pi / 2, r2: 6)
        }

        let boxPath = CGMutablePath()
        // M 15 -13 C 3 -15 -13 -16 -17 -13 Q-20 1 -17 16 Q 0 18 17 15 Q 18 9 17 1
        boxPath.move(to: CGPoint(x: 15, y: -13))
        boxPath.addCurve(to: CGPoint(x: -17, y: -13), control1: CGPoint(x: 3, y: -15), control2: CGPoint(x: -13, y: -16))
        boxPath.addQuadCurve(to: CGPoint(x: -17, y: 16), control: CGPoint(x: -20, y: 1))
        boxPath.addQuadCurve(to: CGPoint(x: 17, y: 15), control: CGPoint(x: 0, y: 18))
        boxPath.addQuadCurve(to: CGPoint(x: 17, y: 1), control: CGPoint(x: 18, y: 9))

        let checkPath = CGMutablePath()
        // M -8 -2 Q -5 2 0 7 Q 11 -9 23 -20
        checkPath.move(to: CGPoint(x: -8, y: -2))
        checkPath.addQuadCurve(to: CGPoint(x: 0, y: 7), control: CGPoint(x: -5, y: 2))
        checkPath.addQuadCurve(to: CGPoint(x: 23, y: -20), control: CGPoint(x: 11, y: -9))

        let items = record.visibleExercises(maxRows: 8)
        let metrics = SharePosterLayout.clubRows(visibleCount: items.count)
        let sc = CGFloat(metrics.scale)
        let nameH = 36 * sc
        let numH = 48 * sc
        let unitH = 32 * sc

        for (i, ex) in items.enumerated() {
            let y = CGFloat(metrics.rowY(index: i, count: items.count))
            let x: CGFloat = 93
            state {
                ctx.translateBy(x: x, y: y)
                ctx.rotate(by: (i % 2 == 1) ? 0.032 : -0.042)
                ctx.scaleBy(x: sc, y: sc)
                strokePath(boxPath, color: ink, width: 4, cap: .round, join: .round)
                strokePath(checkPath, color: ink, width: 5.7, cap: .round, join: .round)
            }
            let wd = label(ex.name, x: 155, y: y - nameH * 0.5, height: nameH, color: ink, font: .hanB, opt: LabelOptions(track: 0.025, maxWidth: 620, minAspectRatio: 0.84))
            let leaderStart = 155 + wd + 29
            if leaderStart < 857 {
                line(leaderStart, y + 7 * sc, 869, y + 7 * sc, color: ink, weight: 2.5, dash: [4, 10])
            }
            label("\(ex.sets)", x: 962, y: y - numH * 0.52, height: numH, color: ink, font: .caveat, opt: LabelOptions(align: .right, stroke: 0.9 * sc, maxWidth: 71))
            label("组", x: 1010, y: y - unitH * 0.5, height: unitH, color: ink, font: .hanB, opt: LabelOptions(align: .right))
        }
        line(69, 1391, 1011, 1391, color: ink, weight: 4)
    }

    // MARK: - 04 · 远山 (summit)

    func drawSummit() {
        art("summit")
        let ink = hex("#242126")
        let milk = hex("#faebd0")
        let vermilion = hex("#b63218")

        let titleChars = Array(record.title)
        let titleCount = max(1, titleChars.count)
        let cap = min(131.0, (458.0 - CGFloat(titleCount - 1) * 25.0) / CGFloat(titleCount))
        vtype(record.title, x: 241, y: 113, height: cap, gap: 24, color: ink, font: .songB)

        let cnDate = record.chineseDate
        vtype(cnDate, x: 103, y: 123, height: 24, gap: 7.5, color: ink, font: .song)
        let sy = 124.0 + CGFloat(cnDate.count) * 31.5 + 11.0
        state {
            ctx.translateBy(x: 102, y: sy + 40)
            ctx.rotate(by: -0.036)
            box(-21, -39, 42, 78, fill: vermilion, radius: 5)
            let border = UIBezierPath(roundedRect: CGRect(x: -24.7, y: -42.7, width: 49.4, height: 85.4), cornerRadius: 6).cgPath
            strokePath(border, color: vermilion, width: 2)
            vtype("完成", x: 0, y: -33, height: 30, gap: 5.5, color: hex("#ffddaf"), font: .songB)
        }

        let meta = "\(SharePosterRecord.cnCount(record.totalExercises))个动作　·　\(SharePosterRecord.cnCount(record.totalSets))组"
        label(meta, x: 541, y: 1159, height: 32, color: milk, font: .songB, opt: LabelOptions(align: .center, track: 0.084, maxWidth: 438))
        line(74, 1175, 298, 1175, color: milk, weight: 1.4)
        line(782, 1175, 1006, 1175, color: milk, weight: 1.4)

        let items = record.visibleExercises(maxRows: 8)
        let grid = SharePosterLayout.summitGrid(visibleCount: items.count)
        let sc = CGFloat(grid.scale)
        let nameH = 33 * sc
        let setsH = 30 * sc

        for (i, ex) in items.enumerated() {
            let pos = grid.cellPosition(index: i, count: items.count)
            let x = 75.0 + 501.0 * CGFloat(pos.col)
            let y = CGFloat(pos.y)
            label(ex.name, x: x, y: y - nameH * 0.5, height: nameH, color: milk, font: .songB, opt: LabelOptions(track: 0.02, maxWidth: 322, minAspectRatio: 0.84))
            setsLabel(ex.sets, x: x + 430, y: y - setsH * 0.5, size: setsH, color: milk, font: .song, maxWidth: 96)
        }

        brand(x: 540, y: 1377, height: 29, color: milk, accent: milk, align: .center)
    }

    // MARK: - 05 · 肌理 (atlas)

    func drawAtlas() {
        let ink = hex("#25201d")
        let red = hex("#b72f1c")
        let paperHex = "#f7ede0"
        let paper = hex(paperHex)
        let paperClear = "#f7ede000"
        let taupe = hex("#79695c")

        let focus = record.atlasFocus
        box(0, 0, w, h, fill: paper)

        let panelIndex: Int? = switch focus {
        case .chest: 0
        case .back: 1
        case .legs: 2
        case .arms: 3
        case .shoulder, .other: nil
        }

        if let panel = panelIndex, let plates = SharePosterRenderer.loadArt("plates"), let cg = plates.cgImage {
            let pw = CGFloat(cg.width) / 2.0
            let ph = CGFloat(cg.height) / 2.0
            let col = CGFloat(panel % 2)
            let row = CGFloat(panel / 2)
            let src = CGRect(x: pw * col + 3, y: ph * row + 3, width: pw - 6, height: ph - 6)
            let dst: CGRect = switch focus {
            case .legs: CGRect(x: 78, y: 82, width: 924, height: 616)
            case .arms: CGRect(x: 114, y: 99, width: 852, height: 568)
            default: CGRect(x: 0, y: 0, width: 1080, height: 720)
            }
            artCropped("plates", src: src, dst: dst)
            if dst.minY > 0 {
                let x = dst.minX, y = dst.minY, a = dst.width, b = dst.height
                gradientBox(x - 2, y - 2, 100, b + 4, from: CGPoint(x: x, y: y), to: CGPoint(x: x + 96, y: y), stops: [(0, paperHex), (1, paperClear)])
                gradientBox(x + a - 98, y - 2, 100, b + 4, from: CGPoint(x: x + a - 96, y: y), to: CGPoint(x: x + a, y: y), stops: [(0, paperClear), (1, paperHex)])
                gradientBox(x - 2, y - 3, a + 4, 38, from: CGPoint(x: x, y: y), to: CGPoint(x: x, y: y + 35), stops: [(0, paperHex), (1, paperClear)])
                gradientBox(x - 2, y + b - 86, a + 4, 90, from: CGPoint(x: x, y: y + b - 86), to: CGPoint(x: x, y: y + b - 2), stops: [(0, paperClear), (1, paperHex)])
            } else {
                gradientBox(0, 540, 1080, 183, from: CGPoint(x: 0, y: 540), to: CGPoint(x: 0, y: 690), stops: [(0, paperClear), (1, paperHex)])
            }
        } else if focus == .shoulder {
            art("atlas", x: 0, y: 0, a: 1080, b: 720)
            gradientBox(0, 545, 1080, 178, from: CGPoint(x: 0, y: 545), to: CGPoint(x: 0, y: 718), stops: [(0, paperClear), (0.4, "#f7ede07a"), (1, paperHex)])
        } else {
            // Multi-part or general workout: combo illustration
            artCropped("plates", src: CGRect(x: 103, y: 0, width: 1330, height: 1024), dst: CGRect(x: 158, y: 112, width: 764, height: 556))
            let edges: [(CGFloat, CGFloat, CGFloat, CGFloat, CGPoint, CGPoint)] = [
                (156, 110, 78, 560, CGPoint(x: 156, y: 110), CGPoint(x: 234, y: 110)),
                (924, 111, -78, 560, CGPoint(x: 924, y: 111), CGPoint(x: 846, y: 111)),
                (156, 110, 768, 47, CGPoint(x: 156, y: 110), CGPoint(x: 156, y: 157)),
                (156, 670, 768, -50, CGPoint(x: 156, y: 670), CGPoint(x: 156, y: 620)),
            ]
            for e in edges {
                gradientBox(e.0, e.1, e.2, e.3, from: e.4, to: e.5, stops: [(0, paperHex), (1, paperClear)])
            }
        }

        brand(x: 54, y: 52, height: 32, color: ink, accent: red)
        label(record.dateDot, x: 1024, y: 55, height: 23, color: ink, font: .mono, opt: LabelOptions(align: .right, track: 0.016, stroke: 0.6))

        if focus == .shoulder {
            state {
                ctx.translateBy(x: 938, y: 115)
                ctx.rotate(by: -0.114)
                label("Deltoid", x: 0, y: 0, height: 42, color: red, font: .caveat, opt: LabelOptions(align: .center, maxWidth: 199))
            }
            let arrow = CGMutablePath()
            // M960 165 Q998 206 953 252 M951 225 Q955 241 949 256 Q959 248 974 245
            arrow.move(to: CGPoint(x: 960, y: 165))
            arrow.addQuadCurve(to: CGPoint(x: 953, y: 252), control: CGPoint(x: 998, y: 206))
            arrow.move(to: CGPoint(x: 951, y: 225))
            arrow.addQuadCurve(to: CGPoint(x: 949, y: 256), control: CGPoint(x: 955, y: 241))
            arrow.addQuadCurve(to: CGPoint(x: 974, y: 245), control: CGPoint(x: 959, y: 248))
            strokePath(arrow, color: red, width: 3.5, cap: .round, join: .round)
        }

        label(record.title, x: 58, y: 704, height: 115, color: ink, font: .songB, opt: LabelOptions(track: 0.025, maxWidth: 449))
        state {
            ctx.translateBy(x: 73, y: 843)
            ctx.rotate(by: -0.058)
            label(record.english, x: 0, y: 0, height: 58, color: red, font: .caveat, opt: LabelOptions(track: 0.001, maxWidth: 407))
        }

        func metric(_ x: CGFloat, _ num: Int, _ caption: String) {
            label("\(num)", x: x, y: 734, height: 94, color: ink, font: .bodoni, opt: LabelOptions(align: .center, track: -0.012, stroke: 0.67, maxWidth: 166))
            label(caption, x: x, y: 856, height: 28, color: ink, font: .hanB, opt: LabelOptions(align: .center, track: 0.09))
        }
        metric(699, record.totalExercises, "动作数")
        metric(937, record.totalSets, "总组数")
        line(818, 749, 818, 890, color: hex("#bfae9e"), weight: 1.7)

        let start: CGFloat = 949
        let end: CGFloat = 1376
        line(56, start, 1024, start, color: ink, weight: 2.8)

        let items = record.visibleExercises(maxRows: 8)
        let metrics = SharePosterLayout.atlasRows(visibleCount: items.count)
        let gh = CGFloat(metrics.gap)
        let sc = CGFloat(metrics.scale)
        let idxH = 26 * sc
        let nameH = 39 * sc
        let setsH = 34 * sc

        for (i, ex) in items.enumerated() {
            let y = CGFloat(metrics.rowY(index: i, count: items.count))
            label(ex.isSummary ? "··" : pad(i + 1), x: 59, y: y - idxH * 0.5, height: idxH, color: taupe, font: .bodoniI, opt: LabelOptions(track: 0.025, stroke: 0.5 * sc))
            label(ex.name, x: 151, y: y - nameH * 0.5, height: nameH, color: ink, font: .hanB, opt: LabelOptions(track: 0.02, maxWidth: 490, minAspectRatio: 0.84))
            if !ex.isSummary {
                let dotGap = min(32.0 * sc, 165.0 / CGFloat(max(1, ex.sets - 1)))
                let r = min(8.9 * sc, dotGap * 0.31)
                for m in 0..<ex.sets {
                    circle(855 - CGFloat(m) * dotGap, y, r, fill: red)
                }
            }
            setsLabel(ex.sets, x: 1023, y: y - setsH * 0.5, size: setsH, color: ink, font: .songB, maxWidth: 132)
            if i < items.count - 1 {
                line(56, y + gh / 2.0, 1024, y + gh / 2.0, color: hex("#beae9c"), weight: 1.5)
            }
        }
        line(56, end, 1024, end, color: ink, weight: 2.8)
    }

    // MARK: - 06 · 晚风 (dusk)

    func drawDusk() {
        let milk = hex("#fff6e3")
        let sun = hex("#ffbd80")
        art("dusk")
        gradientBox(
            0, 1008, 1080, 432,
            from: CGPoint(x: 0, y: 1008),
            to: CGPoint(x: 0, y: 1440),
            stops: [(0, "#080e2300"), (0.4, "#050d2494"), (1, "#09122a84")]
        )
        label("\(record.dateDot)   \(record.weekdayEnglish)", x: 68, y: 67, height: 24, color: milk, font: .mono, opt: LabelOptions(track: 0.024, stroke: 0.65))

        if let letteringName = record.duskLetteringAssetName,
           SharePosterRenderer.loadArt(letteringName) != nil {
            art(letteringName, x: 48, y: 107, a: 481, b: 234)
        } else {
            label(record.title, x: 65, y: 137, height: 122, color: milk, font: .songB, opt: LabelOptions(track: 0.067, maxWidth: 460))
            let brush = CGMutablePath()
            // M70 300 C140 295 266 296 336 282 L304 295 Q381 279 428 286
            brush.move(to: CGPoint(x: 70, y: 300))
            brush.addCurve(to: CGPoint(x: 336, y: 282), control1: CGPoint(x: 140, y: 295), control2: CGPoint(x: 266, y: 296))
            brush.addLine(to: CGPoint(x: 304, y: 295))
            brush.addQuadCurve(to: CGPoint(x: 428, y: 286), control: CGPoint(x: 381, y: 279))
            strokePath(brush, color: milk, width: 4.2, cap: .round)
        }

        label("\(record.totalExercises) 个动作   ·   \(record.totalSets) 组", x: 68, y: 360, height: 34, color: milk, font: .hanB, opt: LabelOptions(track: 0.03))

        if record.showDetails {
            let items = record.visibleExercises(maxRows: 8)
            let grid = SharePosterLayout.duskGrid(visibleCount: items.count)
            let sc = CGFloat(grid.scale)
            let nameH = 35 * sc
            let setsH = 33 * sc
            let dotR = 5.3 * sc

            for (i, ex) in items.enumerated() {
                let pos = grid.cellPosition(index: i, count: items.count)
                let x = 59.0 + 515.0 * CGFloat(pos.col)
                let y = CGFloat(pos.y)
                circle(x + 5, y + 1, dotR, fill: sun)
                label(ex.name, x: x + 29, y: y - nameH * 0.5, height: nameH, color: milk, font: .hanB, opt: LabelOptions(track: 0.022, maxWidth: 314, minAspectRatio: 0.84))
                setsLabel(ex.sets, x: x + 445, y: y - setsH * 0.5, size: setsH, color: sun, font: .hanB, maxWidth: 96)
            }
        }

        brand(x: 540, y: 1357, height: 33, color: milk, accent: milk, align: .center)
        line(59, 1374, 390, 1374, color: hex("#fff8ed75"), weight: 1.4)
        line(690, 1374, 1021, 1374, color: hex("#fff8ed75"), weight: 1.4)
    }
}
