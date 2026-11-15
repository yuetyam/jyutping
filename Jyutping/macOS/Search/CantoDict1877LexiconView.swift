#if os(macOS)

import SwiftUI
import AppDataSource
import CommonExtensions
import Linguistics

struct CantoDict1877LexiconView: View {
        let lexicon: CantoDict1877Lexicon
        var body: some View {
                VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "《粵英辭典》　歐德理（Ernest John Eitel）　香港　1877")
                                .font(.copilot)
                                .airy()
                        VStack(alignment: .leading) {
                                WordDisplayLabel(word: lexicon.word)
                                ForEach(lexicon.units) {
                                        Divider()
                                        Dict1877UnitView(entry: $0)
                                }
                        }
                        .block()
                }
        }
}

private struct Dict1877UnitView: View {
        let entry: CantoDict1877Unit
        var body: some View {
                let homophoneText: String? = entry.homophones.isEmpty ? nil : entry.homophones.joined(separator: String.space)
                let ipaText: String = OldCantonese.IPAText(of: entry.romanization)
                VStack(alignment: .leading) {
                        HStack {
                                Text(verbatim: "讀音").shallow()
                                Text.separator
                                Text(verbatim: entry.pronunciation).font(.title3)
                        }
                        HStack(spacing: 16) {
                                HStack {
                                        Text(verbatim: "轉寫").shallow()
                                        Text.separator
                                        Text(verbatim: entry.romanization).font(.title3).monospaced()
                                }
                                Text(verbatim: ipaText).font(.ipa).airy()
                                Spacer()
                                Speaker(entry.romanization).opacity(entry.romanization.isValidJyutpingSyllable ? 1 : 0)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                                if let homophoneText {
                                        HStack {
                                                Text(verbatim: "同音").shallow()
                                                Text.separator
                                                Text(verbatim: homophoneText)
                                        }
                                }
                                if let interpretation = entry.interpretation {
                                        HStack(alignment: .firstTextBaseline) {
                                                Text(verbatim: "釋義").shallow()
                                                Text.separator
                                                Text(verbatim: interpretation).font(.body).fontDesign(.serif)
                                        }
                                }
                        }
                }
        }
}

#endif
