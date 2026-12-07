import CoreGraphics
import Foundation
import HorizonCore
import SwiftUI

/// Icon outlines from `Resources/icons.json` (written by tools/a2ui-icons.py, shared with the Compose renderer): SVG
/// path data in a 24x24 viewBox for the Basic Catalog `Icon` names (`basic`) and the HorizonUI icon names that the
/// HorizonUI components' `icon` props take (`horizon`, e.g. `GitBranch`).
enum A2UIIcons {
    private struct Table: Decodable {
        let basic: [String: [String]]
        let horizon: [String: [String]]
    }

    private static let table: Table = {
        guard let url = Bundle.module.url(forResource: "icons", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode(Table.self, from: data)
        else { return Table(basic: [:], horizon: [:]) }
        return table
    }()

    static var basic: [String: [String]] { table.basic }
    static var horizon: [String: [String]] { table.horizon }

    /// A Basic Catalog name, else a HorizonUI name (`GitBranch`, or `gitBranch`), else nil.
    static func elements(named name: String) -> [String]? {
        table.basic[name] ?? table.horizon[name] ?? table.horizon[name.prefix(1).uppercased() + name.dropFirst()]
    }

    static func path(for source: A2UIIconSource) -> Path? {
        let elements: [String]
        switch source {
        case .named(let name): elements = Self.elements(named: name) ?? table.basic["help"] ?? []
        case .svg(let data): elements = [data]
        case .none: return nil
        }
        let path = CGMutablePath()
        for element in elements { HzSVGPath.parse(element, into: path) }
        return Path(path)
    }
}

/// An icon outline in the 24x24 viewBox, scaled to the frame.
struct A2UIIconShape: Shape {
    let path: Path

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale)
        return path.applying(transform)
    }
}

/// A stroked Lucide outline (round caps and joins), `strokeWidth` in viewBox units like the kits' own icons.
struct A2UIIconView: View {
    let source: A2UIIconSource
    let size: CGFloat
    let strokeWidth: CGFloat

    var body: some View {
        if let path = A2UIIcons.path(for: source) {
            A2UIIconShape(path: path)
                .stroke(style: StrokeStyle(lineWidth: strokeWidth * size / 24, lineCap: .round, lineJoin: .round))
                .frame(width: size, height: size)
        }
    }
}
