import AppKit
import CoreImage
import CryptoKit
import SwiftUI
import DarkroomCore
import Vision

/// Remote pictures, cached on disk. Product photos from JuzaPhoto sit on white: `cutout` lifts the
/// product off its background with Vision (on the Mac, once per photo, cached as PNG), so cameras
/// and lenses stand on the matte planes instead of in bright white tiles.
actor ImageStore {
    static let shared = ImageStore()

    private let dir: URL
    /// Decoded pictures, bounded: NSCache drops the oldest when the total passes the limit
    /// or memory gets tight. CGImage travels between the actor and the views (NSImage is not Sendable).
    private let memory: NSCache<NSString, CGImage> = {
        let c = NSCache<NSString, CGImage>()
        c.totalCostLimit = 300 * 1024 * 1024
        return c
    }()
    private var running: [String: Task<CGImage?, Never>] = [:]

    init() {
        dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("local.darkroom.Darkroom/images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func key(_ url: URL) -> String {
        SHA256.hash(data: Data(url.absoluteString.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    func image(_ url: URL, cutout: Bool, maxPixels: CGFloat = 1400) async -> CGImage? {
        let k = key(url) + (cutout ? "-cut3" : "")
        if let m = memory.object(forKey: k as NSString) { return m }
        if let t = running[k] { return await t.value }
        let rawFile = dir.appendingPathComponent(key(url) + ".img")
        // Only cutouts have a finished file of their own; a plain picture is the downloaded
        // original, so it always goes through the thumbnail step below (never decoded full size).
        let cutFile: URL? = cutout ? dir.appendingPathComponent(k + ".png") : nil
        let t = Task.detached(priority: .userInitiated) { () -> CGImage? in
            if let cutFile, let src = CGImageSourceCreateWithURL(cutFile as CFURL, nil),
               let img = CGImageSourceCreateImageAtIndex(src, 0, nil) { return img }
            var data = try? Data(contentsOf: rawFile)
            if data == nil {
                var req = URLRequest(url: url, timeoutInterval: 25)
                req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
                guard let (d, r) = try? await URLSession.shared.data(for: req), (r as? HTTPURLResponse)?.statusCode == 200,
                      CGImageSourceCreateWithData(d as CFData, nil).map({ CGImageSourceGetCount($0) > 0 }) == true
                else { return nil }
                try? d.write(to: rawFile, options: .atomic)
                data = d
            }
            guard let data, let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                         kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                                         kCGImageSourceCreateThumbnailWithTransform: true]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
            guard let cutFile else { return cg }
            guard let cut = Self.cutout(cg) else { return nil }
            if let png = NSBitmapImageRep(cgImage: cut).representation(using: .png, properties: [:]) {
                try? png.write(to: cutFile, options: .atomic)
            }
            return cut
        }
        running[k] = t
        let img = await t.value
        running[k] = nil
        if let img { memory.setObject(img, forKey: k as NSString, cost: img.bytesPerRow * img.height) }
        return img
    }

    /// Foreground of a product shot, cropped to the product.
    nonisolated static func cutout(_ cg: CGImage) -> CGImage? {
        // Studio-white shots: a colour key keeps chrome and glass and un-mixes the white fringe.
        if let cut = Cutout.whiteBackground(cg) { return cut }
        let req = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg)
        guard (try? handler.perform([req])) != nil, let obs = req.results?.first, !obs.allInstances.isEmpty,
              let buf = try? obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: true)
        else { return nil }
        let ci = CIImage(cvPixelBuffer: buf)
        return CIContext().createCGImage(ci, from: ci.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    }
}

/// A remote picture: nothing while it loads (no spinner per thumbnail), a fade once it is there.
struct RemoteImage: View {
    let url: URL?
    var cutout = false
    var contentMode: ContentMode = .fit
    var maxPixels: CGFloat = 1400
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else if failed {
                Image(systemName: "camera")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(Color.white.opacity(0.18))
            }
        }
        .task(id: url) {
            image = nil
            failed = false
            guard let url else { failed = true; return }
            var img = await ImageStore.shared.image(url, cutout: cutout, maxPixels: maxPixels)
            if img == nil && cutout { img = await ImageStore.shared.image(url, cutout: false, maxPixels: maxPixels) }
            withAnimation(Motion.reduceMotion ? nil : .easeOut(duration: 0.25)) {
                image = img
                failed = img == nil
            }
        }
    }
}

/// A gear photo cut out of its background, with a soft contact shadow under it: the product stands
/// on the plane, as on a studio table.
struct ProductShot: View {
    let url: URL?
    var shadow = true

    var body: some View {
        RemoteImage(url: url, cutout: true)
            .background(alignment: .bottom) {
                if shadow {
                    // A gradient that fades to nothing at its rim (no visible edge), then a light blur.
                    Ellipse()
                        .fill(EllipticalGradient(stops: [.init(color: .black.opacity(0.42), location: 0),
                                                         .init(color: .black.opacity(0.18), location: 0.45),
                                                         .init(color: .clear, location: 1)]))
                        .frame(height: 34)
                        .padding(.horizontal, 10)
                        .blur(radius: 10)
                        .offset(y: 14)
                }
            }
    }
}
