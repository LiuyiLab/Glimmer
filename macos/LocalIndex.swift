import Foundation
import NaturalLanguage
import SQLite3
import Accelerate

enum QueryMode:String,CaseIterable {case smart="智能混合检索",strict="仅查知识库",chat="普通对话"}

struct Lookup {
  let query:String
  let required:Bool
  let review:Bool
  let follow:Bool
  let enabled:Bool
  static let groups=[
    ["书籍","图书","借阅","归还"],["课表","课程表","教学任务","课程安排","授课计划","上课时间","哪些课","排课","教学进度表","课程教学进度","授课安排","教学安排"],
    ["试卷","考试卷","考卷","试题","考试题","考题"],
    ["脑卒中","中风","stroke"],["高血压","hypertension"],["糖尿病","diabetes"],
    ["脊髓损伤","spinal cord injury"],["随机对照","随机试验","randomized controlled trial"],
    ["综述","系统评价","systematic review"],["文献","论文","期刊"]
  ]
  static func expanded(_ q:String)->[String] {groups.filter{g in g.contains(where:q.lowercased().contains)}.flatMap{$0}}
  init(_ question:String,prior:[Line],mode:QueryMode) {
    let q=question.lowercased()
    let local=["知识库","资料库","我的资料","我有哪些","我这学期","哪些课","我的课","本地文件","我上传","我导入","我保存","我收藏","我之前","我以前","课表","查找","找出","帮我找","检索","原文","这份","这篇","这两","那份","这套","这学期","我的论文","我的文档","我写的","我的文件","我的试卷"].contains(where:q.contains)
    let history=prior.suffix(8)
    let referenced=history.last?.references?.isEmpty==false
    let continuing=["刚才","上面","上次","前面","看不到","继续","这两","这几","这份","这篇","那份","它们","其中","上一","再查","那套","这套","呢？","上文","这些","分别","还有吗","那篇","对照一下"].contains(where:q.contains) || (referenced && q.count<=24 && ["时间","几点","地点","哪里","周几","哪天","第几","第1题","第二题","答案呢","是谁","为什么","还有","哪页","出处","哪一页"].contains(where:q.contains))
    let context=continuing ? history.reversed().filter(\.user).compactMap{$0.text.components(separatedBy:"\n\n").first}.filter{!$0.contains("看不到")}.prefix(1).map{String($0.prefix(120))}.reversed().joined(separator:" "):""
    follow = !context.isEmpty
    let year=Calendar.current.component(.year,from:Date())
    let subject=(follow ? context+" "+question:question).replacingOccurrences(of:"个人专业知识库",with:"知识库")
    query=subject.replacingOccurrences(of:"今年",with:String(year)).replacingOccurrences(of:"去年",with:String(year-1))
    review=["逐题","审阅","审稿","逐条检查","检查试卷","检查一下试卷","重复题","有无错误","有没有错误","错误答案","全文分析","阅读全文","通读","核对全文","审查试卷","检查论文","逐段","校对全文"].contains(where:subject.contains) ||
      (subject.contains("检查") && ["试卷","考卷","论文","考试卷"].contains(where:subject.contains))
    required=mode == .strict || local || (follow && referenced) || review
    let general=["你好","谢谢","早上好","hello","hi","再见","你是谁","你是什么模型"].contains(q.trimmingCharacters(in:.punctuationCharacters)) ||
      ["翻译","润色","写一篇","写首","帮我写","改写","创作","编写代码","讲一个"].contains(where:q.hasPrefix)
    enabled=mode != .chat && (required || (!general && q.count>=2 && q.contains(where:\.isLetter)))
  }
}

// Match a dated personal timetable before generic class lists compete for the
// FTS candidate budget. Never resolve an explicit past period as "this term".
struct TeachingTerm {
  let start:Int
  let first:Bool
  init(year:Int,month:Int){
    start=month>=8 ? year:year-1
    first=month>=8 || month==1
  }
  static var current:TeachingTerm {
    let calendar=Calendar(identifier:.gregorian),now=Date()
    return TeachingTerm(year:calendar.component(.year,from:now),month:calendar.component(.month,from:now))
  }
  var label:String{"\(start)-\(start+1)学年"+(first ? "第一学期":"第二学期")}
  static func personal(_ q:String)->Bool{
    // Only route simple requests for one's own schedule. Additional names,
    // dates, course titles or cross-document comparisons retain full search.
    let text=q.filter{!$0.isWhitespace && !$0.isPunctuation}
    let subject=#"(?:(?:我(?:这学期|本学期)?|(?:这学期|本学期)我?|个人)的?)"#
    let timetable=#"(?:课表|课程表|课程安排|授课安排|授课计划|教学安排)"#
    let request=#"(?:有|要上|要讲|上|讲)?(?:哪些|什么|几门|几节|多少)课(?:程)?"#
    let prefix=#"^(?:请问|请|帮我|查一下|找一下|查看|查询|列出|告诉我|看看|根据|整理一下|全库|知识库|检索)*"#
    let detail=#"(?:分别|共|一共|在哪上课|在哪里上课|多少学时|上课时间|时间|地点|教室|和|与|及|是怎么安排的|是什么|吗|呢)*$"#
    let pattern=prefix+subject+"(?:"+timetable+"(?:[和与及]"+timetable+")?|"+request+")"+detail
    return text.range(of:pattern,options:.regularExpression) != nil
  }
  func matches(_ title:String)->Bool{
    guard ["我的课表","我的课程表","个人课表","个人课程表","我的授课安排","个人授课安排","我的课程安排"].contains(where:title.contains) else{return false}
    let name=title.filter{!$0.isWhitespace}
    let semester=first ? "[一1]":"[二2]"
    let pattern="\(start)[-–—~至]\(start+1)(学年)?[-_]?第?\(semester)学期"
    return name.range(of:pattern,options:.regularExpression) != nil || name.contains(first ? "\(start)年秋季":"\(start+1)年春季")
  }
}

private final class Stmt {
  let p:OpaquePointer
  init(_ db:OpaquePointer,_ sql:String)throws {
    var result:OpaquePointer?
    guard sqlite3_prepare_v2(db,sql,-1,&result,nil)==SQLITE_OK,let result else {throw Problem("搜索索引结构不可用。")}
    p=result
  }
  deinit{sqlite3_finalize(p)}
  func reset(){sqlite3_reset(p);sqlite3_clear_bindings(p)}
  func bind(_ n:Int32,_ s:String){sqlite3_bind_text(p,n,s,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self))}
  func string(_ n:Int32)->String{String(cString:sqlite3_column_text(p,n))}
  func next()throws->Bool{
    let status=sqlite3_step(p)
    if status==SQLITE_ROW{return true}
    guard status==SQLITE_DONE else{throw Problem("搜索索引读写失败，请检查可用空间。")}
    return false
  }
  func finish()throws{_ = try next();reset()}
}

// No model object is shared across lanes. SQLite stays isolated on LocalIndex.
private actor IndexEncoder {
  private lazy var encoder=NLEmbedding.sentenceEmbedding(for:.simplifiedChinese)
  func encode(_ items:[SourceDoc])->[(UUID,[Float])] {
    guard let encoder else{return []}
    var result=[(UUID,[Float])]()
    for doc in items {
      if Task.isCancelled {break}
      let positions=Set([0,doc.parts.count/2,doc.parts.count-1]).sorted()
      let excerpt=positions.compactMap{i -> String? in
        guard doc.parts.indices.contains(i) else{return nil}
        return String(doc.parts[i].text.prefix(positions.count==1 ? 160:64))
      }.joined(separator:" ")
      if let raw=encoder.vector(for:doc.title+" "+excerpt){
        let norm=sqrt(raw.reduce(0){$0+$1*$1})
        if norm>0 {result.append((doc.id,raw.map{Float($0/norm)}))}
      }
    }
    return result
  }
}

actor LocalIndex {
  private let lanes=(0..<min(3,max(1,ProcessInfo.processInfo.activeProcessorCount/3))).map{_ in IndexEncoder()}
  private let path:String
  private var db:OpaquePointer?
  private var keys=[UUID:Int64]()
  private var revisions=[UUID:String]()
  private var titles=[String:Set<UUID>]()
  private var embeddings=[UUID:[Float]]()
  private var languageModel:NLEmbedding?
  private var attempted=false
  private var ready=false
  // Discard whenever files change. Bound the extra in-memory index by passage count.
  private var courseWords=[UUID:[Set<String>]]()
  private var courseCount=0
  private var lastGeneration = -1
  init(_ dir:URL){path=dir.appendingPathComponent("Search17.sqlite").path}
  deinit{if let db{sqlite3_close_v2(db)}}
  private func sql(_ s:String)throws{
    guard let db,sqlite3_exec(db,s,nil,nil,nil)==SQLITE_OK else {throw Problem("无法更新本地搜索索引，请检查磁盘和权限。")}
  }
  private func open()throws{
    if ready{return}
    if let db{sqlite3_close_v2(db);self.db=nil}
    guard sqlite3_open(path,&db)==SQLITE_OK,let db else{throw Problem("无法创建本地搜索索引。")}
    try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:path)
    sqlite3_busy_timeout(db,3000)
    try sql("PRAGMA temp_store=MEMORY; PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; CREATE TABLE IF NOT EXISTS docs(k INTEGER PRIMARY KEY AUTOINCREMENT,uid TEXT UNIQUE,rev TEXT,vector BLOB)")
    do{try sql("CREATE VIRTUAL TABLE IF NOT EXISTS terms USING fts5(title,body,content='',contentless_delete=1)")}
    catch{try sql("CREATE VIRTUAL TABLE IF NOT EXISTS terms USING fts5(title,body)")}
    let q=try Stmt(db,"SELECT k,uid,rev,vector FROM docs")
    keys.removeAll();revisions.removeAll();embeddings.removeAll()
    while try q.next(){
      guard let id=UUID(uuidString:q.string(1)) else{continue}
      keys[id]=sqlite3_column_int64(q.p,0);revisions[id]=q.string(2)
      let bytes=Int(sqlite3_column_bytes(q.p,3))
      if bytes>0,bytes%4==0,let pointer=sqlite3_column_blob(q.p,3){
        var values=[Float](repeating:0,count:bytes/4)
        values.withUnsafeMutableBytes{$0.copyBytes(from:UnsafeRawBufferPointer(start:pointer,count:bytes))}
        embeddings[id]=values
      }
    }
    ready=true
  }

  // Overlapping Chinese pairs and complete ASCII words support exact phrases,
  // hyphenated course codes and dates without a system tokenizer at build time.
  static func tokens(_ s:String)->String {
    var out=String(),prev:Unicode.Scalar?,paired=false
    out.reserveCapacity(s.utf8.count*2)
    func flush(){
      if let p=prev,!paired{out.unicodeScalars.append(p)}
      prev=nil;paired=false
      if !out.isEmpty && out.utf8.last != 32 {out.append(" ")}
    }
    for c in s.unicodeScalars {
      if (0x3400...0x9fff).contains(c.value) {
        if let p=prev{out.unicodeScalars.append(p);out.unicodeScalars.append(c);out.append(" ");paired=true}
        else if !out.isEmpty && out.utf8.last != 32 {out.append(" ")}
        prev=c
      }else if CharacterSet.alphanumerics.contains(c){
        if prev != nil {flush()}
        out.unicodeScalars.append(c)
      }else{flush()}
    }
    flush()
    return out
  }
  static func revision(_ d:SourceDoc)->String{
    (d.tracking?.contentStamp ?? d.original?.contentStamp ?? "saved")+":"+d.title+":"+String(d.parts.count)
  }
  @discardableResult func update(_ docs:[SourceDoc],generation:Int,partial:Bool=false,progress:@Sendable (Int,Int)->Void={_,_ in}) throws->Int{
    try open()
    guard let db,generation>=lastGeneration else{return 0}
    if generation==lastGeneration{return 0}
    courseWords.removeAll();courseCount=0
    let live=Set(docs.map(\.id))
    if !partial {titles.removeAll(keepingCapacity:true)}
    for d in docs {
      for term in Self.tokens((d.title as NSString).deletingPathExtension.lowercased()).split(separator:" "){
        titles[String(term),default:[]].insert(d.id)
      }
    }
    let removed=partial ? [] : keys.keys.filter{!live.contains($0)}
    let changed=docs.filter{Self.revision($0) != revisions[$0.id]}
    if changed.isEmpty && removed.isEmpty{if !partial{lastGeneration=generation};return 0}
    let insert=try Stmt(db,"INSERT INTO terms(rowid,title,body) VALUES(?,?,?)")
    let register=try Stmt(db,"INSERT INTO docs(uid,rev) VALUES(?,?)")
    let drop=try Stmt(db,"DELETE FROM terms WHERE rowid BETWEEN ? AND ?")
    func remove(_ id:UUID)throws{
      guard let key=keys[id] else{return}
      sqlite3_bind_int64(drop.p,1,key<<32);sqlite3_bind_int64(drop.p,2,(key<<32)+4294967295)
      try drop.finish()
      try sql("DELETE FROM docs WHERE k=\(key)")
      keys[id]=nil;revisions[id]=nil;embeddings[id]=nil
    }
    try sql("BEGIN IMMEDIATE")
    do {
      for id in removed {try remove(id)}
      for (i,doc) in changed.enumerated(){
        try Task.checkCancellation()
        try remove(doc.id)
        let rev=Self.revision(doc)
        register.bind(1,doc.id.uuidString);register.bind(2,rev);try register.finish()
        let key=sqlite3_last_insert_rowid(db)
        let title=Self.tokens((doc.title as NSString).deletingPathExtension)
        for (n,part) in doc.parts.enumerated(){
          sqlite3_bind_int64(insert.p,1,(key<<32)+Int64(n))
          insert.bind(2,title);insert.bind(3,Self.tokens(part.text));try insert.finish()
        }
        keys[doc.id]=key;revisions[doc.id]=rev
        if (i+1)%128==0 {
          try sql("COMMIT");progress(i+1,changed.count);try sql("BEGIN IMMEDIATE")
        }
      }
      try sql("COMMIT");if !partial{lastGeneration=generation}
    }catch{try? sql("ROLLBACK");ready=false;lastGeneration = -1;throw error}
    return changed.count
  }

  private func vector(_ text:String)->[Float]?{
    if !attempted{languageModel=NLEmbedding.sentenceEmbedding(for:.simplifiedChinese);attempted=true}
    guard let values=languageModel?.vector(for:text) else{return nil}
    let norm=sqrt(values.reduce(0){$0+$1*$1})
    guard norm>0 else{return nil}
    return values.map{Float($0/norm)}
  }
  func missingVectors(_ docs:[SourceDoc])->([SourceDoc],Int){
    (docs.filter{embeddings[$0.id]==nil},embeddings.count)
  }
  func embed(_ docs:[SourceDoc],generation:Int) async throws->Int {
    guard ready,generation==lastGeneration else{return 0}
    let width=lanes.count
    let encoded=await withTaskGroup(of:[(UUID,[Float])].self){group in
      for (n,lane) in lanes.enumerated() where n<docs.count {
        group.addTask{await lane.encode(stride(from:n,to:docs.count,by:width).map{docs[$0]})}
      }
      var values=[(UUID,[Float])]()
      for await batch in group {values+=batch}
      return values
    }
    try Task.checkCancellation()
    guard ready,let db,generation==lastGeneration else{return 0}
    let set=try Stmt(db,"UPDATE docs SET vector=? WHERE k=?")
    try sql("BEGIN IMMEDIATE")
    do{
      for (id,vec) in encoded {
        guard let key=keys[id] else{continue}
        _=vec.withUnsafeBytes{sqlite3_bind_blob(set.p,1,$0.baseAddress,Int32($0.count),unsafeBitCast(-1,to:sqlite3_destructor_type.self))}
        sqlite3_bind_int64(set.p,2,key);try set.finish()
        embeddings[id]=vec
      }
      try sql("COMMIT")
    }catch{try? sql("ROLLBACK");ready=false;lastGeneration = -1;throw error}
    return embeddings.count
  }

  func search(_ docs:[SourceDoc],generation:Int,scope:Set<UUID>?,query:String,semantic:Bool,limit:Int?=nil) async throws->SearchResults {
    try Task.checkCancellation()
    try update(docs,generation:generation)
    guard lastGeneration==generation,let db else{throw CancellationError()}
    let items=docs.filter{scope?.contains($0.id) ?? true}
    guard !items.isEmpty else{return SearchResults(hits:[],semantic:false)}
    if limit==nil,TeachingTerm.personal(query) {
      let term=TeachingTerm.current
      let schedules=items.filter{term.matches($0.title)}
      let parts=schedules.flatMap{doc in doc.parts.map{(doc,$0)}}
      // Keep all rows and source notes together for short personal timetables.
      // Larger or ambiguous searches still use ordinary passage ranking.
      if !parts.isEmpty,parts.count<=12,parts.reduce(0,{$0+$1.1.text.utf8.count})<=9000 {
        let refs=parts.enumerated().map{i,p in Reference(id:i+1,document:p.0.id,title:p.0.origin ?? p.0.title,passage:p.1)}
        return SearchResults(hits:refs,semantic:false,total:refs.count)
      }
    }
    let byKey=Dictionary(uniqueKeysWithValues:items.compactMap{d in keys[d.id].map{($0,d)}})
    let phrases=SearchTerms.make(query,semantic:semantic)
    let anchors=SearchTerms.anchors(query)
    var titleScore=[UUID:Double]()
    let byID=Dictionary(uniqueKeysWithValues:items.map{($0.id,$0)})
    for word in anchors {
      guard let ids=titles[word] else{continue}
      for id in ids where byID[id] != nil {titleScore[id,default:0]+=1}
    }
    let literal=SearchTerms.clean(query).trimmingCharacters(in:.whitespacesAndNewlines)
    let exam=Lookup.groups[2].contains(where:query.contains)
    let years=query.split(whereSeparator:{!$0.isNumber}).filter{$0.count==4 && $0.hasPrefix("20")}.map{String($0)}
    let major=query.range(of:#"[\p{Han}]{2,12}(?=专业)"#,options:.regularExpression).map{String(query[$0].suffix(4))}
    func priority(_ d:SourceDoc)->Double{
      var boost=titleScore[d.id,default:0]*3
      if exam && Lookup.groups[2].contains(where:d.title.contains){boost+=9}
      if !years.isEmpty && years.contains(where:d.title.contains){boost+=7}
      if let major,major.count==4,d.title.contains(major) || (d.parts.first?.text.contains(major) ?? false){boost+=12}
      return boost
    }
    let filter=scope==nil ? "" : " AND (rowid >> 32) IN ("+byKey.keys.map(String.init).joined(separator:",")+")"
    let plan=ResearchPlan(query)
    var rows=[ResearchPlan.Row](),used=Set<UUID>()
    var similarities=[UUID:Double]()
    if semantic,!embeddings.isEmpty,let q=vector(String(query.prefix(260))) {
      for doc in items {
        if let v=embeddings[doc.id],v.count==q.count {similarities[doc.id]=Double(vDSP.dot(v,q))}
      }
    }
    if !phrases.isEmpty {
      let stmt=try Stmt(db,"SELECT rowid,bm25(terms,6.0,1.0) FROM terms WHERE terms MATCH ?"+filter+" ORDER BY 2 LIMIT 180")
      stmt.bind(1,phrases)
      var seen=[UUID:Int]()
      while try stmt.next(){
        try Task.checkCancellation()
        let id=sqlite3_column_int64(stmt.p,0),n=Int(id & 4294967295)
        guard let doc=byKey[id>>32],doc.parts.indices.contains(n),seen[doc.id,default:0]<6 else{continue}
        seen[doc.id,default:0]+=1
        let score = -sqlite3_column_double(stmt.p,1)
        rows.append((score*(1+max(0,similarities[doc.id] ?? 0)),doc,doc.parts[n]))
        used.insert(doc.id)
      }
    }
    // Name matches are evaluated once per document, so very long documents
    // cannot push all shorter editions out of the passage shortlist.
    let highest=rows.first?.0 ?? 1
    if let maximum=titleScore.values.max(),maximum>=2 || (maximum==1 && anchors.count<=2) {
      let exact=titleScore.filter{$0.value>=max(1,maximum-1)}.compactMap{byID[$0.key]}
      let strongest=exact.map(priority).max() ?? 0
      for doc in exact where priority(doc)>=strongest*0.80 {
        if !used.contains(doc.id),let first=doc.parts.first{
          rows.append((highest*0.3,doc,first));used.insert(doc.id)
        }
      }
    }
    var scored=[UUID:Double]()
    var ranked=[ResearchPlan.Row]()
    for r in rows{
      if scored[r.1.id]==nil{scored[r.1.id]=priority(r.1)}
      // Prefer the actual passage over a title-only occurrence in a long paper.
      var exact=0.0
      if literal.count>=2 {
        if r.2.text.localizedCaseInsensitiveContains(literal){exact+=10}
        if r.1.title.localizedCaseInsensitiveContains(literal){exact+=12}
      }
      ranked.append((r.0 + exact + (scored[r.1.id] ?? 0),r.1,r.2))
    }
    rows=ranked
    if rows.isEmpty && plan.overview && limit==nil && (query.count<=8 || query.contains("全部资料")) {
      for doc in items.prefix(48){if let part=doc.parts.first{rows.append((1,doc,part))}}
    }
    if semantic {
      let best=rows.first?.0 ?? 1
      for doc in items.filter({!used.contains($0.id) && (similarities[$0.id] ?? 0)>0.78}).sorted(by:{similarities[$0.id]!>similarities[$1.id]!}).prefix(4){
        if let part=doc.parts.first{rows.append((best*0.35,doc,part))}
      }
    }
    // Require at least one discriminative match for automatic lookup.
    if anchors.count>=3 && !plan.overview && !rows.isEmpty {
      let needs=max(2,min(4,(anchors.count+2)/3))
      let aliases=semantic ? Lookup.expanded(query):[]
      rows=rows.filter{r in
        if (titleScore[r.1.id] ?? 0)>=Double(needs) {return true}
        if !aliases.isEmpty && aliases.contains(where:{r.1.title.contains($0) || r.2.text.contains($0)}) {return true}
        let words=Set(Self.tokens((r.1.title+" "+r.2.text).lowercased()).split(separator:" ").map{String($0)})
        return anchors.intersection(words).count>=needs
      }
    }
    // FTS may saturate with generic schedule terms. Give dated course rows
    // in indexed timetable files a second chance, confined to the current scope.
    if Compute.has(query,"课表|课程表|授课|教学进度|排课|课程安排|上课|学时") && !TeachingTerm.personal(query) {
      let keys=["课表","程表","进度","授课","排课","安排"]
      let schedules=keys.reduce(into:Set<UUID>()){$0.formUnion(titles[$1] ?? [])}
      let topic=anchors.subtracting(SearchTerms.anchors("教学进度表 授课安排 课程安排 课程表 课表 计划 上课 日期 时间 学时"))
      let best=rows.map{$0.0}.max() ?? 1
      var extra=[ResearchPlan.Row]()
      for id in schedules.sorted(by:{$0.uuidString<$1.uuidString}) where topic.count>=2 {
        guard let doc=byID[id], ["课表","课程表","授课","教学进度","排课","课程安排"].contains(where:doc.title.contains) else{continue}
        try Task.checkCancellation()
        let title=doc.title.lowercased()
        let head=String((doc.parts.first?.text ?? "").prefix(140))
        var choice:ResearchPlan.Row?
        let sets:[Set<String>]
        if let saved=courseWords[id] {sets=saved}
        else {
          sets=doc.parts.prefix(80).map{ p in
            let text=(title+" "+head+" "+p.text).precomposedStringWithCompatibilityMapping.lowercased()
            return Set(Self.tokens(text).split(separator:" ").map(String.init))
          }
          if courseCount+sets.count<=512 {courseWords[id]=sets;courseCount+=sets.count}
        }
        for (p,words) in zip(doc.parts,sets) {
          let count=topic.intersection(words).count
          guard count>=2 else{continue}
          let sameYear=years.isEmpty || years.contains{title.contains($0) || head.contains($0) || p.text.contains($0)}
          let score=best*(sameYear ? 1.25:0.45)+Double(count)*6
          if score > (choice?.0 ?? 0) {choice=(score,doc,p)}
        }
        if let choice {extra.append(choice)}
      }
      for r in extra {
        rows.removeAll{$0.1.id==r.1.id && $0.2.label==r.2.label}
        rows.append(r)
      }
    }
    let codes=Compute.matches(query.lowercased(),#"[a-z]{2,}[0-9]{3,}"#).map{$0[0]}
    if !codes.isEmpty {
      rows=rows.filter{r in codes.contains{code in (r.1.title+" "+r.2.text).lowercased().range(of:"(?<![a-z0-9])"+code+"(?![a-z0-9])",options:.regularExpression) != nil}}
    }
    let top=plan.select(rows,limit:limit)
    var chosen=top.rows
    if exam || plan.comparison || query.contains("哪些") || query.contains("对比"){
      var distinct=Set<UUID>()
      let diverse=rows.sorted{$0.0>$1.0}.filter{distinct.insert($0.1.id).inserted}
      let floor=(diverse.first?.0 ?? 0)*0.58
      let primary=Array(diverse.filter{$0.0>=floor}.prefix(limit ?? 12))
      chosen=Array((primary+top.rows.filter{r in !primary.contains(where:{$0.1.id==r.1.id && $0.2.label==r.2.label})}).prefix(limit ?? max(12,top.rows.count)))
    }
    let refs=chosen.enumerated().map{i,r in Reference(id:i+1,document:r.1.id,title:r.1.origin ?? r.1.title,passage:r.2)}
    return SearchResults(hits:refs,semantic:semantic && !similarities.isEmpty,total:top.total)
  }
}

enum SearchTerms {
  static func clean(_ question:String)->String {
    question.lowercased().replacingOccurrences(of:"在个人专业知识库里|你看不到吗|专业知识库|知识库|资料库|请问|请帮我|帮我|检索|你能|是否|给我|查一下|一下|能够|什么|怎么|这个|我的|有哪|需要|请你|能不能|标注出处|简短回答|哪里|应该|多少|资料中|我保存的|我上传的|请根据|检查|告诉我|有没有|错误",with:" ",options:.regularExpression)
  }
  static func anchors(_ q:String)->Set<String>{
    Set(LocalIndex.tokens(clean(q)).split(separator:" ").map{String($0)}.filter{$0.count>1})
  }
  static func make(_ question:String,semantic:Bool)->String {
    let text=clean(question)
    let stop=Set("请问 请帮 帮我 帮忙 这个 那个 怎么 什么 哪些 我的 是否 今年 有没有 有哪些 可以 一下 资料 知识库 专业知识库 个人 试试 里面 检索 查找 查一下 看不到 回答 整理 总结 分析 进行 问题 根据 原文 需要 以及 还有 多少 这份 这两 具体 如何 现在 the and what how where are for".split(separator:" ").map(String.init))
    let tokenizer=NLTokenizer(unit:.word)
    tokenizer.setLanguage(text.contains(where:{!$0.isASCII}) ? .simplifiedChinese:.english)
    tokenizer.string=text
    var terms=tokenizer.tokens(for:text.startIndex..<text.endIndex).map{String(text[$0])}.filter{$0.count>1 && !stop.contains($0)}
    if text.count<=40 {terms+=text.split(whereSeparator:{!$0.isLetter && !$0.isNumber}).filter{$0.count>1 && $0.count<=10}.map{String($0)}}
    if semantic{terms+=Lookup.expanded(question)}
    for phrase in text.split(whereSeparator:{!$0.isLetter && !$0.isNumber}) where phrase.count>2 && phrase.count<=24{
      if phrase.count<=8{terms.append(String(phrase))}
    }
    if terms.isEmpty && text.count==1 {terms=[text]}
    var unique=Set<String>()
    return terms.prefix(40).compactMap{t in
      let words=LocalIndex.tokens(t).trimmingCharacters(in:.whitespaces)
      guard !words.isEmpty,!stop.contains(t),unique.insert(words).inserted else{return nil}
      return "\""+words+"\""
    }.joined(separator:" OR ")
  }
}

@MainActor extension Engine {
  func beginIndexing(){
    indexEnabled=true
    scheduleIndex()
  }
  func scheduleIndex(){
    guard indexEnabled,!syncing,libraryError.isEmpty,scheduledRevision != libraryRevision else{return}
    scheduledRevision=libraryRevision
    let version=libraryRevision
    indexTask?.cancel()
    indexTask=Task(priority:.utility){[weak self] in
      guard let self else{return}
      do {
        try await Task.sleep(nanoseconds:180_000_000)
        let docs=self.books
        self.indexStatus="核对本地索引…"
        let index=self.localIndex
        try await index.update(docs,generation:version){[weak self] current,total in
          Task{@MainActor in
            if let self,self.libraryRevision==version{self.indexStatus="全文索引 \(current)/\(total)"}
          }
        }
        let (pending,existing)=await index.missingVectors(docs)
        var count=existing
        for n in stride(from:0,to:pending.count,by:24){
          try Task.checkCancellation()
          guard version==self.libraryRevision else{return}
          if n%240==0 {self.indexStatus="全文就绪 · 语义索引 \(existing+n)/\(docs.count)"}
          count=try await index.embed(Array(pending[n..<min(n+24,pending.count)]),generation:version)
          try await Task.sleep(nanoseconds:10_000_000)
        }
        if version==self.libraryRevision{
          self.indexStatus=docs.isEmpty ? "尚未导入资料":"全文 \(docs.count) · 语义 \(count)"
        }
      }catch is CancellationError{}catch{
        guard self.libraryRevision==version else{return}
        self.indexStatus="索引异常 · "+error.localizedDescription
        self.scheduledRevision = -1
      }
    }
  }

  func lookup(_ query:String,category:String?,semantic:Bool,limit:Int?=nil) async throws ->SearchResults{
    guard libraryError.isEmpty else{throw Problem(libraryError)}
    let version=libraryRevision
    if readableCache==nil {readableCache=availableBooks}
    let readable=readableCache ?? []
    let allowed:Set<UUID>? = category==nil && readable.count==books.count ? nil:Set(categories.filter(readable,category).map(\.id))
    let result=try await localIndex.search(books,generation:version,scope:allowed,query:query,semantic:semantic,limit:limit)
    guard version==libraryRevision else{throw Problem("资料库刚刚更新，请重新提问。")}
    return result
  }

  func reviewDocuments(_ hits:[Reference],query:String)->[SourceDoc]{
    var seen=Set<UUID>()
    let ids=hits.filter{seen.insert($0.document).inserted}.map(\.document)
    let map=Dictionary(uniqueKeysWithValues:books.map{($0.id,$0)})
    let docs=ids.compactMap{map[$0]}
    let words=Match.keywords(query.lowercased())
    let year=query.range(of:"20[0-9]{2}",options:.regularExpression).map{String(query[$0])}
    let exam=["考卷","考试卷","试卷","试题"].contains(where:query.contains)
    let variant=query.lowercased().range(of:#"[a-d]\s*卷"#,options:.regularExpression).map{String(query.lowercased()[$0].prefix(1))}
    let candidates=docs.compactMap{doc -> (SourceDoc,Int)? in
      let name=doc.title.lowercased()
      if let v=variant,!name.contains(v+"卷") && !name.contains("卷"+v) {return nil}
      if exam && !["试卷","考卷","考试卷","试题","答案"].contains(where:name.contains) {return nil}
      if let year,name.range(of:"20[0-9]{2}",options:.regularExpression) != nil,!name.contains(year){return nil}
      let score=words.filter{$0.count>=2 && name.contains($0)}.count
      return (doc,score)
    }
    let best=candidates.map{$0.1}.max() ?? 0
    guard best>0 else{return candidates.count==1 && !exam ? [candidates[0].0]:[]}
    var kept=candidates.filter{$0.1>=max(1,best-1)}.map{$0.0}
    if let span=query.range(of:#"[\p{Han}]{2,12}(?=专业)"#,options:.regularExpression) {
      let name=String(query[span].suffix(4))
      let match=kept.filter{$0.title.contains(name) || $0.parts.contains(where:{$0.text.contains(name)})}
      if !match.isEmpty {kept=match}
    }
    return kept
  }
}
