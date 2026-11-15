import Foundation
import SQLite3
import CommonExtensions

public struct CantoDict1877Unit: Hashable, Identifiable {
        public let word: String
        public let romanization: String
        public let pronunciation: String
        public let interpretation: String?
        public let homophones: [String]
        public static func ==(lhs: CantoDict1877Unit, rhs: CantoDict1877Unit) -> Bool {
                return (lhs.word == rhs.word) && (lhs.romanization == rhs.romanization)
        }
        public func hash(into hasher: inout Hasher) {
                hasher.combine(word)
                hasher.combine(romanization)
        }
        public var id: String {
                return word + romanization
        }
}

public struct CantoDict1877Lexicon: Hashable, Identifiable {
        public let word: String
        public let units: [CantoDict1877Unit]
        public static func ==(lhs: CantoDict1877Lexicon, rhs: CantoDict1877Lexicon) -> Bool {
                return lhs.word == rhs.word
        }
        public func hash(into hasher: inout Hasher) {
                hasher.combine(word)
        }
        public let id: UUID = UUID()
}

private extension DataMaster {
        static func matchDict1877(for character: Character) -> CantoDict1877Lexicon? {
                guard let code: UInt32 = character.unicodeScalars.first?.value else { return nil }
                let command: String = "SELECT word, romanization, pronunciation, interpretation FROM dict1877_table WHERE code = \(code);"
                var statement: OpaquePointer? = nil
                defer { sqlite3_finalize(statement) }
                guard sqlite3_prepare_v2(database, command, -1, &statement, nil) == SQLITE_OK else { return nil }
                var entries: [CantoDict1877Unit] = []
                while sqlite3_step(statement) == SQLITE_ROW {
                        let word: String = String(cString: sqlite3_column_text(statement, 0))
                        let romanization: String = String(cString: sqlite3_column_text(statement, 1))
                        let pronunciation: String = String(cString: sqlite3_column_text(statement, 2))
                        let interpretation: String = String(cString: sqlite3_column_text(statement, 3))
                        let optionalText: String? = (interpretation == String.uppercasedLetterX) ? nil : interpretation
                        let instance = CantoDict1877Unit(word: word, romanization: romanization, pronunciation: pronunciation, interpretation: optionalText, homophones: [])
                        entries.append(instance)
                }
                guard let word = entries.first?.word else { return nil }
                return CantoDict1877Lexicon(word: word, units: entries)
        }
        static func fetchDict1877Homophones(for romanization: String) -> [String] {
                let command: String = "SELECT word FROM dict1877_table WHERE romanization = ? LIMIT 11;"
                var statement: OpaquePointer? = nil
                defer { sqlite3_finalize(statement) }
                guard sqlite3_prepare_v2(database, command, -1, &statement, nil) == SQLITE_OK else { return [] }
                guard sqlite3_bind_text(statement, 1, (romanization as NSString).utf8String, -1, DEFINED_SQLITE_TRANSIENT) == SQLITE_OK else { return [] }
                var homophones: [String] = []
                while sqlite3_step(statement) == SQLITE_ROW {
                        if let queried = sqlite3_column_text(statement, 0) {
                                homophones.append(String(cString: queried))
                        }
                }
                return homophones
        }
}
public struct CantoDict1877 {
        public static func search(_ character: Character) -> CantoDict1877Lexicon? {
                if let fetched = DataMaster.matchDict1877(for: character) {
                        return process(lexicon: fetched)
                } else {
                        guard let traditional = String(character).toTraditional().first else { return nil }
                        guard traditional != character else { return nil }
                        guard let fetched = DataMaster.matchDict1877(for: traditional) else { return nil }
                        return process(lexicon: fetched)
                }
        }
        private static func process(lexicon: CantoDict1877Lexicon) -> CantoDict1877Lexicon {
                let units = lexicon.units.distinct().map { unit -> CantoDict1877Unit in
                        let homophones = DataMaster.fetchDict1877Homophones(for: unit.romanization).filter({ $0 != lexicon.word })
                        return CantoDict1877Unit(word: unit.word, romanization: unit.romanization, pronunciation: unit.pronunciation, interpretation: unit.interpretation, homophones: homophones)
                }
                return CantoDict1877Lexicon(word: lexicon.word, units: units)
        }
}
