import SwiftUI
import UIKit

struct JColor: Codable { var h: String; var a: Double; var dh: String?; var da: Double?
    private static func ui(_ h: String, _ a: Double) -> UIColor {
        let v = UInt32(h, radix: 16) ?? 0
        return UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
    }
    var ui: UIColor {
        let light = JColor.ui(h, a)
        guard let dh else { return light }
        let dark = JColor.ui(dh, da ?? 1)
        return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }
    var color: Color { Color(uiColor: ui) }
}

struct JFont: Codable { var n: String?; var s: Double; var w: String?; var d: String?; var i: Bool?
    static func weight(_ w: String?) -> UIFont.Weight {
        switch w { case "ultraLight": return .ultraLight; case "thin": return .thin; case "light": return .light; case "medium": return .medium
        case "semibold": return .semibold; case "bold": return .bold; case "heavy": return .heavy; case "black": return .black; default: return .regular }
    }
    var ui: UIFont {
        if let n, let f = UIFont(name: n, size: s) { return f }
        var f = UIFont.systemFont(ofSize: s, weight: JFont.weight(w))
        if d == "monospaced" { f = .monospacedSystemFont(ofSize: s, weight: JFont.weight(w)) }
        if d == "rounded", let r = f.fontDescriptor.withDesign(.rounded) { f = UIFont(descriptor: r, size: s) }
        if i == true { f = .italicSystemFont(ofSize: s) }
        return f
    }
    var font: Font { Font(ui) }
}

struct JImage: Codable { var id: String?; var sym: String?; var s: Double?; var sw: String?; var w: Double; var h: Double }
struct JGrad: Codable { var c: [JColor]; var l: [Double]; var s: [Double]; var e: [Double] }
struct JBorder: Codable { var c: JColor; var w: Double }
struct JShadow: Codable { var c: JColor; var r: Double; var x: Double; var y: Double }

struct Node: Codable {
    var k: String
    var v: Bool?; var a: Int?; var spacing: Double?; var pad: [Double]?; var size: [Double]?
    var bg: JColor?; var grad: JGrad?; var bgImg: JImage?; var corner: Double?; var border: JBorder?; var kids: [Node]?
    var text: String?; var font: JFont?; var color: JColor?; var lines: Int?; var scale: Double?; var al: Int?
    var date: Double?; var style: String?
    var img: JImage?; var tint: JColor?; var circle: Bool?; var resizable: Bool?; var mode: String?
    var len: Double?; var op: Double?; var url: String?; var tap: String?; var slot: Int?; var sh: JShadow?; var refresh: Double?
}

struct Output { var root: Node?; var images: [String: UIImage] = [:]; var error: String?; var log: String = ""; var hint: String? }
