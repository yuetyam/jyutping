import SwiftUI
import Combine
import CommonExtensions
import CoreIME

final class KeyboardViewController: UIInputViewController, ObservableObject {

        private func layoutMotherBoard() {
                let screenSize: CGSize = fetchAvailableSize()
                adoptKeyboardInterface(screenSize: screenSize)
                updateTopBarHeight()
                let rowHeight: CGFloat = keyboardInterface.keyHeightUnit(of: screenSize) + keyHeightOffset
                let rowCount: CGFloat = (keyboardInterface.isLargePad || needsNumberRow) ? 5 : 4
                keyboardHeight = (rowHeight * rowCount) + topBarHeight
                view.subviews.forEach({ $0.removeFromSuperview() })
                children.forEach({ $0.removeFromParent() })
                let board = UIHostingController(rootView: KeyboardRootView().environmentObject(self))
                board.view.translatesAutoresizingMaskIntoConstraints = false
                addChild(board)
                view.addSubview(board.view)
                viewHeightConstraint = view.heightAnchor.constraint(equalToConstant: keyboardHeight)
                NSLayoutConstraint.activate([
                        board.view.topAnchor.constraint(equalTo: view.topAnchor),
                        board.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                        board.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                        board.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                        viewHeightConstraint
                ])
                board.view.backgroundColor = view.backgroundColor
                board.didMove(toParent: self)
        }
        private lazy var viewHeightConstraint: NSLayoutConstraint = NSLayoutConstraint()
        private func updateViewHeightConstraint() {
                guard abs(viewHeightConstraint.constant - keyboardHeight) > 1 else { return }
                viewHeightConstraint.constant = keyboardHeight
                view.setNeedsLayout()
        }
        private func prepareKeyboard() {
                let screenSize: CGSize = fetchAvailableSize()
                adoptKeyboardInterface(screenSize: screenSize)
                updateKeyboardSize(screenSize: screenSize)
                updateGlobeKeyState()
                responsiveKeyboard()
                InputMemory.prepare()
                Engine.prepare()
                instantiateHapticFeedbacks()
                hasText = textDocumentProxy.hasText
                isKeyboardPrepared = true
                Task {
                        await obtainSupplementaryLexicon()
                }
        }
        private lazy var isKeyboardPrepared: Bool = false
        override func viewDidLoad() {
                super.viewDidLoad()
                registerForTraitChanges([UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self, UITraitUserInterfaceIdiom.self]) { (controller: KeyboardViewController, _: UITraitCollection) in
                        guard controller.isKeyboardPrepared else { return }
                        controller.adoptKeyboardInterface()
                        controller.updateKeyboardSize()
                        controller.updateGlobeKeyState()
                }
        }
        override func viewWillAppear(_ animated: Bool) {
                super.viewWillAppear(animated)
                if isKeyboardPrepared.negative {
                        layoutMotherBoard()
                }
        }
        override func viewDidAppear(_ animated: Bool) {
                super.viewDidAppear(animated)
                if isKeyboardPrepared.negative {
                        prepareKeyboard()
                }
        }
        private func responsiveKeyboard(for keyboardType: UIKeyboardType? = nil) {
                let keyboardType: UIKeyboardType = keyboardType ?? textDocumentProxy.keyboardType ?? .default
                let suitableInputMethodMode = keyboardType.inputMethodMode
                let suitableKeyboardForm = keyboardType.keyboardForm
                if inputMethodMode != suitableInputMethodMode {
                        if suitableInputMethodMode.isABC {
                                toggleInputMethodMode()
                        }
                }
                if keyboardForm != suitableKeyboardForm {
                        updateKeyboardForm(to: suitableKeyboardForm)
                }
        }

        override func textDidChange(_ textInput: UITextInput?) {
                super.textDidChange(textInput)
                guard isKeyboardPrepared else { return }
                let containsText: Bool = textInput?.hasText ?? textDocumentProxy.hasText
                hasText = containsText
                let didUserClearTextField: Bool = containsText.negative && inputStage.isBuffering
                if didUserClearTextField {
                        clearBuffer()
                }
        }
        private lazy var hasText: Bool? = nil {
                didSet {
                        guard oldValue.isNotNil else { return }
                        guard hasText != oldValue else { return }
                        refreshEnterKey()
                }
        }

        override func viewWillDisappear(_ animated: Bool) {
                super.viewWillDisappear(animated)
                isKeyboardPrepared = false
                InputMemoryTransferController.shared.cancelExport()
                releaseHapticFeedbacks()
                view.subviews.forEach({ $0.removeFromSuperview() })
                children.forEach({ $0.removeFromParent() })
                clearBuffer()
        }


        // MARK: - Mark & Input

        private lazy var text2mark: String = String.empty {
                didSet {
                        guard canMarkText else { return }
                        markText()
                }
        }
        private func markText() {
                if text2mark.isEmpty {
                        textDocumentProxy.setMarkedText(String.empty, selectedRange: NSRange(location: 0, length: 0))
                        textDocumentProxy.unmarkText()
                } else {
                        textDocumentProxy.setMarkedText(text2mark, selectedRange: NSRange(location: text2mark.utf16.count, length: 0))
                }
        }
        private lazy var canMarkText: Bool = true {
                didSet {
                        guard canMarkText else { return }
                        markText()
                }
        }

        private func input(_ text: String) {
                guard text.isNotEmpty else { return }
                canMarkText = false
                performInput(text)
        }
        private func inputBufferText(followedBy text2insert: String? = nil) {
                let text: String = {
                        guard let text2insert, text2insert.isNotEmpty else { return joinedBufferTexts() }
                        return joinedBufferTexts() + text2insert
                }()
                guard text.isNotEmpty else { return }
                canMarkText = false
                clearBuffer()
                performInput(text)
        }
        private func performInput(_ text: String) {
                let previousContext: String = textDocumentProxy.documentContextBeforeInput ?? String.empty
                if previousContext.isEmpty {
                        textDocumentProxy.setMarkedText(String.empty, selectedRange: NSRange(location: 0, length: 0))
                        Task {
                                try? await Task.sleep(for: .milliseconds(10)) // 0.01s
                                textDocumentProxy.insertText(text)
                                try? await Task.sleep(for: .milliseconds(10)) // 0.01s
                                hasText = true
                                canMarkText = true
                        }
                } else {
                        defer {
                                Task {
                                        try? await Task.sleep(for: .milliseconds(10)) // 0.01s
                                        textDocumentProxy.setMarkedText(String.zeroWidthSpace, selectedRange: NSRange(location: String.zeroWidthSpace.utf16.count, length: 0))
                                        try? await Task.sleep(for: .milliseconds(10)) // 0.01s
                                        canMarkText = true
                                }
                        }
                        textDocumentProxy.setMarkedText(text, selectedRange: NSRange(location: text.utf16.count, length: 0))
                        textDocumentProxy.unmarkText()
                        let previousLength: Int = previousContext.count
                        let currentContext: String = textDocumentProxy.documentContextBeforeInput ?? String.empty
                        guard currentContext.count == previousLength else { return }
                        guard currentContext == previousContext else { return }
                        textDocumentProxy.insertText(text)
                }
        }


        // MARK: - Buffer

        @Published private(set) var inputStage: InputStage = .standby
        @Published private(set) var isReverseLookup: Bool = false
        private func updateReverseLookupState(to isLookup: Bool) {
                if isReverseLookup != isLookup {
                        isReverseLookup = isLookup
                }
        }

        private lazy var inputLengthSequence: [Int] = []
        private lazy var pulses: [InputPulse] = [] {
                didSet {
                        switch (oldValue.isEmpty, pulses.isEmpty) {
                        case (true, true):
                                inputStage = .standby
                        case (true, false):
                                inputStage = .starting
                                refreshEnterKey()
                        case (false, false):
                                inputStage = .ongoing
                                if keyboardLayout.isNineKey &&
                                        selectedSyllables.isNotEmpty &&
                                        pulses.count == (oldValue.count - 1) {
                                        selectedSyllables = []
                                }
                        case (false, true):
                                inputStage = .ending
                                suggestionTask?.cancel()
                                candidates = []
                                text2mark = String.empty
                                clearSidebarSyllables()
                                if keyboardForm.isDedicatedStroke {
                                        updateKeyboardForm(to: .primary)
                                }
                                ensureCompositionType(to: .primary)
                                refreshEnterKey()
                                if Options.isInputMemoryOn && selectedLexicons.isNotEmpty {
                                        let concatenated = selectedLexicons.filter(\.isCantonese).joined()
                                        concatenated.flatMap(InputMemory.handle(_:))
                                }
                                selectedLexicons = []
                        }
                        switch pulses.first {
                        case .none:
                                updateReverseLookupState(to: false)
                        case .some(let pulse) where pulse.isReverseLookupTrigger:
                                updateReverseLookupState(to: true)
                                let trigger: VirtualInputKey? = switch pulse {
                                case .basic(let event): event.key
                                case .ambiguous(let event): event.keys.first
                                case .combined: nil
                                }
                                guard let trigger else { return }
                                switch trigger {
                                case .letterR:
                                        updateReverseLookupState(to: true)
                                        if keyboardLayout.isNineKey {
                                                nineKeyPinyinReverseLookup()
                                        } else {
                                                ensureCompositionType(to: .pinyin)
                                                pinyinReverseLookup()
                                        }
                                case .letterV:
                                        updateReverseLookupState(to: true)
                                        ensureCompositionType(to: .cangjie)
                                        cangjieReverseLookup()
                                case .letterX:
                                        updateReverseLookupState(to: true)
                                        if strokeLayout.isDedicated && keyboardForm.isDedicatedStroke.negative {
                                                updateKeyboardForm(to: .dedicatedStroke)
                                        } else {
                                                ensureCompositionType(to: .stroke)
                                        }
                                        strokeReverseLookup()
                                case .letterQ:
                                        updateReverseLookupState(to: true)
                                        if keyboardLayout.isNineKey {
                                                nineKeyStructureReverseLookup()
                                        } else if keyboardLayout.isAmbiguous {
                                                structureAmbiguouslyReverseLookup()
                                        } else {
                                                structureReverseLookup()
                                        }
                                default:
                                        break
                                }
                        case .basic, .ambiguous:
                                updateReverseLookupState(to: false)
                                if keyboardLayout.isAmbiguous {
                                        ambiguouslySuggest()
                                } else {
                                        suggest()
                                }
                        case .combined:
                                updateReverseLookupState(to: false)
                                nineKeySuggest()
                        }
                }
        }
        private func joinedBufferTexts() -> String {
                return pulses.map({ pulse -> String in
                        switch pulse {
                        case .basic(let event):
                                return event.isCapitalized ? event.key.text.uppercased() : event.key.text
                        case .ambiguous(let event):
                                let firstText = event.keys.first?.text ?? String.empty
                                return event.case.isCapitalized ? firstText.uppercased() : firstText
                        case .combined(let combo):
                                return combo.letters.first ?? String.empty
                        }
                }).joined()
        }
        private func clearBuffer() {
                inputLengthSequence = []
                pulses = []
        }

        func handle(_ key: VirtualInputKey, isCapitalized: Bool? = nil) {
                let isCapitalized: Bool = isCapitalized ?? keyboardCase.isCapitalized
                defer {
                        adjustKeyboard()
                }
                lazy var text: String = isCapitalized ? key.text.uppercased() : key.text
                let isCantoneseComposeMode: Bool = inputMethodMode.isCantonese && keyboardForm.isBufferable
                guard isCantoneseComposeMode else {
                        textDocumentProxy.insertText(text)
                        return
                }
                let shouldAppendKey: Bool = key.isLetter || (inputStage.isBuffering && (key.isToneNumber || key.isApostrophe))
                guard shouldAppendKey else {
                        if inputStage.isBuffering {
                                inputBufferText(followedBy: text)
                        } else {
                                textDocumentProxy.insertText(text)
                        }
                        return
                }
                inputLengthSequence.append(1)
                if keyboardLayout.isAmbiguous {
                        let newEvent = AmbiguousInputEvent(keys: [key], case: keyboardCase)
                        pulses.append(.ambiguous(newEvent))
                } else {
                        let newEvent = BasicInputEvent(key: key, case: keyboardCase)
                        pulses.append(.basic(newEvent))
                }
        }
        private func process(keys: [VirtualInputKey], isCapitalized: Bool) {
                guard let firstKey = keys.first else { return }
                defer {
                        adjustKeyboard()
                }
                lazy var text: String = isCapitalized ? keys.map(\.text).joined().uppercased() : keys.map(\.text).joined()
                let isCantoneseComposeMode: Bool = inputMethodMode.isCantonese && keyboardForm.isBufferable
                guard isCantoneseComposeMode else {
                        textDocumentProxy.insertText(text)
                        return
                }
                let shouldAppendKey: Bool = firstKey.isLetter || (inputStage.isBuffering && (firstKey.isToneNumber || firstKey.isApostrophe))
                guard shouldAppendKey else {
                        if inputStage.isBuffering {
                                inputBufferText(followedBy: text)
                        } else {
                                textDocumentProxy.insertText(text)
                        }
                        return
                }
                guard keyboardLayout.isAmbiguous.negative else {
                        inputLengthSequence.append(1)
                        let newEvent = AmbiguousInputEvent(keys: Set(keys), case: keyboardCase)
                        pulses.append(.ambiguous(newEvent))
                        return
                }
                let keyCase = keyboardCase
                lazy var isTrailingLetterW: Bool = switch pulses.last {
                case .basic(let event) where (event.key == .letterW): true
                default: false
                }
                let isDoubleTappingKeyGW: Bool = keyboardLayout.isTripleStroke && (keys == VirtualInputKey.GWInputKeys) && (inputLengthSequence.last == 2) && isTrailingLetterW
                if isDoubleTappingKeyGW {
                        let newEvents = VirtualInputKey.KWInputKeys.map({ BasicInputEvent(key: $0, case: keyCase) })
                        let newPulses = newEvents.map({ InputPulse.basic($0) })
                        pulses = pulses.dropLast(2) + newPulses
                } else {
                        inputLengthSequence.append(keys.count)
                        let newEvents = keys.map({ BasicInputEvent(key: $0, case: keyCase) })
                        let newPulses = newEvents.map({ InputPulse.basic($0) })
                        pulses += newPulses
                }
        }
        private func appendBufferText(_ text: String) {
                guard let isCapitalized = text.first?.isUppercase else { return }
                let keys = text.lowercased().compactMap(VirtualInputKey.matchInputKey(for:))
                switch keys.count {
                case 0: return
                case 1: keys.first.flatMap({ handle($0, isCapitalized: isCapitalized) })
                default: process(keys: keys, isCapitalized: isCapitalized)
                }
        }

        func nineKeyHandle(_ combo: KeypadCombo) {
                pulses.append(.combined(combo))
        }
        func nineKeyProcess(_ virtual: VirtualInputKey? = nil) {
                let virtual: VirtualInputKey = virtual ?? VirtualInputKey.letterR
                guard virtual.isApostrophe.negative else { return } // Apostrophe support is not yet implemented
                let event = BasicInputEvent(key: virtual, case: .lowercased)
                pulses.append(.basic(event))
        }

        @Published private(set) var sidebarSyllables: [SidebarSyllable] = []
        private lazy var selectedSyllables: [SidebarSyllable] = []
        func handleSidebarTapping(at index: Int) {
                guard let item = sidebarSyllables.fetch(index) else { return }
                let shouldClearSelected: Bool = item.isSelected && index < (selectedSyllables.count - 1)
                if shouldClearSelected {
                        selectedSyllables = []
                } else {
                        sidebarSyllables.remove(at: index)
                        let newSyllable = SidebarSyllable(text: item.text, isSelected: item.isSelected.negative)
                        sidebarSyllables.insert(newSyllable, at: index)
                        sidebarSyllables.sort(by: { $0.isSelected && $1.isSelected.negative })
                        selectedSyllables = sidebarSyllables.filter(\.isSelected)
                }
                updateSidebarSyllables()
        }
        private func updateSidebarSyllables(shouldRefresh: Bool = false) {
                guard shouldRefresh.negative && selectedSyllables.isNotEmpty else {
                        candidates = nineKeyCachedCandidates
                        sidebarSyllables = candidates.compactMap({ $0.isNotCantonese ? nil : $0.lexicon.romanization.split(separator: Character.space).first?.dropLast() })
                                .distinct()
                                .map({ SidebarSyllable(text: String($0), isSelected: false) })
                        return
                }
                let selected = selectedSyllables.map(\.text)
                let selectedCount: Int = selectedSyllables.count
                candidates = nineKeyCachedCandidates.filter({ item -> Bool in
                        let syllables = item.lexicon.romanization.strippedTones().split(separator: Character.space).map({ String($0) })
                        return (syllables.count < selectedCount) ? selected.starts(with: syllables) : syllables.starts(with: selected)
                })
                if let firstLexicon = candidates.first?.lexicon,
                   firstLexicon.inputCount == pulses.count,
                   firstLexicon.mark != text2mark {
                        text2mark = firstLexicon.mark
                }
                let selectedLength = selected.reduce(0, { $0 + $1.count })
                guard selectedLength < pulses.count else {
                        sidebarSyllables = selectedSyllables
                        return
                }
                let leadingLength = selectedLength + selectedCount
                let newSyllables = candidates.compactMap({ $0.lexicon.romanization.strippedTones().dropFirst(leadingLength).split(separator: Character.space).first })
                        .distinct()
                        .map({ SidebarSyllable(text: String($0), isSelected: false) })
                sidebarSyllables = selectedSyllables + newSyllables
        }
        private func clearSidebarSyllables() {
                sidebarSyllables = []
                selectedSyllables = []
        }


        // MARK: - Operations

        func operate(_ operation: Operation) {
                lazy var shouldAdjustKeyboard: Bool = true
                defer {
                        if shouldAdjustKeyboard {
                                adjustKeyboard()
                        }
                }
                switch operation {
                case .input(let text):
                        textDocumentProxy.insertText(text)
                case .process(let text):
                        let isCantoneseComposeMode: Bool = inputMethodMode.isCantonese && keyboardForm.isBufferable
                        guard isCantoneseComposeMode else {
                                textDocumentProxy.insertText(text)
                                return
                        }
                        let isLetters: Bool = text.first?.isBasicLatinLetter ?? false
                        let shouldAppendText: Bool = isLetters || (inputStage.isBuffering && (text.first?.isCantoneseToneDigit ?? false))
                        if shouldAppendText {
                                appendBufferText(text)
                        } else if inputStage.isBuffering {
                                inputBufferText(followedBy: text)
                        } else {
                                textDocumentProxy.insertText(text)
                        }
                case .space:
                        guard inputMethodMode.isCantonese else {
                                textDocumentProxy.insertText(String.space)
                                return
                        }
                        guard inputStage.isBuffering else {
                                let text: String = (keyboardCase == .uppercased) ? String.fullWidthSpace : String.space
                                textDocumentProxy.insertText(text)
                                return
                        }
                        if let candidate = candidates.first {
                                input(candidate.text)
                                aftercareSelected(candidate)
                        } else {
                                inputBufferText()
                                refreshEnterKey()
                        }
                case .doubleSpace:
                        if inputStage.isBuffering {
                                if let candidate = candidates.first {
                                        input(candidate.text)
                                        aftercareSelected(candidate)
                                } else {
                                        inputBufferText()
                                        refreshEnterKey()
                                }
                        } else {
                                // TODO: Double-space shortcut
                                /*
                                let hasSpaceAhead: Bool = textDocumentProxy.documentContextBeforeInput?.hasSuffix(String.space) ?? false
                                if hasSpaceAhead {
                                        textDocumentProxy.deleteBackward()
                                        let shortcutText: String = inputMethodMode.isABC ? ". " : "。"
                                        textDocumentProxy.insertText(shortcutText)
                                } else {
                                        textDocumentProxy.insertText(String.space)
                                }
                                */
                                textDocumentProxy.insertText(String.space)
                        }
                case .backspace:
                        if inputStage.isBuffering {
                                switch keyboardLayout {
                                case .qwerty, .fourteenKey, .fifteenKey, .eighteenKey, .nineteenKey, .twentyOneKey:
                                        inputLengthSequence = inputLengthSequence.dropLast()
                                        pulses = pulses.dropLast()
                                case .tripleStroke:
                                        guard let lastInputLength = inputLengthSequence.last else { return }
                                        inputLengthSequence = inputLengthSequence.dropLast()
                                        pulses = pulses.dropLast(lastInputLength)
                                case .nineKey:
                                        pulses = pulses.dropLast()
                                }
                        } else {
                                textDocumentProxy.deleteBackward()
                        }
                case .clearBuffer:
                        clearBuffer()
                case .return:
                        if keyboardForm.isDedicatedStroke, let candidate = candidates.first {
                                input(candidate.text)
                                aftercareSelected(candidate)
                        } else if inputStage.isBuffering {
                                inputBufferText()
                                refreshEnterKey()
                        } else {
                                textDocumentProxy.insertText(String.newLine)
                        }
                case .shift:
                        let newCase: KeyboardCase = {
                                switch keyboardCase {
                                case .lowercased:
                                        return .uppercased
                                case .uppercased:
                                        return .lowercased
                                case .capsLocked:
                                        return .lowercased
                                }
                        }()
                        updateKeyboardCase(to: newCase)
                        shouldAdjustKeyboard = false
                case .doubleShift:
                        let newCase: KeyboardCase = {
                                switch keyboardCase {
                                case .lowercased:
                                        return .capsLocked
                                case .uppercased:
                                        return .capsLocked
                                case .capsLocked:
                                        return .lowercased
                                }
                        }()
                        updateKeyboardCase(to: newCase)
                        shouldAdjustKeyboard = false
                case .tab:
                        if inputStage.isBuffering {
                                inputBufferText(followedBy: String.tab)
                        } else {
                                textDocumentProxy.insertText(String.tab)
                        }
                case .dismiss:
                        dismissKeyboard()
                        shouldAdjustKeyboard = false
                case .select(let candidate):
                        input(candidate.text)
                        aftercareSelected(candidate)
                case .copyAllText:
                        let didCopyText: Bool = textDocumentProxy.copyAllText()
                        if didCopyText {
                                updateClipboardEmpty(to: false)
                        }
                        shouldAdjustKeyboard = false
                case .cutAllText:
                        let didCutText: Bool = textDocumentProxy.cutAllText()
                        if didCutText {
                                updateClipboardEmpty(to: false)
                        }
                case .clearAllText:
                        textDocumentProxy.clearAllText()
                case .convertAllText:
                        textDocumentProxy.convertAllText()
                case .clearClipboard:
                        UIPasteboard.general.items.removeAll()
                        updateClipboardEmpty(to: true)
                        shouldAdjustKeyboard = false
                case .paste:
                        if UIPasteboard.general.hasStrings {
                                if let text = UIPasteboard.general.string, text.isNotEmpty {
                                        textDocumentProxy.insertText(text)
                                        updateClipboardEmpty(to: false)
                                } else {
                                        shouldAdjustKeyboard = false
                                }
                        } else {
                                updateClipboardEmpty(to: true)
                                shouldAdjustKeyboard = false
                        }
                case .moveCursorBackward:
                        textDocumentProxy.moveBackward()
                case .moveCursorForward:
                        textDocumentProxy.moveForward()
                case .jumpToHead:
                        textDocumentProxy.jumpToHead()
                case .jumpToTail:
                        textDocumentProxy.jumpToTail()
                case .forwardDelete:
                        guard let offset = textDocumentProxy.documentContextAfterInput?.first?.utf16.count else { return }
                        textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
                        textDocumentProxy.deleteBackward()
                }
        }
        private func aftercareSelected(_ candidate: Candidate) {
                if candidate.isCantonese {
                        selectedLexicons.append(candidate.lexicon)
                } else {
                        selectedLexicons = []
                }
                func isApostrophe(_ pulse: InputPulse?) -> Bool {
                        guard let pulse else { return false }
                        switch pulse {
                        case .basic(let event) where event.key.isApostrophe: return true
                        default: return false
                        }
                }
                switch keyboardLayout {
                case .qwerty, .tripleStroke, .fourteenKey, .fifteenKey, .eighteenKey, .nineteenKey, .twentyOneKey:
                        if isReverseLookup {
                                var tail = pulses.dropFirst(candidate.lexicon.inputCount + 1)
                                while isApostrophe(tail.first) {
                                        tail = tail.dropFirst()
                                }
                                let tailLength = tail.count
                                if tailLength > 0 {
                                        inputLengthSequence = inputLengthSequence.prefix(1) + inputLengthSequence.suffix(tailLength)
                                        pulses = pulses.prefix(1) + pulses.suffix(tailLength)
                                } else {
                                        clearBuffer()
                                }
                        } else {
                                var tail = pulses.dropFirst(candidate.lexicon.inputCount)
                                while isApostrophe(tail.first) {
                                        tail = tail.dropFirst()
                                }
                                let tailLength = tail.count
                                if tailLength > 0 {
                                        inputLengthSequence = inputLengthSequence.suffix(tailLength)
                                        pulses = pulses.suffix(tailLength)
                                } else {
                                        clearBuffer()
                                }
                        }
                case .nineKey:
                        if isReverseLookup {
                                let tailCount: Int = (pulses.count - 1) - candidate.lexicon.inputCount
                                if tailCount > 0 {
                                        pulses = pulses.prefix(1) + pulses.suffix(tailCount)
                                } else {
                                        clearBuffer()
                                }
                        } else {
                                selectedSyllables = []
                                let tailCount: Int = pulses.count - candidate.lexicon.inputCount
                                if tailCount > 0 {
                                        pulses = pulses.suffix(tailCount)
                                } else {
                                        clearBuffer()
                                }
                        }
                }
        }
        private func adjustKeyboard() {
                switch keyboardCase {
                case .lowercased:
                        break
                case .uppercased:
                        updateKeyboardCase(to: .lowercased)
                case .capsLocked:
                        break
                }
                switch keyboardForm {
                case .candidateBoard:
                        if candidates.isEmpty {
                                routeBackKeyboardForm(from: .candidateBoard)
                        }
                default:
                        break
                }
                hasText = textDocumentProxy.hasText
        }


        // MARK: - Candidate Suggestions

        private lazy var suggestionTask: Task<Void, Never>? = nil
        private func nineKeySuggest() {
                suggestionTask?.cancel()
                let combos = pulses.keypadCombos
                let isInputMemoryOn: Bool = Options.isInputMemoryOn
                let isEmojiOn: Bool = isEmojiSuggestionsOn
                let isEnglishOn: Bool = isEnglishSuggestionsOn
                let commentForm: RomanizationForm = {
                        guard Options.commentScene == .all else { return .nothing }
                        return (Options.commentToneStyle == .noTones) ? .toneless : .full
                }()
                suggestionTask = Task.detached(priority: .high) { [weak self] in
                        guard let self else { return }
                        async let defined: [Lexicon] = queryDefinedCandidates(for: combos)
                        async let texts: [Lexicon] = isEnglishOn ? Engine.queryPlainTexts(for: combos) : []
                        let segmentation = NineKeySegmenter.segment(combos)
                        async let memory: [Lexicon] = isInputMemoryOn ? InputMemory.nineKeySearch(combos: combos, segmentation: segmentation) : []
                        async let symbols: [Lexicon] = isEmojiOn ? Engine.nineKeySearchSymbols(combos: combos, segmentation: segmentation) : []
                        async let queried: [Lexicon] = NineKeyEngine.suggest(combos: combos, segmentation: segmentation)
                        let suggestions: [Candidate] = await Converter.dispatch(memory: memory, defined: defined, texts: texts, symbols: symbols, queried: queried, commentForm: commentForm, charset: characterStandard)
                        if Task.isCancelled.negative {
                                await MainActor.run { [weak self] in
                                        guard let self else { return }
                                        text2mark = {
                                                guard let firstCandidate = suggestions.first else { return combos.compactMap(\.letters.first).joined() }
                                                let userInputCount = combos.count
                                                let firstInputCount = firstCandidate.lexicon.inputCount
                                                guard firstInputCount < userInputCount else { return firstCandidate.lexicon.mark }
                                                let tailCombos = combos.suffix(userInputCount - firstInputCount)
                                                let tailText = tailCombos.compactMap(\.letters.first).joined()
                                                return firstCandidate.lexicon.mark + String.space + tailText
                                        }()
                                        nineKeyCachedCandidates = suggestions
                                        updateSidebarSyllables(shouldRefresh: true)
                                }
                        }
                }
        }
        private func nineKeyPinyinReverseLookup() {
                suggestionTask?.cancel()
                let keys = pulses.dropFirst().keypadCombos
                guard keys.isNotEmpty else {
                        text2mark = VirtualInputKey.letterR.text
                        candidates = []
                        return
                }
                let commentForm: RomanizationForm = {
                        guard Options.commentScene != .noneOfAll else { return .nothing }
                        return (Options.commentToneStyle == .noTones) ? .toneless : .full
                }()
                suggestionTask = Task.detached(priority: .high) { [weak self] in
                        guard let self else { return }
                        let segmentation = PinyinNineKeySegmenter.segment(keys)
                        let suggestions = await Engine.pinyinNineKeyReverseLookup(combos: keys, segmentation: segmentation).transformed(commentForm: commentForm, charset: characterStandard)
                        if Task.isCancelled.negative {
                                await MainActor.run { [weak self] in
                                        guard let self else { return }
                                        let tailMark = {
                                                guard let firstCandidate = suggestions.first else { return keys.compactMap(\.letters.first).joined() }
                                                let userInputCount = keys.count
                                                let firstInputCount = firstCandidate.lexicon.inputCount
                                                guard firstInputCount < userInputCount else { return firstCandidate.lexicon.mark }
                                                let tailCombos = keys.suffix(userInputCount - firstInputCount)
                                                let tailText = tailCombos.compactMap(\.letters.first).joined()
                                                return firstCandidate.lexicon.mark + String.space + tailText
                                        }()
                                        text2mark = VirtualInputKey.letterR.text + String.space + tailMark
                                        candidates = suggestions
                                }
                        }
                }
        }

        /// 拆字反查 using component syllables entered on the nine-key keypad.
        private func nineKeyStructureReverseLookup() {
                suggestionTask?.cancel()
                let combos = pulses.dropFirst().keypadCombos
                guard combos.isNotEmpty else {
                        text2mark = VirtualInputKey.letterQ.text
                        candidates = []
                        return
                }
                let commentForm: RomanizationForm = {
                        guard Options.commentScene != .noneOfAll else { return .nothing }
                        return (Options.commentToneStyle == .noTones) ? .toneless : .full
                }()
                suggestionTask = Task.detached(priority: .high) { [weak self] in
                        guard let self else { return }
                        let segmentation = NineKeySegmenter.segment(combos)
                        let suggestions = await Engine.structureNineKeyReverseLookup(combos: combos, segmentation: segmentation).transformed(commentForm: commentForm, charset: characterStandard)
                        if Task.isCancelled.negative {
                                await MainActor.run { [weak self] in
                                        guard let self else { return }
                                        let tailMark = suggestions.first?.lexicon.mark ?? combos.compactMap(\.letters.first).joined()
                                        text2mark = VirtualInputKey.letterQ.text + String.space + tailMark
                                        candidates = suggestions
                                }
                        }
                }
        }

        private func ambiguouslySuggest() {
                suggestionTask?.cancel()
                let events = pulses.ambiguousEvents
                let inputLength = pulses.count
                let isPeculiar: Bool = events.contains(where: \.case.isCapitalized) || events.contains(where: { $0.keys.contains(where: \.isSyllableLetter.negative) })
                let keySetArray: Array<Set<VirtualInputKey>> = events.map(\.keys)
                let isInputMemoryOn: Bool = Options.isInputMemoryOn
                let isEmojiOn: Bool = isEmojiSuggestionsOn
                let isEnglishOn: Bool = isEnglishSuggestionsOn
                let commentForm: RomanizationForm = {
                        guard Options.commentScene == .all else { return .nothing }
                        return (Options.commentToneStyle == .noTones) ? .toneless : .full
                }()
                suggestionTask = Task.detached(priority: .high) { [weak self] in
                        guard let self else { return }
                        let segmentedKeys = Segmenter.bestSegmentedKeys(from: keySetArray)
                        let results = await withTaskGroup(of: (memory: [Lexicon], defined: [Lexicon], texts: [Lexicon], symbols: [Lexicon], queried: [Lexicon]).self) { group in
                                for item in segmentedKeys {
                                        let keys = item.keys
                                        let segmentation = item.segmentation
                                        group.addTask {
                                                let memory: [Lexicon] = isInputMemoryOn ? await InputMemory.suggest(keys, segmentation: segmentation, deepSearch: false) : []
                                                let defined: [Lexicon] = await self.searchDefinedCandidates(for: keys)
                                                let texts: [Lexicon] = isEnglishOn ? Engine.searchPlainTexts(for: keys) : []
                                                let symbols: [Lexicon] = isEmojiOn ? Engine.searchSymbols(for: keys, segmentation: segmentation) : []
                                                let queried: [Lexicon] = Engine.suggest(keys, segmentation: segmentation, deepSearch: inputLength < 6)
                                                return (memory, defined, texts, symbols, queried)
                                        }
                                }
                                var allMemory: [Lexicon] = []
                                var allDefined: [Lexicon] = []
                                var allTexts: [Lexicon] = []
                                var allSymbols: [Lexicon] = []
                                var allQueried: [Lexicon] = []
                                for await result in group {
                                        allMemory.append(contentsOf: result.memory)
                                        allDefined.append(contentsOf: result.defined)
                                        allTexts.append(contentsOf: result.texts)
                                        allSymbols.append(contentsOf: result.symbols)
                                        allQueried.append(contentsOf: result.queried)
                                }
                                return (allMemory, allDefined, allTexts, allSymbols, allQueried)
                        }
                        let suggestions = await Converter.ambiguouslyDispatch(memory: results.0, defined: results.1, texts: results.2, symbols: results.3, queried: results.4, commentForm: commentForm, charset: characterStandard)
                        if Task.isCancelled.negative {
                                await MainActor.run { [weak self] in
                                        guard let self else { return }
                                        text2mark = {
                                                lazy var text: String = joinedBufferTexts()
                                                guard (suggestions.first?.isCantonese ?? false) else { return text }
                                                guard isPeculiar.negative else { return text.toneConverted().markFormatted() }
                                                guard let firstCandidate = suggestions.first else { return text }
                                                guard firstCandidate.lexicon.inputCount != inputLength else { return firstCandidate.lexicon.mark }
                                                return text
                                        }()
                                        candidates = suggestions
                                }
                        }
                }
        }

        private func suggest() {
                suggestionTask?.cancel()
                let events = pulses.basicEvents
                let keys = events.map(\.key)
                let isInputMemoryOn: Bool = Options.isInputMemoryOn
                let isEmojiOn: Bool = isEmojiSuggestionsOn
                let isEnglishOn: Bool = isEnglishSuggestionsOn
                let commentForm: RomanizationForm = {
                        guard Options.commentScene == .all else { return .nothing }
                        return (Options.commentToneStyle == .noTones) ? .toneless : .full
                }()
                suggestionTask = Task.detached(priority: .high) { [weak self] in
                        guard let self else { return }
                        async let defined: [Lexicon] = searchDefinedCandidates(for: keys)
                        async let texts: [Lexicon] = isEnglishOn ? Engine.searchPlainTexts(for: keys) : []
                        let segmentation = Segmenter.segment(keys)
                        async let memory: [Lexicon] = isInputMemoryOn ? InputMemory.suggest(keys, segmentation: segmentation) : []
                        async let symbols: [Lexicon] = isEmojiOn ? Engine.searchSymbols(for: keys, segmentation: segmentation) : []
                        async let queried: [Lexicon] = Engine.suggest(keys, segmentation: segmentation)
                        let suggestions = await Converter.dispatch(memory: memory, defined: defined, texts: texts, symbols: symbols, queried: queried, commentForm: commentForm, charset: characterStandard)
                        if Task.isCancelled.negative {
                                await MainActor.run { [weak self] in
                                        guard let self else { return }
                                        text2mark = {
                                                guard (suggestions.first?.isCantonese ?? false) else { return joinedBufferTexts() }
                                                let isPeculiar: Bool = events.contains(where: { $0.isCapitalized || $0.key.isSyllableLetter.negative })
                                                guard isPeculiar.negative else { return events.normalizedPreviewMark() }
                                                guard let firstCandidate = suggestions.first else { return joinedBufferTexts() }
                                                guard firstCandidate.lexicon.inputCount != keys.count else { return firstCandidate.lexicon.mark }
                                                guard let bestScheme = segmentation.first else { return joinedBufferTexts() }
                                                let leadingLength: Int = bestScheme.length
                                                guard leadingLength < keys.count else { return bestScheme.mark }
                                                return bestScheme.mark + String.space + joinedBufferTexts().dropFirst(leadingLength)
                                        }()
                                        candidates = suggestions
                                }
                        }
                }
        }
        private func pinyinReverseLookup() {
                suggestionTask?.cancel()
                let events = pulses.basicEvents
                let allKeys = events.map(\.key)
                guard allKeys.count > 1 else {
                        text2mark = joinedBufferTexts()
                        let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        let texts: [Candidate] = isEnglishSuggestionsOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        candidates = (defined + texts).distinct()
                        return
                }
                let commentForm: RomanizationForm = {
                        guard Options.commentScene != .noneOfAll else { return .nothing }
                        return (Options.commentToneStyle == .noTones) ? .toneless : .full
                }()
                let keys = allKeys.dropFirst()
                let isEnglishOn: Bool = isEnglishSuggestionsOn
                suggestionTask = Task.detached(priority: .high) { [weak self] in
                        guard let self else { return }
                        async let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        async let texts: [Candidate] = isEnglishOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        let segmentation = PinyinSegmenter.segment(keys)
                        async let lookup = Engine.pinyinReverseLookup(keys, segmentation: segmentation).transformed(commentForm: commentForm, charset: characterStandard)
                        let suggestions = await (defined + texts + lookup).distinct()
                        if Task.isCancelled.negative {
                                await MainActor.run { [weak self] in
                                        guard let self else { return }
                                        let bufferText = joinedBufferTexts()
                                        text2mark = {
                                                guard let firstCandidate = suggestions.first else { return bufferText }
                                                guard firstCandidate.isCantonese else { return bufferText }
                                                let tailMark: String = {
                                                        let isPeculiar: Bool = events.contains(where: { $0.isCapitalized || $0.key.isLetter.negative })
                                                        guard isPeculiar.negative else { return bufferText.dropFirst().markFormatted() }
                                                        guard firstCandidate.lexicon.inputCount != keys.count else { return firstCandidate.lexicon.mark }
                                                        guard let bestScheme = segmentation.first else { return String(bufferText.dropFirst()) }
                                                        let leadingLength: Int = bestScheme.length
                                                        guard leadingLength < keys.count else { return bestScheme.mark }
                                                        return bestScheme.mark + String.space + bufferText.dropFirst(leadingLength + 1)
                                                }()
                                                return bufferText.prefix(1) + String.space + tailMark
                                        }()
                                        candidates = suggestions
                                }
                        }
                }
        }
        private func cangjieReverseLookup() {
                suggestionTask?.cancel()
                let events = pulses.basicEvents
                let allKeys = events.map(\.key)
                let keys = allKeys.dropFirst()
                let cangjieRadicals = keys.compactMap(Converter.cangjie(of:))
                let isValidSequence: Bool = cangjieRadicals.isNotEmpty && (cangjieRadicals.count == keys.count)
                if isValidSequence.negative {
                        text2mark = joinedBufferTexts()
                        let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        let texts: [Candidate] = isEnglishSuggestionsOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        candidates = (defined + texts).distinct()
                } else {
                        let commentForm: RomanizationForm = {
                                guard Options.commentScene != .noneOfAll else { return .nothing }
                                return (Options.commentToneStyle == .noTones) ? .toneless : .full
                        }()
                        let isEnglishOn: Bool = isEnglishSuggestionsOn
                        suggestionTask = Task.detached(priority: .high) { [weak self] in
                                guard let self else { return }
                                async let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                async let texts: [Candidate] = isEnglishOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                async let lookup = Engine.cangjieReverseLookup(keys: keys, variant: cangjieVariant).transformed(commentForm: commentForm, charset: characterStandard)
                                let suggestions = await (defined + texts + lookup).distinct()
                                if Task.isCancelled.negative {
                                        await MainActor.run { [weak self] in
                                                guard let self else { return }
                                                text2mark = (suggestions.first?.isCantonese ?? false) ? String(cangjieRadicals) : joinedBufferTexts()
                                                candidates = suggestions
                                        }
                                }
                        }
                }
        }
        private func strokeReverseLookup() {
                suggestionTask?.cancel()
                let allKeys = pulses.basicEvents.map(\.key)
                let keys = allKeys.dropFirst()
                if keys.isEmpty || StrokeVirtualKey.isValidStrokes(keys).negative {
                        text2mark = joinedBufferTexts()
                        let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        let texts: [Candidate] = isEnglishSuggestionsOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        candidates = (defined + texts).distinct()
                } else {
                        let commentForm: RomanizationForm = {
                                guard Options.commentScene != .noneOfAll else { return .nothing }
                                return (Options.commentToneStyle == .noTones) ? .toneless : .full
                        }()
                        let isEnglishOn: Bool = isEnglishSuggestionsOn
                        suggestionTask = Task.detached(priority: .high) { [weak self] in
                                guard let self else { return }
                                async let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                async let texts: [Candidate] = isEnglishOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                async let lookup = Engine.strokeReverseLookup(keys).transformed(commentForm: commentForm, charset: characterStandard)
                                let suggestions = await (defined + texts + lookup).distinct()
                                if Task.isCancelled.negative {
                                        await MainActor.run { [weak self] in
                                                guard let self else { return }
                                                text2mark = (suggestions.first?.isCantonese ?? false) ? StrokeVirtualKey.displayText(from: keys) : joinedBufferTexts()
                                                candidates = suggestions
                                        }
                                }
                        }
                }
        }

        /// 拆字反查. 例如 木 + 木 = 林: mukmuk
        private func structureReverseLookup() {
                suggestionTask?.cancel()
                let allKeys = pulses.basicEvents.map(\.key)
                let keys = allKeys.dropFirst()
                if keys.isEmpty {
                        text2mark = joinedBufferTexts()
                        let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        let texts: [Candidate] = isEnglishSuggestionsOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                        candidates = (defined + texts).distinct()
                } else {
                        let commentForm: RomanizationForm = {
                                guard Options.commentScene != .noneOfAll else { return .nothing }
                                return (Options.commentToneStyle == .noTones) ? .toneless : .full
                        }()
                        let isEnglishOn: Bool = isEnglishSuggestionsOn
                        suggestionTask = Task.detached(priority: .high) { [weak self] in
                                guard let self else { return }
                                async let defined = searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                async let texts: [Candidate] = isEnglishOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                let segmentation = Segmenter.segment(keys)
                                async let lookup = Engine.structureReverseLookup(keys, segmentation: segmentation).transformed(commentForm: commentForm, charset: characterStandard)
                                let suggestions = await (defined + texts + lookup).distinct()
                                if Task.isCancelled.negative {
                                        await MainActor.run { [weak self] in
                                                guard let self else { return }
                                                let bufferText = joinedBufferTexts()
                                                text2mark = {
                                                        guard (suggestions.first?.isCantonese ?? false) else { return bufferText }
                                                        let tailMark: String = {
                                                                let isPeculiar: Bool = keys.contains(where: \.isSyllableLetter.negative)
                                                                guard isPeculiar.negative else { return bufferText.dropFirst().toneConverted().markFormatted() }
                                                                guard let bestScheme = segmentation.first else { return String(bufferText.dropFirst()) }
                                                                let leadingLength: Int = bestScheme.length
                                                                guard leadingLength < keys.count else { return bestScheme.mark }
                                                                return bestScheme.mark + String.space + bufferText.dropFirst(leadingLength + 1)
                                                        }()
                                                        return bufferText.prefix(1) + String.space + tailMark
                                                }()
                                                candidates = suggestions
                                        }
                                }
                        }
                }
        }
        private func structureAmbiguouslyReverseLookup() {
                suggestionTask?.cancel()
                guard pulses.count > 1 else {
                        text2mark = joinedBufferTexts()
                        candidates = []
                        return
                }
                let events = pulses.dropFirst().ambiguousEvents
                let inputLength = events.count
                let isPeculiar: Bool = events.contains(where: \.case.isCapitalized) || events.contains(where: { $0.keys.contains(where: \.isSyllableLetter.negative) })
                let keySetArray: Array<Set<VirtualInputKey>> = events.map(\.keys)
                let commentForm: RomanizationForm = {
                        guard Options.commentScene != .noneOfAll else { return .nothing }
                        return (Options.commentToneStyle == .noTones) ? .toneless : .full
                }()
                let isEnglishOn: Bool = isEnglishSuggestionsOn
                suggestionTask = Task.detached(priority: .high) { [weak self] in
                        guard let self else { return }
                        let segmentedKeys = Segmenter.bestSegmentedKeys(from: keySetArray)
                        let results = await withTaskGroup(of: (defined: [Candidate], marks: [Candidate], queried: [Candidate]).self) { group in
                                for item in segmentedKeys {
                                        let keys = item.keys
                                        let segmentation = item.segmentation
                                        let allKeys: [VirtualInputKey] = [VirtualInputKey.letterQ] + keys
                                        group.addTask {
                                                let defined: [Candidate] = await self.searchDefinedCandidates(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                                let texts: [Candidate] = isEnglishOn.negative ? [] : Engine.searchPlainTexts(for: allKeys).map({ Candidate(text: $0.text, lexicon: $0) })
                                                let queried: [Candidate] = await Engine.structureReverseLookup(keys, segmentation: segmentation).transformed(commentForm: commentForm, charset: self.characterStandard)
                                                return (defined, texts, queried)
                                        }
                                }
                                var allDefined: [Candidate] = []
                                var allTexts: [Candidate] = []
                                var allQueried: [Candidate] = []
                                for await result in group {
                                        allDefined.append(contentsOf: result.defined)
                                        allTexts.append(contentsOf: result.marks)
                                        allQueried.append(contentsOf: result.queried)
                                }
                                return (allDefined, allTexts, allQueried)
                        }
                        let suggestions = (results.0 + results.1 + results.2).distinct()
                        if Task.isCancelled.negative {
                                await MainActor.run { [weak self] in
                                        guard let self else { return }
                                        let text: String = joinedBufferTexts()
                                        text2mark = {
                                                guard (suggestions.first?.isCantonese ?? false) else { return text }
                                                let tailMark: String = {
                                                        guard isPeculiar.negative else { return text.dropFirst().toneConverted().markFormatted() }
                                                        guard let firstCandidate = suggestions.first else { return String(text.dropFirst()) }
                                                        guard firstCandidate.lexicon.inputCount != inputLength else { return firstCandidate.lexicon.mark }
                                                        return String(text.dropFirst())
                                                }()
                                                return text.prefix(1) + String.space + tailMark
                                        }()
                                        candidates = suggestions
                                }
                        }
                }
        }

        /// Cached Lexicon sequence for InputMemory
        private lazy var selectedLexicons: [Lexicon] = []

        @Published private(set) var candidateState: Int = 0
        @Published private(set) var candidates: [Candidate] = [] {
                didSet {
                        candidateState += 1
                        updateSpaceKeyForm()
                }
        }
        private lazy var nineKeyCachedCandidates: [Candidate] = []

        /// System Text Replacements
        private lazy var definedLexicons: [DefinedLexicon] = []
        private func obtainSupplementaryLexicon() async {
                let lexicon = await requestSupplementaryLexicon()
                definedLexicons = lexicon.entries.compactMap({ entry -> DefinedLexicon? in
                        let input = entry.userInput.lowercased()
                        guard input.isNotEmpty else { return nil }
                        guard input.contains(where: \.isLowercaseBasicLatinLetter.negative).negative else { return nil }
                        let text = entry.documentText
                        guard text.isNotEmpty else { return nil }
                        return DefinedLexicon(input: input, text: text)
                }).distinct()
        }
        private func searchDefinedCandidates<T: RandomAccessCollection<VirtualInputKey>>(for keys: T) -> [Lexicon] {
                guard Options.isTextReplacementsOn else { return [] }
                let complex = keys.count
                let spell = keys.conjoinedCode
                return definedLexicons.filter({ $0.spell == spell && $0.complex == complex }).map(\.mappedLexicon)
        }
        private func queryDefinedCandidates<T: RandomAccessCollection<Combo>>(for combos: T) -> [Lexicon] {
                guard Options.isTextReplacementsOn else { return [] }
                let complex = combos.count
                let nineKeyCode = combos.decimalCombinedCode
                return definedLexicons.filter({ $0.nineKeyCode == nineKeyCode && $0.complex == complex }).map(\.mappedLexicon)
        }


        // MARK: - Properties

        @Published private(set) var isClipboardEmpty: Bool = false
        private func updateClipboardEmpty(to isEmpty: Bool) {
                guard isClipboardEmpty != isEmpty else { return }
                isClipboardEmpty = isEmpty
        }

        @Published private(set) var inspectingCandidate: Candidate = .sample
        func inspect(_ candidate: Candidate) {
                inspectingCandidate = candidate
                updateKeyboardForm(to: .detailInspecting)
        }

        @Published private(set) var inputMethodMode: InputMethodMode = switch PreferredInputMode.saved {
        case .cantonese: .cantonese
        case .abc: .abc
        case .previous: InputMethodMode.fetchSavedLatestInputMode()
        }
        func toggleInputMethodMode() {
                if inputMethodMode.isCantonese && inputStage.isBuffering {
                        inputBufferText()
                }
                let newMode: InputMethodMode = inputMethodMode.isABC ? .cantonese : .abc
                inputMethodMode = newMode
                updateSpaceKeyForm()
                refreshEnterKey()
                InputMethodMode.saveLatestInputMode(mode: newMode)
        }

        private lazy var sequencedKeyboardForms: [KeyboardForm] = []
        @Published private(set) var keyboardForm: KeyboardForm = .placeholder
        func updateKeyboardForm(to form: KeyboardForm) {
                let shouldStayBuffering: Bool = inputMethodMode.isCantonese && form.isBufferable
                if inputStage.isBuffering && shouldStayBuffering.negative {
                        inputBufferText()
                }
                let shouldAdjustKeyboardCase: Bool = keyboardForm.isPrimary && keyboardCase.isCapitalized
                if shouldAdjustKeyboardCase {
                        keyboardCase = .lowercased
                }
                if form.isEditingPanel {
                        let isEmpty = UIPasteboard.general.hasStrings.negative
                        updateClipboardEmpty(to: isEmpty)
                }
                sequencedKeyboardForms.append(keyboardForm)
                keyboardForm = form
                refreshEnterKey()
                updateSpaceKeyForm()
                if isKeyboardHeightExpanded {
                        toggleKeyboardHeight()
                }
        }
        func routeBackKeyboardForm(from form: KeyboardForm? = nil) {
                let current: KeyboardForm = form ?? keyboardForm
                if current == .candidateBoard {
                        let previous: KeyboardForm = sequencedKeyboardForms.last(where: { $0 != .detailInspecting && $0 != .candidateBoard }) ?? .primary
                        updateKeyboardForm(to: previous)
                } else {
                        let previous: KeyboardForm = sequencedKeyboardForms.last ?? .primary
                        updateKeyboardForm(to: previous)
                }
        }

        @Published private(set) var compositionType: CompositionType = .primary
        private func ensureCompositionType(to type: CompositionType) {
                guard compositionType != type else { return }
                compositionType = type
        }

        @Published private(set) var keyboardCase: KeyboardCase = .lowercased
        func updateKeyboardCase(to newCase: KeyboardCase) {
                keyboardCase = newCase
                updateSpaceKeyForm()
        }

        @Published private(set) var enterKeyType: EnterKeyType = .default
        @Published private(set) var enterKeyState: EnterKeyState = .standbyTraditional
        @Published private(set) var enterKeyText: AttributedString = EnterKeyType.default.attributedText(of: .standbyTraditional)
        private func refreshEnterKey() {
                let newType: EnterKeyType = textDocumentProxy.returnKeyType.enterKeyType
                let enablesReturnKeyAutomatically: Bool = textDocumentProxy.enablesReturnKeyAutomatically ?? false
                let isAvailable: Bool = enablesReturnKeyAutomatically.negative || textDocumentProxy.hasText
                let newState: EnterKeyState = EnterKeyState.responsive(isAvailable: isAvailable, isABC: inputMethodMode.isABC, isMutilated: characterStandard.isMutilated, isBuffering: inputStage.isBuffering)
                let shouldUpdateKey: Bool = (enterKeyType != newType) || (enterKeyState != newState)
                guard shouldUpdateKey else { return }
                enterKeyText = newType.attributedText(of: newState)
                if enterKeyType != newType {
                        enterKeyType = newType
                }
                if enterKeyState != newState {
                        enterKeyState = newState
                }
        }
        @Published private(set) var spaceKeyForm: SpaceKeyForm = .fallback
        private func updateSpaceKeyForm() {
                let newForm: SpaceKeyForm = {
                        guard inputMethodMode.isCantonese else { return .english }
                        guard keyboardForm.isDedicatedNumbers.negative else { return .fallback }
                        let isMutilated: Bool = characterStandard.isMutilated
                        if inputStage.isBuffering {
                                if candidates.isEmpty {
                                        return isMutilated ? .confirmMutilated : .confirm
                                } else {
                                        return isMutilated ? .selectMutilated : .select
                                }
                        } else {
                                switch keyboardCase {
                                case .lowercased: return isMutilated ? .lowercasedMutilated : .lowercased
                                case .uppercased: return isMutilated ? .uppercasedMutilated : .uppercased
                                case .capsLocked: return isMutilated ? .capsLockedMutilated : .capsLocked
                                }
                        }
                }()
                if spaceKeyForm != newForm {
                        spaceKeyForm = newForm
                }
        }

        private(set) lazy var isRunningOnPhone: Bool = UIDevice.current.userInterfaceIdiom == .phone

        // iPhone Duo
        private(set) lazy var isRunningOnFoldablePhone: Bool = {
                guard isRunningOnPhone else { return false }
                let screenSize = fetchAvailableSize()
                let minDimension: CGFloat = min(screenSize.width, screenSize.height)
                return minDimension > 442 // Largest regular iPhone: iPhone 18 Pro Max = 440 pt
        }()

        @Published private(set) var needsGlobeKey: Bool = false
        func updateGlobeKeyState() {
                // It seems iPhone Duo always needs the globe key. Maybe this's a bug on iOS 27.1
                needsGlobeKey = needsInputModeSwitchKey || isRunningOnFoldablePhone
        }

        @Published private(set) var keyboardWidth: CGFloat = 440
        @Published private(set) var keyboardHeight: CGFloat = 284
        @Published private(set) var widthUnit: CGFloat = 44
        @Published private(set) var nineKeyWidthUnit: CGFloat = 88
        @Published private(set) var heightUnit: CGFloat = 56
        private func updateKeyboardSize(screenSize: CGSize? = nil) {
                let screenSize: CGSize = screenSize ?? fetchAvailableSize()
                keyboardWidth = view.frame.width
                widthUnit = keyboardWidth / keyboardInterface.coefficient
                nineKeyWidthUnit = keyboardWidth / 5.0

                let baseHeight = keyboardInterface.keyHeightUnit(of: screenSize)
                heightUnit = baseHeight + keyHeightOffset
                let rowCount: CGFloat = (keyboardInterface.isLargePad || needsNumberRow) ? 5 : 4
                keyboardHeight = (heightUnit * rowCount) + topBarHeight
                cachedKeyboardHeight = keyboardHeight
                updateViewHeightConstraint()
        }
        private func fetchAvailableSize() -> CGSize {
                guard let scene = view.window?.windowScene else { return UIScreen.main.bounds.size}
                if #available(iOSApplicationExtension 26.0, *) {
                        return scene.effectiveGeometry.coordinateSpace.bounds.size
                } else {
                        return scene.coordinateSpace.bounds.size
                }
        }

        private lazy var cachedKeyboardHeight: CGFloat = 284
        @Published private(set) var isKeyboardHeightExpanded: Bool = false
        func toggleKeyboardHeight() {
                if isKeyboardHeightExpanded {
                        keyboardHeight = cachedKeyboardHeight
                } else {
                        cachedKeyboardHeight = keyboardHeight
                        keyboardHeight += (keyboardInterface.isPhoneLandscape ? 128 : 168)
                }
                isKeyboardHeightExpanded.toggle()
                updateViewHeightConstraint()
        }

        @Published private(set) var keyboardInterface: KeyboardInterface = .phonePortrait
        private func adoptKeyboardInterface(screenSize: CGSize? = nil) {
                let newInterface = detectKeyboardInterface(screenSize: screenSize)
                if keyboardInterface != newInterface {
                        keyboardInterface = newInterface
                }
        }
        private func detectKeyboardInterface(screenSize: CGSize? = nil) -> KeyboardInterface {
                let isRunningOnPad: Bool = UIDevice.current.userInterfaceIdiom == .pad
                let isPadInterface: Bool = traitCollection.userInterfaceIdiom == .pad
                let isCompactHorizontal: Bool = traitCollection.horizontalSizeClass == .compact
                let isFloatingOnPad: Bool = {
                        guard isRunningOnPad && isPadInterface else { return false }
                        guard isCompactHorizontal.negative else { return true }
                        let viewWidth = view.frame.width
                        guard viewWidth > 100 else { return false }
                        let screenSize: CGSize = screenSize ?? fetchAvailableSize()
                        return viewWidth < (screenSize.width * 0.75)
                }()
                guard isFloatingOnPad.negative else { return .padFloating }
                let isPhoneAppOnPad: Bool = isRunningOnPad && isPadInterface.negative
                if isPhoneAppOnPad {
                        if #unavailable(iOS 27.0, iOSApplicationExtension 27.0) {
                                let isCompactVertical: Bool = traitCollection.verticalSizeClass == .compact
                                return isCompactVertical ? .phoneOnPadLandscape : .phoneOnPadPortrait
                        }
                }
                if isRunningOnPad {
                        let screenSize: CGSize = screenSize ?? fetchAvailableSize()
                        let minDimension: CGFloat = min(screenSize.width, screenSize.height)
                        let isPortrait: Bool = screenSize.width < (minDimension + 2)
                        if minDimension > 840 {
                                return isPortrait ? .padPortraitLarge : .padLandscapeLarge
                        } else if minDimension > 815 {
                                return isPortrait ? .padPortraitMedium : .padLandscapeMedium
                        } else {
                                return isPortrait ? .padPortraitSmall : .padLandscapeSmall
                        }
                } else if isRunningOnFoldablePhone {
                        let screenSize: CGSize = screenSize ?? fetchAvailableSize()
                        let minDimension: CGFloat = min(screenSize.width, screenSize.height)
                        let isFolded: Bool = minDimension < 500
                        if isFolded {
                                let isCompactHorizontal: Bool = traitCollection.horizontalSizeClass == .compact
                                return isCompactHorizontal ? .foldableOuterPortrait : .foldableOuterLandscape
                        } else {
                                let isPortrait: Bool = screenSize.width < (minDimension + 2)
                                return isPortrait ? .foldableInnerPortrait : .foldableInnerLandscape
                        }
                } else {
                        let isCompactVertical: Bool = traitCollection.verticalSizeClass == .compact
                        return isCompactVertical ? .phoneLandscape : .phonePortrait
                }
        }

        /// Cantonese Keyboard Layout. Qwerty / TripleStroke / 9 Key / etc.
        @Published private(set) var keyboardLayout: KeyboardLayout = KeyboardLayout.fetchSavedLayout()
        func updateKeyboardLayout(to layout: KeyboardLayout) {
                keyboardLayout = layout
                let value: Int = layout.rawValue
                UserDefaults.standard.set(value, forKey: UserSettingsKey.KeyboardLayout)
        }

        // @Published private(set) var numericLayout: NumericLayout = NumericLayout.fetchSavedLayout()
        func updateNumericLayout(to layout: NumericLayout) {
                // numericLayout = layout
                preferredNumericForm = layout.isDedicated ? .dedicatedNumbers : .numeric
                let value: Int = layout.rawValue
                UserDefaults.standard.set(value, forKey: UserSettingsKey.NumericLayout)
        }
        @Published private(set) var preferredNumericForm: KeyboardForm = NumericLayout.fetchSavedLayout().isDedicated ? .dedicatedNumbers : .numeric

        /// Keyboard Layout for Stroke Reverse Lookup
        @Published private(set) var strokeLayout: StrokeLayout = StrokeLayout.fetchSavedLayout()
        func updateStrokeLayout(to layout: StrokeLayout) {
                strokeLayout = layout
                let value: Int = layout.rawValue
                UserDefaults.standard.set(value, forKey: UserSettingsKey.StrokeLayout)
        }

        @Published private(set) var needsNumberRow: Bool = Options.fetchNumberRowState()
        func updateNumberRowState(to isOn: Bool) {
                needsNumberRow = isOn
                Options.saveNumberRowState(to: isOn)
                updateKeyboardSize()
                updateViewHeightConstraint()
        }

        @Published private(set) var isLowercaseKeysPreferred: Bool = Options.fetchLowercaseKeysState()
        func updateLowercaseKeysState(to isOn: Bool) {
                isLowercaseKeysPreferred = isOn
                Options.saveLowercaseKeysState(to: isOn)
        }

        @Published private(set) var isKeyTextPreviewEnabled: Bool = Options.fetchKeyTextPreviewState()
        func updateKeyTextPreview(to isOn: Bool) {
                isKeyTextPreviewEnabled = isOn
                Options.saveKeyTextPreview(state: isOn)
        }

        @Published private(set) var keyHeightOffset: CGFloat = Options.fetchKeyHeightOffset()
        func updateKeyHeightOffset(to offset: CGFloat) {
                keyHeightOffset = offset
                updateTopBarHeight()
                let screenSize: CGSize = fetchAvailableSize()
                let baseHeight = keyboardInterface.keyHeightUnit(of: screenSize)
                heightUnit = baseHeight + offset
                let rowCount: CGFloat = (keyboardInterface.isLargePad || needsNumberRow) ? 5 : 4
                keyboardHeight = (heightUnit * rowCount) + topBarHeight
                cachedKeyboardHeight = keyboardHeight
                updateViewHeightConstraint()
                let valueToSaved: Int = Int(offset)
                UserDefaults.standard.set(valueToSaved, forKey: UserSettingsKey.KeyHeightOffset)
        }
        @Published private(set) var topBarHeight: CGFloat = PresetConstant.toolBarHeight
        private func updateTopBarHeight() {
                topBarHeight = PresetConstant.toolBarHeight + (max(0, keyHeightOffset) * 3)
        }

        @Published private(set) var inputKeyStyle: InputKeyStyle = InputKeyStyle.fetchSavedStyle()
        func updateInputKeyStyle(to style: InputKeyStyle) {
                inputKeyStyle = style
                InputKeyStyle.save(style: style)
        }

        @Published private(set) var appearanceStyle: AppearanceStyle = AppearanceStyle.fetchSavedStyle()
        func updateAppearanceStyle(to style: AppearanceStyle) {
                appearanceStyle = style
                AppearanceStyle.save(style: style)
        }

        @Published private(set) var cangjieVariant: CangjieVariant = Options.fetchCangjieVariant()
        func updateCangjieVariant(to variant: CangjieVariant) {
                cangjieVariant = variant
                Options.saveCangjieVariant(to: variant)
        }

        private lazy var isEmojiSuggestionsOn: Bool = Options.fetchEmojiSuggestionsState()
        func updateEmojiSuggestionsState(to isOn: Bool) {
                isEmojiSuggestionsOn = isOn
                Options.saveEmojiSuggestionsState(to: isOn)
        }

        private lazy var isEnglishSuggestionsOn: Bool = Options.fetchEnglishSuggestionsState()
        func updateEnglishSuggestionsState(to isOn: Bool) {
                isEnglishSuggestionsOn = isOn
                Options.saveEnglishSuggestionsState(to: isOn)
        }


        // MARK: - CharacterStandard

        @Published private(set) var characterStandard: CharacterStandard = {
                let savedValue: Int = UserDefaults.standard.integer(forKey: UserSettingsKey.CharacterScriptVariant)
                return (savedValue == 2) ? .mutilated : Options.traditionalCharacterStandard
        }()
        func toggleCharacterScriptVariant() {
                let newStandard: CharacterStandard = characterStandard.isMutilated ? Options.traditionalCharacterStandard : .mutilated
                let value: Int = newStandard.isMutilated ? 2 : 1
                UserDefaults.standard.set(value, forKey: UserSettingsKey.CharacterScriptVariant)
                characterStandard = newStandard
                updateSpaceKeyForm()
                refreshEnterKey()
        }
        func syncTraditionalCharacterStandard(to standard: CharacterStandard) {
                if characterStandard.isTraditional {
                        characterStandard = standard
                }
        }


        // MARK: - Audio and Haptic Feedback

        @Published private(set) var isAudioFeedbackOn: Bool = AudioFeedback.fetchSavedState()
        func updateAudioFeedbackState(to isOn: Bool) {
                isAudioFeedbackOn = isOn
                AudioFeedback.savedState(isOn: isOn)
        }
        func performAudioFeedback(_ feedback: AudioFeedback) {
                guard isAudioFeedbackOn else { return }
                AudioFeedback.perform(feedback)
        }

        private lazy var selectionHapticFeedback: UISelectionFeedbackGenerator? = nil
        private lazy var hapticFeedback: UIImpactFeedbackGenerator? = nil
        private func instantiateHapticFeedbacks() {
                switch hapticFeedbackMode {
                case .disabled:
                        selectionHapticFeedback = nil
                        hapticFeedback = nil
                case .light:
                        selectionHapticFeedback = UISelectionFeedbackGenerator()
                        hapticFeedback = UIImpactFeedbackGenerator(style: .light)
                case .medium:
                        selectionHapticFeedback = UISelectionFeedbackGenerator()
                        hapticFeedback = UIImpactFeedbackGenerator(style: .medium)
                case .heavy:
                        selectionHapticFeedback = UISelectionFeedbackGenerator()
                        hapticFeedback = UIImpactFeedbackGenerator(style: .heavy)
                }
                selectionHapticFeedback?.prepare()
                hapticFeedback?.prepare()
        }
        func prepareSelectionHapticFeedback() {
                selectionHapticFeedback?.prepare()
        }
        func prepareHapticFeedback() {
                hapticFeedback?.prepare()
        }
        func triggerSelectionHapticFeedback() {
                selectionHapticFeedback?.selectionChanged()
                selectionHapticFeedback?.prepare()
        }
        func triggerHapticFeedback() {
                hapticFeedback?.impactOccurred()
                hapticFeedback?.prepare()
        }
        private func releaseHapticFeedbacks() {
                selectionHapticFeedback = nil
                hapticFeedback = nil
        }

        private(set) lazy var hapticFeedbackMode: HapticFeedback = {
                guard hasFullAccess else { return .disabled }
                return HapticFeedback.fetchSavedMode()
        }()
        func updateHapticFeedbackMode(to mode: HapticFeedback) {
                hapticFeedbackMode = mode
                let value: Int = mode.rawValue
                UserDefaults.standard.set(value, forKey: UserSettingsKey.HapticFeedback)
                instantiateHapticFeedbacks()
        }

        @objc func globeKeyFeedback() {
                performAudioFeedback(.modify)
                triggerHapticFeedback()
        }
}
