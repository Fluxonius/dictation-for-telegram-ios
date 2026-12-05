import UIKit
import Display
import TelegramPresentationData
import ChatTextInputMediaRecordingButton

/// Recording-button material and the composer's speech-to-symbol transition, shared by both editors.
public final class ChatCaretDictationControl: UIControl {
    private let rim = ChatRecordingBlobView(frame: .zero)
    private let face = UIView()
    private let glyph: ChatInputDictationSendWaveView
    private let progress = UILabel()
    private let compact: Bool
    private var stopping = false
    private var accent: UIColor?
    public var stop: (() -> Void)?

    public convenience override init(frame: CGRect) {
        self.init(compact: false)
        self.frame = frame
    }

    public init(compact: Bool) {
        self.compact = compact
        self.glyph = ChatInputDictationSendWaveView(scale: compact ? 0.73 : 1)
        super.init(frame: .zero)
        for view in [self.rim, self.face, self.glyph, self.progress] {
            view.isUserInteractionEnabled = false
            self.addSubview(view)
        }
        self.glyph.tintColor = .white
        self.progress.textAlignment = .center
        self.progress.font = Font.medium(11.0)
        self.progress.textColor = .white
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
        NotificationCenter.default.addObserver(self, selector: #selector(self.updateMotion), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        self.updateMotion()
        if self.window != nil && !UIAccessibility.isReduceMotionEnabled {
            self.layer.animateScale(from: 0.78, to: 1.0, duration: 0.2)
        }
    }

    @objc private func updateMotion() {
        let reduced = UIAccessibility.isReduceMotionEnabled
        let moving = self.window != nil && !reduced && !self.stopping
        self.rim.isFlat = reduced
        self.glyph.setListening(moving)
        if moving {
            self.rim.startAnimating()
            self.setLevel(0)
        } else {
            self.rim.stopAnimating()
            if reduced { self.glyph.startOnGlyph() }
        }
    }

    /// The underlying button is live as soon as the session finishes. Only the outgoing
    /// artwork lingers through the handoff, so a quick second tap can start a new session.
    public func finish(over microphone: UIView?) {
        self.stopping = true
        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.updateMotion()
        guard let microphone, let window = self.window, microphone.window === window,
              !microphone.isHidden, !UIAccessibility.isReduceMotionEnabled else {
            self.removeFromSuperview()
            return
        }
        microphone.layer.animateAlpha(from: 0, to: 1, duration: 0.20)
        UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
            self.rim.transform = CGAffineTransform(scaleX: 0.55, y: 0.55)
            self.face.transform = CGAffineTransform(scaleX: 0.60, y: 0.60)
            self.glyph.transform = CGAffineTransform(scaleX: 0.76, y: 0.76)
            self.alpha = 0
        } completion: { _ in
            self.removeFromSuperview()
        }
    }

    @objc private func pressed() {
        guard !self.stopping else { return }
        self.stopping = true
        self.updateMotion()
        self.stop?()
    }

    public func setLevel(_ level: CGFloat) {
        guard !self.stopping, !UIAccessibility.isReduceMotionEnabled else { return }
        // Leave room for both native contours outside the opaque button, even in a pause.
        let normalized = max(0, min(1, level))
        self.rim.updateLevel((0.23 + 0.42 * normalized) * 4)
        self.glyph.setLevel(level)
    }

    public func update(theme: PresentationTheme, accent: UIColor, label: String) {
        let center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        let side = self.compact ? min(26, self.bounds.width) : min(self.bounds.width, self.bounds.height)
        let rimSide = side * (self.compact ? 1.65 : 1.55)
        self.rim.bounds = CGRect(x: 0, y: 0, width: rimSide, height: rimSide)
        self.rim.center = center
        self.rim.isDarkAppearance = theme.overallDarkAppearance
        self.face.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        self.face.center = center
        self.face.layer.cornerRadius = side / 2
        if self.accent != accent {
            self.accent = accent
            self.rim.setColor(accent)
            self.face.backgroundColor = accent
        }
        self.glyph.frame = self.bounds
        self.glyph.update(size: self.bounds.size, color: .white, icon: ChatInputDictationStopButton.iconImage, iconCenter: center)
        self.progress.frame = self.bounds
        self.accessibilityLabel = label
    }

    public func displayDownload(_ value: Double?) {
        self.progress.text = value.map { "\(Int(($0 * 100).rounded()))%" }
        self.glyph.isHidden = value != nil
        self.accessibilityValue = self.progress.text
    }
}
