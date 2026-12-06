
import SwiftUI
import Lottie

// MARK: - Animation Catalogue

enum MokoAnimation: String, CaseIterable {
    // Real files in the bundle: the raw value is the exact file name
    case confetti2 = "Confetti 2"
    case empty = "empty"
    case streakFlame = "flame___streak"
    case loading2 = "loading-2"

    // Exact JSON filename without the .json extension.
    var filename: String { rawValue }

    var defaultLoopMode: Lottie.LottieLoopMode {
        switch self {
        case .streakFlame, .loading2:
            return .loop
        case .confetti2, .empty:
            return .playOnce
        }
    }

    var respectsReduceMotion: Bool {
        self == .confetti2
    }

    var accentColor: Color {
        switch self {
        case .confetti2:
            return Color(red: 0.85, green: 0.20, blue: 0.65)
        case .empty:
            return .gray
        case .streakFlame:
            return .yellow
        case .loading2:
            return MokoScreenTheme.Colors.dataVioletDeep
        }
    }

    var iconName: String {
        switch self {
        case .confetti2: return "party.popper"
        case .empty: return "square.dashed"
        case .streakFlame: return "flame"
        case .loading2: return "arrow.2.circlepath"
        }
    }
}

// MARK: - SwiftUI Lottie View

struct MokoLottieView: View {
    let animation: MokoAnimation

    var loopMode: Lottie.LottieLoopMode? = nil
    var speed: Double = 1.0
    var contentMode: ContentMode = .fit

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    private var effectiveLoopMode: Lottie.LottieLoopMode {
        loopMode ?? animation.defaultLoopMode
    }

    private var resolvedLottieAnimation: LottieAnimation? {
        LottieAnimation.named(animation.filename)
            ?? MokoAnimationAssets.url(named: animation.filename, extension: "json").flatMap { LottieAnimation.filepath($0.path) }
    }

    var body: some View {
        if animation.respectsReduceMotion && reduceMotion {
            fallbackIcon
        } else {
            lottieView
        }
    }

    @ViewBuilder
    private var lottieView: some View {
        if let resolvedLottieAnimation {
            LottieView(animation: resolvedLottieAnimation)
                .configure { view in
                    view.loopMode = effectiveLoopMode
                    view.animationSpeed = CGFloat(speed)
                    view.backgroundBehavior = .pauseAndRestore
                }
                .play()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aspectRatio(contentMode: contentMode)
                .accessibilityLabel("\(animation.filename) animation")
                .accessibilityHidden(true)
        } else {
            fallbackIcon
        }
    }

    private var fallbackIcon: some View {
        Image(systemName: animation.iconName)
            .font(.system(size: 32))
            .foregroundStyle(animation.accentColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

// MARK: - Preview

#Preview {
    ScrollView {
        VStack(spacing: 20) {
            ForEach(MokoAnimation.allCases, id: \.self) { item in
                VStack(spacing: 8) {
                    Text(item.filename)
                        .font(.caption)

                    MokoLottieView(animation: item)
                        .frame(height: 140)
                        .background(
                            MokoScreenTheme.Colors.surfaceLavender
                        )
                        .clipShape(
                            RoundedRectangle(cornerRadius: 16)
                        )
                }
            }
        }
        .padding()
    }
    .background(MokoBackdrop())
}
