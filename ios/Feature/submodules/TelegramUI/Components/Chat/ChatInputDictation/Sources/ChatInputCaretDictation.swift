import UIKit
import AccountContext
import DeviceAccess
import SwiftSignalKit
import TelegramPresentationData
import Display

/// One take, bound to the UITextInput that owns the insertion point.
/// Keep recognition alive independently of keyboard focus. Only revise text still owned by this take.
public final class ChatInputCaretDictation {
    public typealias Input = UIView & UITextInput

    public static func focusedInput(in view: UIView) -> Input? {
        for child in view.subviews {
            if let input = focusedInput(in: child) { return input }
        }
        guard view.isFirstResponder else { return nil }
        return view as? Input
    }

    private weak var input: Input?
    private var anchor: Int
    private var transferPrefix: String?
    private var pendingTranscript: ChatInputDictationSession.Transcript?
    private var finishedDuringTransfer = false
    private var expectedSelection: NSRange
    private var written = ""
    private var displayedTranscript = ""
    private var leadingSpaceLength = 0
    private var before: String
    private var after: String
    private var lastApplied: ChatInputDictationSession.Transcript?
    private var committed: ChatInputDictationSession.Transcript?
    private var pendingFlush = false
    private var lastVolatileLength = 0
    private(set) var isWriting = false
    private(set) var isStopping = false
    private var ended = false
    private let request = MetaDisposable()
    private let interruption = MetaDisposable()
    private var recorder: ManagedAudioRecorder?
    private var session: ChatInputDictationSession?
    private var backgroundObserver: NSObjectProtocol?

    public var textChanged: ((_ text: String, _ volatileLength: Int, _ location: Int) -> Void)?
    public var level: ((Float) -> Void)?

    // Keep the visual envelope on the take while neither input owns it during navigation.
    public static let waveformInterval: CFTimeInterval = 0.065
    public private(set) var waveformSamples: [CGFloat] = []
    public private(set) var lastWaveformSampleTime: CFTimeInterval = 0
    private var levelSum: CGFloat = 0
    private var levelCount = 0

    private func receiveLevel(_ level: Float) {
        self.levelSum += CGFloat(min(1, max(0, level)))
        self.levelCount += 1
        let now = CACurrentMediaTime()
        if now - self.lastWaveformSampleTime >= Self.waveformInterval {
            self.lastWaveformSampleTime = now
            // At five points per stroke this covers even a full-width iPad toolbar.
            if self.waveformSamples.count == 320 { self.waveformSamples.removeFirst() }
            self.waveformSamples.append(self.levelSum / CGFloat(self.levelCount))
            self.levelSum = 0
            self.levelCount = 0
        }
        self.level?(level)
    }

    public private(set) var downloadProgress: Double?
    public var downloadChanged: ((Double?) -> Void)?
    public var completed: ((ChatInputDictationSession.Failure?) -> Void)?

    public init?(input: Input) {
        guard input.markedTextRange == nil, var selection = input.selectedTextRange else { return nil }
        let beginning = input.beginningOfDocument
        // A newly focused article may report its structural opening token as the caret,
        // one position before its first editable paragraph. Anchor to editable text.
        if input.compare(selection.start, to: beginning) == .orderedAscending {
            let end = input.compare(selection.end, to: beginning) == .orderedAscending ? beginning : selection.end
            guard let editable = input.textRange(from: beginning, to: end) else { return nil }
            input.selectedTextRange = editable
            guard let adjusted = input.selectedTextRange else { return nil }
            selection = adjusted
        }
        self.input = input
        let start = input.offset(from: beginning, to: selection.start)
        let end = input.offset(from: beginning, to: selection.end)
        guard start >= 0, end >= start else { return nil }
        self.anchor = end
        self.expectedSelection = NSRange(location: start, length: end - start)
        let caret = selection.end
        func neighbor(_ distance: Int) -> String {
            guard let other = input.position(from: caret, offset: distance),
                  let range = input.textRange(from: distance < 0 ? other : caret, to: distance < 0 ? caret : other) else { return "" }
            return input.text(in: range) ?? ""
        }
        self.before = neighbor(-1)
        self.after = neighbor(1)
        self.backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.cancel()
        }
    }

    deinit {
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        self.request.dispose()
        self.interruption.dispose()
    }

    public func start(context: AccountContext, languages: ChatInputDictationLanguages, present: @escaping (ViewController, Any?) -> Void) {
        DeviceAccess.authorizeAccess(to: .microphone(.audio), presentationData: context.sharedContext.currentPresentationData.with { $0 },
            present: present, openSettings: context.sharedContext.applicationBindings.openSettings, { [weak self] granted in
            guard let self, !self.ended else { return }
            guard granted, self.input != nil || self.transferPrefix != nil else { self.cancel(); return }
            let signal = context.sharedContext.mediaManager.audioRecorder(resumeData: nil, beginWithTone: false,
                pauseMusicOnRecording: context.sharedContext.currentMediaInputSettings.with { $0.pauseMusicOnRecording },
                applicationBindings: context.sharedContext.applicationBindings, beganWithTone: { _ in })
            self.request.set((signal |> take(1) |> deliverOnMainQueue).startStrict(next: { [weak self] recorder in
                guard let self, !self.ended else { return }
                guard let recorder else { self.end(.unavailable); return }
                let tap = ChatInputDictationRecordingTap(recorder: recorder)
                let session = ChatInputDictationSession(audio: ChatInputDictationDebugOverrides.audio(tap),
                    languages: ChatInputDictationDebugOverrides.languages(languages))
                self.recorder = recorder
                self.session = session
                session.levelUpdated = { [weak self] in self?.receiveLevel($0) }
                session.transcriptUpdated = { [weak self] result, _ in self?.receive(result) }
                session.finished = { [weak self] result in
                    guard let self else { return }
                    self.receive(result)
                    if self.transferPrefix != nil || self.pendingTranscript != nil {
                        self.finishedDuringTransfer = true
                        self.stopRecorder()
                    } else {
                        self.end(nil)
                    }
                }
                session.failed = { [weak self] failure in self?.end(failure) }
                session.downloadProgressUpdated = { [weak self] progress in
                    self?.downloadProgress = progress
                    self?.downloadChanged?(progress)
                }
                recorder.start()
                self.interruption.set((recorder.recordingState |> deliverOnMainQueue).startStrict(next: { [weak self] state in
                    if case .stopped = state { self?.stop() }
                }))
                session.start()
            }))
        })
    }

    private var ownsInsertion: Bool {
        guard let input, input.markedTextRange == nil, let selection = input.selectedTextRange else { return false }
        let start = input.offset(from: input.beginningOfDocument, to: selection.start)
        let length = input.offset(from: selection.start, to: selection.end)
        guard NSRange(location: start, length: length) == self.expectedSelection else { return false }
        guard !self.written.isEmpty else { return true }
        guard let range = self.range(length: self.written.utf16.count, in: input) else { return false }
        return input.text(in: range) == self.written
    }

    /// The user's insertion (including keyboard composition) always wins. The next recognition
    /// update appends only speech after the committed boundary at the new caret.
    private func reanchor(in input: Input) -> Bool {
        guard input.markedTextRange == nil, let selection = input.selectedTextRange else { return false }
        let beginning = input.beginningOfDocument
        let caret = input.compare(selection.end, to: beginning) == .orderedAscending ? beginning : selection.end
        self.anchor = input.offset(from: beginning, to: caret)
        self.expectedSelection = NSRange(location: input.offset(from: beginning, to: selection.start),
                                        length: input.offset(from: selection.start, to: selection.end))
        func neighbor(_ distance: Int) -> String {
            guard let other = input.position(from: caret, offset: distance),
                  let range = input.textRange(from: distance < 0 ? other : caret, to: distance < 0 ? caret : other) else { return "" }
            return input.text(in: range) ?? ""
        }
        self.before = neighbor(-1)
        self.after = neighbor(1)
        self.committed = self.lastApplied
        self.written = ""
        self.displayedTranscript = ""
        self.lastVolatileLength = 0
        self.leadingSpaceLength = 0
        self.textChanged?("", 0, self.anchor)
        return true
    }

    private func newSpeech(in result: ChatInputDictationSession.Transcript) -> String {
        guard let committed, !committed.text.isEmpty else { return result.text }
        let text = result.text
        if text.hasPrefix(committed.text) {
            return String(text.dropFirst(committed.text.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let end = committed.segments.last?.end, !result.segments.isEmpty {
            guard let next = result.segments.first(where: { ($0.start + $0.end) * 0.5 > end }),
                  let range = Range(next.range, in: text) else { return "" }
            return String(text[range.lowerBound...])
        }
        // Some recognizers omit timestamps. Keep already displayed words fixed if the recognizer
        // changes their capitalization, punctuation or spelling after a manual edit.
        let count = committed.text.split(whereSeparator: { $0.isWhitespace }).count
        let rest = text.split(whereSeparator: { $0.isWhitespace }).dropFirst(count)
        return rest.first.map { String(text[$0.startIndex...]) } ?? ""
    }

    public func checkInsertion() {
        guard !self.isWriting, !self.ended, self.transferPrefix == nil, self.pendingTranscript != nil,
              !self.pendingFlush else { return }
        self.pendingFlush = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingFlush = false
            if let pending = self.pendingTranscript {
                self.receive(pending)
                if self.finishedDuringTransfer && self.pendingTranscript == nil { self.end(nil) }
            }
        }
    }

    private func range(length: Int, in input: Input) -> UITextRange? {
        guard let start = input.position(from: input.beginningOfDocument, offset: self.anchor),
              let end = input.position(from: start, offset: length) else { return nil }
        return input.textRange(from: start, to: end)
    }

    /// Commit the visible take into the document snapshot, while the recognizer keeps listening.
    public func detachForEditor() -> Bool {
        guard !self.ended, !self.isStopping, let input, self.ownsInsertion || self.reanchor(in: input),
              let start = self.range(length: 0, in: input)?.start,
              let prefix = input.textRange(from: input.beginningOfDocument, to: start) else { return false }
        self.transferPrefix = input.text(in: prefix) ?? ""
        self.input = nil
        self.level = nil
        self.textChanged = nil
        self.downloadChanged = nil
        self.completed = nil
        return true
    }

    /// The rich document includes structural positions between paragraphs. Match the visible
    /// prefix as well as the inserted words before allowing the recognizer to revise the take.
    public func resume(in input: Input, restoreVisibleText: (String, Int) -> Void) -> Bool {
        guard !self.ended, let prefix = self.transferPrefix else { return false }
        let beginning = input.beginningOfDocument
        let limit = input.offset(from: beginning, to: input.endOfDocument)
        var low = 0
        var high = limit
        while low < high {
            let mid = low + (high - low) / 2
            guard let pos = input.position(from: beginning, offset: mid),
                  let range = input.textRange(from: beginning, to: pos) else { return false }
            if (input.text(in: range) ?? "").utf16.count < prefix.utf16.count { low = mid + 1 } else { high = mid }
        }
        guard low <= limit else { return false }
        for offset in low...limit {
            self.anchor = offset
            guard let range = self.range(length: self.written.utf16.count, in: input),
                  let leading = input.textRange(from: beginning, to: range.start),
                  input.text(in: leading) ?? "" == prefix else { break }
            guard input.text(in: range) ?? "" == self.written else { continue }
            guard let caret = input.textRange(from: range.end, to: range.end) else { return false }
            // Some document positions snap across structural tokens to the first editable
            // character of a paragraph. Keep the resolved position, not the probe offset.
            self.anchor = input.offset(from: beginning, to: range.start)
            self.input = input
            input.selectedTextRange = caret
            self.expectedSelection = NSRange(location: input.offset(from: beginning, to: caret.end), length: 0)
            self.transferPrefix = nil
            restoreVisibleText(self.displayedTranscript, self.anchor + self.leadingSpaceLength)
            if let pending = self.pendingTranscript {
                self.pendingTranscript = nil
                self.receive(pending)
            }
            if self.finishedDuringTransfer && self.pendingTranscript == nil { self.end(nil) }
            return true
        }
        return false
    }

    /// A compact composer may flatten an editor block. Its committed text is already in
    /// the draft, so append only recognition after the handoff if the old range cannot map.
    public func resumeAtCurrentCaret(in input: Input) -> Bool {
        guard !self.ended, self.transferPrefix != nil, self.reanchor(in: input) else { return false }
        self.input = input
        self.transferPrefix = nil
        if let pending = self.pendingTranscript {
            self.pendingTranscript = nil
            self.receive(pending)
        }
        if self.finishedDuringTransfer && self.pendingTranscript == nil { self.end(nil) }
        return true
    }

    private func receive(_ result: ChatInputDictationSession.Transcript) {
        guard !self.ended else { return }
        if self.transferPrefix != nil {
            self.pendingTranscript = result
            return
        }
        guard let input, input.window != nil, input.markedTextRange == nil, input.selectedTextRange != nil else {
            self.pendingTranscript = result
            return
        }
        self.pendingTranscript = nil
        self.isWriting = true
        defer { self.isWriting = false }
        if !self.ownsInsertion && !self.reanchor(in: input) {
            self.pendingTranscript = result
            return
        }
        let transcript = self.newSpeech(in: result)
        self.lastApplied = result
        let prefix = !transcript.isEmpty && self.before.last.map { !$0.isWhitespace } == true && transcript.first?.isPunctuation == false ? " " : ""
        let suffix = !transcript.isEmpty && self.after.first.map { $0.isLetter || $0.isNumber } == true ? " " : ""
        let value = prefix + transcript + suffix
        let tail = result.volatile.components(separatedBy: .whitespacesAndNewlines).last ?? ""
        let volatileLength = min(transcript.utf16.count, tail.utf16.count)
        guard value != self.written || volatileLength != self.lastVolatileLength else { return }
        if value != self.written {
            // Leave stable text, formatting and emoji in place. Ordinary text edits remain usable
            // by the keyboard and by the sticker panel between successive speech hypotheses.
            var prefixEnd = value.startIndex
            for (old, new) in zip(self.written, value) {
                guard old.utf16.elementsEqual(new.utf16) else { break }
                prefixEnd = value.index(after: prefixEnd)
            }
            let offset = value[..<prefixEnd].utf16.count
            let beginning = input.beginningOfDocument
            guard let oldRange = self.range(length: self.written.utf16.count, in: input),
                  let changed = input.position(from: oldRange.start, offset: offset),
                  let range = input.textRange(from: changed, to: oldRange.end) else { return }
            self.anchor = input.offset(from: beginning, to: oldRange.start)
            let replacement = String(value[prefixEnd...])
            input.replace(range, withText: replacement)
            if let caret = input.position(from: input.beginningOfDocument, offset: self.anchor + value.utf16.count),
               let finalSelection = input.textRange(from: caret, to: caret) {
                input.selectedTextRange = finalSelection
            }
            if let selection = input.selectedTextRange {
                self.expectedSelection = NSRange(location: input.offset(from: input.beginningOfDocument, to: selection.start),
                                                length: input.offset(from: selection.start, to: selection.end))
            }
        }
        self.written = value
        self.displayedTranscript = transcript
        self.leadingSpaceLength = prefix.utf16.count
        self.lastVolatileLength = volatileLength
        self.textChanged?(transcript, volatileLength, self.anchor + self.leadingSpaceLength)
    }

    public func stop() {
        guard !self.ended, !self.isStopping else { return }
        self.isStopping = true
        guard let session, self.downloadProgress == nil else {
            // Nothing is transcribing during a visible model download. Keep the current draft.
            self.cancel()
            return
        }
        self.stopRecorder()
        session.stop()
    }

    public func cancel() {
        guard !self.ended else { return }
        self.session?.cancel()
        self.end(nil)
    }

    private func stopRecorder() {
        self.recorder?.stop()
        self.recorder = nil
    }

    private func end(_ failure: ChatInputDictationSession.Failure?) {
        guard !self.ended else { return }
        self.ended = true
        self.request.dispose()
        self.interruption.dispose()
        self.stopRecorder()
        self.completed?(failure)
    }
}
