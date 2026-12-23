import Foundation
import PDFKit
@main struct Tests {
 @MainActor static func main() async throws {
    ImportReader.runWorkerIfNeeded()
    precondition(StudyLoopback.endpoint("items/ABCD1234/fulltext",0)?.host=="127.0.0.1")
    for path in ["../items","items/top?q=x","items/ABCD1234/file","items/top\n","http://example.invalid"]{
        precondition(StudyLoopback.endpoint(path,0)==nil)
    }
    print("PASS Zotero local read boundaries")
    let p=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:p)}
    let privacyDir=p.appendingPathComponent("modes")
    var policy=LibraryMode.read(privacyDir)
    precondition(policy.policy=="local" && !policy.mcp && policy.idle==5)
    let lan="http://192.168.5.3:8000/v1/chat/completions"
    let remote="https://api.example.invalid/v1/chat/completions"
    precondition(LibraryMode.allowed("cloud",remote,"demo") != nil)
    precondition(LibraryMode.allowed("lan",lan,"demo") != nil)
    for invalid in [remote,"http://192.168.2.8"+"@evil.invalid/v1/chat/completions","http://192.168.2.300/v1/chat/completions",lan+"?file=1",lan+"/..","http://172.32.1.1/v1/chat/completions"]{
        precondition(LibraryMode.allowed("lan",invalid,"demo")==nil)
    }
    policy.address=lan;policy.remoteModel="demo"
    precondition((try? policy.request("x",""))==nil)
    policy.policy="lan"
    precondition((try? policy.request("x","secret"))==nil)
    let req=try policy.request("synthetic","")
    precondition(req.httpMethod=="POST" && req.value(forHTTPHeaderField:"Authorization")==nil)
    try policy.write(privacyDir)
    precondition(LibraryMode.read(privacyDir).policy=="lan" && LibraryMode.read(p).policy=="local")
    for m in [LocalModel.q4,.q9] {precondition(m.arguments.contains("--offline") && !m.arguments.contains("--mmproj") && m.arguments.contains(m.light!.name))}
    print("PASS default offline, private address validation, no cleartext credential, library isolation and compact model plans")
    precondition(LocalModel.prefer("查日期",visual:false,review:false) == .qwen)
    precondition(LocalModel.prefer("精读文献",visual:false,review:false) == .muse)
    precondition(LocalModel.prefer("描述",visual:true,review:false) == .muse)
    precondition(!LocalModel.qwen.arguments.contains("--model-draft") && LocalModel.qwen.arguments.contains("off"))
    precondition(Compute.numbers("汇总：-1.2、3.1、0.1")!.contains("合计 2 "))
    precondition(Compute.numbers("平均值：0.1 0.2")!.contains("平均值 0.15") && Compute.numbers("统计 1mg 20kg")==nil)
    precondition(Compute.column("汇总「人数」列")=="人数")
    precondition(Compute.table("人数","Sheet · 第1行 · A=组 | C=人数\nSheet · 第2行 · A=甲 | C=4\nSheet · 第3行 · A=乙 | C=6\nSheet · 第4行 · A=总计 | C=10").contains("合计 10 "))
    precondition(Compute.table("人数","组|人数\n甲|4\n乙|缺失").contains("无法"))
    let sampleGrid="日期|节次|学时\n9/1|1-3|3\n9/1|1-3|3\n10/8|5-6|2\n11/2|1-3|3\n合计8学时"
    precondition(Compute.hours("9月和10月课表统计",[sampleGrid]).contains("2 次，小计 5 学时"))
    precondition(Compute.hours("课表统计",["每次3学时\n- 9/1、9/8 2–4 节"]).contains("合计 6 学时"))
    print("PASS 2.2 routing, decimal list, schedule filters, duplicates and multi-date sessions")
    try await checkLibraries(p)
    try await checkProgressive(p)
    if CommandLine.arguments.contains("--libraries") {return}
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
    let src=p.appendingPathComponent("manual"), dest=p.appendingPathComponent("manual-installed")
    try FileManager.default.createDirectory(at:src,withIntermediateDirectories:true)
    let item=src.appendingPathComponent(sample.name)
    for bad in [nil,"bad"] as [String?] {
        if let bad {try Data(bad.utf8).write(to:item)}
        do{try await transfer([sample],to:dest,limit:1,offline:src);fatalError()}catch is Problem{}
        precondition(!FileManager.default.fileExists(atPath:dest.appendingPathComponent(sample.name).path))
    }
    try Data("abc".utf8).write(to:item)
    try await transfer([sample],to:dest,limit:1,offline:src)
    try Data("bad".utf8).write(to:item)
    try await transfer([sample],to:dest,limit:1,offline:src)
    let validCopy=try sample.valid(dest.appendingPathComponent(sample.name))
    precondition(validCopy)
    print("PASS offline model install, bad hash, missing file and no overwrite")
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
            let parsed=try await ImportReader.extract(u,trace:FileTrace(u)){_ in}.parts.map(\.text).joined().filter{!$0.isWhitespace}
            print("OCR",parsed)
            for row in rows {precondition(parsed.contains(row.filter{!$0.isWhitespace}))}
        }
    }
    let invitation=try SourceDoc("成立大会邀请函.docx",[("","临床研究 随机对照 doi: sample")])
    let unknown=try SourceDoc("备忘录.txt",[("","详情见 doi: sample")])
    let course=try SourceDoc("课程教学进度.xlsx",[("","研究论文")])
    precondition(LocalClassification.suggest(invitation)=="会议与活动")
    precondition(LocalClassification.suggest(unknown)==nil && LocalClassification.suggest(course)=="课表与教务")
    let sorter=Engine(archive:Archive(p.appendingPathComponent("review")))
    try sorter.editCategory(nil,to:"研究论文")
    try sorter.addBook(invitation,category:"研究论文")
    try sorter.addBook(course);try sorter.addBook(unknown)
    let proposed=await sorter.classificationPlan()
    precondition(proposed.defaults==[course.id] && proposed.remaining==1 && proposed.choices.count==2)
    precondition(sorter.categories.name(invitation)=="研究论文")
    try sorter.applyClassification(proposed,selected:proposed.defaults)
    precondition(sorter.categories.name(course)=="课表与教务" && sorter.categories.name(invitation)=="研究论文")
    let nextPlan=await sorter.classificationPlan()
    try sorter.applyClassification(nextPlan,selected:[invitation.id])
    let savedSorter=Engine(archive:sorter.archive)
    precondition(savedSorter.categories.name(invitation)=="会议与活动" && savedSorter.categories.name(unknown)=="")
    let repeatPlan=await savedSorter.classificationPlan()
    precondition(repeatPlan.choices.isEmpty)
    print("PASS classification preview, explicit correction, safe defaults, unknowns, saved result and repeat")
    if CommandLine.arguments.contains("--office") {
      let fixtures=Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("fixtures")
      let linked=p.appendingPathComponent("linked")
      try FileManager.default.createDirectory(at:linked,withIntermediateDirectories:true)
      let base=linked.resolvingSymlinksInPath()
      let sheet=base.appendingPathComponent("星云课表.xlsx")
      let ppt=fixtures.appendingPathComponent("talk.pptx")
      try FileManager.default.copyItem(at:fixtures.appendingPathComponent("schedule.xlsx"),to:sheet)
      let x=try SourceDoc.read(sheet),slides=try SourceDoc.read(ppt)
      precondition(x.parts.count==1 && x.parts[0].label.contains("第3行") && x.parts[0].text.contains("B=STAR87") && x.parts[0].text.contains("D=42"))
      precondition(slides.parts.count==2 && slides.parts[0].text.contains("ORBIT78") && slides.parts[1].text.contains("TAIL42"))
      var root=LinkedFolder(path:base.path,category:"",identity:try LinkedFolder.identifier(base.path))
      let empty=SearchResults(hits:[],semantic:false)
      func find(_ roots:[LinkedFolder]) async throws ->[Reference]{
        try await Hybrid.supplement(empty,question:"星云课表",roots:roots,known:[],limit:nil).hits
      }
      let none=try await find([])
      precondition(none.isEmpty && !Hybrid.allowed(ppt,root))
      let link=base.appendingPathComponent("星云课表.pptx")
      try FileManager.default.createSymbolicLink(at:link,withDestinationURL:ppt)
      precondition(!Hybrid.allowed(link,root))
      let hits=try await find([root])
      precondition(hits.count==1 && hits.first?.external?.path==sheet.path && hits.first?.passage.text.contains("STAR87")==true)
      let test=Engine(archive:Archive(p.appendingPathComponent("hybrid")))
      test.categories.folders=[root]
      let ref=hits.first!
      let target=try Original.resolve(ref,doc:test.sourceFor(ref))
      precondition(target.current && test.books.isEmpty)
      root.paused=true
      let paused=try await find([root])
      precondition(paused.isEmpty)
      root.paused=false;root.excluded.insert(sheet.path)
      let excluded=try await find([root])
      test.categories.folders=[root]
      precondition(excluded.isEmpty && test.sourceFor(ref)==nil)
      let bad=base.appendingPathComponent("bad.xlsx")
      try Data([0,1,2]).write(to:bad)
      do{_=try SourceDoc.read(bad);fatalError()}catch{}
      let report=await test.importFiles([sheet,ppt],folders:false,category:""){_ in}
      precondition(report.added==2)
      print("PASS Office cells, slide order, hybrid on demand, linked roots, exclusions, pause, revoked access and classification")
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
    precondition(again.unchanged==3 && again.added==0 && engine.books.count==4)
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
      qa.switchTo()
      let course=try SourceDoc("秋季课程表.txt",[("","秋季课程表：周三上午的课程是天文学，地点为蓝色教室。")])
      try qa.addBook(course)
      precondition(qa.queryMode == .smart && !qa.useLibrary)
      qa.draft="根据我的课表，周三上午上什么课？"
      qa.send()
      for _ in 0..<180 where qa.busy {try await Task.sleep(nanoseconds:1_000_000_000)}
      let auto=try qa.archive.read(qa.active).lines.last
      guard !qa.busy,let auto,!auto.user,auto.text.contains("天文学"),auto.references?.first?.document==course.id else{print(qa.warning);exit(1)}
      print("PASS default smart chat retrieved timetable, answered and saved source")
      qa.switchTo()
      let paper=try SourceDoc("天文学试卷A.docx",[("","第1题：演示观测站的编号是什么？")])
      let key=try SourceDoc("天文学试卷A答案.docx",[("","第1题答案：演示观测站编号为 829471。")])
      try qa.addBook(paper);try qa.addBook(key)
      qa.draft="逐题检查天文学试卷，列出每一题的答案。"
      qa.send()
      for _ in 0..<180 where qa.busy {try await Task.sleep(nanoseconds:1_000_000_000)}
      let review=try qa.archive.read(qa.active).lines.last
      guard !qa.busy,let review,!review.user,review.text.contains("829471"),Set(review.references?.map(\.document) ?? [])==[paper.id,key.id] else{print(qa.warning);exit(1)}
      print("PASS automatic exam and answer review with both source links")
      return
    }
    try await testIndex(p)
    try await test15(p)
    try await test16(p)
    try await testIncremental(p)
    try await testInterruptedImport(p)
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
 @MainActor static func testIndex(_ base:URL) async throws {
    let store=Archive(base.appendingPathComponent("Search"))
    let e=Engine(archive:store)
    let exam=try SourceDoc("康复课程试卷A.docx",[("","运动方向；第一题。机密代号 736209。")])
    let solution=try SourceDoc("康复课程试卷A答案.docx",[("","运动方向；第一题答案如下。")])
    let time=try SourceDoc("周课程表.txt",[("","周二在蓝色教学楼授课。")])
    try e.editCategory(nil,to:"课程")
    try e.addBook(exam);try e.addBook(solution);try e.addBook(time,category:"课程")
    let first=try await e.lookup("课表",category:nil,semantic:true)
    precondition(first.hits.first?.document==time.id)
    let history=[Line(user:true,text:"逐题检查康复课程试卷"),Line(user:false,text:"请上传")]
    let plan=Lookup("在个人专业知识库里，你看不到吗",prior:history,mode:.smart)
    precondition(plan.enabled && plan.required && plan.follow && plan.review)
    let hit=try await e.lookup(plan.query,category:nil,semantic:true)
    precondition(Set(e.reviewDocuments(hit.hits,query:plan.query).map(\.id))==[exam.id,solution.id])
    precondition(!Lookup("你好",prior:[],mode:.smart).enabled)
    precondition(!Lookup("谢谢",prior:[Line(user:false,text:"",references:hit.hits)],mode:.smart).enabled)
    precondition(e.reviewDocuments(hit.hits,query:"检查康复课程试卷B卷").isEmpty)
    precondition(!Lookup("搜索我的课表",prior:history,mode:.chat).enabled)
    precondition(Lookup("任意问题",prior:[],mode:.strict).required)
    let outside=try await e.lookup("736209",category:"课程",semantic:false)
    precondition(outside.hits.isEmpty)
    let index=LocalIndex(store.dir)
    let changes=try await index.update(e.books,generation:0)
    precondition(changes==0)
    try e.removeBook(exam)
    let stale=try await e.lookup("736209",category:nil,semantic:false)
    precondition(stale.hits.isEmpty)
    let doc=try SourceDoc("安排名单.txt",[("","调课代号 396841")])
    try e.addBook(doc)
    let added=try await e.lookup("396841",category:nil,semantic:false)
    precondition(added.hits.first?.document==doc.id)
    let matches=try GlimmerMCP.hits("396841",dir:store.dir)
    precondition(matches.first?.contains("396841")==true)
    let removed=try GlimmerMCP.hits("736209",dir:store.dir)
    precondition(removed.isEmpty)
    var ready=false
    func ask(_ method:String,_ params:String="{}",_ answer:String?=nil)->String {
        let message=#"{"jsonrpc":"2.0","id":1,"method":"\#(method)","params":\#(params)}"#
        let data=GlimmerMCP.reply(message,ready:&ready){q in precondition(q=="396841");return answer}
        return String(data:data!,encoding:.utf8)!
    }
    let request=#"{"name":"glimmer_search","arguments":{"query":"396841"}}"#
    precondition(ask("tools/call",request).contains("-32601"))
    precondition(ask("initialize").contains("protocolVersion"))
    precondition(ask("tools/list").contains("glimmer_search"))
    precondition(ask("tools/call",request).contains(GlimmerMCP.withheld))
    precondition(ask("tools/call",request,"approved").contains("approved"))
    precondition(ask("tools/call",request,String(repeating:"a",count:361)).contains(GlimmerMCP.withheld))
    precondition(ask("tools/call",#"{"name":"glimmer_search","arguments":{"query":"test","path":".."}}"#).contains("-32602"))
    print("PASS MCP consent, scoped read-only index, stale rows, size limit and path rejection")
    let reopened=Engine(archive:store)
    let persisted=try await reopened.lookup("396841",category:nil,semantic:false)
    precondition(persisted.hits.first?.document==doc.id)
    let f=base.appendingPathComponent("changed")
    try FileManager.default.createDirectory(at:f,withIntermediateDirectories:true)
    let url=f.appendingPathComponent("first.txt")
    try "094832".write(to:url,atomically:true,encoding:.utf8)
    _=await reopened.importFiles([f],folders:true,category:""){_ in}
    let original=try await reopened.lookup("094832",category:nil,semantic:false)
    precondition(original.hits.count==1)
    try "094833".write(to:url,atomically:true,encoding:.utf8)
    await reopened.refreshFolders()
    let previous=try await reopened.lookup("094832",category:nil,semantic:false)
    let changed=try await reopened.lookup("094833",category:nil,semantic:false)
    precondition(previous.hits.isEmpty && changed.hits.first?.document==original.hits.first?.document)
    let fall=TeachingTerm(year:2031,month:9)
    precondition(fall.label==TeachingTerm(year:2032,month:1).label)
    precondition(fall.matches("个人课表（2031–2032 学年第1学期）.pdf"))
    precondition(!fall.matches("个人课表 2031-2032 第二学期.pdf"))
    precondition(TeachingTerm(year:2032,month:4).matches("我的授课安排 2032年春季.md"))
    precondition(!TeachingTerm.personal("请比较上学期和这学期的课表"))
    precondition(!TeachingTerm.personal("我的课表与其他班级的课表有何不同"))
    precondition(!TeachingTerm.personal("这学期的课表里有其他老师的课程吗"))
    let term=TeachingTerm.current.label
    let mine=try SourceDoc("我的课表与授课安排（"+term+"）.md",[("","周一星图识读"),("","周四观测实验")])
    try e.addBook(mine)
    try e.addBook(SourceDoc("个人课表 2018-2019学年第一学期.md",[("","过去的安排")]))
    try e.addBook(SourceDoc("其他班级课表 "+term+".pdf",[("","其他课程")]))
    for question in ["这学期我有哪些课？","这学期的课表和授课安排","我的课表","我这学期的授课安排","这学期我有哪些课？分别在哪上课，共多少学时？"] {
      let answer=try await e.lookup(question,category:nil,semantic:true)
      precondition(answer.hits.map(\.document)==[mine.id,mine.id])
    }
    let scoped=try await e.lookup("我的课表",category:"课程",semantic:true)
    precondition(!scoped.hits.contains{$0.document==mine.id})
    precondition(Scan.needsOCR("扫描全能王 创建") && Scan.needsOCR("Scanned with CamScanner"))
    precondition(!Scan.needsOCR("课程教学进度表\n扫描全能王 创建"))
    print("PASS personal timetable, semester boundaries, category scope and scanner watermarks")
    print("PASS 1.8 local FTS, modes, follow-up, scope, restart reuse, change, deletion and review selection")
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
    precondition(latest.books.isEmpty && latest.lines.last?.annotated.contains("0198")==true)
    try "春季图书计划 0628".write(to:mainFile,atomically:true,encoding:.utf8)
    await latest.refreshFolders()
    precondition(latest.books.count==1 && latest.books.first?.parts==expectedDoc.parts)
    let restoredDoc=latest.books[0]
    try latest.configureFolder(rootID,paused:nil)
    try "新版本".write(to:mainFile,atomically:true,encoding:.utf8)
    await latest.refreshFolders()
    precondition(latest.books==[restoredDoc] && latest.categories.folders?.isEmpty==true)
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

 @MainActor static func test16(_ p:URL) async throws {
    let fm=FileManager.default
    let archive=Archive(p.appendingPathComponent("sync16"))
    let e=Engine(archive:archive)
    let a=p.appendingPathComponent("甲库"), b=p.appendingPathComponent("乙库")
    let sub=a.appendingPathComponent("报告")
    for dir in [sub,b] {try fm.createDirectory(at:dir,withIntermediateDirectories:true)}
    try e.editCategory(nil,to:"专题")
    let original=a.appendingPathComponent("一.txt")
    let renamed=sub.appendingPathComponent("新一.txt")
    let moved=b.appendingPathComponent("二.txt")
    let outside=p.appendingPathComponent("移出.txt")
    let text="资料编号 0058。"
    try text.write(to:original,atomically:true,encoding:.utf8)
    let batch=await e.importFiles([a,b],folders:true,category:""){_ in}
    precondition(batch.added==1 && e.categories.folders?.count==2)
    let saved=e.books[0]
    try e.move(saved,to:"专题")
    e.attach(saved,full:false)
    let citation=try await KnowledgeSearch.shared.search(e.books,"0058",semantic:false).hits[0]
    e.lines=[Line(user:false,text:"0058[1]",references:[citation])]
    precondition(e.flush())
    try fm.moveItem(at:original,to:renamed)
    await e.refreshFolders()
    precondition(e.books.count==1 && e.books[0].id==saved.id && e.source?.title=="新一.txt")
    try fm.moveItem(at:renamed,to:moved)
    try "新编资料 0036。".write(to:renamed,atomically:true,encoding:.utf8)
    await e.refreshFolders()
    let after=Engine(archive:archive)
    let active=after.books.first{$0.id==saved.id}!
    let file=try Original.resolve(citation,doc:active)
    precondition(file.url.standardizedFileURL==moved.standardizedFileURL && active.origin=="乙库/二.txt")
    precondition(after.books.count==2 && after.categories.name(active)=="专题")
    try fm.moveItem(at:moved,to:outside)
    await after.refreshFolders()
    precondition(after.books.count==1 && !after.books.contains(active) && after.categories.assignments[active.id.uuidString]==nil)
    let stale=try await KnowledgeSearch.shared.search(after.books,"0058",semantic:false)
    precondition(stale.hits.isEmpty && after.lines.last?.references==[citation])
    try fm.removeItem(at:renamed)
    let offline=p.appendingPathComponent("旧目录")
    try fm.moveItem(at:a,to:offline)
    try fm.createDirectory(at:a,withIntermediateDirectories:true)
    await after.refreshFolders()
    precondition(after.books.count==1)
    try fm.removeItem(at:a)
    try fm.moveItem(at:offline,to:a)
    after.attach(after.books[0],full:false)
    await after.refreshFolders()
    precondition(after.books.isEmpty && after.source==nil)
    let direct=await after.importFiles([outside],folders:false,category:""){_ in}
    precondition(direct.added==1)
    let standalone=after.books[0]
    let hit=try await KnowledgeSearch.shared.search([standalone],"0058",semantic:false).hits[0]
    let directFile=try Original.resolve(hit,doc:standalone)
    precondition(directFile.page==nil && directFile.index==0)
    try "另一个内容".write(to:outside,atomically:true,encoding:.utf8)
    precondition((try? Original.resolve(hit,doc:standalone))==nil)
    try fm.removeItem(at:outside)
    await after.refreshFolders()
    precondition(after.books==[standalone] && (try? Original.resolve(hit,doc:standalone))==nil)
    // Cross-volume equivalent: independent copy with a different inode.
    try text.write(to:original,atomically:true,encoding:.utf8)
    await after.refreshFolders()
    let copyID=after.books.first{$0.title=="一.txt"}!.id
    try fm.copyItem(at:original,to:moved)
    try fm.removeItem(at:original)
    await after.refreshFolders()
    precondition(after.books.count==2 && after.books.first{$0.title=="二.txt"}?.id==copyID)
    let root=after.categories.folders!.first{$0.title=="乙库"}!
    try after.configureFolder(root.id,paused:true)
    try fm.removeItem(at:moved)
    await after.refreshFolders()
    precondition(after.books.count==2)
    try after.configureFolder(root.id,paused:false)
    await after.refreshFolders()
    precondition(after.books==[standalone])
    print("PASS rename, cross-root move with reused name, persistence, disappearance, changed root, standalone, copy-delete and pause")
    let pdf=a.appendingPathComponent("活动说明.pdf")
    try makePDF(pdf,["Page one","Page two","Check number 8306"])
    await after.refreshFolders()
    let ref=try await KnowledgeSearch.shared.search(after.books,"8306",semantic:false).hits[0]
    let linked=Reference.linked("编号 8306[1]，[1] [99]",refs:[ref])
    let urls=linked.runs.compactMap{$0.link}
    precondition(urls.count==2 && Reference.target(urls[0],refs:[ref])==ref)
    precondition(Reference.target(URL(string:"file:///tmp/1")!,refs:[ref])==nil)
    let pdfDoc=after.books.first{$0.id==ref.document}!
    let page=try Original.resolve(ref,doc:pdfDoc)
    precondition(page.page==3)
    _=NSApplication.shared
    let view=PDFView(frame:NSRect(x:0,y:0,width:720,height:435))
    let loaded=PDFDocument(url:page.url)!
    view.document=loaded;view.displayMode = .singlePage
    PageView.show(view,document:loaded,number:page.page!)
    precondition(view.currentPage===loaded.page(at:2))
    let renamedPDF=b.appendingPathComponent("新版.pdf")
    try fm.moveItem(at:pdf,to:renamedPDF)
    await after.refreshFolders()
    let reopened=Engine(archive:archive)
    let newDoc=reopened.books.first{$0.id==ref.document}!
    let newPage=try Original.resolve(ref,doc:newDoc)
    precondition(newPage.page==3 && newPage.url.lastPathComponent=="新版.pdf")
    try makePDF(renamedPDF,["Check number 8306","Page one","Page two"])
    let changed=try Original.resolve(ref,doc:newDoc)
    precondition(changed.page==1)
    try makePDF(renamedPDF,["No matching text"])
    precondition((try? Original.resolve(ref,doc:newDoc))==nil)
    try fm.removeItem(at:renamedPDF)
    await reopened.refreshFolders()
    precondition(reopened.books==[standalone] && (try? Original.resolve(ref,doc:nil))==nil)
    let md=p.appendingPathComponent("笔记.md")
    try (String(repeating:"正文内容。",count:200)+"末段编号 0351").write(to:md,atomically:true,encoding:.utf8)
    let word=p.appendingPathComponent("示例.docx")
    let data=try NSAttributedString(string:"Word 末段校验 0482").data(from:NSRange(location:0,length:("Word 末段校验 0482" as NSString).length),documentAttributes:[.documentType:NSAttributedString.DocumentType.officeOpenXML])
    try data.write(to:word)
    let extra=await reopened.importFiles([word,md],folders:false,category:""){_ in}
    precondition(extra.added==2)
    for query in ["0482","0351"] {
      let hit=try await KnowledgeSearch.shared.search(reopened.books,query,semantic:false).hits[0]
      let target=try Original.resolve(hit,doc:reopened.books.first{$0.id==hit.document})
      precondition(target.page==nil && target.parts[target.index].text.contains(query))
      if query=="0351" {precondition(target.index>0)}
    }
    print("PASS DOCX and multi-paragraph Markdown navigation")
    // Simulate a 1.5 library. Its traces lack the birth timestamp and
    // root ID and the folder record lacks the persistent identity.
    let compat=Engine(archive:Archive(p.appendingPathComponent("compat")))
    let legacyRoot=p.appendingPathComponent("版本兼容")
    try fm.createDirectory(at:legacyRoot,withIntermediateDirectories:true)
    let initial=legacyRoot.appendingPathComponent("旧名.txt")
    let changedPath=legacyRoot.appendingPathComponent("新名.txt")
    try text.write(to:initial,atomically:true,encoding:.utf8)
    var legacy=try SourceDoc.read(initial)
    legacy.tracking=try FileTrace(initial)
    legacy.tracking?.birth=nil
    legacy.origin="版本兼容/旧名.txt"
    try compat.addBook(legacy)
    try compat.storeFolders([LinkedFolder(path:legacyRoot.standardizedFileURL.path,category:"")])
    try fm.moveItem(at:initial,to:changedPath)
    let migrated=Engine(archive:compat.archive)
    await migrated.refreshFolders()
    precondition(migrated.books.count==1 && migrated.books[0].id==legacy.id && migrated.books[0].title=="新名.txt")
    precondition(migrated.categories.folders?.first?.identity != nil)
    print("PASS 1.5 trace migration after an offline rename")
    print("PASS citation links, PDFView page 3, rename and reopen, new page 1, obsolete and missing originals")
 }
 @MainActor static func makePDF(_ url:URL,_ strings:[String]) throws {
    var rect=CGRect(x:0,y:0,width:680,height:380)
    let pdf=CGContext(url as CFURL,mediaBox:&rect,nil)!
    for text in strings {
      pdf.beginPDFPage(nil)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current=NSGraphicsContext(cgContext:pdf,flipped:false)
      NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:20)]).draw(at:NSPoint(x:30,y:170))
      NSGraphicsContext.restoreGraphicsState()
      pdf.endPDFPage()
    }
    pdf.closePDF()
 }
}

extension Tests {
 @MainActor static func testIncremental(_ base:URL) async throws {
    let root=base.appendingPathComponent("import-162")
    let fm=FileManager.default
    let archive=Archive(base.appendingPathComponent("archive-162"))
    for name in ["a","b"] {
      let dir=root.appendingPathComponent(name)
      try fm.createDirectory(at:dir,withIntermediateDirectories:true)
      try "研究方案".write(to:dir.appendingPathComponent("指南.txt"),atomically:true,encoding:.utf8)
    }
    let bad=root.appendingPathComponent("empty.txt")
    try "".write(to:bad,atomically:true,encoding:.utf8)
    let first=Engine(archive:archive)
    let batch=await first.importFiles([root],folders:true,category:""){_ in}
    precondition(batch.duplicates==1 && batch.added==1 && batch.failures.count==1)
    precondition(first.categories.name(first.books[0])=="指南与共识")
    try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:root.appendingPathComponent("a/指南.txt").path)
    try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:bad.path)
    for _ in 0..<3 {
      let next=Engine(archive:archive)
      await next.refreshFolders()
      precondition(next.libraryError.isEmpty && next.importReads==0 && next.deferredFiles.count==2 && next.books.count==1)
    }
    let next=Engine(archive:archive)
    await next.refreshFolders(retry:.failed)
    precondition(next.importReads==1)
    try "systematic review".write(to:bad,atomically:true,encoding:.utf8)
    await next.refreshFolders()
    precondition(next.importReads==1 && next.books.count==2 && next.deferredFiles.count==1)
    let review=next.books.first{$0.title=="empty.txt"}!
    precondition(next.categories.name(review)=="综述与荟萃分析")
    try next.move(review,to:"")
    let sorted=try await next.classifyUnassigned()
    precondition(sorted==1 && next.categories.name(review)=="综述与荟萃分析")
    try fm.removeItem(at:root.appendingPathComponent("a/指南.txt"))
    await next.refreshFolders()
    precondition(next.importReads==1 && next.deferredFiles.isEmpty && next.books.count==2)
    let x=root.appendingPathComponent("pending.txt")
    try "教学大纲".write(to:x,atomically:true,encoding:.utf8)
    next.deferredFiles[x.path]=ImportMemo(root:next.categories.folders![0].id,stamp:try FileTrace(x).contentStamp,kind:.pending)
    next.saveMemos()
    let legacy=Engine(archive:archive)
    await legacy.refreshFolders()
    precondition(legacy.importReads==0 && legacy.books.count==2)
    await legacy.refreshFolders(retry:.pending)
    precondition(legacy.importReads==1 && legacy.books.count==3 && legacy.deferredFiles.isEmpty)
    let failed=[root.appendingPathComponent("修复.txt"),root.appendingPathComponent("继续失败.txt")]
    for url in failed {try "".write(to:url,atomically:true,encoding:.utf8)}
    await legacy.refreshFolders()
    precondition(legacy.books.count==3 && legacy.deferredFiles.count==2)
    let trace=try legacy.reviewTrace(failed[0].path)
    let opened=try LibraryFile.resolve(trace)
    precondition(opened==failed[0])
    try legacy.editCategory(nil,to:"示例草稿")
    try legacy.labelFailure(failed[0].path,as:"示例草稿")
    try legacy.editCategory("示例草稿",to:"自选资料")
    let fixed=Engine(archive:archive)
    await fixed.refreshFolders(only:[failed[0].path])
    precondition(fixed.importReads==1 && fixed.deferredFiles[failed[0].path]?.manualCategory=="自选资料")
    await fixed.refreshFolders(only:Set(failed.map(\.path)))
    precondition(fixed.importReads==2 && fixed.books.count==3)
    try "康复教学大纲".write(to:failed[0],atomically:true,encoding:.utf8)
    precondition((try? fixed.reviewTrace(failed[0].path))==nil)
    await fixed.refreshFolders(only:[failed[0].path])
    precondition(fixed.importReads==1 && fixed.books.count==4 && fixed.deferredFiles.count==1)
    precondition(fixed.categories.name(fixed.books.first{$0.tracking?.path==failed[0].path}!)=="自选资料")
    try "例行同步修复".write(to:failed[1],atomically:true,encoding:.utf8)
    await fixed.refreshFolders()
    precondition(fixed.importReads==1 && fixed.books.count==5 && fixed.deferredFiles.isEmpty)
    await fixed.refreshFolders()
    precondition(fixed.importReads==0 && fixed.books.count==5)
    let renamed=root.appendingPathComponent("c/指南.txt")
    try fm.createDirectory(at:renamed.deletingLastPathComponent(),withIntermediateDirectories:true)
    try "".write(to:renamed,atomically:true,encoding:.utf8)
    await fixed.refreshFolders()
    try "研究方案".write(to:renamed,atomically:true,encoding:.utf8)
    await fixed.refreshFolders(only:[renamed.path])
    precondition(fixed.importReads==1 && fixed.deferredFiles[renamed.path]?.kind == .duplicate && fixed.books.count==5)
    try "".write(to:failed[1],atomically:true,encoding:.utf8)
    await fixed.refreshFolders()
    precondition(fixed.availableBooks.count==4 && fixed.books.count==5)
    let stale=try await fixed.lookup("例行同步修复",category:nil,semantic:false)
    precondition(!stale.hits.contains{$0.passage.text.contains("例行同步修复")})
    try fixed.labelFailure(failed[1].path,as:"自选资料")
    try "可再次使用".write(to:failed[1],atomically:true,encoding:.utf8)
    await fixed.refreshFolders(only:[failed[1].path])
    precondition(fixed.availableBooks.count==5 && fixed.categories.name(fixed.books.first{$0.tracking?.path==failed[1].path}!)=="自选资料")
    print("PASS 2.1.1 review, manual label across restart, selected and batch retry, auto recovery, no re-import")
    print("PASS 1.6.2 zero re-reads across three launches, duplicate promotion, retry, legacy pending, local categories")
 }
 @MainActor static func testInterruptedImport(_ base:URL) async throws {
    let fm=FileManager.default,root=base.appendingPathComponent("断点")
    try fm.createDirectory(at:root,withIntermediateDirectories:true)
    for i in 0..<750 {
      try "非真实资料 \(i)".write(to:root.appendingPathComponent(String(format:"%04d.txt",i)),atomically:true,encoding:.utf8)
    }
    let store=Archive(base.appendingPathComponent("恢复测试"))
    let first=Engine(archive:store)
    try first.editCategory(nil,to:"示例")
    let job=Task {await first.importFiles([root],folders:true,category:"示例"){ label in
      if label.contains("741/750") {withUnsafeCurrentTask{$0?.cancel()}}
    }}
    let stopped=await job.value
    precondition(stopped.stopped && first.books.count==740 && first.categories.folders?.first?.paused==true)
    let savedIDs=Set(first.books.map(\.id))
    let fresh=Engine(archive:store)
    await fresh.refreshFolders()
    precondition(fresh.categories.folders?.first?.incomplete==true && fresh.books.count==740)
    // Simulate the previous version's interrupted import with no saved folder.
    var catalog=fresh.categories
    catalog.folders=nil
    try fresh.shelf.saveCategories(catalog)
    let recovered=Engine(archive:store)
    await recovered.refreshFolders()
    precondition(recovered.categories.folders?.count==1 && recovered.categories.folders?.first?.paused==true)
    precondition(recovered.books.count==740)
    let paused=recovered.categories.folders![0]
    let resumed=await recovered.importFiles([URL(fileURLWithPath:paused.path)],folders:true,category:paused.category){_ in}
    precondition(resumed.unchanged==740 && resumed.added==10 && resumed.failures.isEmpty)
    precondition(recovered.books.count==750 && savedIDs.isSubset(of:Set(recovered.books.map(\.id))))
    print("PASS interrupted at 740/750, paused across restart, legacy recovery, resume without re-reading 740")
    let firstDoc=recovered.books[0]
    recovered.attach(firstDoc,full:true)
    let unrelated=try SourceDoc("独立文档",[("","其他分类中的保留记录")])
    try recovered.addBook(unrelated)
    let ids=Set(recovered.categories.filter(recovered.books,"示例").map(\.id))
    let moved=firstDoc.id,staged=recovered.shelf.url.appendingPathComponent("Organization/Removal/"+UUID().uuidString)
    try fm.createDirectory(at:staged,withIntermediateDirectories:true)
    try fm.moveItem(at:recovered.shelf.path(moved),to:staged.appendingPathComponent(moved.uuidString+".json"))
    let repaired=try recovered.shelf.load()
    precondition(repaired.count==751)
    try recovered.removeBooks(ids)
    precondition(recovered.source==nil && recovered.books==[unrelated] && recovered.categories.assignments.isEmpty)
    let remaining=Engine(archive:store)
    await remaining.refreshFolders()
    let originalCount=try fm.contentsOfDirectory(atPath:root.path).count
    precondition(remaining.books==[unrelated] && originalCount==750 && remaining.categories.folders?[0].excluded.count==750)
    print("PASS interrupted removal rollback, bulk removal of 750, other category intact, 750 originals retained and excluded on refresh")
    let stall=Process()
    stall.executableURL=URL(fileURLWithPath:"/bin/sleep")
    stall.arguments=["15"]
    do {_=try await ImportReader.collect(stall,pdf:false,stall:0.15){_ in};fatalError("timeout not detected")}
    catch let issue as Problem {precondition(issue.message.contains("超时"))}
    precondition(!stall.isRunning)
    let pdf=base.appendingPathComponent("跳过.pdf")
    try makePDF(pdf,["First","Next","Last"])
    let bad=base.appendingPathComponent("损坏.pdf")
    try Data("not pdf".utf8).write(to:bad)
    let good=base.appendingPathComponent("保留.txt")
    try "书籍 830".write(to:good,atomically:true,encoding:.utf8)
    let skipTask=Task {await remaining.importFiles([pdf,bad,good],folders:false,category:""){_ in}}
    while remaining.currentRead==nil {await Task.yield()}
    remaining.currentRead?.cancel()
    let report=await skipTask.value
    precondition(report.added==1 && report.failures.count==2 && !report.stopped)
    precondition(report.failures[0].contains("手动跳过"))
    print("PASS stalled worker timeout, skip current, corrupt PDF does not block next file")
 }
}

@MainActor private func checkLibraries(_ p:URL) async throws {
    let base=p.appendingPathComponent("catalog-test")
    let qa=Engine(archive:Archive(base))
    let old=LibraryCatalog.original.id
    let a=try SourceDoc("个人课表.txt",[("","排课编号 721945")])
    try qa.addBook(a)
    try qa.editCategory(nil,to:"教学")
    try qa.move(a,to:"教学")
    qa.draft="保留这条草稿"
    let original=qa.active
    let location=qa.shelf.path(a.id)
    let bytes=try Data(contentsOf:location)
    let originalHit=try await qa.lookup("721945",category:nil,semantic:false)
    precondition(originalHit.hits.first?.document==a.id)
    let folder=p.appendingPathComponent("materials")
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    try "教学进度 139852".write(to:folder.appendingPathComponent("教学进度表.txt"),atomically:true,encoding:.utf8)
    for ext in ["mp3","wav","m4a","mp4","jpg"] {try Data().write(to:folder.appendingPathComponent("sample."+ext))}
    let batch=try ImportList.scan([folder],folders:true)
    precondition(batch.files.count==1 && batch.skipped==5)
    try await qa.openLibrary(creating:"  科研  ")
    let second=qa.libraries.selected
    precondition(qa.libraryName=="科研" && qa.books.isEmpty && qa.categories.names.isEmpty && qa.active != original && qa.draft.isEmpty)
    let saved=try qa.archive.read(original)
    precondition(saved.draft=="保留这条草稿")
    for bad in [""," 科研 ","个人专业知识库",String(repeating:"字",count:33)] {
      do {try await qa.openLibrary(creating:bad);preconditionFailure()} catch {}
    }
    let report=await qa.importFiles([folder],folders:true,category:""){_ in}
    precondition(report.added==1 && qa.books.count==1 && qa.categories.folders?.count==1)
    let newHit=try await qa.lookup("139852",category:nil,semantic:false)
    let hidden=try await qa.lookup("721945",category:nil,semantic:false)
    precondition(!newHit.hits.isEmpty && hidden.hits.isEmpty)
    let restored=Engine(archive:Archive(base))
    precondition(restored.libraries.selected==second && restored.books.count==1 && restored.categories.folders?.count==1)
    let stale=await restored.classificationPlan()
    try await restored.openLibrary(old)
    precondition(restored.books.map(\.id)==[a.id] && restored.categories.name(a)=="教学" && restored.categories.folders==nil)
    let away=try await restored.hybridLookup("139852",category:nil,semantic:false)
    precondition(away.hits.isEmpty)
    do {try restored.applyClassification(stale,selected:stale.defaults);preconditionFailure()} catch {}
    let unchanged=try Data(contentsOf:location)
    precondition(unchanged==bytes)
    print("PASS libraries: legacy data, separate folders, index, scope, drafts, restart, stale previews, duplicate names, excluded audio and media")
}

@MainActor private func checkProgressive(_ base:URL) async throws {
    let folder=base.appendingPathComponent("volume")
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    let count=CommandLine.arguments.contains("--volume") ? 1000:144
    let learner=Engine(archive:Archive(base.appendingPathComponent("examples")))
    try learner.editCategory(nil,to:"光谱")
    for i in 1...3 {try learner.addBook(SourceDoc("星云光谱测定\(i).txt",[("","示例")]),category:i<3 ? "光谱":"")}
    let learned=await learner.classificationPlan()
    precondition(learned.choices.first?.after=="光谱" && learned.defaults.isEmpty)
    let personalized=Engine(archive:Archive(base.appendingPathComponent("learn21")))
    try personalized.editCategory(nil,to:"观测数据")
    func example21(_ i:Int,_ text:String) throws -> SourceDoc {
      var doc=try SourceDoc("记录\(i).txt",[("","开头"),("","附页"),("",text),("","结束")])
      doc.origin="演示/观星/原始/记录\(i).txt"
      return doc
    }
    let detail="天体光谱测定 恒星距离估算 波长色散分析 多次采样结果 观测星图"
    for i in 1...5 {try personalized.addBook(example21(i,detail),category:"观测数据")}
    let query21=try example21(9,detail),weak21=try example21(10,"江山")
    try personalized.addBook(query21);try personalized.addBook(weak21)
    var meeting=try example21(12,"请主讲老师到会场签到")
    meeting.origin="示例/学术会议/活动.txt"
    var unrelated=try example21(13,"其他内容")
    unrelated.origin=meeting.origin
    precondition(LibraryClassifier.genre(meeting)=="会议与活动" && LibraryClassifier.genre(unrelated)==nil)
    let learned21=await personalized.classificationPlan()
    precondition(learned21.defaults==[query21.id] && learned21.folders==[weak21.id])
    precondition(learned21.choices.first{$0.id==weak21.id}?.after=="目录 · 观星")
    let empty21=LibraryClassifier([],labels:[:])
    precondition(empty21.predict(query21)==nil)
    var conflict=[String:String](),exampleDocs=[SourceDoc]()
    for i in 11..<21{
      let sample=try example21(i,detail);exampleDocs.append(sample)
      conflict[sample.id.uuidString]=i%2==0 ? "甲":"乙"
    }
    precondition(LibraryClassifier(exampleDocs,labels:conflict).predict(query21)?.strong != true)
    precondition(LibraryClassifier(exampleDocs,labels:conflict.mapValues{_ in "目录 · 观星"}).predict(query21)==nil)
    try personalized.applyClassification(learned21,selected:learned21.defaults.union(learned21.folders))
    let again21=Engine(archive:personalized.archive)
    precondition(again21.categories.name(weak21)=="目录 · 观星" && again21.categories.name(query21)=="观测数据")
    let repeat21=await again21.classificationPlan()
    precondition(repeat21.choices.isEmpty)
    print("PASS 2.1 local training, summary evidence, conflicting labels, directory opt-in, isolation, restart")
    let note=String(repeating:"本次教学演示记录。课程与评估，资料整理和关键词检索。\n",count:20)
    for n in 0..<count {
        try (note+"资料号 \(708000+n)").write(to:folder.appendingPathComponent("教学进度表-\(n).txt"),atomically:true,encoding:.utf8)
    }
    let e=Engine(archive:Archive(base.appendingPathComponent("fresh20")))
    e.beginIndexing();await e.indexTask?.value
    var partial=false
    let start=Date()
    let report=await e.importFiles([folder],folders:true,category:""){_ in
        if !e.books.isEmpty && e.books.count<count && e.queuedFiles.count==count && e.indexStatus.contains("后台索引"){partial=true}
    }
    let loaded=Date()
    precondition(partial && report.added==count && report.failures.isEmpty && e.queuedFiles.isEmpty && e.categories.assignments.count==count)
    await e.indexTask?.value
    let indexed=Date()
    let search=try await e.lookup("708123",category:nil,semantic:true)
    precondition(search.hits.first?.passage.text.contains("708123")==true)
    let searchEnd=Date()
    await e.refreshFolders()
    precondition(e.importReads==0)
    let end=Date()
    let trace=e.books.first!.tracking!
    let url=try LibraryFile.resolve(trace)
    try "changed".write(to:url,atomically:true,encoding:.utf8)
    precondition((try? LibraryFile.resolve(trace))==nil)
    await e.refreshFolders()
    precondition(e.importReads==1)
    let memo=try SourceDoc("活动工作汇报.docx",[("","开展教学活动")])
    let study=try SourceDoc("示例教学效果.pdf",[("","方法 结果 摘要 关键词 教学资料")])
    precondition(LocalClassification.suggest(memo)=="行政与事务" && LocalClassification.suggest(study)=="研究论文")
    print("PASS progressive",count,"load",loaded.timeIntervalSince(start),"index tail",indexed.timeIntervalSince(loaded),"search",searchEnd.timeIntervalSince(indexed),"no-change",end.timeIntervalSince(searchEnd),"one change, file identity, genre")
}
