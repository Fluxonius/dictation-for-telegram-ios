import UIKit
import RichTextEditorUIKit
import Display
import ComponentFlow
import GlassBackgroundComponent
import ChatInputDictation
import ChatPresentationInterfaceState
import TelegramPresentationData
import UndoUI

/// Dictation launched from the chat caret menu.
final class ChatDraftDictation {
    private weak var panel: ChatTextInputPanelNode?
    private var wave: ChatInputDictationSendWaveView?
    private let words = ChatInputDictationTextEffect(softWordArrival: true)
    private var glow: ChatInputDictationGlowView?
    private(set) var session: ChatInputCaretDictation?

    init(panel: ChatTextInputPanelNode) {
        self.panel = panel
    }

    func start(continuing take: ChatInputCaretDictation? = nil) {
        guard let panel, let context = panel.context, let state = panel.presentationInterfaceState,
              self.session == nil, take != nil || panel.offersDraftDictation else { take?.cancel(); return }
        if case .media = state.inputMode {
            panel.interfaceInteraction?.updateInputModeAndDismissedButtonKeyboardMessageId { state in
                return (.text, state.keyboardButtonsMessage?.id)
            }
        }
        if take != nil { panel.ensureFocused() }
        guard let node = panel.richTextInputNode else { take?.cancel(); return }
        if ChatInputCaretDictation.focusedInput(in: node.inputView) == nil { panel.ensureFocused() }
        guard let input = ChatInputCaretDictation.focusedInput(in: node.inputView), let session = take ?? ChatInputCaretDictation(input: input) else { take?.cancel(); return }
        self.session = session
        self.words.textView = node.glyphHostTextView
        self.words.canvasWordLayout = nil
        if self.words.textView == nil {
            var ancestor: UIView? = input
            while let view = ancestor {
                if let editor = view as? RichTextEditorView {
                    self.words.canvasWordLayout = { [weak editor] in editor?.dictationWordLayout($0) }
                    break
                }
                ancestor = view.superview
            }
        }
        self.words.fieldView = panel.textInputContainerBackgroundView
        self.words.apply = { [weak panel] runs in
            panel?.richTextInputNode?.setTransientTextColors(runs.map { (range: $0.range, color: $0.color) })
        }
        session.textChanged = { [weak self] text, volatileLength, location in
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            self?.words.setText(text, volatileLength: volatileLength, location: location)
        }
        session.level = { [weak self] value in
            self?.wave?.setLevel(CGFloat(value))
            self?.glow?.setLevel(CGFloat(value))
        }
        session.downloadChanged = { [weak panel] _ in panel?.requestLayout() }
        session.completed = { [weak self, weak panel] failure in
            guard let self else { return }
            self.finish()
            if let failure {
                let message = chatInputDictationFailureText(failure, speechDenied: state.strings.Chat_Dictation_ErrorSpeechDenied, unavailable: state.strings.Chat_Dictation_ErrorUnavailable, generic: state.strings.Chat_Dictation_ErrorGeneric)
                panel?.interfaceInteraction?.displayUndo(.info(title: nil, text: message, timeout: nil, customUndoText: nil))
            }
        }
        if take != nil {
            if !session.resume(in: input, restoreVisibleText: { [weak self] text, location in
                self?.words.resetText(text, location: location)
            }) && !session.resumeAtCurrentCaret(in: input) {
                self.finish()
                session.cancel()
                return
            }
            panel.requestLayout()
            return
        }
        panel.requestLayout()
        session.start(context: context, languages: panel.dictation.dictationLanguages(), present: { [weak panel] overlay, _ in
            panel?.interfaceInteraction?.presentGlobalOverlayController(overlay, nil)
        })
    }

    func takeForEditor() -> ChatInputCaretDictation? {
        guard let session, session.detachForEditor() else { return nil }
        self.finish()
        return session
    }

    private func finish() {
        self.session = nil
        self.words.clear()
        self.finishGlow()
        if let wave {
            wave.settle { [weak self, weak wave] in
                guard let self, let wave, self.wave === wave, self.session == nil else { return }
                self.wave = nil
                wave.removeFromSuperview()
                self.panel?.sendActionButtons.sendIconHidden = false
            }
        }
        self.panel?.requestLayout()
    }

    private func finishGlow() {
        guard let glow = self.glow else { return }
        self.glow = nil
        glow.setListening(false)
        if glow.window == nil || UIAccessibility.isReduceMotionEnabled {
            glow.removeFromSuperview()
            glow.interiorView.removeFromSuperview()
        } else {
            glow.becameIdle = { [weak glow] in
                glow?.removeFromSuperview()
                glow?.interiorView.removeFromSuperview()
            }
            glow.fadeOut(duration: 0.24)
        }
    }

    func layout(visible: Bool, fieldFrame: CGRect, cornerRadius: CGFloat, actionFrame: CGRect, state: ChatPresentationInterfaceState, transition: ContainedViewLayoutTransition) {
        guard let panel else { return }
        guard visible else { return }
        self.session?.checkInsertion()
        let field = panel.textInputContainerBackgroundView.contentView
        guard self.session != nil else { return }
        let buttons = panel.sendActionButtons
        let accent = buttons.customSendColor ?? state.theme.chat.inputPanel.panelControlAccentColor
        self.words.updateColors(baseColor: state.theme.chat.inputPanel.primaryTextColor, accentColor: accent)
        let bounds = buttons.sendContainerNode.bounds
        let wave = self.wave ?? ChatInputDictationSendWaveView()
        if self.wave == nil {
            self.wave = wave
            buttons.sendContainerNode.view.addSubview(wave)
            wave.startOnGlyph()
        }
        buttons.sendIconHidden = true
        wave.frame = bounds
        wave.update(size: bounds.size, color: chatInputDictationSendGlyphColor(theme: state.theme), icon: buttons.sendButton.imageNode.image, iconCenter: bounds.center)
        wave.setListening(!UIAccessibility.isReduceMotionEnabled)
        if UIAccessibility.isReduceMotionEnabled {
            self.finishGlow()
        } else if let glow = self.glow {
            glow.layout(fieldFrame: fieldFrame, cornerRadius: cornerRadius, accentColor: accent, isDark: state.theme.overallDarkAppearance, transition: transition)
        } else {
            let glow = ChatInputDictationGlowView()
            self.glow = glow
            field.insertSubview(glow.interiorView, at: 0)
            panel.view.insertSubview(glow, aboveSubview: panel.glassBackgroundContainer)
            glow.layout(fieldFrame: fieldFrame, cornerRadius: cornerRadius, accentColor: accent, isDark: state.theme.overallDarkAppearance, transition: .immediate)
            glow.start(origin: panel.view.convert(actionFrame.center, to: glow))
        }
    }
}
