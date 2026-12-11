import Foundation

/// Small helpers to read server-rendered pages. The pages Darkroom reads (JuzaPhoto, RCE Foto)
/// are plain HTML with stable markup, so regular expressions over the source are enough.
public enum HTML {
    /// Text of a fragment: tags out, entities decoded, white space collapsed.
    public static func text(_ fragment: String) -> String {
        var s = fragment.replacingOccurrences(of: "<br\\s*/?>", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        s = decode(s)
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "euro": "€",
        "agrave": "à", "egrave": "è", "eacute": "é", "igrave": "ì", "ograve": "ò", "ugrave": "ù",
        "Agrave": "À", "Egrave": "È", "Eacute": "É", "deg": "°", "micro": "µ", "times": "×",
        "raquo": "»", "laquo": "«", "rsquo": "'", "lsquo": "'", "rdquo": "\"", "ldquo": "\"",
        "ndash": "-", "mdash": "-", "hellip": "...", "middot": "·", "frac12": "½", "plusmn": "±",
        "ouml": "ö", "uuml": "ü", "auml": "ä", "szlig": "ß", "ccedil": "ç", "ntilde": "ñ",
    ]

    /// Decodes named, decimal and hex entities (RCE writes JSON attributes as `&#x7B;`).
    public static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = ""
        out.reserveCapacity(s.count)
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c == "&", let semi = s[i...].prefix(12).firstIndex(of: ";") {
                let name = String(s[s.index(after: i)..<semi])
                var rep: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    if let v = UInt32(name.dropFirst(2), radix: 16), let u = Unicode.Scalar(v) { rep = String(Character(u)) }
                } else if name.hasPrefix("#") {
                    if let v = UInt32(name.dropFirst()), let u = Unicode.Scalar(v) { rep = String(Character(u)) }
                } else {
                    rep = named[name]
                }
                if let rep {
                    out += rep
                    i = s.index(after: semi)
                    continue
                }
            }
            out.append(c)
            i = s.index(after: i)
        }
        return out
    }

    /// All matches of `pattern` in `s`, each as its capture groups (empty string when a group
    /// didn't take part).
    public static func matches(_ pattern: String, in s: String, options: NSRegularExpression.Options = [.dotMatchesLineSeparators]) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (1..<max(1, m.numberOfRanges)).map { g in
                let r = m.range(at: g)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    public static func first(_ pattern: String, in s: String, options: NSRegularExpression.Options = [.dotMatchesLineSeparators]) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (1..<max(1, m.numberOfRanges)).map { g in
            let r = m.range(at: g)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
    }

    /// "1.290" / "1290,50" / "664 €" -> 1290 / 1290.5 / 664.
    public static func euros(_ s: String) -> Double? {
        let digits = s.filter { $0.isNumber || $0 == "." || $0 == "," }
        guard !digits.isEmpty else { return nil }
        var t = digits
        if t.contains(",") {
            t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else if let dot = t.lastIndex(of: "."), t.distance(from: dot, to: t.endIndex) == 4 {
            t = t.replacingOccurrences(of: ".", with: "")
        }
        return Double(t)
    }
}

enum Net {
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    static func get(_ url: URL, session: URLSession = .shared) async throws -> (Data, Int) {
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("it-IT,it;q=0.9,en;q=0.6", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: req)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func page(_ url: URL, session: URLSession = .shared) async throws -> String {
        let (data, status) = try await get(url, session: session)
        guard status == 200 else { throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(status)"]) }
        return String(decoding: data, as: UTF8.self)
    }
}
