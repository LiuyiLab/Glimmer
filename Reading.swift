import Foundation

/// The excerpts come from the input, independently of the model's notes.
struct Reading: Sendable {
  let pages: [String]
  let excerpts: [String]
  let hints: String
  let direct: String?

  init(_ doc: SourceDoc, _ question: String) {
    var groups = [(label: String, text: String)]()
    for part in doc.parts {
      let page = part.label.components(separatedBy: " · ").dropLast().joined(separator: " · ")
      if groups.last?.label != page { groups.append((page, "")) }
      groups[groups.count - 1].text += part.text
    }
    pages = groups.map { $0.label.isEmpty ? $0.text : "【\($0.label)】\n" + $0.text }
    direct = Self.extract(groups.map(\.text), question)
    let terms = Match.keywords(question.lowercased())
    var candidates = [(score: Int, text: String)]()
    var unique = Set<String>()
    for group in groups {
      let prefix = group.label.isEmpty ? "" : "【\(group.label)】"
      let sentences = group.text.split { "。！？；\n".contains($0) }
      for (i, sentence) in sentences.enumerated() {
        let line = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty { continue }
        let lower = line.lowercased()
        let score = terms.reduce(0) { $0 + (lower.contains($1) ? 2 : 0) }
          + (line.unicodeScalars.contains(where: CharacterSet.decimalDigits.contains) ? 3 : 0)
          + (["结论","决定","截止","负责人","风险","例外","取消","不得","改为","最终","必须","注意"].contains(where: line.contains) ? 4 : 0)
          + (i == 0 || i == sentences.count - 1 ? 2 : 0)
        if score > 0 && unique.insert(prefix + line).inserted { candidates.append((score, prefix + line)) }
      }
    }
    excerpts = candidates.map(\.text)
    var selected = Set<Int>(), remaining = 1400
    // Keep both ends, then prioritize question matches and explicit facts.
    let ranked = candidates.indices.sorted { candidates[$0].score > candidates[$1].score }
    for i in [0, candidates.count - 1] + ranked where candidates.indices.contains(i) {
      let text = candidates[i].text
      if text.utf8.count + 1 <= remaining && !selected.contains(i) {
        remaining -= text.utf8.count + 1
        selected.insert(i)
      }
    }
    hints = selected.sorted().map { candidates[$0].text }.joined(separator: "\n")
  }

  // Only answer unambiguous verbatim requests. Leave comparisons, conditions and
  // free-form questions to the model with the original evidence.
  private static func extract(_ texts: [String], _ question: String) -> String? {
    let q = question.filter { !$0.isWhitespace }
    let ends = #"(?:开篇|开头|首段|首句|首)(?:与|和|及|、)?(?:末尾|结尾|末段|最后|尾)"#
    let pattern = #"^请?(?:提取|找出|列出|摘录|给出|输出)(?:全文中?|文中)?("# + ends + #"|全部|所有)?(?:的)?(?:两个|2个)?(登记代号|登记编号|订单号|合同编号|编号|代号|代码|四位数|4位数)(?:字)?[，。；,]?(?:只(?:写|输出|要)(?:两个|2个)?(?:数字|编号|代号|四位数))?[。！.]?$"#
    guard let match = try? NSRegularExpression(pattern: pattern).firstMatch(
      in: q, range: NSRange(q.startIndex..., in: q)), let r = Range(match.range(at: 2), in: q)
    else { return nil }
    let field = String(q[r])
    let digits = field.hasSuffix("位数")
    let rule = digits ? #"(?<![0-9A-Za-z])([0-9]{4})(?![0-9A-Za-z])"#
      : field + #"\s*(?:为|是)?\s*[:：#]?\s*([a-zA-Z0-9]+(?:[-_][A-Za-z0-9]+)*)(?![A-Za-z0-9_./-])"#
    guard let regex = try? NSRegularExpression(pattern: rule) else { return nil }
    var values = [String]()
    for text in texts {
      let hits = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
      if !digits && text.components(separatedBy: field).count - 1 != hits.count { return nil }
      for hit in hits {
        guard let range = Range(hit.range(at: 1), in: text) else { return nil }
        values.append(String(text[range]))
      }
    }
    guard !values.isEmpty else { return nil }
    if !digits && texts.contains(where: { $0.range(of: field + #"\s*(?:为|是)?\s*[:：#]?\s*[a-zA-Z0-9_-]+\s*[,，、/]\s*[a-zA-Z0-9]"#, options: .regularExpression) != nil }) { return nil }
    if q.range(of: ends, options: .regularExpression) != nil {
      guard values.count >= 2 else { return nil }
      values = [values[0], values[values.count - 1]]
    }
    if (q.contains("两个") || q.contains("2个")) && values.count != 2 { return nil }
    if q.contains("数字") && values.contains(where: { !$0.allSatisfy(\.isNumber) }) { return nil }
    return values.joined(separator: "\n")
  }
}
