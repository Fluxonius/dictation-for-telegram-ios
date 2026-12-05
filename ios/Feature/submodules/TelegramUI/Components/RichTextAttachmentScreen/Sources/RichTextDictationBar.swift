import UIKit
import ChatInputDictation
import ComponentFlow
import Display
import GlassBackgroundComponent
import TelegramPresentationData

/// The editor's single active tool while the current take owns text input.
final class RichTextDictationBar: UIView {
    private let container = GlassBackgroundContainerView(spacing: 3)
    private let toolInk = UIView()
    private let toolMask = CAGradientLayer()
    private let waveMask = CAGradientLayer()
    private var toolGlasses: [GlassBackgroundView] = []
    private var isListening = false
    private let glass = GlassBackgroundView()
    private let waveWindow = UIView()
    private let microphone = UIImageView(image: UIImage(bundleImageName: "Chat/Input/Text/IconMicrophone")?.withRenderingMode(.alwaysTemplate))
    private var microphoneFrame = CGRect.zero
    private let waveInk = CAGradientLayer()
    private let waveform = CAShapeLayer()
    private var glow: ChatInputDictationGlowView?
    private var theme: PresentationTheme?
    private let stopButton = UIButton(type: .system)
    private weak var take: ChatInputCaretDictation?
    private var drawnSampleTime: CFTimeInterval = 0
    var stop: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addSubview(self.container)
        self.container.contentView.addSubview(self.glass)
        self.waveWindow.isUserInteractionEnabled = false
        self.waveWindow.clipsToBounds = true
        self.addSubview(self.waveWindow)
        self.toolInk.isUserInteractionEnabled = false
        self.toolInk.accessibilityElementsHidden = true
        self.addSubview(self.toolInk)
        for mask in [self.toolMask, self.waveMask] {
            mask.startPoint = CGPoint(x: 0, y: 0.5)
            mask.endPoint = CGPoint(x: 1, y: 0.5)
        }
        self.toolMask.colors = [UIColor.white.cgColor, UIColor.clear.cgColor]
        self.waveMask.colors = [UIColor.clear.cgColor, UIColor.white.cgColor]
        self.toolInk.layer.mask = self.toolMask
        self.waveWindow.layer.mask = self.waveMask
        self.microphone.contentMode = .center
        self.microphone.isUserInteractionEnabled = false
        self.microphone.alpha = 0
        self.addSubview(self.microphone)
        self.waveInk.startPoint = CGPoint(x: 0, y: 0.5)
        self.waveInk.endPoint = CGPoint(x: 1, y: 0.5)
        self.waveInk.mask = self.waveform
        self.waveform.strokeColor = UIColor.white.cgColor
        self.waveWindow.layer.addSublayer(self.waveInk)
        self.addSubview(self.stopButton)
        self.waveform.lineWidth = 2.5
        self.waveform.lineCap = .round
        self.waveform.fillColor = nil
        self.stopButton.addTarget(self, action: #selector(self.stopPressed), for: .touchUpInside)
        let symbol = UIImage(systemName: "stop.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular))
        self.stopButton.setImage(symbol, for: .normal)
        NotificationCenter.default.addObserver(self, selector: #selector(self.motionChanged), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { preconditionFailure() }

    @objc private func stopPressed() { self.stop?() }

    func displayDownload(_ progress: Double?) {
        self.stopButton.accessibilityValue = progress.map { "\(Int($0 * 100))%" }
    }

    func update(size: CGSize, microphoneFrame: CGRect, theme: PresentationTheme, strings: PresentationStrings) {
        let bounds = CGRect(origin: .zero, size: size)
        self.container.frame = bounds
        self.container.update(size: size, isDark: theme.overallDarkAppearance, transition: .immediate)
        let geometryChanged = self.microphoneFrame != microphoneFrame || self.waveWindow.frame != bounds
        self.microphoneFrame = microphoneFrame
        self.microphone.frame = microphoneFrame
        self.microphone.tintColor = theme.chat.inputPanel.panelControlColor
        self.waveWindow.layer.cornerRadius = size.height / 2
        if geometryChanged || self.theme !== theme {
            self.waveWindow.frame = bounds
            self.toolInk.frame = bounds
            let maskWidth = size.width * 3 + 48
            for mask in [self.toolMask, self.waveMask] {
                mask.bounds = CGRect(x: 0, y: 0, width: maskWidth, height: size.height)
                mask.locations = [NSNumber(value: Double(0.5 - 9 / maskWidth)), NSNumber(value: Double(0.5 + 9 / maskWidth))]
            }
            self.setGlassFrame(bounds, theme: theme, transition: .immediate)
        }
        let ink = theme.list.itemPrimaryTextColor
        self.stopButton.tintColor = ink
        self.stopButton.accessibilityLabel = strings.Chat_Dictation_Stop
        let height = max(0, size.height - 12)
        self.stopButton.frame = CGRect(x: size.width - height - 6, y: 6, width: height, height: height)
        let chart = CGRect(x: 16, y: 0, width: max(0, self.stopButton.frame.minX - 28), height: size.height)
        let resize = self.waveInk.frame != chart
        let changedTheme = self.theme !== theme
        self.theme = theme
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.waveInk.frame = chart
        self.waveform.frame = self.waveInk.bounds
        CATransaction.commit()
        if changedTheme { self.updateWaveInk(theme: theme) }
        if resize || changedTheme { self.updateGlow() }
        if resize || changedTheme { self.drawWave(animated: false) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard self.isUserInteractionEnabled, !self.isHidden, self.alpha > 0.01 else { return nil }
        if self.bounds.contains(point), self.stopButton.frame.insetBy(dx: -6, dy: -6).contains(point) { return self.stopButton }
        return super.hitTest(point, with: event)
    }

    private func updateGlow() {
        guard let theme, !self.bounds.isEmpty else { return }
        guard !UIAccessibility.isReduceMotionEnabled else {
            self.glow?.setListening(false)
            self.glow?.interiorView.removeFromSuperview()
            self.glow?.removeFromSuperview()
            self.glow = nil
            return
        }
        let glow = self.glow ?? ChatInputDictationGlowView(frame: .zero)
        let isNew = self.glow == nil
        if isNew {
            self.glow = glow
            self.insertSubview(glow, belowSubview: self.container)
            self.insertSubview(glow.interiorView, aboveSubview: self.container)
            glow.interiorView.clipsToBounds = true
        }
        glow.frame = ChatInputDictationGlowView.frame(fieldFrame: self.bounds)
        glow.interiorView.frame = self.bounds
        glow.interiorView.layer.cornerRadius = self.bounds.height / 2
        glow.update(size: glow.bounds.size, cornerRadius: self.bounds.height / 2,
                    accentColor: theme.chat.inputPanel.panelControlAccentColor,
                    isDark: theme.overallDarkAppearance, transition: .immediate)
        if isNew {
            glow.start(origin: self.convert(self.stopButton.center, to: glow))
        }
    }

    // The fixed glass islands and the expanding microphone share one native material.
    // Only the foreground is captured; sampling a glass view here would bake in its backdrop.
    func prepareTools(_ tools: [(glass: UIView, ink: UIView)]) {
        guard let theme else { return }
        self.toolInk.subviews.forEach { $0.removeFromSuperview() }
        self.toolGlasses.forEach { $0.removeFromSuperview() }
        self.toolGlasses.removeAll()
        for (source, ink) in tools where source.superview != nil && !ink.bounds.isEmpty {
            let frame = source.convert(source.bounds, to: self)
            let island = GlassBackgroundView()
            self.container.contentView.insertSubview(island, belowSubview: self.glass)
            island.frame = frame
            if self.isListening && !GlassBackgroundContainerView.mergesShapes { island.alpha = 0 }
            island.update(size: frame.size, cornerRadius: frame.height / 2, isDark: theme.overallDarkAppearance,
                          tintColor: .init(kind: .panel), isInteractive: false, transition: .immediate)
            self.toolGlasses.append(island)

            let image = UIGraphicsImageRenderer(size: ink.bounds.size).image { context in
                context.cgContext.translateBy(x: -ink.bounds.minX, y: -ink.bounds.minY)
                ink.layer.render(in: context.cgContext)
            }
            let glyphs = UIImageView(image: image)
            glyphs.frame = ink.convert(ink.bounds, to: self.toolInk)
            self.toolInk.addSubview(glyphs)
        }
    }

    private func setGlassFrame(_ frame: CGRect, theme: PresentationTheme, transition: ComponentTransition, completion: ((Bool) -> Void)? = nil) {
        transition.setFrame(view: self.glass, frame: frame)
        self.glass.update(size: frame.size, cornerRadius: frame.height / 2, isDark: theme.overallDarkAppearance,
                          tintColor: .init(kind: .panel), isInteractive: false, transition: transition)
        // The soft boundary passes each control in its real on-screen position.
        let x = frame.minX - (frame.width == self.bounds.width ? 10 : 0)
        let boundary = CGPoint(x: x, y: frame.midY)
        // Clear the tool just ahead of the glass so its glyph never lingers under the wave.
        transition.setPosition(layer: self.toolMask, position: CGPoint(x: x - 8, y: frame.midY))
        transition.setPosition(layer: self.waveMask, position: boundary, completion: completion)
    }

    func expandFromMicrophone(resuming: Bool) {
        self.isUserInteractionEnabled = true
        self.accessibilityElementsHidden = false
        self.isListening = true
        guard let theme else { return }
        if !resuming {
            self.setGlassFrame(self.microphoneFrame, theme: theme, transition: .immediate)
            self.microphone.alpha = 1
            self.stopButton.alpha = 0
            self.glow?.alpha = 0
            self.glow?.interiorView.alpha = 0
        } else if let glow {
            glow.start(origin: self.convert(self.stopButton.center, to: glow))
        }
        let instant = UIAccessibility.isReduceMotionEnabled || self.window == nil
        let travel: ComponentTransition = instant ? .immediate : ComponentTransition(animation: .curve(duration: 0.31, curve: .custom(0.30, 0.08, 0.30, 1.0)))
        let glyph: ComponentTransition = instant ? .immediate : .easeInOut(duration: 0.08)
        self.setGlassFrame(self.bounds, theme: theme, transition: travel)
        glyph.setAlpha(view: self.microphone, alpha: 0)
        glyph.setAlpha(view: self.stopButton, alpha: 1)
        if let glow {
            for light in [glow, glow.interiorView] {
                glyph.setAlpha(view: light, alpha: 1, delay: instant ? 0 : 0.18)
            }
        }
        // Older renderers stack translucent surfaces instead of fusing them.
        if !GlassBackgroundContainerView.mergesShapes {
            for island in self.toolGlasses { travel.setAlpha(view: island, alpha: 0) }
        }
    }

    func finish(completion: @escaping () -> Void) {
        self.isListening = false
        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.glow?.setListening(false)
        guard let theme, !UIAccessibility.isReduceMotionEnabled, self.window != nil else {
            completion()
            self.removeFromSuperview()
            return
        }
        let travel = chatInputDictationComponentTransition(.animated(duration: 0.24, curve: chatInputDictationIslandCurve))
        let fade = ComponentTransition.easeInOut(duration: 0.08)
        if !GlassBackgroundContainerView.mergesShapes {
            for island in self.toolGlasses { travel.setAlpha(view: island, alpha: 1) }
        }
        if let glow {
            fade.setAlpha(view: glow, alpha: 0)
            fade.setAlpha(view: glow.interiorView, alpha: 0)
        }
        fade.setAlpha(view: self.stopButton, alpha: 0, delay: 0.14)
        fade.setAlpha(view: self.microphone, alpha: 1, delay: 0.15)
        // Complete the handover after the three native shapes have separated.
        self.setGlassFrame(self.microphoneFrame, theme: theme, transition: travel) { [weak self] finished in
            guard finished, let self, !self.isListening else { return }
            completion()
            self.removeFromSuperview()
        }
    }

    @objc private func motionChanged() {
        self.updateGlow()
        self.waveform.removeAllAnimations()
        self.drawWave(animated: false)
    }

    func follow(_ take: ChatInputCaretDictation) {
        self.take = take
        self.waveform.removeAnimation(forKey: "level")
        self.drawWave(animated: false)
        take.level = { [weak self, weak take] level in
            guard let self, let take, self.window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
            self.glow?.setLevel(CGFloat(level))
            if self.drawnSampleTime != take.lastWaveformSampleTime {
                self.drawWave(animated: true)
            }
        }
    }

    /// The slide already reveals this panel. The take started in the chat.
    func showOngoingDictation() {
        self.isListening = true
        self.accessibilityElementsHidden = false
        self.isUserInteractionEnabled = true
        self.microphone.alpha = 0
        self.stopButton.alpha = 1
        self.glow?.setLevel(self.take?.waveformSamples.last ?? 0)
    }

    // Let the moving glass light show through the strokes, including at the brightest edge.
    private func updateWaveInk(theme: PresentationTheme) {
        let dark = theme.overallDarkAppearance
        let ink = dark ? UIColor.white : UIColor.black
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.waveInk.colors = [
            ink.withAlphaComponent(dark ? 0.34 : 0.30).cgColor,
            ink.withAlphaComponent(dark ? 0.62 : 0.54).cgColor
        ]
        CATransaction.commit()
    }

    private func drawWave(animated: Bool) {
        let path = CGMutablePath()
        let count = max(0, Int(self.waveform.bounds.width / 5))
        let samples = self.take?.waveformSamples.suffix(count) ?? []
        self.drawnSampleTime = self.take?.lastWaveformSampleTime ?? 0
        for distance in 0 ..< count {
            let level = distance < samples.count ? samples[samples.endIndex - 1 - distance] : 0
            let x = self.waveform.bounds.maxX - CGFloat(distance) * 5 - 2
            let halfHeight: CGFloat = UIAccessibility.isReduceMotionEnabled ? 0.75 : 0.5 + 10 * level * level
            let mid = self.waveform.bounds.midY
            path.move(to: CGPoint(x: x, y: mid - halfHeight))
            path.addLine(to: CGPoint(x: x, y: mid + halfHeight))
        }
        let previous = self.waveform.presentation()?.path ?? self.waveform.path
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.waveform.path = path
        CATransaction.commit()
        if animated, let previous {
            let blend = CABasicAnimation(keyPath: "path")
            blend.fromValue = previous
            blend.toValue = path
            blend.duration = ChatInputCaretDictation.waveformInterval
            self.waveform.add(blend, forKey: "level")
        }
    }
}
