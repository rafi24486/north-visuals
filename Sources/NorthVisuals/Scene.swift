import Foundation

/// The structured scene file Gemini writes. The app turns it into a Hyperframes composition,
/// and the timeline edits it directly — no free-form AI code.
struct SceneDoc: Codable, Equatable {
    var title: String
    var duration: Double
    var background: String
    var accent: String
    var textColor: String
    var fontFamily: String
    var layers: [Layer]

    init(title: String, duration: Double, background: String, accent: String, textColor: String,
         fontFamily: String, layers: [Layer]) {
        self.title = title; self.duration = duration; self.background = background
        self.accent = accent; self.textColor = textColor; self.fontFamily = fontFamily; self.layers = layers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? c.decode(String.self, forKey: .title)) ?? "Motion Graphic"
        duration = max(1, min(600, (try? c.decode(Double.self, forKey: .duration)) ?? 15))
        background = (try? c.decode(String.self, forKey: .background)) ?? "#140B17"
        accent = (try? c.decode(String.self, forKey: .accent)) ?? "#C77DD8"
        textColor = (try? c.decode(String.self, forKey: .textColor)) ?? "#FFFFFF"
        fontFamily = (try? c.decode(String.self, forKey: .fontFamily)) ?? "sans"
        let raw = (try? c.decode([Layer].self, forKey: .layers)) ?? []
        // Make ids unique and keep every layer inside the video.
        var seen = Set<String>()
        layers = raw.enumerated().map { index, layer in
            var l = layer
            var id = l.id.isEmpty ? "layer-\(index)" : l.id
            while seen.contains(id) { id += "-\(index)" }
            seen.insert(id)
            l.id = id
            l.start = max(0, min(l.start, 599))
            l.duration = max(0.3, l.duration)
            return l
        }
    }

    var effectiveDuration: Double {
        max(duration, layers.map { $0.start + $0.duration }.max() ?? 0)
    }
}

struct Layer: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable { case text, caption, shape, asset }

    var id: String
    var kind: Kind
    var text: String?
    var asset: String?
    var start: Double
    var duration: Double
    var x: Double
    var y: Double
    var width: Double
    var height: Double?
    var size: Double
    var color: String?
    var weight: Int
    var shape: String?
    var animIn: String
    var animOut: String
    var emphasis: String
    var track: Int

    static let animInOptions = ["fadeUp", "popIn", "slideLeft", "slideRight", "scaleIn", "spinIn", "blurIn", "wipe", "typeOn", "kinetic", "none"]
    static let animOutOptions = ["fade", "slideUp", "scaleOut", "none"]
    static let emphasisOptions = ["none", "pulse", "float", "shake"]

    init(id: String, kind: Kind, text: String? = nil, asset: String? = nil, start: Double, duration: Double,
         x: Double = 0.5, y: Double = 0.5, width: Double = 0.8, height: Double? = nil, size: Double = 0.06,
         color: String? = nil, weight: Int = 800, shape: String? = nil, animIn: String = "fadeUp",
         animOut: String = "fade", emphasis: String = "none", track: Int = 1) {
        self.id = id; self.kind = kind; self.text = text; self.asset = asset; self.start = start
        self.duration = duration; self.x = x; self.y = y; self.width = width; self.height = height
        self.size = size; self.color = color; self.weight = weight; self.shape = shape
        self.animIn = animIn; self.animOut = animOut; self.emphasis = emphasis; self.track = track
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func d(_ k: CodingKeys, _ def: Double) -> Double { (try? c.decode(Double.self, forKey: k)) ?? def }
        id = ((try? c.decode(String.self, forKey: .id)) ?? "").filter { $0.isLetter || $0.isNumber || $0 == "-" }.lowercased()
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .text
        text = try? c.decode(String.self, forKey: .text)
        asset = try? c.decode(String.self, forKey: .asset)
        start = d(.start, 0)
        duration = d(.duration, 2)
        x = min(1, max(0, d(.x, 0.5)))
        y = min(1, max(0, d(.y, 0.5)))
        width = min(1.2, max(0.02, d(.width, 0.8)))
        height = (try? c.decode(Double.self, forKey: .height)).map { min(1.2, max(0.005, $0)) }
        size = min(0.3, max(0.015, d(.size, 0.06)))
        color = try? c.decode(String.self, forKey: .color)
        weight = (try? c.decode(Int.self, forKey: .weight)) ?? 800
        shape = try? c.decode(String.self, forKey: .shape)
        let ai = (try? c.decode(String.self, forKey: .animIn)) ?? "fadeUp"
        animIn = Layer.animInOptions.contains(ai) ? ai : "fadeUp"
        let ao = (try? c.decode(String.self, forKey: .animOut)) ?? "fade"
        animOut = Layer.animOutOptions.contains(ao) ? ao : "fade"
        let em = (try? c.decode(String.self, forKey: .emphasis)) ?? "none"
        emphasis = Layer.emphasisOptions.contains(em) ? em : "none"
        track = (try? c.decode(Int.self, forKey: .track)) ?? 1
    }

    var label: String {
        switch kind {
        case .asset: return asset ?? "asset"
        case .shape: return shape ?? "shape"
        default: return text ?? ""
        }
    }
}

/// Builds a Hyperframes project folder (index.html + assets) from a SceneDoc.
enum Composer {
    struct Input {
        var doc: SceneDoc
        var width: Int
        var height: Int
        var assets: [String: URL]      // @handle -> file
        var voiceover: URL?
        var gsapFile: URL?
    }

    static func buildProject(_ input: Input, in dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir.appendingPathComponent("assets"), withIntermediateDirectories: true)
        if let gsap = input.gsapFile {
            let dest = dir.appendingPathComponent("gsap.min.js")
            try? fm.removeItem(at: dest)
            try fm.copyItem(at: gsap, to: dest)
        }
        var assetPaths: [String: String] = [:]
        for (handle, url) in input.assets {
            let name = safeName(handle) + "." + url.pathExtension.lowercased()
            let dest = dir.appendingPathComponent("assets").appendingPathComponent(name)
            try? fm.removeItem(at: dest)
            try fm.copyItem(at: url, to: dest)
            assetPaths[handle] = "assets/" + name
        }
        var voPath: String?
        if let vo = input.voiceover {
            let dest = dir.appendingPathComponent("assets").appendingPathComponent("voiceover." + vo.pathExtension.lowercased())
            try? fm.removeItem(at: dest)
            try fm.copyItem(at: vo, to: dest)
            voPath = "assets/" + dest.lastPathComponent
        }
        let html = makeHTML(input, assetPaths: assetPaths, voiceoverPath: voPath)
        try html.write(to: dir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
    }

    static func makeHTML(_ input: Input, assetPaths: [String: String], voiceoverPath: String?) -> String {
        let doc = input.doc
        let W = input.width, H = input.height
        let total = doc.effectiveDuration
        let font = fontStack(doc.fontFamily)
        var body = ""
        var script = ""

        for layer in doc.layers {
            let id = "l-" + safeName(layer.id)
            let left = fmt(layer.x * 100), top = fmt(layer.y * 100), width = fmt(layer.width * 100)
            let common = "id=\"\(id)\" class=\"clip layer\" data-start=\"\(fmt(layer.start))\" data-duration=\"\(fmt(layer.duration))\" data-track-index=\"\(max(1, layer.track))\""
            let color = cssColor(layer.color ?? (layer.kind == .shape ? doc.accent : doc.textColor))

            switch layer.kind {
            case .text, .caption:
                let px = Int(layer.size * Double(H))
                let content = textContent(layer.text ?? "", mode: layer.animIn)
                let extra = layer.kind == .caption
                    ? "background:rgba(0,0,0,0.55);padding:\(Int(Double(px) * 0.3))px \(Int(Double(px) * 0.6))px;border-radius:\(Int(Double(px) * 0.35))px;"
                    : ""
                body += "<div \(common) style=\"left:\(left)%;top:\(top)%;width:\(width)%;font-size:\(px)px;font-weight:\(layer.weight);color:\(color);\(extra)\">\(content)</div>\n"
            case .shape:
                let h = layer.height.map { "height:\(fmt($0 * 100))%;" } ?? "aspect-ratio:1/1;"
                let radius: String
                switch layer.shape ?? "rect" {
                case "circle": radius = "50%"
                case "line": radius = "999px"
                default: radius = "\(Int(Double(min(W, H)) * 0.02))px"
                }
                let heightCSS = (layer.shape == "line" && layer.height == nil) ? "height:\(max(4, H / 200))px;" : h
                body += "<div \(common) style=\"left:\(left)%;top:\(top)%;width:\(width)%;\(heightCSS)background:\(color);border-radius:\(radius);\"></div>\n"
            case .asset:
                guard let handle = layer.asset, let path = assetPaths[handle] else { continue }
                let kind = AssetKind.of(URL(fileURLWithPath: path))
                switch kind {
                case .video:
                    body += "<video \(common) src=\"\(path)\" muted playsinline style=\"left:\(left)%;top:\(top)%;width:\(width)%;\"></video>\n"
                case .audio:
                    body += "<audio id=\"\(id)\" src=\"\(path)\" data-start=\"\(fmt(layer.start))\" data-duration=\"\(fmt(layer.duration))\" data-track-index=\"\(20 + max(1, layer.track))\" data-volume=\"0.8\"></audio>\n"
                    continue
                default:
                    body += "<img \(common) src=\"\(path)\" alt=\"\" style=\"left:\(left)%;top:\(top)%;width:\(width)%;\">\n"
                }
            }
            script += animationJS(layer, selector: "#\(id)", W: W, H: H)
        }

        if let vo = voiceoverPath {
            body += "<audio id=\"voiceover\" src=\"\(vo)\" data-start=\"0\" data-duration=\"\(fmt(total))\" data-track-index=\"30\" data-volume=\"1\"></audio>\n"
        }

        let bg = cssColor(doc.background), accent = cssColor(doc.accent)
        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <title>\(escape(doc.title))</title>
        <style>
        html,body{margin:0;padding:0;background:\(bg);}
        #root{position:relative;width:\(W)px;height:\(H)px;overflow:hidden;background:radial-gradient(120% 80% at 70% 0%, \(accent)33 0%, \(bg) 60%);font-family:\(font);}
        .layer{position:absolute;box-sizing:border-box;text-align:center;line-height:1.05;letter-spacing:-0.01em;}
        img.layer,video.layer{object-fit:contain;display:block;}
        .w,.ch{display:inline-block;white-space:pre;}
        </style>
        </head>
        <body>
        <div id="root" data-composition-id="main" data-start="0" data-duration="\(fmt(total))" data-width="\(W)" data-height="\(H)">
        \(body)</div>
        <script src="gsap.min.js"></script>
        <script>
        const tl = gsap.timeline({ paused: true });
        gsap.set(".layer", { xPercent: -50, yPercent: -50 });
        \(script)tl.set({}, {}, \(fmt(total)));
        window.__timelines = window.__timelines || {};
        window.__timelines["main"] = tl;
        </script>
        </body>
        </html>
        """
    }

    static func animationJS(_ layer: Layer, selector s: String, W: Int, H: Int) -> String {
        let start = layer.start, end = layer.start + layer.duration
        let inDur = min(0.7, layer.duration * 0.4)
        let outDur = min(0.45, layer.duration * 0.25)
        let q = "\"\(s)\""
        var js = ""
        switch layer.animIn {
        case "fadeUp": js += "tl.from(\(q), {opacity:0, y:\(H / 16), duration:\(fmt(inDur)), ease:\"power3.out\"}, \(fmt(start)));\n"
        case "popIn": js += "tl.from(\(q), {opacity:0, scale:0, duration:\(fmt(inDur)), ease:\"back.out(1.7)\"}, \(fmt(start)));\n"
        case "slideLeft": js += "tl.from(\(q), {opacity:0, x:\(W / 2), duration:\(fmt(inDur)), ease:\"power4.out\"}, \(fmt(start)));\n"
        case "slideRight": js += "tl.from(\(q), {opacity:0, x:\(-W / 2), duration:\(fmt(inDur)), ease:\"power4.out\"}, \(fmt(start)));\n"
        case "scaleIn": js += "tl.from(\(q), {opacity:0, scale:1.6, duration:\(fmt(inDur)), ease:\"expo.out\"}, \(fmt(start)));\n"
        case "spinIn": js += "tl.from(\(q), {opacity:0, scale:0, rotation:-180, duration:\(fmt(inDur)), ease:\"back.out(1.4)\"}, \(fmt(start)));\n"
        case "blurIn": js += "tl.from(\(q), {opacity:0, filter:\"blur(24px)\", duration:\(fmt(inDur)), ease:\"power2.out\"}, \(fmt(start)));\n"
        case "wipe": js += "tl.from(\(q), {clipPath:\"inset(0% 100% 0% 0%)\", duration:\(fmt(inDur)), ease:\"power3.inOut\"}, \(fmt(start)));\n"
        case "typeOn":
            let count = max(1, (layer.text ?? "").count)
            js += "tl.from(\"\(s) .ch\", {opacity:0, duration:0.01, stagger:\(fmt(min(0.05, max(0.01, layer.duration * 0.5 / Double(count)))))}, \(fmt(start)));\n"
        case "kinetic":
            js += "tl.from(\"\(s) .w\", {opacity:0, y:\(H / 20), scale:0.8, duration:0.35, ease:\"back.out(2)\", stagger:0.08}, \(fmt(start)));\n"
        default: break
        }
        let midStart = start + inDur, midEnd = end - outDur
        if midEnd - midStart > 0.6 {
            switch layer.emphasis {
            case "pulse": js += "tl.to(\(q), {scale:1.06, duration:0.3, yoyo:true, repeat:1, ease:\"sine.inOut\"}, \(fmt(midStart + 0.1)));\n"
            case "float": js += "tl.to(\(q), {y:\"-=\(H / 80)\", duration:\(fmt((midEnd - midStart) / 2)), yoyo:true, repeat:1, ease:\"sine.inOut\"}, \(fmt(midStart)));\n"
            case "shake": js += "tl.to(\(q), {x:\"+=\(W / 120)\", duration:0.05, yoyo:true, repeat:5}, \(fmt(midStart + 0.1)));\n"
            default: break
            }
        }
        switch layer.animOut {
        case "fade": js += "tl.to(\(q), {opacity:0, duration:\(fmt(outDur))}, \(fmt(end - outDur)));\n"
        case "slideUp": js += "tl.to(\(q), {opacity:0, y:\(-H / 16), duration:\(fmt(outDur)), ease:\"power2.in\"}, \(fmt(end - outDur)));\n"
        case "scaleOut": js += "tl.to(\(q), {opacity:0, scale:0.6, duration:\(fmt(outDur)), ease:\"power2.in\"}, \(fmt(end - outDur)));\n"
        default: break
        }
        return js
    }

    static func textContent(_ text: String, mode: String) -> String {
        switch mode {
        case "typeOn":
            return text.map { "<span class=\"ch\">\(escape(String($0)))</span>" }.joined()
        case "kinetic":
            return text.split(separator: " ").map { "<span class=\"w\">\(escape(String($0)))</span>" }.joined(separator: " ")
        default:
            return escape(text).replacingOccurrences(of: "\n", with: "<br>")
        }
    }

    static func fontStack(_ family: String) -> String {
        switch family {
        case "serif": return "'Didot','Bodoni 72','Georgia',serif"
        case "condensed": return "'Impact','Avenir Next Condensed','Helvetica Neue',sans-serif"
        case "rounded": return "'SF Pro Rounded','Arial Rounded MT Bold','Helvetica Neue',sans-serif"
        default: return "-apple-system,'SF Pro Display','Helvetica Neue',Arial,sans-serif"
        }
    }

    static func cssColor(_ value: String) -> String {
        let v = value.trimmingCharacters(in: .whitespaces)
        let hex = v.hasPrefix("#") ? String(v.dropFirst()) : v
        if [3, 6, 8].contains(hex.count), hex.allSatisfy({ $0.isHexDigit }) { return "#" + hex }
        return "#FFFFFF"
    }

    static func safeName(_ s: String) -> String {
        let out = s.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let joined = String(out).split(separator: "-").joined(separator: "-")
        return joined.isEmpty ? "x" : joined
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func fmt(_ v: Double) -> String { String(format: "%.3f", v) }

    /// A built-in sample used for the engine self-test and the CI smoke render.
    static let sample = SceneDoc(
        title: "North Visuals sample", duration: 4, background: "#140B17", accent: "#C77DD8", textColor: "#FFFFFF",
        fontFamily: "sans",
        layers: [
            Layer(id: "bar", kind: .shape, start: 0, duration: 4, y: 0.62, width: 0.5, height: 0.012, shape: "line",
                  animIn: "wipe", animOut: "none", track: 1),
            Layer(id: "make", kind: .text, text: "MAKE IT", start: 0.2, duration: 3.6, y: 0.42, size: 0.07,
                  color: "#F3C4F7", animIn: "kinetic", animOut: "fade", track: 2),
            Layer(id: "move", kind: .text, text: "MOVE", start: 0.8, duration: 3.0, y: 0.52, size: 0.11,
                  animIn: "popIn", animOut: "scaleOut", emphasis: "pulse", track: 3)
        ])
}
