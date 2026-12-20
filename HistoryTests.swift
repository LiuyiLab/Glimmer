import Foundation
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
}
