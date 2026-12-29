import SkiTrackerKit
import SwiftUI

enum Alpine {
    static let run = Color(red: 0.95, green: 0.13, blue: 0.27)
    static let lift = Color(red: 0.25, green: 0.32, blue: 0.51)
    static let idle = Color(red: 0.62, green: 0.67, blue: 0.74)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 0.38, blue: 0.46, alpha: 1)
            : UIColor(red: 0.80, green: 0.04, blue: 0.19, alpha: 1)
    })
    static let ice = Color(red: 0.68, green: 0.89, blue: 1)
    static var background: some View {
        LinearGradient(
            colors: [.cyan.opacity(0.11), .indigo.opacity(0.05), .clear],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ).background(Color(uiColor: .systemGroupedBackground))
    }

    static func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)))
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes == 0 { return "\(Int(seconds))s" }
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }
}

extension SkiActivityState {
    var title: String {
        switch self {
        case .run: "Skiing"
        case .lift: "On Lift"
        case .idle: "Idle"
        }
    }

    var icon: String {
        switch self {
        case .run: "figure.skiing.downhill"
        case .lift: "cablecar.fill"
        case .idle: "pause.fill"
        }
    }

    var color: Color {
        switch self {
        case .run: Alpine.run
        case .lift: Alpine.lift
        case .idle: Alpine.idle
        }
    }
}

extension View {
    func alpineCard(padding: CGFloat = 16) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.23), lineWidth: 1))
            .shadow(color: .black.opacity(0.045), radius: 9, y: 4)
    }

    func alpineHero() -> some View {
        padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background {
                LinearGradient(colors: [Color(red: 0.06, green: 0.13, blue: 0.25),
                                        Color(red: 0.15, green: 0.34, blue: 0.52)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        Canvas { context, size in
                            for (index, heights) in [
                                [0.80, 0.64, 0.69, 0.46, 0.58, 0.48, 0.55, 0.29, 0.41, 0.35, 0.47],
                                [0.93, 0.87, 0.76, 0.83, 0.71, 0.79, 0.66, 0.71, 0.61, 0.66, 0.56]
                            ].enumerated() {
                                var ridge = Path()
                                ridge.move(to: CGPoint(x: 0, y: size.height))
                                for (i, height) in heights.enumerated() {
                                    ridge.addLine(to: CGPoint(x: size.width * CGFloat(i) / 10,
                                                              y: size.height * CGFloat(height)))
                                }
                                ridge.addLine(to: CGPoint(x: size.width, y: size.height))
                                context.fill(ridge, with: .color(index == 0 ? Alpine.ice.opacity(0.10) : .black.opacity(0.16)))
                            }
                        }
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Alpine.lift.opacity(0.16), radius: 10, y: 5)
    }
}

struct AlpineMetric: View {
    let title: String
    let value: String
    var unit = ""
    var icon: String?
    var size: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .opacity(0.82)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: size, weight: .bold, design: .rounded))
                if !unit.isEmpty { Text(unit).font(.subheadline.bold()).opacity(0.8) }
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.55)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension SkiDifficulty {
    var trailColor: Color {
        switch self {
        case .novice, .easy: .green
        case .intermediate: .blue
        case .advanced, .expert: Color(uiColor: .label)
        case .freeride: .orange
        case .lift: Alpine.lift
        case .unknown: .secondary
        }
    }
}

struct DifficultyMark: View {
    let difficulty: SkiDifficulty

    var body: some View {
        HStack(spacing: -2) {
            switch difficulty {
            case .novice, .easy: Image(systemName: "circle.fill")
            case .intermediate: Image(systemName: "square.fill")
            default:
                Image(systemName: "diamond.fill")
                if difficulty == .expert { Image(systemName: "diamond.fill") }
            }
        }
        .font(.system(size: 11)).foregroundStyle(difficulty.trailColor)
        .background(.white, in: RoundedRectangle(cornerRadius: 3))
        .accessibilityLabel(difficulty.displayLabel)
    }
}
