import Foundation

enum LocalModel {
    case muse, qwen
    var alias:String {self == .muse ? model:"Qwen3.5-27B"}
    var label:String {self == .muse ? "Muse Glimmer":"Qwen3.5-27B"}
    static func executable(_ root:URL)->Bool {
        FileManager.default.isExecutableFile(atPath:root.appendingPathComponent("llama-b13526/llama-server").path)
    }
    var root:URL {self == .muse ? folder:Edition.qwen.directory}
    var runtime:URL {Self.executable(folder) ? folder:root}
    var available:Bool {
        if self == .muse {return Inspection().issues.isEmpty}
        guard ProcessInfo.processInfo.physicalMemory >> 30 >= 20, Self.executable(runtime) else{return false}
        return catalog.filter{$0.edition == .qwen}.allSatisfy{length(root.appendingPathComponent($0.name))==$0.size}
    }
    static func prefer(_ prompt:String,visual:Bool,review:Bool)->LocalModel {
        if visual || review || Compute.has(prompt,"精读|看图|图片|图表|扫描|影像|逐页|文献|论文|研究方法|样本量|临床试验|系统评价|循证|交叉核对|跨文档|全文") {return .muse}
        return .qwen
    }
    var installedChoice:LocalModel {
        let other:LocalModel=self == .muse ? .qwen:.muse
        return !available && other.available ? other:self
    }
    var options:[String:Any] {self == .muse ? ["reasoning_effort":"low"]:["enable_thinking":false]}
    var arguments:[String] {
        let weights=self == .muse ? model+"-INT4-Q4_K.gguf":"Qwen3.5-27B-Q4_K_M.gguf"
        let vision=self == .muse ? "mmproj-"+model+"-INT4.gguf":"mmproj-F16.gguf"
        var args=["--offline","--host","127.0.0.1","--port","18751","--cors-origins","localhost","--no-webui","-m",weights,"--mmproj",vision,"--alias",alias,"--image-max-tokens","4096","-ngl","999","-fa","on","-c","8192","-np","1"]
        if self == .qwen {return args+["--reasoning","off","--image-min-tokens","1024"]}
        args += ["--chat-template-kwargs","{\"reasoning_effort\":\"low\"}"]
        if Inspection.fast {args += ["--model-draft","dflash-"+model+"-INT4-Q4_K.gguf","--spec-type","draft-dflash","--spec-draft-n-max","15","-ngld","999"]}
        return args
    }
}
