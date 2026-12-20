import SwiftUI
import Metal

struct Inspection {
    static let files:[(String,Int64)] = [
        (model+"-INT4-Q4_K.gguf",15686273440),
        ("mmproj-"+model+"-INT4.gguf",1664293760),
        ("dflash-"+model+"-INT4-Q4_K.gguf",1883980192)
    ]
    var issues:[String] = []
    var missing:Int64 = 0
    let ram = ProcessInfo.processInfo.physicalMemory >> 30
    let free:Int64
    let metal = MTLCreateSystemDefaultDevice()?.name
    init(at dir:URL = folder) {
        let fm = FileManager.default
        var root = dir
        while !fm.fileExists(atPath:root.path) && root.path != "/" { root.deleteLastPathComponent() }
        free = (try? fm.attributesOfFileSystem(forPath:root.path)[.systemFreeSize] as? Int64) ?? 0
        if metal == nil { issues.append("未检测到 Metal 设备") }
        if ram < 20 { issues.append("此配置内存不足，建议使用 32 GB 或以上的 Mac") }
        if !fm.isExecutableFile(atPath:dir.appendingPathComponent("llama-b13526/llama-server").path) {
            issues.append("缺少可执行的 llama.cpp b13526")
        }
        for (name,size) in Self.files {
            let url = dir.appendingPathComponent(name)
            guard let f = try? FileHandle(forReadingFrom:url) else {
                issues.append("缺少或无法读取 "+name)
                missing += size
                continue
            }
            defer {try? f.close()}
            if (try? f.seekToEnd()) != UInt64(size) || (try? f.seek(toOffset:0)) == nil || (try? f.read(upToCount:4)) != Data("GGUF".utf8) {
                issues.append("文件异常，请移走后重装 "+name)
                missing += size
            }
        }
        if missing > 0 && free < missing + 2_000_000_000 { issues.append("请腾出更多磁盘空间，安装需额外预留 2 GB") }
    }
}

struct Guide:View {
    @ObservedObject var engine:Engine
    @Environment(\.dismiss) var dismiss
    @State private var report = Inspection()
    @State private var error = ""
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            Label("Muse Glimmer  ·  初次使用",systemImage:"sparkles").font(.title.bold()).foregroundStyle(accent)
            GroupBox {
                VStack(alignment:.leading,spacing:7){
                    Text("\(report.metal ?? "无 Metal")    ·    内存 \(report.ram) GB    ·    磁盘可用 \(report.free / 1_000_000_000) GB")
                    if report.ram < 32 {Text("内存偏紧，加载前请关闭其他大型应用。").foregroundStyle(.orange)}
                    if report.issues.isEmpty {
                        Label("文件初检通过，连接后将验证模型服务。",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                    }
                    ForEach(report.issues,id:\.self){Text($0).foregroundStyle(.orange)}
                }.frame(maxWidth:.infinity,alignment:.leading).padding(8)
            } label:{ Text("1   检查这台 Mac").bold() }
            Text("2   准备本地模型").font(.headline)
            Text("首次完整下载约 19.2 GB。请先阅读[模型条款与使用政策](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF)。在终端确认下载，完成后回到这里重新检测。")
            HStack{
                Button("打开安装终端"){
                    guard let u=Bundle.main.url(forResource:"Setup",withExtension:"command"),NSWorkspace.shared.open(u) else {error="无法打开终端，请参阅安装说明。";return}
                }
                Button("模型目录"){
                    do{try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true);NSWorkspace.shared.open(folder)}
                    catch let e {error=e.localizedDescription}
                }
                Button("重新检测"){report=Inspection()}
            }
            if !error.isEmpty {Text(error).foregroundStyle(.orange)}
            Text("3   发送第一条消息").font(.headline)
            Text("点击连接，等顶部显示绿色。试试「用三句话介绍月球」，按回车发送，Shift + 回车换行。也可添加图片后提问。对话和图片自动保存到本机。")
            Divider()
            HStack{
                Button("稍后再说"){dismiss()}
                Spacer()
                Button(report.issues.isEmpty ? "连接模型" : "尝试连接已有服务"){
                    dismiss()
                    Task{await engine.connect()}
                }.buttonStyle(.borderedProminent)
            }
        }.padding(26).frame(width:566).textSelection(.enabled)
    }
}
