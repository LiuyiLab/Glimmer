import AppKit
import Foundation

// Separate from the library format. An unreadable policy never enables sharing.
struct LibraryMode:Codable {
    var policy="local", address="", remoteModel=""
    var mcp=false
    var choice="auto", idle=5
    var links=[[String]]()
    static func file(_ dir:URL)->URL { dir.appendingPathComponent("GlimmerMode25.settings") }
    static func read(_ dir:URL)->Self {
        guard let data=try? Data(contentsOf:file(dir)),let result=try? JSONDecoder().decode(Self.self,from:data) else{return Self()}
        return result
    }
    func write(_ dir:URL)throws {
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        try JSONEncoder().encode(self).write(to:Self.file(dir),options:.atomic)
    }
    static func allowed(_ policy:String,_ address:String,_ modelName:String)->URL? {
        guard ["lan","cloud"].contains(policy),address.utf8.count<400,
              modelName.range(of:#"\A[A-Za-z0-9][A-Za-z0-9_./:+-]{0,119}\z"#,options:.regularExpression) != nil,
              address.range(of:#"\Ahttps?://[a-zA-Z0-9.-]+(:[0-9]{1,5})?(/[a-zA-Z0-9_-]+)*/v1/chat/completions\z"#,options:.regularExpression) != nil,
              let url=URL(string:address),let host=url.host,(1...65535).contains(url.port ?? 443) else{return nil}
        let words=host.components(separatedBy:".")
        if policy=="cloud" {
            guard url.scheme=="https",words.count>=2,words.allSatisfy({!$0.isEmpty}),host.range(of:#"\.[a-zA-Z]{2,63}$"#,options:.regularExpression) != nil else{return nil}
        }else{
            let octets=words.compactMap{UInt8($0)}
            guard words.count==4,octets.count==4,octets.map({String($0)})==words,
             octets[0]==10 || (octets[0]==172 && (16...31).contains(octets[1])) || (octets[0]==192 && octets[1]==168) || host=="127.0.0.1" else{return nil}
        }
        return url
    }
    func request(_ text:String,_ key:String)throws->URLRequest {
        guard let url=Self.allowed(policy,address,remoteModel),!text.isEmpty,text.utf8.count<=24000,
              key.isEmpty || (url.scheme=="https" && key.utf8.count<=1024 && key.utf8.allSatisfy({$0>32 && $0<127})) else{throw Problem("请检查地址与模型。明文 HTTP 禁止发送密钥。")}
        var req=URLRequest(url:url,timeoutInterval:90)
        req.httpMethod="POST";req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        if !key.isEmpty{req.setValue("Bearer "+key,forHTTPHeaderField:"Authorization")}
        req.httpBody=try JSONSerialization.data(withJSONObject:["model":remoteModel,"messages":[["role":"user","content":text]],"stream":false])
        return req
    }
    static func send(_ request:URLRequest)async throws->String {
        let (bytes,response)=try await StudyLoopback.session.bytes(for:request)
        guard let r=response as? HTTPURLResponse,r.statusCode==200 else{throw Problem("服务未接受请求，未重试或改用其他服务。")}
        var data=Data()
        for try await b in bytes {
            if data.count>=2_000_000{throw Problem("响应过大")}
            data.append(b)
        }
        guard let obj=try JSONSerialization.jsonObject(with:data) as? [String:Any],
         let choices=obj["choices"] as? [[String:Any]],let msg=choices.first?["message"] as? [String:Any],
         let reply=msg["content"] as? String,!reply.isEmpty else{throw Problem("响应不符合接口格式。")}
        return reply
    }
}
@MainActor extension StudyView.Bridge {
    func options()->[String:Any] {
        let m=LibraryMode.read(engine.libraryDir)
        return ["name":engine.libraryName,"policy":m.policy,"address":m.address,"remoteModel":m.remoteModel,"mcp":m.mcp,
                "choice":m.choice,"idle":m.idle,"links":m.links,"state":engine.state,
                "q4":LocalModel.q4.available,"q9":LocalModel.q9.available]
    }
    func modeAction(_ op:String,_ b:[String:Any])async throws->Any{
        let dir=engine.libraryDir
        var m=LibraryMode.read(dir)
        func str(_ key:String)->String {b[key] as? String ?? ""}
        switch op {
        case "modes":return options()
        case "pair":
            let a=str("a"),c=str("b")
            func valid(_ id:String)->Bool {
                if id.hasPrefix("z:"){return StudyLoopback.key(String(id.dropFirst(2)))}
                return UUID(uuidString:id) != nil && engine.books.contains{$0.id.uuidString==id}
            }
            guard valid(a),valid(c),a != c,a.hasPrefix("z:")==c.hasPrefix("z:") else{break}
            let pair=[a,c].sorted()
            m.links.removeAll{$0==pair}
            if b["add"] as? Bool==true {m.links.append(pair)}
            try m.write(dir);return m.links
        case "preferences":
            let p=str("policy"),choice=str("choice")
            guard ["auto","q4","q9","off"].contains(choice),let n=b["idle"] as? Int,[1,5,15,30].contains(n),
                  p=="local" || LibraryMode.allowed(p,str("address"),str("remoteModel")) != nil else{break}
            if choice != m.choice {try engine.releaseModel()}
            m.choice=choice;m.idle=n;m.policy=p;m.address=p=="local" ? "":str("address")
            m.remoteModel=p=="local" ? "":str("remoteModel");m.mcp=p=="cloud" && b["mcp"] as? Bool==true
            try m.write(dir);return options()
        case "release":try engine.releaseModel();return options()
        case "compact":
            guard let a=lightAssets[str("choice")],let target=LocalModel(rawValue:str("choice")),!Downloads.shared.active else{break}
            var from:URL?
            if str("how")=="offline"{
                let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false
                panel.message="选择已下载的 "+a.name+" 所在目录。缺少引擎时需同时提供对应压缩包。"
                guard panel.runModal() == .OK,let dir=panel.url else{throw Problem("已取消")}
                from=dir
            }else{
                let ask=NSAlert();ask.messageText="联网下载 "+target.label+" 文字版？"
                ask.informativeText="从 Hugging Face 获取 "+gb(a.size)+" 权重，必要时从 GitHub 获取 llama.cpp。请先核对上游许可。不会上传资料。"
                ask.addButton(withTitle:"取消");ask.addButton(withTitle:"同意并下载")
                guard ask.runModal() == .alertSecondButtonReturn else{throw Problem("已取消")}
            }
            let files=[a]+(LocalModel.executable(target.runtime) ? []:catalog.filter{$0.engine})
            try await transfer(files,to:target.root,limit:1,offline:from)
            return options()
        case "remote":
            let text=str("text")
            guard m.policy==str("policy"),m.address==str("address"),m.remoteModel==str("remoteModel") else{break}
            let req=try m.request(text,str("secret"))
            let ask=NSAlert()
            ask.messageText="仅发送下面的文本一次？"
            ask.informativeText="当前库："+engine.libraryName+"\n"+m.address+"\n模型："+m.remoteModel+(req.url?.scheme=="http" ? "\n警告：HTTP 为明文，局域网服务也可能转发。":"\n对方可能保留内容。请勿发送敏感信息。")
            let scroll=NSScrollView(frame:NSRect(x:0,y:0,width:540,height:260))
            let v=NSTextView(frame:scroll.bounds);v.isRichText=false;v.isEditable=false;v.string=text
            scroll.hasVerticalScroller=true;scroll.documentView=v;ask.accessoryView=scroll
            ask.addButton(withTitle:"取消");ask.addButton(withTitle:"确认发送一次")
            guard ask.runModal() == .alertSecondButtonReturn else{throw Problem("未发送")}
            let current=LibraryMode.read(dir)
            guard !ended,scope==engine.libraries.selected,current.address==m.address,current.policy==m.policy,current.remoteModel==m.remoteModel else{break}
            do{return try await LibraryMode.send(req)}catch{throw Problem("服务未返回有效结果，未切换到其他服务。")}
        default:break
        }
        throw Problem("操作未执行，请核对当前库权限、地址和模型名。")
    }
}
