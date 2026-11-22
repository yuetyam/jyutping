#if canImport(UIKit)

import SwiftUI
import AppDataSource
import CommonExtensions

struct SearchView: View {

        init(placeholder: LocalizedStringKey = "General.Search", submitLabel: SubmitLabel = .search, animationState: Binding<Int>) {
                self.placeholder = placeholder
                self.submitLabel = submitLabel
                self._animationState = animationState
        }

        private let placeholder: LocalizedStringKey
        private let submitLabel: SubmitLabel
        @Binding private var animationState: Int

        @State private var inputText: String = String.empty
        @State private var previousInputText: String = String.empty
        @State private var lexicons: [CantoneseLexicon] = []
        @State private var dict1877Lexicons: [CantoDict1877Lexicon] = []
        @State private var yingWaaLexicons: [YingWaaLexicon] = []
        @State private var choHokLexicons: [ChoHokLexicon] = []
        @State private var fanWanLexicons: [FanWanLexicon] = []
        @State private var gwongWanLexicons: [GwongWanLexicon] = []

        var body: some View {
                Section {
                        TextField(placeholder, text: $inputText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                                .submitLabel(submitLabel)
                                .onSubmit {
                                        let trimmedInput: String = inputText.trimmed()
                                        guard trimmedInput != previousInputText else { return }
                                        previousInputText = trimmedInput
                                        defer { animationState += 1 }
                                        guard trimmedInput.isNotEmpty else {
                                                lexicons = []
                                                dict1877Lexicons = []
                                                yingWaaLexicons = []
                                                choHokLexicons = []
                                                fanWanLexicons = []
                                                gwongWanLexicons = []
                                                return
                                        }
                                        let ideographicCharacters: [Character] = {
                                                let characters = trimmedInput.filter(\.isIdeographic).distinct()
                                                guard characters.isNotEmpty && characters.count < 10 else { return [] }
                                                return characters
                                        }()
                                        lexicons = AppMaster.searchCantoneseLexicons(for: trimmedInput)
                                        dict1877Lexicons = ideographicCharacters.compactMap(CantoDict1877.search(_:))
                                        yingWaaLexicons = ideographicCharacters.compactMap(YingWaa.search(_:))
                                        choHokLexicons = ideographicCharacters.compactMap(ChoHok.search(_:))
                                        fanWanLexicons = ideographicCharacters.compactMap(FanWan.search(_:))
                                        gwongWanLexicons = ideographicCharacters.compactMap(GwongWan.search(_:))
                                }
                }
                ForEach(lexicons) {
                        LexiconSectionView(lexicon: $0)
                }
                ForEach(dict1877Lexicons) {
                        CantoDict1877LexiconSectionView(lexicon: $0)
                }
                ForEach(yingWaaLexicons) {
                        YingWaaLexiconSectionView(lexicon: $0)
                }
                ForEach(choHokLexicons) {
                        ChoHokLexiconSectionView(lexicon: $0)
                }
                ForEach(fanWanLexicons) {
                        FanWanLexiconSectionView(lexicon: $0)
                }
                ForEach(gwongWanLexicons) {
                        GwongWanLexiconSectionView(lexicon: $0)
                }
        }
}

#endif
