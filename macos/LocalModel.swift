import Foundation

enum LocalModel:String {
    case muse, qwen, q4, q9
    var light:Asset? { lightAssets[rawValue] }
    var alias:String {self == .muse ? model:(self == .q4 ? "Qwen3.5-4B":self == .q9 ? "Qwen3.5-9B":"Qwen3.5-27B")}
    var label:String {self == .muse ? "Muse Glimmer":alias}
    static func executable(_ root:URL)->Bool {
        FileManager.default.isExecutableFile(atPath:root.appendingPathComponent("llama-b13526/llama-server").path)
    }
    var root:URL {
        if light != nil {return folder.deletingLastPathComponent().appendingPathComponent(alias+"-GGUF")}
        return self == .muse ? folder:Edition.qwen.directory
    }
    var runtime:URL {Self.executable(folder) ? folder:root}
    var available:Bool {
        if let a=light {return Self.executable(runtime) && length(root.appendingPathComponent(a.name))==a.size}
        if self == .muse {return Inspection().issues.isEmpty}
        guard ProcessInfo.processInfo.physicalMemory >> 30 >= 20, Self.executable(runtime) else{return false}
        return catalog.filter{$0.edition == .qwen}.allSatisfy{length(root.appendingPathComponent($0.name))==$0.size}
    }
    static func prefer(_ prompt:String,visual:Bool,review:Bool)->LocalModel {
        if visual || review || Compute.has(prompt,"精读|看图|图片|图表|扫描|影像|逐页|文献|论文|研究方法|样本量|临床试验|系统评价|循证|交叉核对|跨文档|全文") {return .muse}
        return .qwen
    }
    var installedChoice:LocalModel {
        if light != nil{return self}
        let other:LocalModel=self == .muse ? .qwen:.muse
        return !available && other.available ? other:self
    }
    var options:[String:Any] {self == .muse ? ["reasoning_effort":"low"]:["enable_thinking":false]}
    var arguments:[String] {
        if let a=light {return ["--offline","--host","127.0.0.1","--port","18751","--cors-origins","localhost","--no-webui","-m",a.name,"--alias",alias,"-ngl","999","-fa","on","-c","8192","-np","1","--reasoning","off"]}
        let weights=self == .muse ? model+"-INT4-Q4_K.gguf":"Qwen3.5-27B-Q4_K_M.gguf"
        let vision=self == .muse ? "mmproj-"+model+"-INT4.gguf":"mmproj-F16.gguf"
        var args=["--offline","--host","127.0.0.1","--port","18751","--cors-origins","localhost","--no-webui","-m",weights,"--mmproj",vision,"--alias",alias,"--image-max-tokens","4096","-ngl","999","-fa","on","-c","8192","-np","1"]
        if self == .qwen {return args+["--reasoning","off","--image-min-tokens","1024"]}
        args += ["--chat-template-kwargs","{\"reasoning_effort\":\"low\"}"]
        if Inspection.fast {args += ["--model-draft","dflash-"+model+"-INT4-Q4_K.gguf","--spec-type","draft-dflash","--spec-draft-n-max","15","-ngld","999"]}
        return args
    }
}

let lightAssets:[String:Asset]=[
 "q4":Asset(.qwen,"Qwen3.5-4B-Q4_K_M.gguf",2740937888,"00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4","https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/e87f176479d0855a907a41277aca2f8ee7a09523/Qwen3.5-4B-Q4_K_M.gguf"),
 "q9":Asset(.qwen,"Qwen3.5-9B-Q4_K_M.gguf",5680522464,"03b74727a860a56338e042c4420bb3f04b2fec5734175f4cb9fa853daf52b7e8","https://huggingface.co/unsloth/Qwen3.5-9B-GGUF/resolve/3885219b6810b007914f3a7950a8d1b469d598a5/Qwen3.5-9B-Q4_K_M.gguf"),
]
