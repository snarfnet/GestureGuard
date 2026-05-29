import SwiftUI
import Vision

struct OverlayView: View {
    let persons: [TrackedPerson]

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                for person in persons {
                    guard person.level != .normal || person.score > 5 else { continue }

                    let rect = visionToSwiftUI(person.bbox, in: size)
                    let color = person.level.color

                    // Bounding box
                    var path = Path(rect.insetBy(dx: 1, dy: 1))
                    ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2, dash: [8, 4]))

                    // Score fill (thin bar at top)
                    let barW = rect.width * CGFloat(min(person.score / 100, 1))
                    let barRect = CGRect(x: rect.minX, y: rect.minY - 5, width: barW, height: 4)
                    ctx.fill(Path(barRect), with: .color(color.opacity(0.8)))
                }
            }
            .overlay(
                // Labels (SwiftUI Text over canvas)
                ZStack {
                    ForEach(persons) { person in
                        if person.level != .normal || person.score > 5 {
                            let rect = visionToSwiftUI(person.bbox, in: geo.size)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("#\(person.displayIndex)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(person.level.color)
                                if person.level != .normal {
                                    Text(person.level.label)
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundColor(person.level.color)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 2)
                                        .background(person.level.color.opacity(0.2))
                                        .cornerRadius(4)
                                }
                            }
                            .position(x: rect.minX + 4 + 30, y: rect.minY + 18)
                        }
                    }
                }
            )
        }
    }

    private func visionToSwiftUI(_ visionRect: CGRect, in size: CGSize) -> CGRect {
        CGRect(
            x: visionRect.origin.x * size.width,
            y: (1 - visionRect.origin.y - visionRect.height) * size.height,
            width: visionRect.width * size.width,
            height: visionRect.height * size.height
        )
    }
}
