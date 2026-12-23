import Foundation
import CryptoKit
import SwiftUI

enum Edition:String,CaseIterable {
    case gguf="Muse 4bit", qwen="Qwen 27B", int4="INT4", bf16="BF16"
    var directory:URL {
        if self == .gguf {return folder}
        if self == .qwen {return folder.deletingLastPathComponent().appendingPathComponent("Qwen3.5-27B-GGUF")}
        return folder.deletingLastPathComponent().appendingPathComponent(model+(self == .int4 ? "-INT4":""))
    }
    func assets(fast:Bool)->[Asset] {
        if self == .qwen {return catalog.filter{$0.edition == .qwen || ($0.engine && !LocalModel.executable(folder))}}
        return catalog.filter{$0.edition == self && (fast || !$0.name.hasPrefix("dflash-"))}
    }
    var sizeText:String {gb(assets(fast:true).reduce(0){$0+$1.size})}
}
func gb(_ bytes:Int64)->String {String(format:"%.1f GB",Double(bytes)/1e9)}
func length(_ url:URL)->Int64 {
    (try? FileManager.default.attributesOfItem(atPath:url.path)[.size] as? NSNumber)?.int64Value ?? 0
}
struct Asset {
    let edition:Edition, name:String, size:Int64, digest:String, source:String
    init(_ edition:Edition,_ name:String,_ size:Int64,_ digest:String,_ source:String){
        self.edition=edition;self.name=name;self.size=size;self.digest=digest;self.source=source
    }
    var engine:Bool {name=="engine.tar.gz"}
    func available(_ dir:URL)->Int64 {
        let u=dir.appendingPathComponent(name)
        if engine && FileManager.default.isExecutableFile(atPath:dir.appendingPathComponent("llama-b13526/llama-server").path){return size}
        if length(u)==size{return size}
        let part=length(u.appendingPathExtension("part"))
        return part<=size ? part:0
    }
    func valid(_ u:URL)throws->Bool {
        guard length(u)==size else{return false}
        let f=try FileHandle(forReadingFrom:u)
        defer{try? f.close()}
        var sha=SHA256()
        var blob=Insecure.SHA1()
        if digest.count==40 {blob.update(data:Data("blob \(size)\0".utf8))}
        while let d=try f.read(upToCount:4*1024*1024), !d.isEmpty {
            try Task.checkCancellation()
            if digest.count==40 {blob.update(data:d)} else {sha.update(data:d)}
        }
        let bytes=digest.count==40 ? Array(blob.finalize()):Array(sha.finalize())
        return bytes.map{String(format:"%02x",$0)}.joined()==digest
    }
    static func run(_ exe:String,_ args:[String])async throws->Int32 {
        try Task.checkCancellation()
        let p=Process()
        p.executableURL=URL(fileURLWithPath:exe);p.arguments=args
        p.standardInput=FileHandle.nullDevice;p.standardOutput=FileHandle.nullDevice
        p.standardError=FileHandle.nullDevice
        try p.run()
        while p.isRunning {
            do {try await Task.sleep(nanoseconds:200_000_000)}
            catch {if p.isRunning {p.terminate()};p.waitUntilExit();throw error}
        }
        try Task.checkCancellation()
        return p.terminationStatus
    }
    func install(in dir:URL,from offline:URL?=nil)async throws {
        let fm=FileManager.default
        let dest=dir.appendingPathComponent(name),part=dest.appendingPathExtension("part")
        if engine && fm.isExecutableFile(atPath:dir.appendingPathComponent("llama-b13526/llama-server").path){return}
        if let offline,!fm.fileExists(atPath:dest.path) {
            let input=offline.appendingPathComponent(engine ? "llama-b13526-bin-macos-arm64.tar.gz":name)
            let src=engine && !fm.fileExists(atPath:input.path) ? offline.appendingPathComponent(name):input
            guard let info=try? src.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),
                  info.isRegularFile==true,info.isSymbolicLink==false,length(src)==size else {
                throw Problem("缺少文件或大小不符 · "+input.lastPathComponent)
            }
            let stage=dir.appendingPathComponent(".manual-"+UUID().uuidString)
            defer{try? fm.removeItem(at:stage)}
            try fm.copyItem(at:src,to:stage)
            guard try valid(stage) else{throw Problem("手动文件校验失败 · "+name)}
            try Task.checkCancellation()
            try fm.moveItem(at:stage,to:dest)
        } else if fm.fileExists(atPath:dest.path) {
            guard try valid(dest) else{throw Problem("已有文件校验失败，请移走后重试 · "+name)}
        } else {
            guard (try? fm.destinationOfSymbolicLink(atPath:part.path)) == nil else{throw Problem("请移走链接 "+part.lastPathComponent)}
            if length(part)>size {throw Problem("临时文件过大，请移走 "+part.lastPathComponent)}
            for attempt in 0..<4 where length(part)<size {
                let code=try await Self.run("/usr/bin/curl",["-q","--proto","=https","-fsSL","--connect-timeout","18","--speed-limit","1024","--speed-time","40","--max-filesize",String(size),"-C","-","-o",part.path,source])
                if length(part)==size {break}
                if attempt==3 {throw Problem("\(name) 下载中断（curl \(code)）。检查网络后继续；若不支持续传，请移走对应 .part。")}
                try await Task.sleep(nanoseconds:UInt64(1<<attempt)*1_000_000_000)
            }
            guard try valid(part) else{
                let bad=part.appendingPathExtension(UUID().uuidString+".invalid")
                try fm.moveItem(at:part,to:bad)
                throw Problem(name+" 校验失败，已隔离，请重试。")
            }
            try Task.checkCancellation()
            try fm.moveItem(at:part,to:dest)
        }
        if engine {
            let target=dir.appendingPathComponent("llama-b13526")
            guard !fm.fileExists(atPath:target.path) else {throw Problem("请先移走不完整的 llama-b13526 目录。")}
            let stage=dir.appendingPathComponent(".unpack-"+UUID().uuidString)
            try fm.createDirectory(at:stage,withIntermediateDirectories:false)
            defer{try? fm.removeItem(at:stage)}
            guard try await Self.run("/usr/bin/tar",["-xzf",dest.path,"-C",stage.path])==0,
                  try await Self.run(stage.appendingPathComponent("llama-b13526/llama-server").path,["--version"])==0 else {throw Problem("引擎解压或运行失败")}
            try fm.moveItem(at:stage.appendingPathComponent("llama-b13526"),to:target)
        }
    }
}

func transfer(_ files:[Asset],to dir:URL,limit:Int,offline:URL?=nil)async throws {
    let fm=FileManager.default
    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
    let lock=dir.appendingPathComponent(".download.lock")
    let fd=open(lock.path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
    guard fd>=0 else{throw Problem("模型目录不可写")}
    defer{close(fd)}
    guard flock(fd,LOCK_EX|LOCK_NB)==0,!fm.fileExists(atPath:dir.appendingPathComponent(".install-lock").path) else{throw Problem("另一个安装任务正在运行")}
    try await withThrowingTaskGroup(of:Void.self){group in
        var i=0
        while i<files.count {
            try Task.checkCancellation()
            if i>=limit {try await group.next()}
            let f=files[i];i+=1
            group.addTask{try await f.install(in:dir,from:offline)}
        }
        while try await group.next() != nil {}
    }
}

@MainActor final class Downloads:ObservableObject {
    static let shared=Downloads()
    @Published var status=""
    @Published var active=false
    @Published var rate=""
    @Published var done:Int64=0
    private var task:Task<Void,Never>?
    func pause(){status="正在暂停…";task?.cancel()}
    func pauseForQuit() async {pause();await task?.value}
    func start(_ files:[Asset],dir:URL,limit:Int,offline:URL?=nil,finish:@escaping ()->Void){
        guard !active else{return}
        active=true;status=offline == nil ? "准备下载":"正在本机安装";rate=""
        let total=files.reduce(Int64(0)){$0+$1.size}
        func current()->Int64 {files.reduce(Int64(0)){$0+$1.available(dir)}}
        done=current()
        task=Task {
            let timer=Task { @MainActor in
                var last=done,stamp=Date()
                while !Task.isCancelled {
                    done=current()
                    let t=Date().timeIntervalSince(stamp)
                    if t>=1 {
                        let speed=Double(max(0,done-last))/t
                        rate=speed>0 ? String(format:"%.2f MB/s",speed/1e6):""
                        last=done;stamp=Date()
                    }
                    status=offline != nil ? "正在本机复制与校验，请稍候…":done>=total ? "正在校验文件与准备组件…":"正在下载 · 最多 \(limit) 路"
                    try? await Task.sleep(nanoseconds:400_000_000)
                }
            }
            defer{timer.cancel();active=false;task=nil;rate="";finish()}
            do{
                try await transfer(files,to:dir,limit:limit,offline:offline)
                done=total;status="校验完成 · 文件已就绪"
            }catch{status=Task.isCancelled ? "已暂停，保留下载进度":error.localizedDescription}
        }
    }
}
