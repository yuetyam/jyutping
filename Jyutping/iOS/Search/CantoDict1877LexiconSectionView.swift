#if canImport(UIKit)

import SwiftUI
import AppDataSource
import CommonExtensions
import Linguistics

struct CantoDict1877LexiconSectionView: View {
        let lexicon: CantoDict1877Lexicon
        var body: some View {
                Section {
                        WordTextLabel(word: lexicon.word)
                        ForEach(lexicon.units) {
                                Dict1877PronunciationUnitView(entry: $0)
                        }
                } header: {
                        ViewThatFits(in: .horizontal) {
                                Text(verbatim: "《粵英辭典》　歐德理 (Ernest John Eitel)　香港　1877").textCase(nil)
                                Text(verbatim: "《粵英辭典》　歐德理　1877　香港").textCase(nil)
                                Text(verbatim: "《粵英辭典》歐德理 1877 香港").textCase(nil)
                        }
                }
                .textSelection(.enabled)
        }
}

private struct Dict1877PronunciationUnitView: View {
        let entry: CantoDict1877Unit
        var body: some View {
                let homophoneText: String? = entry.homophones.isEmpty ? nil : entry.homophones.joined(separator: String.space)
                let ipaText: String = OldCantonese.IPAText(of: entry.romanization)
                VStack(alignment: .leading) {
                        HStack(spacing: 2) {
                                Text(verbatim: "讀音").font(.copilot).shallow()
                                Text.separator
                                Text(verbatim: entry.pronunciation)
                        }
                        HStack(spacing: 16) {
                                HStack(spacing: 2) {
                                        Text(verbatim: "轉寫").font(.copilot).shallow()
                                        Text.separator
                                        Text(verbatim: entry.romanization).monospaced()
                                }
                                Text(verbatim: ipaText).font(.ipa).foregroundStyle(Color.secondary)
                                Spacer()
                                Speaker(entry.romanization).opacity(entry.romanization.isValidJyutpingSyllable ? 1 : 0)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                                if let homophoneText {
                                        HStack(spacing: 2) {
                                                Text(verbatim: "同音").font(.copilot).shallow()
                                                Text.separator
                                                Text(verbatim: homophoneText)
                                        }
                                }
                                if let interpretation = entry.interpretation {
                                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                                                Text(verbatim: "釋義").font(.copilot).shallow()
                                                Text.separator
                                                Text(verbatim: interpretation)
                                        }
                                }
                        }
                }
        }
}

#endif
