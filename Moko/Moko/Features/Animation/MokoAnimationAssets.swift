import Foundation
import SwiftUI
import Lottie

/// Central place to locate and load the supplied animation assets.
enum MokoAnimationAssets {
    // Inline/small loading (Lottie JSON).
    static let inlineLoaderName = "loading"
    // Quest library loading animation (Lottie JSON).
    static let questLibraryLoadingLottie = "loading-2"

    // Relax session completion celebration (Lottie JSON).
    static let relaxCompletionConfetti = "Confetti 2"

    /// Cached Lottie animation for the inline loader to avoid repeated decoding.
    static let inlineLoaderAnimation: LottieAnimation? = LottieAnimation.named(inlineLoaderName)

    /// Finds a bundled resource URL by trying common animation folders.
    static func url(named name: String, extension ext: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: ext) { return url }
        let fm = FileManager.default
        guard let bundlePath = Bundle.main.resourcePath else { return nil }
        let candidates = [
            (bundlePath as NSString).appendingPathComponent("\(name).\(ext)"),
            (bundlePath as NSString).appendingPathComponent("Features/Animation/\(name).\(ext)"),
            (bundlePath as NSString).appendingPathComponent("Animation/\(name).\(ext)")
        ]
        for path in candidates where fm.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    /// Preloads commonly used animation assets to reduce first-render delay.
    static func preloadCommonAnimations() {
        _ = LottieAnimation.named(questLibraryLoadingLottie)
        _ = LottieAnimation.named(relaxCompletionConfetti)
    }
}
