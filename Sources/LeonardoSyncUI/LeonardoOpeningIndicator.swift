import SwiftUI

/// Mount only while an opening is pending. Removing the view cancels the reveal
/// without delaying the document or leaving animation work running.
public struct LeonardoOpeningIndicator: View {
    private let title: String
    private let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealedAt: Date?

    public init(_ title: String, size: CGFloat) {
        self.title = title
        self.size = size
    }

    public var body: some View {
        ZStack {
            Color.clear.accessibilityHidden(true)
            if let revealedAt {
                VStack(spacing: 7) {
                    if reduceMotion {
                        mark(phase: 0.5)
                    } else {
                        TimelineView(.animation) { context in
                            let elapsed = max(0, context.date.timeIntervalSince(revealedAt))
                            mark(phase: elapsed.truncatingRemainder(dividingBy: 0.72) / 0.72)
                        }
                    }
                    Text(title).font(.caption)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityIdentifier("leonardo-opening-indicator")
            }
        }
        .task {
            do {
                try await Task.sleep(for: .milliseconds(150))
                try Task.checkCancellation()
                revealedAt = .now
            } catch {
                // A document that opens quickly leaves the indicator hidden.
            }
        }
    }

    private func mark(phase: Double) -> some View {
        Canvas { context, bounds in
            var context = context
            context.scaleBy(x: bounds.width / 48, y: bounds.height / 48)
            let ink = Color.primary.opacity(0.33)
            let red = context.environment.colorScheme == .dark
                ? Color(red: 0.96, green: 0.45, blue: 0.36)
                : Color(red: 0.62, green: 0.18, blue: 0.13)
            var rules = Path()
            for offset in [10.0, 38.0] {
                rules.move(to: CGPoint(x: 7, y: offset))
                rules.addLine(to: CGPoint(x: 41, y: offset))
                rules.move(to: CGPoint(x: offset, y: 7))
                rules.addLine(to: CGPoint(x: offset, y: 41))
            }
            context.stroke(rules, with: .color(ink), lineWidth: 0.7)
            context.stroke(Path(ellipseIn: CGRect(x: 5, y: 5, width: 38, height: 38)),
                           with: .color(ink), lineWidth: 1)

            let start = reduceMotion ? -90 : -90 + 360 * phase
            let sweep = reduceMotion ? 250 : 36 + 160 * (1 - abs(2 * phase - 1))
            var trace = Path()
            trace.addArc(center: CGPoint(x: 24, y: 24), radius: 19, startAngle: .degrees(start),
                         endAngle: .degrees(start + sweep), clockwise: false)
            context.stroke(trace, with: .color(red), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))

            context.fill(polygon([(17, 13), (21, 13), (26, 18), (26, 31), (33, 31), (33, 36), (17, 36)]),
                         with: .color(red))
            context.fill(polygon([(21, 13), (26, 18), (21, 18)]),
                         with: .color(Color(red: 0.88, green: 0.63, blue: 0.44)))
            context.fill(polygon([(17, 36), (26, 31), (33, 31), (33, 36)]),
                         with: .color(.black.opacity(0.26)))
        }
        .frame(width: size, height: size)
    }

    private func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            path.closeSubpath()
        }
    }
}
