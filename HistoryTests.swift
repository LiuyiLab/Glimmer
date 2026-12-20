import Foundation
@main struct Tests {
 @MainActor static func main() async throws {
    let p=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:p)}
    let empty=Inspection(at:p)
    precondition(empty.missing==19234547392 && empty.issues.count>=4)
    try FileManager.default.createDirectory(at:p,withIntermediateDirectories:true)
    try Data("GGUF".utf8).write(to:p.appendingPathComponent(Inspection.files[0].0))
    precondition(Inspection(at:p).issues.contains{$0.contains("异常")})
    print("PASS missing runtime, missing and truncated weights")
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
