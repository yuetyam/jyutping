#if canImport(UIKit)

import SwiftUI
import AppDataSource
import CommonExtensions
import Linguistics

struct YingWaaLexiconSectionView: View {
        let lexicon: YingWaaLexicon
        var body: some View {
                Section {
                        WordTextLabel(word: lexicon.word)
                        ForEach(lexicon.units) {
                                YingWaaPronunciationUnitView(entry: $0)
                        }
                } header: {
                        ViewThatFits(in: .horizontal) {
                                Text(verbatim: "《英華分韻撮要》　衛三畏 (Samuel Wells Williams)　廣州　1856").textCase(nil)
                                Text(verbatim: "《英華分韻撮要》　衛三畏　1856　廣州").textCase(nil)
                                Text(verbatim: "《英華分韻撮要》衛三畏 1856 廣州").textCase(nil)
                        }
                }
                .textSelection(.enabled)
        }
}

private struct YingWaaPronunciationUnitView: View {
        let entry: YingWaaUnit
        var body: some View {
                let homophoneText: String? = entry.homophones.isEmpty ? nil : entry.homophones.joined(separator: String.space)
                let ipaText: String = OldCantonese.IPAText(of: entry.romanization)
                VStack(alignment: .leading) {
                        HStack(spacing: 16) {
                                HStack(spacing: 2) {
                                        Text(verbatim: "讀音").font(.copilot).shallow()
                                        Text.separator
                                        Text(verbatim: entry.pronunciation)
                                }
                                if let note = entry.note {
                                        Text(verbatim: note).font(.footnote).italic()
                                }
                        }
                        HStack(spacing: 16) {
                                HStack(spacing: 2) {
                                        Text(verbatim: "轉寫").font(.copilot).shallow()
                                        Text.separator
                                        Text(verbatim: entry.romanization).monospaced()
                                }
                                Text(verbatim:ipaText).font(.ipa).foregroundStyle(Color.secondary)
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
                                                Text(verbatim: interpretation).font(.callout).fontDesign(.serif)
                                        }
                                }
                        }
                }
        }
}

#endif
