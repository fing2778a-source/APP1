import SwiftUI

import NaturalLanguage

@MainActor
final class Notebook: ObservableObject {
    @Published var words: [Entry] = [] { didSet { save(words, "words") } }
    @Published var saved: [Entry] = [] { didSet { save(saved, "saved") } }
    @Published var recent: [Entry] = [] { didSet { save(recent, "recent") } }
    init() {
        words = load("words")
        saved = load("saved")
        recent = load("recent")
    }
    private func load(_ name: String) -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: name) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }
    private func save(_ entries: [Entry], _ name: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: name)
    }
    func put(_ word: Entry) {
        words.removeAll { $0.pair == word.pair && $0.original.key == word.original.key }
        words.insert(word, at: 0)
    }
    func toggle(_ item: Entry) {
        if let i = saved.firstIndex(where: { $0.pair == item.pair && $0.original == item.original && $0.result == item.result }) {
            saved.remove(at:i)
        } else { saved.insert(item, at:0) }
    }
    func remember(_ item: Entry) {
        recent.removeAll { $0.pair == item.pair && $0.original == item.original }
        recent.insert(item, at:0)
        if recent.count > 80 { recent.removeLast(recent.count - 80) }
    }
}

struct Job {
    let pair: Pair
    let text: String
    let terms: [Entry]
    func prompt(_ input: String) -> String {
        func language(_ lang: Lang) -> (String,String) {
            switch lang {
            case .zh: return ("Chinese","zh-Hans")
            case .en: return ("English","en")
            case .idn: return ("Indonesian","id-ID")
            }
        }
        let (a, ac) = language(pair.from)
        let (b, bc) = language(pair.to)
        let safe = input.replacingOccurrences(of:"<start_of_turn>",with:"＜start_of_turn＞").replacingOccurrences(of:"<end_of_turn>",with:"＜end_of_turn＞")
        return """
        <start_of_turn>user
        You are a professional \(a) (\(ac)) to \(b) (\(bc)) translator. Translate the following text accurately and naturally into \(b). Output only the translation. Preserve names, numbers, units, and identifiers such as QZX10000XZQ exactly.

        \(safe)<end_of_turn>
        <start_of_turn>model
        """ + "\n"
    }
}

enum Engine {
    static func detect(_ text: String) -> Lang? {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.simplifiedChinese, .traditionalChinese, .english, NLLanguage(rawValue: "id")]
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value >= 0.65 else { return nil }
        switch best.key.rawValue {
        case "zh-Hans", "zh-Hant": return .zh
        case "en": return .en
        case "id": return .idn
        default: return nil
        }
    }
    static func run(_ work: Job) async throws -> (String,String) {
        if let known = work.terms.first(where: { $0.pair == work.pair && $0.original.key == work.text.key }) {
            return (known.result, "已使用自定义词条")
        }
        var rows = [String]()
        var notes = [String]()
        for line in work.text.components(separatedBy:"\n") {
            var pieces = [String]()
            for block in TextBatch.split(line) where !block.clean.isEmpty {
                try Task.checkCancellation()
                let plan = TermPlan(block, pair: work.pair, dictionary: work.terms)
                let first = try await Translator.shared.infer(work.prompt(plan.input))
                var rendered = first
                if !plan.hits.isEmpty {
                    if let fixed = plan.restore(first) {
                        rendered = fixed
                        notes.append("已套用词条：" + plan.hits.map { $0.1 }.joined(separator: "、"))
                    } else {
                        rendered = try await Translator.shared.infer(work.prompt(block))
                        notes.append("模型改写了标记，本段已改用原文重译。请核对 " + plan.hits.map { $0.1 + " → " + $0.2 }.joined(separator: "、"))
                    }
                }
                guard !rendered.clean.isEmpty else { throw CocoaError(.coderValueNotFound) }
                pieces.append(rendered.clean)
            }
            rows.append(pieces.joined(separator: work.pair.to == .zh ? "" : " "))
        }
        let result = rows.joined(separator: "\n")
        if result.numbers != work.text.numbers { notes.insert("数字或格式发生变化，请核对金额和单位。", at: 0) }
        if result.key == work.text.key { notes.append("译文与原文相同，请核对语言或添加自定义词条。") }
        return (result, notes.joined(separator:"\n"))
    }
}

