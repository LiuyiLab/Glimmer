import Foundation
import PDFKit
@main struct Tests {
 @MainActor static func main() async throws {
    let p=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:p)}
    let empty=Inspection(at:p,fast:true)
    precondition(empty.missing==19234547392 && empty.issues.count>=4)
    try FileManager.default.createDirectory(at:p,withIntermediateDirectories:true)
    try Data("GGUF".utf8).write(to:p.appendingPathComponent(Inspection.files[0].0))
    precondition(Inspection(at:p,fast:true).issues.contains{$0.contains("异常")})
    print("PASS missing runtime, missing and truncated weights")
    precondition(!Inspection.preferFast(ram:24,free:50000000000,remaining:19000000000))
    precondition(!Inspection.preferFast(ram:48,free:20000000000,remaining:19000000000))
    precondition(Inspection.preferFast(ram:48,free:50000000000,remaining:19000000000))
    precondition(Edition.gguf.assets(fast:false).count==3)
    precondition(Edition.bf16.assets(fast:false).filter{$0.name.hasSuffix(".safetensors")}.count==12)
    precondition(Edition.int4.assets(fast:false).filter{$0.name.hasSuffix(".safetensors")}.count==4)
    let sample=Asset(.gguf,"sample",3,"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad","https://example.invalid")
    let partial=p.appendingPathComponent("sample.part")
    try Data("ab".utf8).write(to:partial)
    precondition(sample.available(p)==2)
    try Data("abc".utf8).write(to:partial)
    try await transfer([sample],to:p,limit:3)
    try await transfer([sample],to:p,limit:1)
    let saved=p.appendingPathComponent("sample")
    try Data("bad".utf8).write(to:saved)
    do{try await transfer([sample],to:p,limit:1);fatalError()}catch is Problem{}
    let kept=try Data(contentsOf:saved)
    precondition(kept==Data("bad".utf8))
    let cancel=Task{try await Asset.run("/bin/sleep",["10"])}
    try await Task.sleep(nanoseconds:300_000_000)
    cancel.cancel()
    do{_=try await cancel.value;fatalError()}catch is CancellationError{}
    print("PASS recommendation, catalog, partial progress, hash, reuse, corruption protection and cancellation")
    if CommandLine.arguments.contains("--network") {
        for edition in [Edition.int4,.bf16] {
            let batch=edition.assets(fast:false).filter{["config.json","LICENSE","generation_config.json"].contains($0.name)}
            let dest=p.appendingPathComponent(edition.rawValue)
            try await transfer(batch,to:dest,limit:3)
            let u=dest.appendingPathComponent("config.json")
            let d=try Data(contentsOf:u)
            try d.prefix(200).write(to:dest.appendingPathComponent("config.json.part"))
            try FileManager.default.removeItem(at:u)
            try await transfer(batch,to:dest,limit:3)
            print("PASS",edition.rawValue,"parallel + resume")
        }
        return
    }
    let text=String(repeating:"山河日月。文档分块测试，保留所有文字。",count:1000)+"登记编号 7391"
    let long=try SourceDoc("长文",[("",text)])
    precondition(long.parts.count>10 && long.parts.map(\.text).joined()==text)
    let other=try SourceDoc("资料",[("第2页 · ","书店活动场地为二楼阅览室。")])
    let matches=Match.search([long,other],"书店活动场地在哪里？")
    precondition(matches.first?.ref=="资料 · 第2页 · 第1段")
    precondition(Match.search([long,other],"7391").first?.part==long.parts.last)
    precondition(Match.search([long,other],"月球背面").isEmpty)
    let shelf=Shelf(url:p.appendingPathComponent("library"))
    try shelf.save(long);try shelf.save(other)
    let savedBooks=try shelf.load()
    precondition(savedBooks.count==2 && savedBooks.contains(other))
    try shelf.remove(long)
    let remaining=try shelf.load()
    precondition(remaining==[other])
    let txt=p.appendingPathComponent("段落.txt")
    try text.write(to:txt,atomically:true,encoding:.utf8)
    let parsed=try SourceDoc.read(txt)
    precondition(parsed.parts==long.parts)
    do{_=try SourceDoc("空白",[("","  ")]);fatalError()}catch is Problem{}
    print("PASS long UTF-8 round trip, last section, source references, no match, persistent library, deletion, TXT and empty input")
    let question="提取开篇与末尾两个登记代号。只写两个数字。"
    for offset in 0..<8 {
        let body=String(repeating:"x",count:1486+offset)+"登记代号为 0028。日期 2026 年。登记代号：7210。"
        let doc=try SourceDoc("跨段",[("",body),("第2页 · ","最终登记代号为 9614。")])
        let read=Reading(doc,question)
        precondition(read.direct=="0028\n9614" && read.pages.first==body)
        precondition(Reading(doc,"列出所有登记代号").direct=="0028\n7210\n9614")
        precondition(Reading(doc,"只提取2026年之后的登记代号").direct==nil)
        precondition(read.excerpts.last=="【第2页】最终登记代号为 9614")
    }
    let ids=try SourceDoc("数据",[("","编号 AB-123。编号 0007。编号 0007。")])
    precondition(Reading(ids,"列出全部编号").direct=="AB-123\n0007\n0007")
    let list=try SourceDoc("多值",[("","编号为 0123、0456。")])
    precondition(Reading(list,"列出所有编号").direct==nil)
    let detail=String(repeating:"普通段落。",count:1500)
    let record=try SourceDoc("计划",[("","负责人林岚。"+detail+"预算 3270 元。"+detail+"最终决定延期至 9 月 21 日。")])
    let summary=Reading(record,"概括主要事实")
    precondition(summary.direct==nil && summary.hints.contains("林岚") && summary.hints.contains("3270") && summary.hints.contains("21"))
    let previous=Line(user:false,text:"旧版回答")
    let previousData=try JSONEncoder().encode(previous)
    let restoredLine=try JSONDecoder().decode(Line.self,from:previousData)
    precondition(restoredLine.excerpts==nil)
    print("PASS boundary-spanning codes, leading zeros, mixed IDs, duplicates, ambiguous tasks, evidence and legacy messages")
    if CommandLine.arguments.contains("--ocr") {
        let pdf=PDFDocument()
        let rows=["Rainy Night Bookshop • Event code 7391","春季阅读计划 登记编号 0286","会议室 Room B 日期 2026-05-18"]
        let rect=CGRect(x:0,y:0,width:720,height:420)
        let img=NSImage(size:rect.size)
        img.lockFocus()
        NSColor.white.setFill();rect.fill()
        for (i,row) in rows.enumerated(){
            NSAttributedString(string:row,attributes:[.font:NSFont.systemFont(ofSize:25),.foregroundColor:NSColor.black]).draw(at:NSPoint(x:20,y:330-i*90))
        }
        img.unlockFocus()
        pdf.insert(PDFPage(image:img)!,at:0)
        let u=p.appendingPathComponent("scan.pdf")
        precondition(pdf.write(to:u))
        for _ in 0..<3 {
            let parsed=try SourceDoc.read(u).parts.map(\.text).joined().filter{!$0.isWhitespace}
            print("OCR",parsed)
            for row in rows {precondition(parsed.contains(row.filter{!$0.isWhitespace}))}
        }
    }
    let legacy=try SourceDoc("原有文档",[("","已有的未分类资料。")])
    let kb=Archive(p.appendingPathComponent("Personal"))
    let files=Shelf(url:kb.dir.appendingPathComponent("Knowledge"))
    try files.save(legacy)
    let original=try Data(contentsOf:files.path(legacy.id))
    let engine=Engine(archive:kb)
    precondition(engine.categories.name(legacy)=="" && engine.books==[legacy])
    try engine.editCategory(nil,to:"书目")
    try engine.editCategory(nil,to:"教学")
    do {try engine.editCategory(nil,to:"教学");fatalError()}catch is Problem{}
    let folder=p.appendingPathComponent("资料")
    let sub=folder.appendingPathComponent("子目录")
    try FileManager.default.createDirectory(at:sub,withIntermediateDirectories:true)
    for (filename,value) in [("目录.txt","图书归还处设在东门蓝色柜台。"),("子目录/目录.txt","宾馆位于湖畔。"),("子目录/手册.MD","登记码 0836"),(".隐藏.txt","隐藏"),("~$锁定.docx","临时"),("忽略.csv","忽略"),("空白.txt"," ")] {
      try value.write(to:folder.appendingPathComponent(filename),atomically:true,encoding:.utf8)
    }
    try FileManager.default.createSymbolicLink(at:sub.appendingPathComponent("循环"),withDestinationURL:folder)
    let firstBatch=await engine.importFiles([folder],folders:true,category:"书目"){_ in}
    precondition(firstBatch.added==3 && firstBatch.failures.count==1 && firstBatch.skipped==4)
    let again=await engine.importFiles([folder],folders:true,category:"教学"){_ in}
    precondition(again.duplicates==3 && again.added==0 && engine.books.count==4)
    try engine.editCategory("书目",to:"读者服务")
    let reloaded=Engine(archive:kb)
    let docs=reloaded.categories.filter(reloaded.books,"读者服务")
    precondition(docs.count==3 && reloaded.categories.filter(reloaded.books,"")==[legacy])
    let hotel=docs.first{$0.origin=="资料/子目录/目录.txt"}!
    try reloaded.move(hotel,to:"教学")
    try reloaded.editCategory("教学",to:nil)
    let check=Engine(archive:kb)
    precondition(check.categories.name(hotel)=="" && check.books.count==4)
    let oldBytes=try Data(contentsOf:files.path(legacy.id))
    precondition(original==oldBytes)
    let idHits=try await KnowledgeSearch.shared.search(docs,"0836",semantic:true)
    precondition(idHits.hits.count==1 && idHits.hits.first?.title=="资料/子目录/手册.MD")
    let exact=try await KnowledgeSearch.shared.search(docs,"书籍",semantic:false)
    precondition(exact.hits.isEmpty)
    let page=try SourceDoc("报名.pdf",[("第3页 · ","审核编号 9457，地点在南门。")])
    let hit=try await KnowledgeSearch.shared.search([page],"9457",semantic:false)
    let line=Line(user:false,text:Reference.normalize("南门【1】[0][99]",count:1),references:hit.hits)
    precondition(line.text=="南门[1]（出处未核实）（出处未核实）")
    precondition(line.annotated.contains("[1] 报名.pdf · 第3页 · 第1段") && line.annotated.contains("审核编号 9457"))
    try check.addBook(page,category:"读者服务")
    check.lines=[Line(user:true,text:"审核地点？"),line];precondition(check.flush())
    try check.removeBook(page)
    let after=Engine(archive:kb)
    precondition(after.lines.last==line && !after.books.contains(page))
    let interrupted=Task {await after.importFiles([folder],folders:true,category:""){_ in}}
    interrupted.cancel()
    let cancelled=await interrupted.value
    precondition(cancelled.stopped && cancelled.added==0)
    print("PASS legacy knowledge, categories, nested folders, duplicates, errors, symlinks, cancellation, citation validation, copy and persistence")
    if CommandLine.arguments.contains("--semantic") {
      let en=try SourceDoc("Staff",[("","Please contact the doctor at reception.")])
      for _ in 0..<3 {
        for (q,expected) in [("书籍","图书"),("酒店","宾馆"),("physician","doctor")] {
          let result=try await KnowledgeSearch.shared.search(docs+[en],q,semantic:true)
          precondition(result.semantic && result.hits.first?.passage.text.contains(expected)==true)
        }
        let outside=try await KnowledgeSearch.shared.search(after.categories.filter(after.books,"读者服务"),"酒店",semantic:true)
        precondition(!outside.hits.contains{$0.document==hotel.id})
        let none=try await KnowledgeSearch.shared.search(docs,"火星轨道",semantic:true)
        precondition(none.hits.isEmpty)
      }
      print("PASS semantic and keyword distinction, Chinese, English, no match, category isolation x3")
    }
    if CommandLine.arguments.contains("--knowledge") {
      let qa=Engine(archive:Archive(p.appendingPathComponent("QA")))
      defer { qa.shutdown() }
      try qa.editCategory(nil,to:"读者服务")
      let guide=try SourceDoc("读者指南.txt",[("","读者借阅服务：图书归还处设在东门蓝色柜台，开放到晚上八点。")])
      try qa.addBook(guide,category:"读者服务")
      try qa.addBook(SourceDoc("其他分馆.txt",[("","书籍送到西门。")]))
      await qa.connect()
      guard qa.ready else {print(qa.warning);exit(1)}
      qa.askLibrary("读者服务",semantic:true)
      qa.draft="书籍应该送到哪里？请简短回答并标注出处。"
      qa.send()
      for _ in 0..<180 where qa.busy { try await Task.sleep(nanoseconds:1_000_000_000) }
      let last=try qa.archive.read(qa.active).lines.last
      print(qa.warning,last?.text ?? "")
      guard !qa.busy, let last, !last.user, last.text.contains("东门"), !last.text.contains("西门"),
        last.text.contains("[1]"),last.references?.map(\.document)==[guide.id],
        last.references?.first?.passage==guide.parts.first else {exit(1)}
      print("PASS scoped semantic QA with a persisted, numbered original passage")
      return
    }
    try await test15(p)
    let store=Archive(p)
    if CommandLine.arguments.contains("--smoke") {
        let e=Engine(archive:store)
        await e.connect()
        guard e.ready else {print(e.warning); e.shutdown();exit(1)}
        e.draft="请只回答数字，1加1等于几？"
        e.send()
        for _ in 0..<180 where e.busy {try await Task.sleep(nanoseconds:1_000_000_000)}
        print(e.state,e.warning,e.lines.last?.text ?? "")
        e.shutdown()
        guard e.lines.last?.user==false,e.lines.last?.text.contains("2")==true else {exit(1)}
        return
    }
    let a=Engine(archive:store)
    let first=a.active
    let photo=Data([55,88,22])
    a.lines=[Line(user:true,text:"第一条",photo:photo),Line(user:false,text:"回答内容")]
    a.draft="草稿";a.picture=photo
    try await Task.sleep(nanoseconds:900_000_000)
    let restored=try store.read(first)
    precondition(!a.pending && restored.lines.count==2 && restored.lines[0].photo==photo && restored.picture==photo)
    a.switchTo()
    let second=a.active
    a.draft="新对话草稿"
    a.switchTo(first)
    precondition(a.history.count==2 && a.draft=="草稿" && a.picture==photo)
    a.rename(first,"重命名")
    let b=Engine(archive:store)
    precondition(b.active==first && b.title=="重命名" && b.lines.last?.text=="回答内容")
    let stamp=b.history.first(where:{$0.id==first})!.modified
    b.draft=String(b.draft);b.flush()
    precondition(b.history.first(where:{$0.id==first})!.modified==stamp)
    b.switchTo(second)
    precondition(b.draft=="新对话草稿")
    b.lines=[Line(user:true,text:"问"),Line(user:false,text:"")]
    b.shutdown()
    let c=Engine(archive:store)
    precondition(c.active==second && c.lines.count==1)
    let broken=store.file(UUID());try Data([0]).write(to:broken)
    let d=Engine(archive:store)
    precondition(d.damaged==1 && d.history.count==2 && d.active==second)
    let data=try Data(contentsOf:broken)
    precondition(data==Data([0]))
    print("PASS auto-save, images, draft, switch, titles, reload, interrupted reply, damaged record isolation")
 }
 @MainActor static func test15(_ p:URL) async throws {
    // Isolated folder with a stable document identity, an independent history snapshot
    // and a second category used for manual moves.
    let syncArchive=Archive(p.appendingPathComponent("SyncArchive"))
    let syncEngine=Engine(archive:syncArchive)
    try syncEngine.editCategory(nil,to:"报告")
    try syncEngine.editCategory(nil,to:"归档")
    let root=p.appendingPathComponent("关联目录")
    let nested=root.appendingPathComponent("第二期")
    try FileManager.default.createDirectory(at:nested,withIntermediateDirectories:true)
    let mainFile=root.appendingPathComponent("计划.txt")
    try "春季图书计划 0198".write(to:mainFile,atomically:true,encoding:.utf8)
    let batch=await syncEngine.importFiles([root],folders:true,category:"报告"){_ in}
    precondition(batch.added==1 && syncEngine.categories.folders?.count==1)
    let oldDoc=syncEngine.books[0],rootID=syncEngine.categories.folders![0].id
    let snapshot=try await KnowledgeSearch.shared.search([oldDoc],"0198",semantic:true)
    syncEngine.lines=[Line(user:true,text:"计划？"),Line(user:false,text:"0198[1]",references:snapshot.hits)]
    precondition(syncEngine.flush())
    try syncEngine.move(oldDoc,to:"归档")
    try syncEngine.editCategory("报告",to:"年度报告")
    let newFile=nested.appendingPathComponent("计划.md")
    try "下半年安排 0734".write(to:newFile,atomically:true,encoding:.utf8)
    try "春季图书计划 0268".write(to:mainFile,atomically:true,encoding:.utf8)
    let reopened=Engine(archive:syncArchive)
    reopened.attach(reopened.books.first!,full:false)
    // The production timer executes one initial check before sleeping.
    reopened.startSync(seconds:1)
    for _ in 0..<60 where reopened.books.count<2 || reopened.syncing {try await Task.sleep(nanoseconds:100_000_000)}
    precondition(reopened.books.count==2 && reopened.source?.id==oldDoc.id && reopened.source?.parts[0].text.contains("0268")==true)
    precondition(reopened.categories.name(oldDoc)=="归档")
    let secondDoc=reopened.books.first{$0.id != oldDoc.id}!
    precondition(reopened.categories.name(secondDoc)=="年度报告")
    try "春季图书计划 0527".write(to:mainFile,atomically:false,encoding:.utf8)
    for _ in 0..<60 where reopened.source?.parts[0].text.contains("0527") != true || reopened.syncing {try await Task.sleep(nanoseconds:100_000_000)}
    precondition(reopened.source?.parts[0].text.contains("0527")==true)
    reopened.shutdown()
    let latest=Engine(archive:syncArchive)
    let updated=try await KnowledgeSearch.shared.search(latest.books,"0527",semantic:true)
    let stale=try await KnowledgeSearch.shared.search(latest.books,"0198",semantic:true)
    precondition(stale.hits.isEmpty && updated.hits.first?.document==oldDoc.id && latest.lines.last?.annotated.contains("0198")==true)
    try latest.configureFolder(rootID,paused:true)
    try "春季图书计划 0628".write(to:mainFile,atomically:true,encoding:.utf8)
    await latest.refreshFolders()
    precondition(latest.books.first{$0.id==oldDoc.id}!.parts[0].text.contains("0527"))
    try latest.configureFolder(rootID,paused:false)
    await latest.refreshFolders()
    let expectedDoc=latest.books.first{$0.id==oldDoc.id}!
    precondition(expectedDoc.parts[0].text.contains("0628"))
    try "".write(to:mainFile,atomically:true,encoding:.utf8)
    await latest.refreshFolders()
    precondition(latest.books.contains(expectedDoc) && latest.folderStatus[rootID]?.contains("异常")==true)
    try FileManager.default.removeItem(at:mainFile)
    let away=p.appendingPathComponent("离线")
    try FileManager.default.moveItem(at:root,to:away)
    await latest.refreshFolders()
    precondition(latest.books.count==2 && latest.books.contains(expectedDoc))
    try FileManager.default.moveItem(at:away,to:root)
    try latest.removeBook(secondDoc)
    await latest.refreshFolders()
    precondition(latest.books==[expectedDoc])
    try latest.configureFolder(rootID,paused:nil)
    try "新版本".write(to:mainFile,atomically:true,encoding:.utf8)
    await latest.refreshFolders()
    precondition(latest.books==[expectedDoc] && latest.categories.folders?.isEmpty==true)
    print("PASS folder startup and timer, atomic replacement, same-size edits, subfolders, stable ID, saved evidence, moves, pause/resume, read failure, offline, exclusions, unlink")
    let library=try (0..<7).map { i in
      try SourceDoc("分馆\(i)",(0..<(i==0 ? 20:2)).map{ page in ("第\(page+1)页 · ","四月活动到场人数 \(100+i) 人，批次 \(i)-\(page)。") })
    }
    let combined=try await KnowledgeSearch.shared.search(library,"综合比较四月活动到场人数",semantic:false)
    precondition(Set(combined.hits.prefix(7).map(\.document)).count==7 && combined.hits.count>7)
    precondition(combined.hits.map(\.id)==Array(1...combined.hits.count))
    let mixedQuery=try await KnowledgeSearch.shared.search(library,"综合比较各分馆四月活动到场人数，标注出处。只列六行，不写其他内容。",semantic:false)
    precondition(Set(mixedQuery.hits.map(\.document)).count==7)
    let overview=try await KnowledgeSearch.shared.search(library,"概括所有文档",semantic:false)
    precondition(Set(overview.hits.map(\.document)).count==7)
    let brief=try await KnowledgeSearch.shared.search(library,"106",semantic:false)
    precondition(brief.hits.count==2 && brief.hits.allSatisfy{$0.document==library.last!.id})
    let multiple=Reference.normalize("对照【资料1，4、6】[2][19]",count:6)
    precondition(multiple=="对照[1][4][6][2]（出处未核实）")
    let rich=Reference(id:17,document:UUID(),title:"项目",passage:Passage(label:"第1段",text:String(repeating:"其他文字。",count:45)+"预算上限 3821 元。"+String(repeating:"其他文字。",count:30)))
    let excerpt=rich.material("预算上限",bytes:100)
    precondition(excerpt.contains("3821") && excerpt.hasPrefix("[17]"))
    precondition(rich.material("预算上限",bytes:64).contains("3821"))
    let large=try (1...55).map{try SourceDoc("分馆报告\($0)",[("","四月活动到场人数 \($0) 人。")])}
    let bounded=try await KnowledgeSearch.shared.search(large,"比较四月活动到场人数",semantic:false)
    precondition(bounded.total==55 && Set(bounded.hits.map(\.document)).count==48)
    print("PASS adaptive retrieval, multi-document diversity, coverage, focused numeric question, grouped citations and long context excerpts")
 }
}
