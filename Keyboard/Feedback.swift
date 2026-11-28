import UIKit
import AudioToolbox

/// Key vibration and click sound (Android: handlehapticfeedback / playClick).
/// Both need Full Access on iOS; without it they are silently skipped.
final class Feedback {
    /// the keyboard's instance, so views can tick without a reference chain
    static weak var shared: Feedback?

    private var impact: UIImpactFeedbackGenerator?
    private var vibrate = true
    private var strength: CGFloat = 0.5
    private var sound = true
    var hasFullAccess = false

    func reload(_ s: AppSettings) {
        vibrate = s.vibrate
        strength = CGFloat(max(5, min(100, s.vibrateStrength))) / 100
        sound = s.sound
        let style: UIImpactFeedbackGenerator.FeedbackStyle = strength < 0.34 ? .light : strength < 0.67 ? .medium : .heavy
        impact = UIImpactFeedbackGenerator(style: style)
        impact?.prepare()
    }

    /// code: the key's primary code, picks the system click (delete / modifier / letter).
    func keyDown(code: Int) {
        guard hasFullAccess else { return }
        if vibrate {
            if #available(iOS 13.0, *) { impact?.impactOccurred(intensity: strength) } else { impact?.impactOccurred() }
            impact?.prepare()
        }
        if sound {
            // 1104 = keyboard click, 1155 = delete, 1156 = modifier (same sounds as the system keyboard)
            let id: SystemSoundID = code == KeyCode.delete ? 1155 : (code < 0 || code == 32 || code == 10) ? 1156 : 1104
            AudioServicesPlaySystemSound(id)
        }
    }

    func tick() {
        guard hasFullAccess, vibrate else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
