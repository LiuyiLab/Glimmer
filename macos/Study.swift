import SwiftUI
import WebKit
import UniformTypeIdentifiers

// Only fixed, read-only personal-library endpoints. Never follow /file redirects.
final class StudyLoopback:NSObject,URLSessionTaskDelegate {
    static let shared=StudyLoopback()
    static let session:URLSession = {
        let c=URLSessionConfiguration.ephemeral
        c.connectionProxyDictionary=[:];c.httpShouldSetCookies=false;c.urlCache=nil
        c.urlCredentialStorage=nil;c.timeoutIntervalForRequest=180
        return URLSession(configuration:c,delegate:shared,delegateQueue:nil)
    }()
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){completionHandler(nil)}
    static func key(_ s:String)->Bool{s.range(of:#"\A[A-Z0-9]{8}\z"#,options:.regularExpression) != nil}
    static func endpoint(_ path:String,_ start:Int)->URL?{
        guard (0...50000).contains(start),
          path.range(of:#"\A(?:collections|(?:collections/[A-Z0-9]{8}/)?items/top|items/[A-Z0-9]{8}/(?:children|fulltext))\z"#,options:.regularExpression) != nil else{return nil}
        let base=URL(string:"http://127.0.0.1:23119/api")!
        let personal=base.appendingPathComponent("users").appendingPathComponent("0")
        var url=URLComponents(url:personal.appendingPathComponent(path),resolvingAgainstBaseURL:false)
        url?.queryItems=[URLQueryItem(name:"limit",value:"100"),URLQueryItem(name:"start",value:String(start))]
        return url?.url
    }
    static func fetch(_ path:String,_ start:Int) async throws->Any{
        guard let url=endpoint(path,start) else{throw Problem("查询范围不支持")}
        var req=URLRequest(url:url,timeoutInterval:15)
        req.setValue("3",forHTTPHeaderField:"Zotero-API-Version")
        let (data,res)=try await session.data(for:req)
        guard let r=res as? HTTPURLResponse,r.statusCode==200,data.count<24_000_000 else{
            throw Problem("请检查 Zotero 高级设置中的本机访问权限和附件索引。")
        }
        return try JSONSerialization.jsonObject(with:data)
    }
}

struct StudyPanel:View {
    let engine:Engine
    var initialTab="read"
    @Environment(\.dismiss) var dismiss
    var body:some View{
        VStack(spacing:0){
            HStack{
                Label("Glimmer  /  文献研究",systemImage:"books.vertical").fontWeight(.semibold)
                Spacer()
                Text("当前工作区关闭后清空，请先导出").font(.caption).foregroundStyle(.secondary)
                Button("完成"){dismiss()}
            }.padding(12)
            Divider()
            StudyView(engine:engine,initialTab:initialTab)
        }.frame(minWidth:850,idealWidth:1080,maxWidth:1280,minHeight:520,idealHeight:720,maxHeight:880)
        .interactiveDismissDisabled()
    }
}
struct StudyView:NSViewRepresentable {
    let engine:Engine
    var initialTab="read"
    func makeCoordinator()->Bridge{Bridge(engine)}
    func makeNSView(context:Context)->WKWebView{
        let c=WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.userContentController.add(context.coordinator,name:"study")
        let v=WKWebView(frame:.zero,configuration:c)
        v.navigationDelegate=context.coordinator
        let html=Bundle.main.url(forResource:"Study",withExtension:"html").flatMap{try? String(contentsOf:$0,encoding:.utf8)}
        v.loadHTMLString((html ?? "文献工作区未安装，请重新安装应用。").replacingOccurrences(of:"__INITIAL_TAB__",with:initialTab),baseURL:nil)
        return v
    }
    func updateNSView(_ v:WKWebView,context:Context){}
    static func dismantleNSView(_ v:WKWebView,coordinator:Bridge){
        coordinator.ended=true
        v.configuration.userContentController.removeScriptMessageHandler(forName:"study")
        v.stopLoading()
    }
    @MainActor final class Bridge:NSObject,WKScriptMessageHandler,WKNavigationDelegate{
        let engine:Engine
        let scope:UUID
        var ended=false
        init(_ e:Engine){engine=e;scope=e.libraries.selected}
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
            decisionHandler(action.request.url?.absoluteString=="about:blank" && action.navigationType == .other ? .allow:.cancel)
        }
        func userContentController(_ c:WKUserContentController,didReceive message:WKScriptMessage){
            guard !ended,message.frameInfo.isMainFrame,let v=message.webView,let body=message.body as? [String:Any],let id=body["id"] as? Int else{return}
            Task { @MainActor in
                var result:[String:Any]=["id":id]
                do{result["value"]=try await handle(body)}
                catch let p as Problem{result["error"]=p.localizedDescription}
                catch{result["error"]="操作失败。请确认 Zotero 已启动、允许本机访问或检查本机文件权限。"}
                guard !ended else{return}
                _=try? await v.callAsyncJavaScript("receive(reply)",arguments:["reply":result],in:nil,contentWorld:.page)
            }
        }
        func handle(_ b:[String:Any])async throws->Any{
            guard !ended,scope==engine.libraries.selected else{throw Problem("已切换知识库，请重新打开工作区。")}
            let key=b["key"] as? String ?? ""
            switch b["op"] as? String{
            case "modes","preferences","release","remote","pair","compact":return try await modeAction(b["op"] as! String,b)
            case "list":
                return engine.books.map{["id":$0.id.uuidString,"title":($0.title as NSString).lastPathComponent,"category":engine.categories.name($0),"sample":String(($0.parts.first?.text ?? "").prefix(240))]}
            case "read":
                guard let id=UUID(uuidString:key),let doc=engine.books.first(where:{$0.id==id}) else{throw Problem("来源已变动，请刷新。")}
                return doc.parts.map{["text":$0.text,"label":$0.label,"kind":"body"]}
            case "zot":return try await StudyLoopback.fetch(b["path"] as? String ?? "",b["start"] as? Int ?? -1)
            case "jump":
                guard StudyLoopback.key(key),let page=b["page"] as? Int,(0...1000000).contains(page) else{break}
                let prefix=b["pdf"] as? Bool==true ? "open-pdf":"select"
                return NSWorkspace.shared.open(URL(string:"zotero://"+prefix+"/library/items/"+key+(page>0 ? "?page=\(page)":""))!)
            case "analyze":
                guard let text=b["text"] as? String,text.count<=5000 else{break}
                return try await engine.studyAnswer(text)
            case "save":
                guard let ext=b["format"] as? String,["svg","png","pdf","html","xlsx"].contains(ext),let type=UTType(filenameExtension:ext),
                  let raw=b["data"] as? String,raw.utf8.count<=64000000,let bytes=Data(base64Encoded:raw) else{break}
                let panel=NSSavePanel()
                panel.allowedContentTypes=[type];panel.nameFieldStringValue=(ext=="xlsx" ? "医学证据表":(ext=="html" ? "文献关系网" : "科研图"))+"."+ext
                panel.message="导出含题名或原文。请确认保存位置不会自动同步到云端。"
                guard panel.runModal() == .OK,let url=panel.url else{return false}
                try bytes.write(to:url,options:.atomic)
                return true
            default:break
            }
            throw Problem("无效请求或导出过大，请减少文献数量。")
        }
    }
}
