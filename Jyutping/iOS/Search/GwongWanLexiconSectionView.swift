#if canImport(UIKit)

import SwiftUI
import AppDataSource
import CommonExtensions

struct GwongWanLexiconSectionView: View {
        let lexicon: GwongWanLexicon
        var body: some View {
                Section {
                        WordTextLabel(word: lexicon.word)
                        ForEach(lexicon.units) {
                                GwongWanCharacterView(entry: $0)
                        }
                } header: {
                        Text(verbatim: "《大宋重修廣韻》　陳彭年等　北宋").textCase(nil)
                }
                .textSelection(.enabled)
        }
}

struct GwongWanCharacterView: View {
        let entry: GwongWanCharacter
        var body: some View {
                VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 2) {
                                Text(verbatim: "讀音").font(.copilot).shallow()
                                Text.separator
                                HStack(spacing: 16) {
                                        Text(verbatim: entry.faancitText)
                                        Text(verbatim: entry.hierarchy).minimumScaleFactor(0.5).lineLimit(1)
                                }
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Text(verbatim: "釋義").font(.copilot).shallow()
                                Text.separator
                                Text(verbatim: entry.interpretation)
                        }
                }
        }
}

#endif
