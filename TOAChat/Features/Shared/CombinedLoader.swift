import SwiftUI

struct CombinedLoader: View {
    enum LoaderSize { case mini, screen }
    let label: String
    var progress: Double?
    var size: LoaderSize = .mini
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var started = Date()

    var body: some View {
        Group {
            if size == .mini { mini } else { screen }
        }
        .onAppear { started = Date() }
    }

    private var markSize: CGFloat { size == .mini ? 24 : 140 }

    private var mini: some View {
        HStack(spacing: 6) {
            mark.frame(width: markSize, height: markSize)
            Text(verbatim: label).font(ToaFont.cairo(14, .semibold)).foregroundStyle(ToaColor.textPrimary)
            if let progress { Text(verbatim: "\(Int((progress * 100).rounded()))%").font(ToaFont.montserrat(12.5, .semibold)).foregroundStyle(ToaColor.textSecondary) }
        }
    }

    private var screen: some View {
        ZStack {
            Rectangle().fill(ToaColor.surfaceSunken).opacity(0.96).ignoresSafeArea()
            VStack(spacing: ToaLayout.Space.s4) {
                mark.frame(width: markSize, height: markSize)
                VStack(spacing: 2) {
                    Text(verbatim: label).font(ToaFont.cairo(20, .semibold, relativeTo: .title2)).foregroundStyle(ToaColor.textPrimary)
                    if let progress {
                        Text(verbatim: "\(Int((progress * 100).rounded()))%")
                            .font(ToaFont.montserrat(16, .semibold, relativeTo: .title3)).monospacedDigit().foregroundStyle(ToaColor.textSecondary)
                    }
                }
            }
            .padding(ToaLayout.Space.s5)
            .toaCard()
        }
    }

    private var mark: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSince(started)
            let breath = reduceMotion ? 1 : 1 + 0.06 * (0.5 - 0.5 * cos(t * 2 * .pi / 2.6))
            ZStack {
                Image("AppMark").resizable().scaledToFit().clipShape(.rect(cornerRadius: markSize * 0.22, style: .continuous))
                Circle().trim(from: 0, to: 0.28).stroke(ToaColor.brandGold, style: StrokeStyle(lineWidth: max(1.5, markSize * 0.04), lineCap: .round))
                    .rotationEffect(.radians(reduceMotion ? 0 : t * 2 * .pi / 1.8))
                    .padding(-markSize * 0.25)
                Circle().trim(from: 0, to: 0.14).stroke(ToaColor.glow.opacity(0.7), style: StrokeStyle(lineWidth: max(1, markSize * 0.025), lineCap: .round))
                    .rotationEffect(.radians(reduceMotion ? 0 : -t * 2 * .pi / 2.7))
                    .padding(-markSize * 0.38)
            }
            .scaleEffect(breath)
        }
    }
}
