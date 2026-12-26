import SwiftUI

struct Sparkline: View {
    let values: [Double]
    @Environment(\.robaltTheme) private var theme

    var body: some View {
        GeometryReader { geo in
            let samples = Array(values.suffix(30))
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, value in
                    let fraction = min(max(value / 100, 0.04), 1)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(theme.tertiary.opacity(0.85))
                        .frame(height: max(2, geo.size.height * fraction))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .frame(height: 18)
        .accessibilityLabel("CPU history")
    }
}
