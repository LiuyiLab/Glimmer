import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ImageIO

let model = "Muse-Glimmer-1.5-30B"
let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Models/\(model)-GGUF")
let endpoint = "http://127.0.0.1:18751"
let accent = Color(red:0.32,green:0.38,blue:0.86)
struct Line: Identifiable, Codable, Equatable {
    var id=UUID()
    var user:Bool
    var text:String
    var photo:Data? = nil
    var body:[String:Any] {
        var parts:[[String:Any]]=[]
        if let photo { parts.append(["type":"image_url","image_url":["url":"data:image/jpeg;base64,"+photo.base64EncodedString()]]) }
        parts.append(["type":"text","text":text])
        return ["role":user ? "user":"assistant","content":parts.count==1 ? (text as Any) : (parts as Any)]
    }
}
struct Problem:LocalizedError {
    var message:String
    var errorDescription:String? {message}
    init(_ s:String){message=s}
}
struct ThreadInfo:Identifiable {
    var id:UUID
    var title:String
    var modified:Date
    var hasDraft:Bool
}
struct Conversation:Codable {
    var id:UUID
    var name:String
    var modified:Date
    var lines:[Line]
    var draft:String
    var picture:Data?
    var info:ThreadInfo {
        let text=(lines.first?.text ?? draft).split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
        let fallback=text.isEmpty ? (picture == nil ? "新对话":"图片对话") : String(text.prefix(34))
        return ThreadInfo(id:id,title:name.isEmpty ? fallback:name,modified:modified,hasDraft:!draft.isEmpty || picture != nil)
    }
}
struct Archive {
    let dir:URL
    init(_ url:URL?=nil){
        dir=url ?? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Muse Glimmer/Chats",isDirectory:true)
    }
    func file(_ id:UUID)->URL{dir.appendingPathComponent(id.uuidString+".json")}
    func prepare()throws{
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    }
    func write(_ chat:Conversation)throws{
        try prepare()
        try JSONEncoder().encode(chat).write(to:file(chat.id),options:.atomic)
    }
    func read(_ id:UUID)throws->Conversation{
        let value=try JSONDecoder().decode(Conversation.self,from:Data(contentsOf:file(id)))
        guard value.id==id else{throw Problem("对话标识不一致。")}
        return value
    }
    func select(_ id:UUID)throws{
        try prepare()
        try Data(id.uuidString.utf8).write(to:dir.appendingPathComponent("selected"),options:.atomic)
    }
    var selected:UUID?{
        guard let t=try? String(contentsOf:dir.appendingPathComponent("selected"),encoding:.utf8) else{return nil}
        return UUID(uuidString:t)
    }
}

@MainActor final class Engine: ObservableObject {
    @Published var lines:[Line]=[] {didSet{changed()}}
    @Published var draft="" {didSet{if oldValue != draft{changed()}}}
    @Published var picture:Data? {didSet{if oldValue != picture{changed()}}}
    @Published var state="正在连接"
    @Published var ready=false
    @Published var busy=false
    @Published var warning=""
    @Published var thinking=false
    @Published var external=false
    @Published var history:[ThreadInfo]=[]
    @Published var active=UUID()
    @Published var name=""
    @Published var saveError=""
    @Published var pending=false
    @Published var damaged=0
    var title:String{history.first(where:{$0.id==active})?.title ?? "新对话"}
    let archive:Archive
    private var lastSaved:Conversation?
    private var restoring=false
    private var timer:Task<Void,Never>?
    init(archive:Archive=Archive()){
        self.archive=archive
        do{
            try archive.prepare()
            for u in try FileManager.default.contentsOfDirectory(at:archive.dir,includingPropertiesForKeys:nil) where u.pathExtension=="json" {
                guard let id=UUID(uuidString:u.deletingPathExtension().lastPathComponent) else{continue}
                do{history.append(try archive.read(id).info)}catch{damaged+=1}
            }
            history.sort{$0.modified>$1.modified}
            if let id=archive.selected {
                if history.contains(where:{$0.id==id}){load(id)}
            }else if let id=history.first?.id {load(id)}
        }catch{saveError="无法读取历史对话。"+error.localizedDescription}
    }
    private func changed(){
        guard !restoring else{return}
        if !pending{pending=true}
        guard timer==nil else{return}
        timer=Task{[weak self] in
            try? await Task.sleep(nanoseconds:650_000_000)
            if !Task.isCancelled{self?.flush()}
        }
    }
    @discardableResult func flush()->Bool{
        timer?.cancel();timer=nil
        guard pending else{return true}
        do{
            let content=lines.filter{$0.user || !$0.text.isEmpty}
            if let saved=lastSaved,saved.id==active,saved.lines==content,saved.draft==draft,saved.picture==picture,saved.name==name {
                pending=false;saveError="";return true
            }
            if !content.isEmpty || !draft.isEmpty || picture != nil || history.contains(where:{$0.id==active}) {
                let chat=Conversation(id:active,name:name,modified:Date(),lines:content,draft:draft,picture:picture)
                try archive.write(chat)
                lastSaved=chat
                history.removeAll{$0.id==active}
                history.insert(chat.info,at:0)
            }
            try archive.select(active)
            pending=false;saveError=""
            return true
        }catch{saveError="保存失败，切换前请重试。"+error.localizedDescription;return false}
    }
    private func load(_ id:UUID?){
        do {
            let chat=try id.map{try archive.read($0)}
            let target=chat?.id ?? UUID()
            try archive.select(target)
            lastSaved=chat
            restoring=true
            active=target;name=chat?.name ?? "";lines=chat?.lines ?? []
            draft=chat?.draft ?? "";picture=chat?.picture;warning="";saveError=""
            restoring=false
        }catch{saveError="未打开该对话。"+error.localizedDescription}
    }
    func switchTo(_ id:UUID?=nil){
        guard !busy,id != active,flush() else{return}
        load(id)
    }
    func rename(_ id:UUID,_ title:String){
        guard !busy,flush() else{return}
        do{
            var c=try archive.read(id)
            c.name=String(title.trimmingCharacters(in:.whitespacesAndNewlines).prefix(100))
            try archive.write(c)
            if active==id{name=c.name;lastSaved=c}
            if let i=history.firstIndex(where:{$0.id==id}){history[i]=c.info}
            saveError=""
        }catch{saveError="重命名失败。"+error.localizedDescription}
    }
    func trash(_ id:UUID){
        guard !busy,flush() else{return}
        do{
            try FileManager.default.trashItem(at:archive.file(id),resultingItemURL:nil)
            history.removeAll{$0.id==id}
            if active==id{load(history.first?.id)}
        }catch{saveError="未能移至废纸篓。"+error.localizedDescription}
    }
    private var process:Process?
    private var task:Task<Void,Never>?
    private var generation=UUID()
    private var loading=false
    private let session:URLSession = {
        let c=URLSessionConfiguration.ephemeral
        c.connectionProxyDictionary=[:]
        c.timeoutIntervalForRequest=180
        c.timeoutIntervalForResource=1200
        return URLSession(configuration:c)
    }()
    func check() async throws -> Bool {
        let u=URLRequest(url:URL(string:endpoint+"/v1/models")!,timeoutInterval:3)
        let (d,r)=try await session.data(for:u)
        if (r as? HTTPURLResponse)?.statusCode==503 {return false}
        let obj=try? JSONSerialization.jsonObject(with:d) as? [String:Any]
        guard let arr=obj?["data"] as? [[String:Any]],arr.contains(where:{$0["id"] as? String == model}) else {throw Problem("本机端口 18751 已被其他程序使用。")}
        return true
    }
    func connect() async {
        guard !loading else{return}
        loading=true;defer{loading=false}
        warning="";ready=false;state="正在连接"
        do {
            do {
                if try await check() {
                    external=process?.isRunning != true;ready=true;state=external ? "已连接现有服务":"本地就绪";return
                }
            } catch let e as URLError where e.code == .cannotConnectToHost {
                if process?.isRunning != true {
                    if let issue=Inspection().issues.first {throw Problem(issue+"，请打开使用向导。")}
                    let p=Process()
                    p.currentDirectoryURL=folder
                    p.executableURL=folder.appendingPathComponent("llama-b13526/llama-server")
                    p.arguments=["--offline","--host","127.0.0.1","--port","18751","--cors-origins","localhost","-m",model+"-INT4-Q4_K.gguf","--mmproj","mmproj-"+model+"-INT4.gguf","--alias",model,"--image-max-tokens","4096","-ngl","999","-fa","on","-c","8192","-np","1","--chat-template-kwargs","{\"reasoning_effort\":\"low\"}"]
                    if Inspection.fast {p.arguments! += ["--model-draft","dflash-"+model+"-INT4-Q4_K.gguf","--spec-type","draft-dflash","--spec-draft-n-max","15","-ngld","999"]}
                    p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
                    try p.run();process=p
                }
            }
            state="正在加载模型"
            for _ in 0..<120 {
                try await Task.sleep(nanoseconds:1_000_000_000)
                if let p=process,!p.isRunning{process=nil;throw Problem("模型启动失败，请检查内存及模型目录。")}
                if (try? await check()) == true {
                    external=process?.isRunning != true;ready=true;state=external ? "已连接现有服务":"本地就绪";return
                }
            }
            throw Problem("模型加载超时，请稍后重试。")
        } catch {state="连接中断";warning=error.localizedDescription}
    }
    func shutdown(){flush();task?.cancel();if let p=process,p.isRunning{p.terminate()}}
    func stop(){
        task?.cancel();generation=UUID();busy=false
        if lines.last?.user==false && lines.last?.text=="" {lines.removeLast()};flush()
    }
    func choose(){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.image]
        guard panel.runModal() == .OK,let url=panel.url else{return}
        let opts=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1600] as CFDictionary
        guard let src=CGImageSourceCreateWithURL(url as CFURL,nil),let img=CGImageSourceCreateThumbnailAtIndex(src,0,opts),let data=NSBitmapImageRep(cgImage:img).representation(using:.jpeg,properties:[.compressionFactor:0.9]) else {warning="无法读取这张图片。";return}
        picture=data
    }
    func send(){
        let t=draft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard ready,!busy,!t.isEmpty || picture != nil else{return}
        let input=Line(user:true,text:t.isEmpty ? "请描述这张图片。":t,photo:picture)
        let key=UUID();generation=key;busy=true;warning="";thinking=false
        let effort="low"
        task=Task {
            await connect()
            guard key==generation else{return}
            defer{if key==generation{busy=false;flush()}}
            guard ready else{return}
            lines.append(input);draft="";picture=nil;flush()
            let messages=lines.map{$0.body}
            lines.append(Line(user:false,text:""))
            do {
                var r=URLRequest(url:URL(string:endpoint+"/v1/chat/completions")!)
                r.httpMethod="POST";r.setValue("application/json",forHTTPHeaderField:"Content-Type")
                let args:[String:Any]=["model":model,"messages":messages,"stream":true,"temperature":0.6,"max_tokens":3072,"chat_template_kwargs":["reasoning_effort":effort]]
                r.httpBody=try JSONSerialization.data(withJSONObject:args)
                let (bytes,res)=try await session.bytes(for:r)
                guard (res as? HTTPURLResponse)?.statusCode==200 else {throw Problem("请求未能完成。若对话过长，请新建对话后重试。")}
                var buffer=""
                var last=Date.distantPast
                for try await line in bytes.lines {
                    guard key==generation else{return}
                    if line=="data: [DONE]"{break}
                    guard line.hasPrefix("data: "),let obj=try? JSONSerialization.jsonObject(with:Data(line.dropFirst(6).utf8)) as? [String:Any],let row=(obj["choices"] as? [[String:Any]])?.first else{continue}
                    if let delta=row["delta"] as? [String:Any] {
                        if delta["reasoning_content"] != nil && !thinking{thinking=true}
                        buffer += delta["content"] as? String ?? ""
                        if !buffer.isEmpty && Date().timeIntervalSince(last)>0.08 {lines[lines.count-1].text=buffer;last=Date()}
                    }
                    if row["finish_reason"] as? String=="length"{warning="已到回复长度上限，可以请模型继续。"}
                }
                guard key==generation else{return}
                if buffer.isEmpty{throw Problem("模型未返回正文，请缩短输入或新建对话。")}
                lines[lines.count-1].text=buffer
            } catch {
                guard key==generation else{return}
                if lines.last?.text==""{lines.removeLast(2);draft=input.text;picture=input.photo}
                warning=error.localizedDescription
                if error is URLError {ready=false;state="连接中断"}
            }
        }
    }
}
@MainActor final class Delegate:NSObject,NSApplicationDelegate {
    let engine=Engine()
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        if Downloads.shared.active {
            guard engine.flush() else{return .terminateCancel}
            Task {
                await Downloads.shared.pauseForQuit()
                sender.reply(toApplicationShouldTerminate:true)
            }
            return .terminateLater
        }
        if engine.flush(){return .terminateNow}
        let alert=NSAlert();alert.messageText="当前对话未能保存";alert.informativeText=engine.saveError
        alert.addButton(withTitle:"返回对话");alert.addButton(withTitle:"放弃未保存的修改并退出")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow:.terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ notification:Notification){engine.shutdown()}
}
struct Chat:View {
    @ObservedObject var e:Engine

    @AppStorage("guide12Seen") private var seen=false
    @State private var guide=false
    @FocusState private var focused:Bool
    @State private var copied:UUID?
    func save(){
        let p=NSSavePanel();p.allowedContentTypes=[.plainText];p.nameFieldStringValue="Muse 对话.txt"
        guard p.runModal() == .OK,let url=p.url else{return}
        do{try e.lines.map{($0.user ? "我":"Muse Glimmer")+"\n"+($0.photo==nil ? "":"[图片]\n")+$0.text}.joined(separator:"\n\n").write(to:url,atomically:true,encoding:.utf8)}catch{e.warning=error.localizedDescription}
    }
    var welcome:some View {
        VStack(spacing:16){
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:80,height:80)
            Text("今天想聊点什么？").font(.system(size:26,weight:.semibold))
            Text("Muse Glimmer 1.5    ·    30B    ·    本机运行").foregroundStyle(.secondary)
            HStack(spacing:12){
                ForEach([["text.quote","润色文稿","请润色下面的文字，保留原意、事实与我的语气。\n"],["film","拆分镜头","请把下面的情节拆成连续的分镜，列出时长、景别、动作与衔接。\n"],["photo","分析图片","请描述图片中可见的细节，区分事实与推测。"]],id:\.self){item in
                    Button{
                        if item[0]=="photo"{e.choose()}
                        if e.draft.isEmpty{e.draft=item[2]}
                        focused=true
                    }label:{
                        Label(item[1],systemImage:item[0]).padding(.horizontal,10).padding(.vertical,7)
                    }.buttonStyle(.bordered)
                }
            }.padding(.top,9)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    func bubble(_ m:Line)->some View{
        VStack(alignment:m.user ? .trailing:.leading,spacing:8){
            if !m.user {Label("Muse Glimmer",systemImage:"sparkles").foregroundStyle(accent).font(.headline)}
            if let d=m.photo,let img=NSImage(data:d){Image(nsImage:img).resizable().scaledToFit().frame(maxWidth:240,maxHeight:170).clipShape(RoundedRectangle(cornerRadius:10))}
            if m.text.isEmpty {
                HStack{ProgressView().controlSize(.small);Text(e.thinking ? "正在思考…":"正在准备回复…").foregroundStyle(.secondary)}
            }else{
                Text(m.text).font(.system(size:16)).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    .padding(m.user ? 14:0).background(m.user ? accent.opacity(0.11):.clear,in:RoundedRectangle(cornerRadius:16))
                Button{
                    NSPasteboard.general.clearContents();NSPasteboard.general.setString(m.text,forType:.string);copied=m.id
                }label:{Label(copied==m.id ? "已复制":"复制",systemImage:copied==m.id ? "checkmark":"doc.on.doc")}.buttonStyle(.plain).foregroundStyle(.secondary).font(.caption)
            }
        }.frame(maxWidth:.infinity,alignment:m.user ? .trailing:.leading)
    }
    @State private var query=""
    @State private var editID:UUID?
    @State private var editTitle=""
    @State private var deleteID:UUID?
    func begin(){
        e.switchTo();query="";focused=true
    }
    func row(_ info:ThreadInfo)->some View{
        Button{e.switchTo(info.id);focused=true}label:{
            VStack(alignment:.leading,spacing:5){
                Text(info.title).lineLimit(1).font(.system(size:14,weight:e.active==info.id ? .semibold:.regular))
                HStack(spacing:6){
                    if info.hasDraft{Text("草稿").foregroundStyle(accent)}
                    Text(info.modified.formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier:"zh_CN"))))
                }.font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical,9).padding(.horizontal,11).frame(maxWidth:.infinity,alignment:.leading)
                .background(e.active==info.id ? accent.opacity(0.14):Color.clear,in:RoundedRectangle(cornerRadius:10)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(e.busy)
        .contextMenu{
            Button("重命名",systemImage:"pencil"){editTitle=info.title;editID=info.id}
            Button("移至废纸篓",systemImage:"trash",role:.destructive){deleteID=info.id}
        }.help(info.title+" · 右键可重命名或移至废纸篓")
    }
    var sidebar:some View{
        VStack(alignment:.leading,spacing:12){
            Button{begin()}label:{
                Label("新建对话",systemImage:"square.and.pencil").font(.headline).frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,6)
            }.buttonStyle(.borderedProminent).disabled(e.busy)
            HStack{
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索标题",text:$query).textFieldStyle(.plain)
                if !query.isEmpty{Button{query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
            }.padding(8).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
            Text("历史对话").font(.subheadline.bold()).foregroundStyle(.secondary).padding(.horizontal,5)
            ScrollViewReader{proxy in
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:4){
                        let results=e.history.filter{query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)}
                        if results.isEmpty{Text(query.isEmpty ? "开始聊天后，记录会显示在这里。":"没有匹配的对话").font(.callout).foregroundStyle(.secondary).padding(6)}
                        ForEach(results){item in row(item).id(item.id)}
                    }
                }.onAppear{proxy.scrollTo(e.active)}.onChange(of:e.history.first?.id){_,id in if id==e.active{proxy.scrollTo(id,anchor:.top)}}
            }
            if e.damaged>0{Text("有 \(e.damaged) 份记录无法读取，原文件已保留。").font(.caption).foregroundStyle(.orange)}
            Divider()
            Button{guide=true}label:{Label("环境检测与使用向导",systemImage:"questionmark.circle")}.buttonStyle(.plain).disabled(e.busy)
            Button{NSWorkspace.shared.open(e.archive.dir)}label:{Label("本机记录文件夹",systemImage:"folder")}.buttonStyle(.plain).foregroundStyle(.secondary)
        }.padding(14).navigationSplitViewColumnWidth(min:205,ideal:238,max:340)
        .alert("重命名对话",isPresented:Binding(get:{editID != nil},set:{if !$0{editID=nil}}),presenting:editID){id in
            TextField("标题",text:$editTitle)
            Button("取消",role:.cancel){}
            Button("保存"){e.rename(id,editTitle)}
        }
        .alert("将这段对话移至废纸篓？",isPresented:Binding(get:{deleteID != nil},set:{if !$0{deleteID=nil}}),presenting:deleteID){id in
            Button("取消",role:.cancel){}
            Button("移至废纸篓",role:.destructive){e.trash(id)}
        }message:{_ in Text("对话和附带的图片副本将一并移走，原始图片不受影响。")}
    }
    var body:some View{
        NavigationSplitView{sidebar}detail:{detail}
            .frame(minWidth:860,minHeight:530)
            .sheet(isPresented:$guide){Guide(engine:e)}
            .task{
                focused=true
                if !seen {seen=true;guide=true}
                else {await e.connect();if !e.ready{guide=true}}
            }
    }
    var detail:some View{
        VStack(spacing:0){
            if e.lines.isEmpty{welcome}else{
                ScrollViewReader{reader in
                    ScrollView{
                        LazyVStack(spacing:24){
                            ForEach(e.lines){m in bubble(m)}
                            Color.clear.frame(height:2).id("end")
                        }.padding(28).frame(maxWidth:820).frame(maxWidth:.infinity)
                    }.id(e.active).onAppear{reader.scrollTo("end",anchor:.bottom)}.onChange(of:e.active){_,_ in reader.scrollTo("end",anchor:.bottom)}.onChange(of:e.lines.last?.text){_,_ in reader.scrollTo("end",anchor:.bottom)}
                }
            }
            VStack(spacing:10){
                if !e.warning.isEmpty{HStack{Text(e.warning).foregroundStyle(.orange);if !e.ready{Button("重新连接"){Task{await e.connect()}}}}}
                VStack(alignment:.leading,spacing:10){
                    if let d=e.picture,let p=NSImage(data:d){HStack{Image(nsImage:p).resizable().scaledToFit().frame(height:64);Button("移除图片"){e.picture=nil}}}
                    TextField("输入消息，Shift + 回车换行",text:$e.draft,axis:.vertical)
                        .focused($focused).textFieldStyle(.plain).font(.system(size:16)).lineLimit(2...7)
                        .onKeyPress(keys:[.return],phases:.down){press in if press.modifiers.contains(.shift){e.draft+="\n";return .handled};e.send();return .handled}
                    HStack{
                        Button{e.choose()}label:{Label("添加图片",systemImage:"photo.badge.plus")}.buttonStyle(.plain)
                        Spacer()
                        if e.busy{
                            Button("停止生成",systemImage:"stop.fill"){e.stop()}.buttonStyle(.bordered)
                        }else{
                            Button{e.send()}label:{Image(systemName:"arrow.up.circle.fill").font(.system(size:30)).foregroundStyle(accent)}
                                .buttonStyle(.plain).accessibilityLabel("发送").help("发送 ⌘↩").keyboardShortcut(.return,modifiers:.command)
                                .disabled(!e.ready || (e.picture==nil && e.draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                        }
                    }
                }.padding(16).background(.background,in:RoundedRectangle(cornerRadius:20))
                    .overlay(RoundedRectangle(cornerRadius:20).stroke(accent.opacity(focused ? 0.55:0.22),lineWidth:1))
                    .shadow(color:.black.opacity(0.05),radius:8,y:3).disabled(e.busy && !e.ready)
                if !e.saveError.isEmpty{
                    HStack{Text(e.saveError).foregroundStyle(.orange);if e.pending{Button("重试"){e.flush()}}}
                }else{
                    Label(e.pending ? "正在保存…":(e.history.contains(where:{$0.id==e.active}) ? "已保存在本机":"对话与图片将自动保存在本机"),systemImage:e.pending ? "clock":"internaldrive").font(.caption).foregroundStyle(.secondary)
                }
            }.frame(maxWidth:780).padding(.horizontal,32).padding(.bottom,16)
        }.frame(minWidth:580,minHeight:510)
        .background(LinearGradient(colors:[accent.opacity(0.06),Color(nsColor:.windowBackgroundColor)],startPoint:.topLeading,endPoint:.bottom))
        .toolbar{
            ToolbarItem(placement:.principal){
                HStack{Circle().fill(e.ready ? .green:.orange).frame(width:7,height:7);Text(e.state).font(.callout).foregroundStyle(.secondary)}
                    .help(e.external ? "使用原来已运行的模型，退出不会关闭外部服务":"退出时自动停止本应用启动的模型")
            }
            ToolbarItemGroup{
                Button("导出文字",systemImage:"square.and.arrow.up"){save()}.disabled(e.lines.isEmpty || e.busy).help("导出对话文字")
                Button("新建对话",systemImage:"square.and.pencil"){begin()}.disabled(e.busy).keyboardShortcut("n").help("新建对话")
            }
        }
        .navigationTitle(e.title)

    }
}
#if !TEST
@main struct Muse:App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    var body:some Scene {
        Window("Muse Glimmer",id:"main"){Chat(e:delegate.engine).tint(accent)}
            .defaultSize(width:1130,height:740)
    }
}

#endif
