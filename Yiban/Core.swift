import Foundation

enum Lang: String, CaseIterable, Codable, Identifiable {
    case zh = "zh-Hans", idn = "id", en = "en"
    var id: String { rawValue }
    var language: Locale.Language { Locale.Language(identifier: rawValue) }
    var name: String {
        switch self { case .zh: return "中文"; case .idn: return "印尼语"; case .en: return "英语" }
    }
    var voice: String {
        switch self { case .zh: return "zh-CN"; case .idn: return "id-ID"; case .en: return "en-US" }
    }
}
struct Pair: Hashable, Codable, Identifiable {
    var from: Lang
    var to: Lang
    var id: String { from.rawValue + "_" + to.rawValue }
    var title: String { from.name + " → " + to.name }
    var reverse: Pair { Pair(from: to, to: from) }
    static let all = Lang.allCases.flatMap { a in Lang.allCases.filter { $0 != a }.map { Pair(from: a, to: $0) } }
}
struct Entry: Identifiable, Codable, Equatable {
    var id = UUID()
    var pair: Pair
    var original: String
    var result: String
    var date = Date()
}
extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var key: String { clean.lowercased() }
    var numbers: [String] {
        components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }.sorted()
    }
}
struct TermPlan {
    var input: String
    var hits: [(String, String, String)] = []
    init(_ source: String, pair: Pair, dictionary: [Entry]) {
        input = source
        let terms = dictionary.filter { $0.pair == pair && !$0.original.clean.isEmpty }
            .sorted { $0.original.count > $1.original.count }
        guard !terms.isEmpty, !source.uppercased().contains("QZX") else { return }
        var used = IndexSet()
        let ns = source as NSString
        var replacements = [(NSRange, String)]()
        for item in terms {
            let word = NSRegularExpression.escapedPattern(for: item.original)
            let pattern = pair.from == .zh ? word : "(?<![\\p{L}\\p{N}])" + word + "(?![\\p{L}\\p{N}])"
            guard let expr = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            for match in expr.matches(in: source, range: NSRange(location: 0, length: ns.length)) {
                let span = match.range.location..<NSMaxRange(match.range)
                guard !used.intersects(integersIn: span) else { continue }
                used.insert(integersIn: span)
                let tag = "QZX\(10000 + hits.count)XZQ"
                replacements.append((match.range, tag))
                hits.append((tag, item.original, item.result))
            }
        }
        let m = NSMutableString(string: source)
        for (range, tag) in replacements.sorted(by: { $0.0.location > $1.0.location }) {
            m.replaceCharacters(in: range, with: tag)
        }
        input = m as String
    }
    func restore(_ output: String) -> String? {
        var result = output
        for (tag, _, value) in hits {
            guard result.uppercased().components(separatedBy: tag).count == 2 else { return nil }
            result = result.replacingOccurrences(of: tag, with: value, options: .caseInsensitive)
        }
        return result
    }
}
enum TextBatch {
    static func split(_ text: String, limit: Int = 420) -> [String] {
        var rest = text[...]
        var blocks = [String]()
        while !rest.isEmpty {
            let head = rest.prefix(limit)
            var end = head.endIndex
            if end < rest.endIndex {
                if let i = head.lastIndex(where: { "。！？!?；;\n".contains($0) }) ?? head.lastIndex(where: { $0.isWhitespace }) {
                    end = rest.index(after: i)
                }
            }
            blocks.append(String(rest[..<end]))
            rest = rest[end...]
        }
        return blocks
    }
}
