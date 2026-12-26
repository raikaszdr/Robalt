import AppKit
import Foundation

public enum LayoutPreset: String, Codable, CaseIterable, Sendable {
    case equal, twoUp, threeUp, grid, stack

    /// Non-overlapping frames for `instances` windows inside `screenFrame`.
    public static func frames(for preset: LayoutPreset, instances: Int, screenFrame: NSRect) -> [CGRect] {
        guard instances > 0, screenFrame.width > 0, screenFrame.height > 0 else { return [] }
        let cols: Int
        switch preset {
        case .equal: cols = instances
        case .twoUp: cols = min(2, instances)
        case .threeUp: cols = min(3, instances)
        case .grid: cols = max(1, Int(ceil(sqrt(Double(instances)))))
        case .stack: cols = 1
        }
        let rows = max(1, Int(ceil(Double(instances) / Double(cols))))
        let cellW = screenFrame.width / Double(cols)
        let cellH = screenFrame.height / Double(rows)
        return (0..<instances).map { i in
            let row = i / cols
            let col = i % cols
            return CGRect(
                x: screenFrame.origin.x + Double(col) * cellW,
                y: screenFrame.origin.y + Double(row) * cellH,
                width: cellW,
                height: cellH
            )
        }
    }
}
