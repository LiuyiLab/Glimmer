import Foundation
import NaturalLanguage

// nil scope means all documents. The empty name is reserved for uncategorized items.
struct Categories: Codable, Equatable {
  var names = [String]()
  var autoClassify:Bool?
  var committedRemoval:UUID?
  var folders: [LinkedFolder]? = nil
  var assignments = [String:String]()
  func name(_ doc: SourceDoc) -> String { assignments[doc.id.uuidString] ?? "" }
  func filter(_ books: [SourceDoc], _ scope: String?) -> [SourceDoc] {
    guard let scope else { return books }
    return books.filter { name($0) == scope }
  }
  mutating func set(_ doc: SourceDoc, _ category: String) throws {
    guard category.isEmpty || names.contains(category) else { throw Problem("分类已不存在，请重新选择。") }
    assignments[doc.id.uuidString] = category.isEmpty ? nil : category
  }
  mutating func edit(_ old: String?, to new: String?) throws {
    if let old, !names.contains(old) { throw Problem("分类不存在。") }
    if let new {
      guard !new.isEmpty, new.count <= 32, !["未分类","全部资料"].contains(new),
            !names.contains(where: { $0 != old && $0.localizedCaseInsensitiveCompare(new) == .orderedSame })
      else { throw Problem("请输入不重复的分类名（1 至 32 字），避开「未分类」和「全部资料」。") }
    }
    if let old {
      names.removeAll { $0 == old }
      if var roots=folders {
        for i in roots.indices where roots[i].category==old {roots[i].category=new ?? ""}
        folders=roots
      }
      for (id,name) in assignments where name == old { assignments[id] = new }
    }
    if let new { names.append(new); names.sort { $0.localizedStandardCompare($1) == .orderedAscending } }
  }
}

extension Shelf {
  var catalog: URL { url.appendingPathComponent("Organization/categories.json") }
  func categories() throws -> Categories {
    guard FileManager.default.fileExists(atPath: catalog.path) else { return Categories() }
    return try JSONDecoder().decode(Categories.self, from: Data(contentsOf: catalog))
  }
  func saveCategories(_ value: Categories) throws {
    try FileManager.default.createDirectory(at: catalog.deletingLastPathComponent(), withIntermediateDirectories:true)
    try JSONEncoder().encode(value).write(to: catalog, options:.atomic)
  }
}

struct ImportList: Sendable {
  struct Entry: Sendable { let url: URL; let relative: String? }
  var files = [Entry]()
  var skipped = 0
  var failures = [String]()
  static func scan(_ selected: [URL], folders: Bool) throws -> ImportList {
    var list = ImportList()
    let keys: Set<URLResourceKey> = [.isRegularFileKey,.isSymbolicLinkKey,.isDirectoryKey,.isHiddenKey,.isPackageKey]
    func visit(_ item: URL, relative: String?) throws {
      try Task.checkCancellation()
      do {
        let v = try item.resourceValues(forKeys: keys)
        if v.isSymbolicLink == true || v.isHidden == true || item.lastPathComponent.hasPrefix("~$") {
          list.skipped += 1
        } else if v.isDirectory == true && folders && v.isPackage != true {
          let children = try FileManager.default.contentsOfDirectory(at: item, includingPropertiesForKeys: Array(keys))
          for u in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            try visit(u,relative: (relative ?? item.lastPathComponent) + "/" + u.lastPathComponent)
          }
        } else if v.isRegularFile == true && SourceDoc.extensions.contains(item.pathExtension.lowercased()) {
          list.files.append(Entry(url:item,relative:relative))
        } else { list.skipped += 1 }
      } catch is CancellationError { throw CancellationError() }
      catch { list.failures.append((relative ?? item.lastPathComponent)+" · "+error.localizedDescription) }
    }
    for u in selected { try visit(u,relative:nil) }
    return list
  }
}

struct ImportReport {
  var moved=0, removed=0
  var added=0, updated=0, duplicates=0, skipped=0
  var unchanged=0, pending=0
  var unavailable=false
  var failures=[String]()
  var stopped=false
  var summary:String {
    (stopped ? "已停止 · " : "") + "新增 \(added)  · 已有 \(unchanged) · 更新 \(updated) · 重复 \(duplicates) · 跳过 \(skipped) · 失败 \(failures.count)"+(pending>0 ? " · 待核对 \(pending)":"")
  }
}

@MainActor extension Engine {
  func editCategory(_ old:String?, to new:String?) throws {
    var next=categories
    try next.edit(old,to:new)
    try shelf.saveCategories(next)
    categories=next
    if let old {
      if scope==old {scope=new ?? ""}
      let paths=deferredFiles.compactMap{$0.value.manualCategory==old ? $0.key:nil}
      for path in paths {deferredFiles[path]?.manualCategory=new}
      if !paths.isEmpty {saveMemos()}
    }
  }
  func move(_ doc:SourceDoc, to category:String) throws {
    var next=categories
    try next.set(doc,category)
    try shelf.saveCategories(next)
    categories=next
  }
  func askLibrary(_ category:String?, semantic:Bool) {
    queryMode = .strict;scope=category; useSemantic=semantic; useLibrary=true; source=nil; picture=nil; warning=""
  }
  func importFiles(_ urls:[URL], folders:Bool, category:String,
                   progress:(String)->Void) async -> ImportReport {
    if folders {return await linkFolders(urls,category:category,progress:progress)}
    var result=ImportReport()
    guard !syncing,libraryError.isEmpty else {
      result.failures=["正在同步或资料库暂不可用。"];return result
    }
    syncing=true;stopRefresh=false
    defer {syncing=false;stopRefresh=false}
    do {
      progress("正在查找可导入的文件…")
      let batch=try await withThrowingTaskGroup(of:ImportList.self) { group in
        group.addTask {try ImportList.scan(urls,folders:folders)}
        return try await group.next()!
      }
      result.skipped=batch.skipped; result.failures=batch.failures
      for (i,item) in batch.files.enumerated() {
        try Task.checkCancellation()
        let label="\(i+1)/\(batch.files.count) · "+item.url.lastPathComponent
        progress(label)
        do {
          let start=try FileTrace(item.url)
          if books.contains(where:{$0.original==start || $0.tracking==start}) {result.unchanged+=1;continue}
          var doc=try await readForImport(item.url,trace:start,label:label)
          doc.original=start
          try Task.checkCancellation()
          doc.origin=item.relative
          if let n=books.firstIndex(where:{$0.title==doc.title && $0.parts==doc.parts}) {
            // Reconnect legacy one-off imports without changing their category or old citations.
            if books[n].tracking==nil && books[n].original==nil {
              var legacy=books[n];legacy.original=doc.original
              try shelf.save(legacy);books[n]=legacy
            }
            result.duplicates+=1; continue
          }
          try addImported(doc,category:category)
          result.added+=1
        } catch is CancellationError { throw CancellationError() }
        catch { result.failures.append((item.relative ?? item.url.lastPathComponent)+" · "+error.localizedDescription) }
      }
    } catch is CancellationError {result.stopped=true}
    catch {result.failures.append(error.localizedDescription)}
    return result
  }
}

struct Reference: Codable, Equatable, Sendable, Identifiable {
  let id:Int
  let document:UUID
  let title:String
  let passage:Passage
  var external:FileTrace? = nil
  var location:String { "[\(id)] \(title) · \(passage.label)" }
  static func normalize(_ answer:String, count:Int) -> String {
    let re=try! NSRegularExpression(pattern:#"[\[【［]\s*(?:来源|资料|文档)?\s*([0-9]+(?:\s*[,，、]\s*[0-9]+)*)\s*[\]】］]"#)
    var output=answer
    for m in re.matches(in:answer,range:NSRange(answer.startIndex...,in:answer)).reversed() {
      guard let digits=Range(m.range(at:1),in:answer),let r=Range(m.range,in:output) else {continue}
      let labels=answer[digits].split{!$0.isNumber}.map { part -> String in
        let n=Int(part) ?? 0
        return n>0 && n<=count ? "[\(n)]" : "（出处未核实）"
      }
      output.replaceSubrange(r,with:labels.joined())
    }
    return output
  }
}

extension Line {
  var annotated:String {
    guard let refs=references,!refs.isEmpty else {return text}
    return text+"\n\n检索原文\n"+refs.map{$0.location+"\n"+$0.passage.text}.joined(separator:"\n\n")
  }
}

struct SearchResults: Sendable {
  let hits:[Reference]
  let semantic:Bool
  var total:Int=0
}

// Keep the system's vector models and bounded in-memory passage cache off the main actor.
actor KnowledgeSearch {
  static let shared=KnowledgeSearch()
  private var words=[NLLanguage:NLEmbedding]()
  private var sentences=[NLLanguage:NLEmbedding]()
  private var vectors=[String:[Double]]()
  private let fillers:Set<String>=["请问","如何","请","什么","怎么","多少","哪儿","哪里","怎样","哪些","可以","提供","怎样做","请用","问题","请简","简短","回答","标注","出处","资料","根据","应该","可以","里的","中的","的是","并标","原文","在哪","the","was","and","are","where","what","how","for","does","when","with"]
  func search(_ docs:[SourceDoc], _ question:String, semantic:Bool, limit:Int?=nil) throws -> SearchResults {
    let q=question.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
    let plan=ResearchPlan(q)
    let lang:NLLanguage=q.contains(where:{!$0.isASCII && $0.isLetter}) ? .simplifiedChinese : .english
    let active=semantic && q.contains(where:\.isLetter)
    if active {
      if words[lang]==nil {words[lang]=NLEmbedding.wordEmbedding(for:lang)}
      if sentences[lang]==nil {sentences[lang]=NLEmbedding.sentenceEmbedding(for:lang)}
    }
    // Strip only the formatting requests, not the sentence containing the query.
    let content=q.replacingOccurrences(of:"标注出处|只回答|简短回答",with:" ",options:.regularExpression)
    let terms=content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? q:content
    let tokenizer=NLTokenizer(unit:.word)
    tokenizer.setLanguage(lang);tokenizer.string=terms
    let tokens=Set(tokenizer.tokens(for:terms.startIndex..<terms.endIndex).map{String(terms[$0])}
      .filter{!fillers.contains($0) && $0.count>1})
    let keys=Match.keywords(terms).subtracting(fillers).filter { $0.count > 1 || terms.count == 1 || $0.allSatisfy(\.isNumber) }
    var nearby=[String:Double]()
    if active, let model=words[lang] {
      for token in tokens.sorted().prefix(24) where token.contains(where:\.isLetter) {
        try Task.checkCancellation()
        for (word,distance) in model.neighbors(for:token,maximumCount:6) where word.count>1 && distance<0.99 {
          nearby[word]=max(nearby[word] ?? 0, 3 + (1-distance)*20)
        }
      }
    }
    let sentence=active ? sentences[lang] : nil
    let query=sentence?.vector(for:terms)
    var ranked=[(Double,SourceDoc,Passage)]()
    for doc in docs {
      let filename=(doc.title as NSString).deletingPathExtension.lowercased()
      let byName=filename.count>1 && q.contains(filename)
      let titleScore=tokens.filter{filename.contains($0)}.count
      for part in doc.parts {
        try Task.checkCancellation()
        let text=part.text.lowercased()
        var score=byName ? 12.0 : (plan.comparison ? Double(titleScore)*3 : 0)
        if plan.overview && limit==nil {score+=0.1}
        if !q.isEmpty && text.contains(q) {score+=100}
        for term in keys where text.contains(term) {score+=Double(min(term.count,10))}
        for term in tokens where text.contains(term) {score+=10}
        let related=nearby.compactMap { text.contains($0.key) ? $0.value : nil }.sorted(by:>)
        score+=related.prefix(3).reduce(0,+)
        // Sentence embeddings also encode writing style. Require a term or a
        // neighboring word before applying sentence similarity as a reranker.
        guard score>0 else {continue}
        if let query, let sentence {
          let id=lang.rawValue+doc.id.uuidString+part.label+":"+String(text.hashValue)
          let vec=vectors[id] ?? sentence.vector(for:text)
          if let vec {
            if vectors.count>=5000 {vectors.removeAll(keepingCapacity:true)}
            vectors[id]=vec
            var dot=0.0,a=0.0,b=0.0
            for (x,y) in zip(query,vec){dot+=x*y;a+=x*x;b+=y*y}
            let similarity=dot/max(1e-10,sqrt(a*b))
            score+=max(0,similarity)*4
          }
        }
        ranked.append((score,doc,part))
      }
    }
    let selection=plan.select(ranked,limit:limit)
    let top=selection.rows
    let hits=top.enumerated().map { (i,t) in
      Reference(id:i+1,document:t.1.id,title:t.1.origin ?? t.1.title,passage:t.2)
    }
    return SearchResults(hits:hits,semantic:active && (words[lang] != nil || query != nil),total:selection.total)
  }
}

// Stage only library-owned UUID records. The atomic catalog write is the
// commit point. An interrupted batch is rolled back or completed at launch.
extension Shelf {
  private var staging:URL {url.appendingPathComponent("Organization/Removal")}
  func recoverRemoval()throws {
    let fm=FileManager.default
    guard fm.fileExists(atPath:staging.path) else {return}
    let committed=try categories().committedRemoval
    for dir in try fm.contentsOfDirectory(at:staging,includingPropertiesForKeys:nil) {
      guard let token=UUID(uuidString:dir.lastPathComponent),
            try dir.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink==false else {continue}
      for file in try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) {
        guard file.pathExtension=="json",let id=UUID(uuidString:file.deletingPathExtension().lastPathComponent) else {continue}
        if committed==token {try fm.removeItem(at:file)}
        else {try fm.moveItem(at:file,to:path(id))}
      }
      if try fm.contentsOfDirectory(atPath:dir.path).isEmpty {try fm.removeItem(at:dir)}
    }
  }
  func removeBatch(_ ids:Set<UUID>,categories:inout Categories)throws {
    try recoverRemoval()
    let fm=FileManager.default,token=UUID()
    let dir=staging.appendingPathComponent(token.uuidString)
    try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    do {
      for id in ids {
        let file=path(id)
        try fm.moveItem(at:file,to:dir.appendingPathComponent(file.lastPathComponent))
      }
      categories.committedRemoval=token
      try saveCategories(categories)
    } catch {
      try recoverRemoval()
      throw error
    }
    // A failure to clean up after commit must not bring records back.
    try? recoverRemoval()
  }
}

// Prefer a manually chosen category. Classification uses only the extracted
// text already in memory, including when organizing an existing library.
enum LocalClassification {
  static let rules:[(String,[String])] = [
        ("会议与活动",["邀请函","邀请信","请柬","会议通知","会议议程","会议纪要","会议日程","成立大会","参会回执","会议手册","活动方案","invitation"]),
        ("课表与教务",["课程教学进度","教学进度","课程表","课表","授课安排","教学任务","排课","教学安排","调课","教学日历","监考安排"]),
        ("考试与题库",["试卷","试题","考卷","考题","题库","模拟题","答题卡","参考答案","选择题","评分标准"]),
        ("科研项目",["课题申报","项目申报","申请书","开题报告","研究方案","伦理审查","研究计划","结题报告","知情同意书","study protocol"]),
        ("教学资料",["课件","教案","教学大纲","讲义","授课","课堂","课程设计","教学查房","备课","lecture notes"]),
        ("指南与共识",["指南","专家共识","临床路径","guideline","expert consensus"]),
        ("综述与荟萃分析",["综述","系统评价","荟萃分析","meta-analysis","systematic review","scoping review"]),
        ("量表与评估",["量表","评分表","评定表","评估表","questionnaire","rating scale"]),
        ("书籍与教材",["教材","专著","教科书","手册","isbn","textbook","handbook"]),
        ("行政与事务",["工作总结","工作计划","工作报告","登记表","审批表","申请表","推荐表","报名表","公示","通知书"]),
        ("临床资料",["病历","病程记录","出院小结","出院记录","入院记录","检查报告","康复处方"]),
        ("研究论文",["研究论文","临床研究","随机对照","队列研究","original article","randomized trial"])
  ]
  static func suggest(_ doc:SourceDoc)->String? {assess(doc)?.0}
  static func assess(_ doc:SourceDoc)->(String,String)? {
    let heading=String((doc.parts.first?.text ?? "").prefix(120)).lowercased()
    let title=doc.title.lowercased()
    // Genre in the heading outranks incidental research terms or a DOI in a footer.
    let intro=doc.parts.prefix(3).map{String($0.text.prefix(450))}.joined(separator:" ").lowercased()
    if let word=rules[0].1.first(where:{title.contains($0) || heading.contains($0)}) {return (rules[0].0,"文种 · "+word)}
    if title.range(of:"工作汇报|活动总结|个人简介|专家简介|人员名单|申请审批|履历",options:.regularExpression) != nil{return ("行政与事务","文种 · 汇报或人员资料")}
    if title.range(of:"课程标准|教学设计|授课提纲",options:.regularExpression) != nil{return ("教学资料","文种 · 课程材料")}
    let excerpts=Array(doc.parts.dropFirst(3).prefix(4))+Array(doc.parts.suffix(1))
    let evidence=intro+" "+excerpts.map{String($0.text.prefix(300))}.joined(separator:" ").lowercased()
    let structure=[["doi:","doi.org/"],["摘要","abstract"],["关键词","keywords"],["方法","methods"],["结果","results"],["参考文献","references"]]
    if !rules.prefix(4).contains(where:{$0.1.contains(where:title.contains)}),
       title.range(of:"综述|指南|共识|meta-analysis|systematic review",options:.regularExpression)==nil,
       structure.filter({group in group.contains(where:evidence.contains)}).count>=3 {return ("研究论文","跨段论文结构")}
    for (i,sample) in [title,heading,intro].enumerated() {
      for (label,words) in rules {
        guard let word=words.first(where:sample.contains) else{continue}
        if label=="研究论文",i>0 {continue}
        return (label,(i==0 ? "文件名 · ":"正文 · ")+word)
      }
    }
    let votes=rules.map{label,words in (label,words.filter(evidence.contains).count)}.sorted{$0.1>$1.1}
    if votes[0].1>=2 && votes[0].1>votes[1].1{return (votes[0].0,"多段文种特征")}
    let signals=[["doi:","doi.org/"],["摘要","abstract"],["关键词","keywords"],["方法","methods"],["结果","results"]]
    if signals.filter({group in group.contains(where:intro.contains)}).count>=3 {return ("研究论文","多项论文结构特征")}
    return nil
  }
}

@MainActor extension Engine {
  func addImported(_ doc:SourceDoc,category:String)throws {
    guard category.isEmpty,categories.autoClassify != false,let name=LocalClassification.suggest(doc) else {
      try addBook(doc,category:category);return
    }
    if !categories.names.contains(name){try editCategory(nil,to:name)}
    try addBook(doc,category:name)
  }
}

struct ClassificationPlan: Identifiable, Sendable {
  struct Choice:Identifiable,Sendable {
    let id:UUID
    let title:String
    let before:String
    let after:String
    let reason:String
    var review=false
    var isFolder:Bool {after.hasPrefix(LibraryClassifier.prefix)}
  }
  var folders:Set<UUID>{Set(choices.filter{$0.before.isEmpty && $0.isFolder}.map(\.id))}
  let id=UUID()
  let revision:Int
  let choices:[Choice]
  let remaining:Int
  var defaults:Set<UUID>{Set(choices.filter{$0.before.isEmpty && !$0.isFolder && !$0.review}.map(\.id))}
}

@MainActor extension Engine {
  func classificationPlan() async -> ClassificationPlan {
    let labels=categories.assignments,docs=books,version=libraryRevision
    return await Task.detached(priority:.utility){
      let model=LibraryClassifier(docs,labels:labels)
      var changes=[ClassificationPlan.Choice](),remaining=0
      for doc in docs {
        let old=labels[doc.id.uuidString] ?? ""
        if old.hasPrefix(LibraryClassifier.prefix){continue}
        let title=doc.origin ?? doc.title
        if let (label,reason)=LocalClassification.assess(doc) {
          if old != label {changes.append(.init(id:doc.id,title:title,before:old,after:label,reason:reason))}
        } else if old.isEmpty {
          let prediction=model.predict(doc)
          let genre=LibraryClassifier.genre(doc)
          if let genre,prediction?.strong != true || prediction?.label==genre {
            changes.append(.init(id:doc.id,title:title,before:old,after:genre,reason:"目录或文件名 · 正文佐证"))
          } else if let prediction,prediction.strong,genre==nil {
            changes.append(.init(id:doc.id,title:title,before:old,after:prediction.label,reason:"本机模型 · 多项吻合"))
          } else if let group=LibraryClassifier.group(doc) {
            changes.append(.init(id:doc.id,title:title,before:old,after:group,reason:"按来源目录归组"))
          } else if let prediction {
            changes.append(.init(id:doc.id,title:title,before:old,after:prediction.label,reason:"本机模型 · 请复核",review:true))
          } else {remaining+=1}
        }
      }
      changes.sort{!$0.isFolder && $1.isFolder}
      return ClassificationPlan(revision:version,choices:changes,remaining:remaining)
    }.value
  }
  @discardableResult
  func applyClassification(_ plan:ClassificationPlan,selected:Set<UUID>) throws -> Int {
    guard !syncing,libraryError.isEmpty else{throw Problem("请等待文件夹同步完成。")}
    guard plan.revision==libraryRevision else{throw Problem("资料已变化，请重新预览。")}
    var next=categories,n=0
    for item in plan.choices where selected.contains(item.id) {
      guard (next.assignments[item.id.uuidString] ?? "")==item.before else{throw Problem("分类已变化，请重新预览。")}
      if !next.names.contains(item.after){try next.edit(nil,to:item.after)}
      next.assignments[item.id.uuidString]=item.after
      n+=1
    }
    if n>0 {try shelf.saveCategories(next);categories=next}
    return n
  }
  func classifyUnassigned() async throws ->Int {
    let plan=await classificationPlan()
    return try applyClassification(plan,selected:plan.defaults)
  }
}

// The original, unpartitioned shelf stays in place. Names are display-only.
struct LibraryCatalog: Codable {
  struct Item: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
  }
  static let original=Item(id:UUID(uuidString:"00000000-0000-0000-0000-000000000000")!,name:"个人专业知识库")
  var selected=original.id
  var added=[Item]()
  var items:[Item] { [Self.original]+added }
  var current:Item { items.first{$0.id==selected} ?? Self.original }
  static func file(_ base:URL)->URL { base.appendingPathComponent("Libraries/catalog.json") }
  func dir(_ base:URL)->URL {
    selected==Self.original.id ? base : Self.file(base).deletingLastPathComponent().appendingPathComponent(selected.uuidString)
  }
  static func load(_ base:URL)throws -> Self {
    let path=file(base)
    guard FileManager.default.fileExists(atPath:path.path) else{return Self()}
    let value=try JSONDecoder().decode(Self.self,from:Data(contentsOf:path))
    guard value.current.id==value.selected, Set(value.items.map(\.id)).count==value.items.count else{throw Problem("知识库目录异常，请检查备份。")}
    return value
  }
  mutating func create(_ input:String)throws {
    let name=input.trimmingCharacters(in:.whitespacesAndNewlines)
    guard !name.isEmpty,name.count<=32,name.rangeOfCharacter(from:.controlCharacters)==nil,
          !items.contains(where:{$0.name.localizedCaseInsensitiveCompare(name) == .orderedSame})
    else{throw Problem("请输入不重复的知识库名称（1 至 32 字）。")}
    selected=UUID()
    added.append(Item(id:selected,name:name))
  }
}

@MainActor extension Engine {
  var libraryDir:URL {libraries.dir(archive.dir)}
  var libraryName:String {libraries.current.name}

  func openLibrary(_ id:UUID?=nil,creating name:String?=nil) async throws {
    guard !busy,!syncing,!changingLibrary,currentRead==nil else{throw Problem("请等待当前操作完成后再切换。")}
    var next=libraries
    if let name {try next.create(name)}
    else if let id,next.items.contains(where:{$0.id==id}) {next.selected=id}
    else {throw Problem("找不到此知识库。")}
    guard next.selected != libraries.selected else{return}
    guard try LibraryCatalog.load(archive.dir).items==libraries.items else{throw Problem("知识库列表已变更，请重开软件。")}
    guard flush() else{throw Problem(saveError)}
    changingLibrary=true
    defer{changingLibrary=false}
    let dir=next.dir(archive.dir)
    let target=Shelf(url:dir.appendingPathComponent("Knowledge"))
    let (docs,groups,memos)=try await Task.detached(priority:.userInitiated){ () throws -> ([SourceDoc],Categories,[String:ImportMemo]) in
      if name != nil {
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
      } else if !FileManager.default.fileExists(atPath:dir.path) {
        throw Problem("该知识库的目录暂不可用，请检查本地备份。")
      }
      let docs=try target.load(),groups=try target.categories()
      let url=target.catalog.deletingLastPathComponent().appendingPathComponent("import-state.json")
      let memos=FileManager.default.fileExists(atPath:url.path) ? try JSONDecoder().decode([String:ImportMemo].self,from:Data(contentsOf:url)) : [:]
      return (docs,groups,memos)
    }.value
    try Task.checkCancellation()
    guard !syncing,!busy else{throw Problem("请等待当前操作完成。")}
    try releaseModel()
    try JSONEncoder().encode(next).write(to:LibraryCatalog.file(archive.dir),options:.atomic)
    indexTask?.cancel()
    libraries=next
    localIndex=LocalIndex(dir)
    libraryError="";indexStatus="";folderStatus=[:];lastSync="";syncSummary="";readProgress=""
    deferredFiles=memos;categories=groups;books=docs
    recoverIncompleteFolders()
    // Persist the old conversation, then start without the previous library's context.
    switchTo()
    chooseMode(.smart)
  }
}
