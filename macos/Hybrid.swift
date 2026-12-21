import Foundation
import NaturalLanguage

enum Office {
  static let extensions=["xls","xlsx","ppt","pptx"]
  static func task(_ url:URL)->Process {
    let p=Process()
    #if TEST
    let dir=Bundle.main.executableURL!.deletingLastPathComponent()
    #else
    let dir=Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS")
    #endif
    p.executableURL=dir.appendingPathComponent("glimmer-office")
    p.arguments=[url.path]
    return p
  }
  static func pages(_ data:Data)throws->[(String,String)] {
    guard let rows=try? JSONDecoder().decode([[String]].self,from:data),!rows.isEmpty,
          rows.allSatisfy({$0.count==2}) else{throw Problem("Office 文件没有可读正文，或已加密、超限。")}
    return rows.map{($0[0]+" · ",$0[0]+" · "+$0[1])}
  }
  static func read(_ url:URL)throws->[(String,String)] {
    let p=task(url),pipe=Pipe()
    p.standardOutput=pipe;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
    try p.run()
    let timeout=DispatchWorkItem{if p.isRunning{p.terminate()}}
    DispatchQueue.global().asyncAfter(deadline:.now()+25,execute:timeout)
    defer{timeout.cancel()}
    let data=pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus==0 else{throw Problem("Office 文件无正文、已加密、超限或格式不受支持。")}
    return try pages(data)
  }
}

enum Hybrid {
  static func active(_ root:LinkedFolder)->Bool {
    guard !root.paused,root.incomplete != true,let identity=root.identity,root.path != "/",
          (try? LinkedFolder.identifier(root.path))==identity else{return false}
    return (try? URL(fileURLWithPath:root.path).resourceValues(forKeys:[.volumeIsLocalKey]).volumeIsLocal)==true
  }
  static func allowed(_ url:URL,_ root:LinkedFolder)->Bool {
    let path=url.standardizedFileURL.path
    guard path.hasPrefix(root.path+"/"),!root.excluded.contains(path),
          !url.lastPathComponent.hasPrefix("~$"),SourceDoc.extensions.contains(url.pathExtension.lowercased()),
          (try? FileTrace(url)) != nil,
          let size=try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size<=32*1024*1024 else{return false}
    var part=url.standardizedFileURL
    while part.path != root.path {
      guard part.path.hasPrefix(root.path+"/"),!part.lastPathComponent.hasPrefix("."),
            let v=try? part.resourceValues(forKeys:[.isHiddenKey,.isPackageKey,.isSymbolicLinkKey]),
            v.isHidden != true,v.isSymbolicLink != true,v.isPackage != true else{return false}
      part.deleteLastPathComponent()
    }
    return true
  }
  static func keywords(_ query:String)->[String] {
    let text=SearchTerms.clean(query).replacingOccurrences(of:"这学期|本学期|查找|搜索|有哪些|帮我找|里的|关于",with:" ",options:.regularExpression)
    let tokenizer=NLTokenizer(unit:.word)
    tokenizer.setLanguage(.simplifiedChinese);tokenizer.string=text
    var fields=tokenizer.tokens(for:text.startIndex..<text.endIndex).map{String(text[$0])}
    fields+=text.split(whereSeparator:{!$0.isLetter && !$0.isNumber}).map(String.init)
    if Lookup.groups[1].contains(where:query.contains){fields+=["课表","课程表","教学进度","授课安排","教学任务"]}
    var seen=Set<String>()
    return Array(fields.filter{$0.count>=2 && $0.count<=32 && $0.allSatisfy({$0.isLetter || $0.isNumber}) && seen.insert($0).inserted}.prefix(12))
  }

  // A separate, bounded Spotlight query per approved root. Never run an
  // unscoped query, including when the list of linked folders is empty.
  static func spotlight(_ root:LinkedFolder,_ words:[String]) async throws->[URL] {
    guard active(root),!words.isEmpty,words.allSatisfy({$0.allSatisfy{$0.isLetter || $0.isNumber}}) else{return []}
    let p=Process()
    p.executableURL=URL(fileURLWithPath:"/usr/bin/mdfind")
    let terms=words.map{"(kMDItemFSName == '*\($0)*'cd || kMDItemTextContent == '*\($0)*'cd)"}
    p.arguments=["-0","-onlyin",root.path,terms.joined(separator:" || ")]
    let bytes=try await ImportReader.collect(p,pdf:false,stall:2,update:{_ in})
    return bytes.split(separator:0).prefix(400).map{URL(fileURLWithPath:String(decoding:$0,as:UTF8.self))}
  }

  static func supplement(_ local:SearchResults,question:String,roots:[LinkedFolder],known:Set<String>,limit:Int?) async throws->SearchResults {
    let words=keywords(question)
    guard !words.isEmpty,!roots.isEmpty else{return local}
    let start=ProcessInfo.processInfo.systemUptime
    func time()->Double{ProcessInfo.processInfo.systemUptime-start}
    var found=[(Int,URL,LinkedFolder)](),seen=known
    for root in roots where active(root) && time()<2.5 {
      try Task.checkCancellation()
      func add(_ url:URL,_ indexed:Bool){
        let name=url.lastPathComponent.lowercased()
        let score=words.filter{name.contains($0)}.reduce(0){$0+$1.count}
        guard (score>0 || indexed),seen.insert(url.standardizedFileURL.path).inserted,allowed(url,root) else{return}
        found.append((score,url,root))
      }
      for url in (try? await spotlight(root,words)) ?? [] {add(url,true)}
      try Task.checkCancellation()
      // A short, filename-only fallback for volumes not indexed by Spotlight.
      if found.count<6,let files=FileManager.default.enumerator(at:URL(fileURLWithPath:root.path),includingPropertiesForKeys:nil,options:[.skipsHiddenFiles,.skipsPackageDescendants]){
        for case let url as URL in files.prefix(16000) {
          try Task.checkCancellation()
          if time()>2.6{break}
          add(url,false)
        }
      }
    }
    var extra=[Reference](),used=Set<String>()
    let ranked=found.sorted{$0.0==$1.0 ? $0.1.lastPathComponent>$1.1.lastPathComponent : $0.0>$1.0}
    for (score,url,root) in ranked.prefix(6) {
      try Task.checkCancellation()
      guard time()<6.5,active(root),allowed(url,root),let trace=try? FileTrace(url) else{continue}
      do {
        let doc=try await ImportReader.extract(url,trace:trace,stall:3){_ in}
        guard active(root),allowed(url,root),try FileTrace(url)==trace else{continue}
        let matches=doc.parts.map{part ->(Int,Passage) in
          let text=part.text.lowercased()
          return (words.filter{text.contains($0)}.reduce(0){$0+$1.count},part)
        }.filter{$0.0+score>0}.sorted{$0.0>$1.0}
        for (_,part) in matches.prefix(2) where used.insert(part.text).inserted {
          extra.append(Reference(id:0,document:doc.id,title:doc.title,passage:part,external:trace))
        }
      }catch is CancellationError{throw CancellationError()} catch{continue}
    }
    try Task.checkCancellation()
    guard !extra.isEmpty else{return local}
    var all=Array(extra.prefix(2))+Array(local.hits.prefix(5))
    all.append(contentsOf:extra.dropFirst(2));all.append(contentsOf:local.hits.dropFirst(5))
    let refs=all.prefix(limit ?? max(12,local.hits.count)).enumerated().map{n,r in
      Reference(id:n+1,document:r.document,title:r.title,passage:r.passage,external:r.external)
    }
    return SearchResults(hits:refs,semantic:local.semantic,total:local.total+extra.count)
  }
}

@MainActor extension Engine {
  func hybridLookup(_ query:String,category:String?,semantic:Bool,limit:Int?=nil) async throws ->SearchResults{
    let result=try await lookup(query,category:category,semantic:semantic,limit:limit)
    guard category==nil,let roots=categories.folders,!roots.isEmpty else{return result}
    if TeachingTerm.personal(query),result.hits.contains(where:{TeachingTerm.current.matches($0.title)}) {return result}
    let version=libraryRevision
    var known=Set(books.compactMap{($0.tracking ?? $0.original)?.path})
    known.formUnion(deferredFiles.keys)
    let merged=try await Hybrid.supplement(result,question:query,roots:roots,known:known,limit:limit)
    guard version==libraryRevision,roots==categories.folders else{throw Problem("文件夹范围已变化，请重新检索。")}
    return merged
  }
  func sourceFor(_ ref:Reference)->SourceDoc?{
    guard let link=ref.external else{return books.first{$0.id==ref.document}}
    let url=URL(fileURLWithPath:link.path)
    guard (categories.folders ?? []).contains(where:{Hybrid.active($0) && Hybrid.allowed(url,$0)}),
          (try? FileTrace(url))==link else{return nil}
    return SourceDoc(id:ref.document,original:link,title:ref.title,passage:ref.passage)
  }
}
extension SourceDoc {
  init(id:UUID,original:FileTrace,title:String,passage:Passage){
    self.id=id;self.original=original;self.title=title;parts=[passage]
  }
}
