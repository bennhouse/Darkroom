import CoreGraphics
import Foundation

/// Lifts a product off a studio-white background (JuzaPhoto's product shots) with a colour key
/// built for that case, where a generic subject mask stumbles:
/// - the background is what is reachable from the borders through near-white pixels, so white
///   highlights inside the product (glass, chrome, labels) stay;
/// - along the edge, alpha comes from how much darker a pixel is than the background, relative to
///   the product around it, so a silver mount keeps its edge as well as a black barrel;
/// - edge pixels are un-mixed from the white (premultiplied colour minus the background share),
///   which removes the light halo on a dark plane.
/// Returns nil when the borders are not a uniform light background (then use another method).
public enum Cutout {
    public static func whiteBackground(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 16, h > 16 else { return nil }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Background colour: median of the border, which must be light and uniform.
        var border: [(Int, Int, Int)] = []
        for x in stride(from: 0, to: w, by: 2) { border.append(rgb(px, x, 0, w)); border.append(rgb(px, x, h - 1, w)) }
        for y in stride(from: 0, to: h, by: 2) { border.append(rgb(px, 0, y, w)); border.append(rgb(px, w - 1, y, w)) }
        func median(_ v: [Int]) -> Int { v.sorted()[v.count / 2] }
        let bg = (median(border.map(\.0)), median(border.map(\.1)), median(border.map(\.2)))
        guard min(bg.0, bg.1, bg.2) >= 225 else { return nil }
        let close = border.filter { abs($0.0 - bg.0) + abs($0.1 - bg.1) + abs($0.2 - bg.2) <= 36 }.count
        guard Double(close) / Double(border.count) >= 0.85 else { return nil }

        // Darkness against the background: the largest channel drop (a red badge counts too).
        let n = w * h
        var d = [UInt8](repeating: 0, count: n)
        for i in 0..<n {
            let r = bg.0 - Int(px[i * 4]), g = bg.1 - Int(px[i * 4 + 1]), b = bg.2 - Int(px[i * 4 + 2])
            d[i] = UInt8(clamping: max(0, r, g, b))
        }

        // Background: flood from the borders through pixels close to white (JPEG noise included).
        let fill: UInt8 = 16
        var isBG = [Bool](repeating: false, count: n)
        var queue: [Int] = []
        queue.reserveCapacity(n / 4)
        func seed(_ i: Int) { if !isBG[i] && d[i] <= fill { isBG[i] = true; queue.append(i) } }
        for x in 0..<w { seed(x); seed((h - 1) * w + x) }
        for y in 0..<h { seed(y * w); seed(y * w + w - 1) }
        var head = 0
        while head < queue.count {
            let i = queue[head]; head += 1
            let x = i % w, y = i / w
            if x > 0 { seed(i - 1) }
            if x < w - 1 { seed(i + 1) }
            if y > 0 { seed(i - w) }
            if y < h - 1 { seed(i + w) }
        }
        let bgCount = queue.count
        guard bgCount > n / 10, bgCount < n * 97 / 100 else { return nil }

        // Chrome and white parts at the edge are as light as the background, so the flood bites
        // notches into them. A closing of the product's silhouette (grow, then shrink, 4 px) fills
        // those notches back in; openings wider than that (a strap lug's ring) stay open.
        var solid = isBG.map { !$0 }
        solid = Self.erode(Self.dilate(solid, w, h, 4), w, h, 4)
        for i in 0..<n where solid[i] { isBG[i] = false }
        // Shape coverage: the silhouette softened over about 1 px. It gives an anti-aliased
        // edge where darkness cannot (a light rim against white), without stair steps.
        let shape = Self.boxBlur(Self.boxBlur(solid.map { $0 ? Float(1) : 0 }, w, h), w, h)

        // Distance (in pixels, up to 3) from the boundary between background and product.
        var dist = [UInt8](repeating: 255, count: n)
        var front: [Int] = []
        for i in 0..<n {
            let x = i % w, y = i / w
            let me = isBG[i]
            if (x > 0 && isBG[i - 1] != me) || (x < w - 1 && isBG[i + 1] != me)
                || (y > 0 && isBG[i - w] != me) || (y < h - 1 && isBG[i + w] != me) {
                dist[i] = 0; front.append(i)
            }
        }
        for step in 1...3 {
            var next: [Int] = []
            for i in front {
                let x = i % w, y = i / w
                for j in [x > 0 ? i - 1 : -1, x < w - 1 ? i + 1 : -1, y > 0 ? i - w : -1, y < h - 1 ? i + w : -1] where j >= 0 && dist[j] == 255 {
                    dist[j] = UInt8(step); next.append(j)
                }
            }
            front = next
        }

        // Alpha: 0 in the background, 1 inside, graded across the edge band.
        var alpha = [Float](repeating: 0, count: n)
        for i in 0..<n {
            if dist[i] > 3 { alpha[i] = isBG[i] ? 0 : 1; continue }
            // The product's own darkness nearby (5×5), so pale parts are not made see-through.
            let x = i % w, y = i / w
            var ref: UInt8 = 0
            for yy in max(0, y - 3)...min(h - 1, y + 3) {
                for xx in max(0, x - 3)...min(w - 1, x + 3) where !isBG[yy * w + xx] { ref = max(ref, d[yy * w + xx]) }
            }
            let r = Float(max(ref, 28))
            let v = Float(d[i])
            if isBG[i] {
                alpha[i] = v <= 5 ? 0 : min(1, (v - 5) / r)
            } else {
                alpha[i] = min(1, max(0, (v - 3) / r * 1.08))
            }
            alpha[i] = max(alpha[i], shape[i])
        }

        // Colour of the edge band: taken from the solid product just inside (the deeper pixels
        // of a 7×7 window), not from the pixel itself, which is still part white: un-mixing alone
        // leaves a pale 1–2 px line around the product on a dark plane. Thin parts with nothing
        // deeper nearby (a strap lug) fall back to un-mixing.
        var out = [UInt8](repeating: 0, count: n * 4)
        var minX = w, minY = h, maxX = -1, maxY = -1
        let bgf = (Float(bg.0), Float(bg.1), Float(bg.2))
        for i in 0..<n {
            let a = alpha[i]
            guard a > 0.004 else { continue }
            let ai = a * 255
            var c: (Float, Float, Float)
            if dist[i] <= 3 {
                let x = i % w, y = i / w
                let mine = isBG[i] ? -1 : Int(dist[i])
                var sum: (Float, Float, Float) = (0, 0, 0), count: Float = 0
                for yy in max(0, y - 3)...min(h - 1, y + 3) {
                    for xx in max(0, x - 3)...min(w - 1, x + 3) {
                        let j = yy * w + xx
                        guard !isBG[j], Int(dist[j]) > mine, dist[j] >= 2 else { continue }
                        sum.0 += Float(px[j * 4]); sum.1 += Float(px[j * 4 + 1]); sum.2 += Float(px[j * 4 + 2]); count += 1
                    }
                }
                if count > 0 {
                    c = (sum.0 / count, sum.1 / count, sum.2 / count)
                    // Keep the pixel's own colour where it is already darker than that (fine detail).
                    if !isBG[i] {
                        c = (min(c.0, Float(px[i * 4])), min(c.1, Float(px[i * 4 + 1])), min(c.2, Float(px[i * 4 + 2])))
                    }
                } else {
                    let k = 1 - a
                    c = (max(0, Float(px[i * 4]) - k * bgf.0) / max(a, 0.01), max(0, Float(px[i * 4 + 1]) - k * bgf.1) / max(a, 0.01),
                         max(0, Float(px[i * 4 + 2]) - k * bgf.2) / max(a, 0.01))
                }
            } else {
                c = (Float(px[i * 4]), Float(px[i * 4 + 1]), Float(px[i * 4 + 2]))
            }
            out[i * 4] = UInt8(clamping: Int(min(ai, c.0 * a).rounded()))
            out[i * 4 + 1] = UInt8(clamping: Int(min(ai, c.1 * a).rounded()))
            out[i * 4 + 2] = UInt8(clamping: Int(min(ai, c.2 * a).rounded()))
            out[i * 4 + 3] = UInt8(clamping: Int(ai.rounded()))
            if a > 0.05 {
                let x = i % w, y = i / w
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX > minX, maxY > minY else { return nil }
        guard let full = CGContext(data: &out, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage() else { return nil }
        let pad = 2
        let crop = CGRect(x: max(0, minX - pad), y: max(0, minY - pad),
                          width: min(w, maxX + pad + 1) - max(0, minX - pad), height: min(h, maxY + pad + 1) - max(0, minY - pad))
        return full.cropping(to: crop)
    }

    /// Square grow / shrink of a mask by `r` pixels (separable: rows, then columns).
    private static func dilate(_ m: [Bool], _ w: Int, _ h: Int, _ r: Int) -> [Bool] { morph(m, w, h, r, grow: true) }
    private static func erode(_ m: [Bool], _ w: Int, _ h: Int, _ r: Int) -> [Bool] { morph(m, w, h, r, grow: false) }

    private static func morph(_ m: [Bool], _ w: Int, _ h: Int, _ r: Int, grow: Bool) -> [Bool] {
        // Outside the image counts as background, so shrinking eats from the frame edge too.
        func pass(_ src: [Bool], horizontal: Bool) -> [Bool] {
            var dst = src
            let (outer, inner) = horizontal ? (h, w) : (w, h)
            for o in 0..<outer {
                // Running count of set pixels in the window.
                var count = 0
                func at(_ k: Int) -> Bool { horizontal ? src[o * w + k] : src[k * w + o] }
                for k in 0...min(r, inner - 1) where at(k) { count += 1 }
                for k in 0..<inner {
                    let lo = k - r, hi = k + r
                    let span = min(hi, inner - 1) - max(lo, 0) + 1
                    let full = 2 * r + 1
                    let v = grow ? count > 0 : (count == full && span == full)
                    if horizontal { dst[o * w + k] = v } else { dst[k * w + o] = v }
                    if lo >= 0, at(lo) { count -= 1 }
                    if hi + 1 < inner, at(hi + 1) { count += 1 }
                }
            }
            return dst
        }
        return pass(pass(m, horizontal: true), horizontal: false)
    }

    /// 3×3 box blur, edges clamped.
    private static func boxBlur(_ v: [Float], _ w: Int, _ h: Int) -> [Float] {
        var tmp = v, out = v
        for y in 0..<h {
            for x in 0..<w {
                let a = v[y * w + max(0, x - 1)], b = v[y * w + x], c = v[y * w + min(w - 1, x + 1)]
                tmp[y * w + x] = (a + b + c) / 3
            }
        }
        for y in 0..<h {
            for x in 0..<w {
                out[y * w + x] = (tmp[max(0, y - 1) * w + x] + tmp[y * w + x] + tmp[min(h - 1, y + 1) * w + x]) / 3
            }
        }
        return out
    }

    private static func rgb(_ px: [UInt8], _ x: Int, _ y: Int, _ w: Int) -> (Int, Int, Int) {
        let i = (y * w + x) * 4
        return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
    }
}
