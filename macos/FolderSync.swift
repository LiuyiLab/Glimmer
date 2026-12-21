import Darwin
import Foundation
import SwiftUI

struct LinkedFolder: Codable, Identifiable, Equatable, Sendable {
  var id=UUID()
  var path:String
  var category:String
  var identity:String?
  var paused=false
  var incomplete:Bool?
  var excluded=Set<String>()
  var title:String { URL(fileURLWithPath:path).lastPathComponent }
}

struct FileTrace:Codable, Equatable, Sendable {
  let path:String
  let stamp:String
  var birth:String?
  var key:String {stamp.split(separator:":").prefix(2).joined(separator:":")}
  func sameFile(_ other:FileTrace)->Bool {
    key==other.key && (birth==nil || other.birth==nil || birth==other.birth)
  }

  init(_ url:URL) throws {
    path=url.standardizedFileURL.path
    var info=stat()
    guard lstat(path,&info)==0, (info.st_mode & S_IFMT)==S_IFREG,
          url.resolvingSymlinksInPath().standardizedFileURL.path==path else {
      throw Problem("文件不可用或路径已改变。")
    }
    birth="\(info.st_birthtimespec.tv_sec):\(info.st_birthtimespec.tv_nsec)"
    stamp="\(info.st_dev):\(info.st_ino):\(info.st_size):\(info.st_mtimespec.tv_sec):\(info.st_mtimespec.tv_nsec):\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec)"
  }
}

@MainActor extension Engine {
  // Old imports wrote each document before registering its root. Recover only
  // unambiguous groups lacking a catalog. Never start a scan on that inference.
  func recoverIncompleteFolders() {
    guard categories.folders==nil else {return}
    var recovered=[LinkedFolder]()
    for (id,group) in Dictionary(grouping:books,by:{$0.folderID}) {
      guard let id, let sample=group.first,let path=sample.tracking?.path,
            let relative=sample.origin,relative.contains("/"),path.hasSuffix("/"+relative) else {continue}
      let prefix=String(path.dropLast(relative.count))
      let root=prefix+relative.prefix(while:{$0 != "/"})
      guard !root.isEmpty,group.allSatisfy({ doc in
        guard let origin=doc.origin,let file=doc.tracking?.path else {return false}
        return file==prefix+origin && file.hasPrefix(root+"/")
      }) else {continue}
      recovered.append(LinkedFolder(id:id,path:String(root),category:categories.name(sample),paused:true,incomplete:true))
    }
    if !recovered.isEmpty {categories.folders=recovered.sorted{$0.path<$1.path}}
  }

  func storeFolders(_ value:[LinkedFolder]) throws {
    var next=categories
    next.folders=value
    try shelf.saveCategories(next)
    categories=next
  }

  func configureFolder(_ id:UUID, paused:Bool?) throws {
    var next=categories.folders ?? []
    guard let i=next.firstIndex(where:{$0.id==id}) else {return}
    if let paused {next[i].paused=paused}
    else {next.remove(at:i)}
    try storeFolders(next)
    folderStatus[id]=nil
  }

  func startSync(seconds:UInt64=30) {
    guard syncTask==nil else {return}
    syncTask=Task { [weak self] in
      while !Task.isCancelled {
        await self?.refreshFolders()
        do {try await Task.sleep(nanoseconds:seconds * 1_000_000_000)} catch {break}
      }
    }
  }

  func refreshFolders() async {
    guard !syncing,libraryError.isEmpty,let roots=categories.folders,roots.contains(where:{!$0.paused}) else {return}
    syncing=true;stopRefresh=false
    defer {syncing=false;stopRefresh=false}
    _=await reconcile(roots.filter{!$0.paused},manual:false){_ in}
  }

  private func displaySync(_ report:ImportReport,_ root:LinkedFolder) {
    let time=Date().formatted(date:.omitted,time:.standard)
    let state=report.failures.isEmpty ?
      "已检查 \(time) · 新增 \(report.added) · 更新 \(report.updated) · 移动或改名 \(report.moved) · 移除 \(report.removed)" :
      "检查异常 \(time) · "+report.failures[0]
    folderStatus[root.id]=state
    if report.added+report.updated+report.moved+report.removed>0 || !report.failures.isEmpty {
      lastSync=root.title+" · "+state
    }
  }

  func linkFolders(_ urls:[URL],category:String,progress:(String)->Void) async -> ImportReport {
    var report=ImportReport()
    guard !syncing,libraryError.isEmpty else {
      report.failures.append("正在同步或资料库暂不可用。");return report
    }
    syncing=true;stopRefresh=false
    defer {syncing=false;stopRefresh=false}
    for url in urls {
      if Task.isCancelled { report.stopped=true; break }
      do {
        let path=url.resolvingSymlinksInPath().standardizedFileURL.path
        let roots=categories.folders ?? []
        var root=roots.first{$0.path==path} ?? LinkedFolder(path:path,category:category)
        if root.identity==nil {root.identity=try LinkedFolder.identifier(path)}
        let keepPaused=root.paused && root.incomplete != true
        root.paused=true; root.incomplete=true
        try storeFolders(roots.filter{$0.id != root.id}+[root])
        let batch=await reconcile([root],manual:true,progress:progress)[root.id] ?? ImportReport()
        report.moved+=batch.moved
        report.added+=batch.added;report.updated+=batch.updated;report.skipped+=batch.skipped
        report.duplicates+=batch.duplicates;report.failures+=batch.failures
        if batch.stopped {report.stopped=true;break}
        if !batch.unavailable {
          root.paused=keepPaused;root.incomplete=nil
          try storeFolders((categories.folders ?? []).filter{$0.id != root.id}+[root])
        }
        displaySync(batch,root)
      } catch {report.failures.append(error.localizedDescription)}
    }
    return report
  }

  // Inventory every active root before removing anything. A file may have
  // crossed root boundaries, or its previous name may already be in use.
  private func reconcile(_ roots:[LinkedFolder],manual:Bool,progress:(String)->Void) async -> [UUID:ImportReport] {
    var reports=Dictionary(uniqueKeysWithValues:roots.map{($0.id,ImportReport())})
    var snapshots=[UUID:Inventory]()
    let before=books
    let all=(categories.folders ?? [])+roots
    func owner(_ doc:SourceDoc)->LinkedFolder? {
      guard let path=doc.tracking?.path else {return nil}
      if let id=doc.folderID,let linked=all.first(where:{$0.id==id}) {return linked}
      return all.filter{path.hasPrefix($0.path+"/")}.max{$0.path.count<$1.path.count}
    }
    for root in roots {
      if Task.isCancelled || stopRefresh {reports[root.id]?.stopped=true;break}
      progress("正在检查「"+root.title+"」及其子目录…")
      do {
        let snapshot=try await withThrowingTaskGroup(of:Inventory.self) { group in
          group.addTask {try Inventory(root)}
          return try await group.next()!
        }
        if root.identity==nil,var links=categories.folders,let index=links.firstIndex(where:{$0.id==root.id}) {
          links[index].identity=snapshot.identity
          try storeFolders(links)
        }
        reports[root.id]?.skipped=snapshot.skipped
        reports[root.id]?.failures=snapshot.failures
        snapshots[root.id]=snapshot
      } catch is CancellationError {reports[root.id]?.stopped=true;return reports}
      catch {
        reports[root.id]?.unavailable=true
        reports[root.id]?.failures=["目录不可用，保留上次内容。"+error.localizedDescription]
      }
    }
    var seen=Set<String>()
    let entries=roots.sorted{$0.path.count>$1.path.count}.flatMap{snapshots[$0.id]?.files ?? []}.filter{seen.insert($0.trace.path).inserted}
    let managed=before.filter { doc in
      guard let folder=owner(doc) else {return false}
      return snapshots[folder.id] != nil
    }
    let byPath=Dictionary(grouping:managed,by:{$0.tracking!.path})
    let byKey=Dictionary(grouping:managed,by:{$0.tracking!.key})
    var claimed=Set<UUID>(),prior=[String:SourceDoc]()
    func bind(_ entry:Inventory.File,_ doc:SourceDoc?) {
      guard prior[entry.trace.path]==nil,let doc,claimed.insert(doc.id).inserted else {return}
      prior[entry.trace.path]=doc
    }
    for entry in entries {
      bind(entry,byPath[entry.trace.path]?.first{$0.tracking!.sameFile(entry.trace)})
    }
    for entry in entries {
      bind(entry,byKey[entry.trace.key]?.first{!claimed.contains($0.id) && $0.tracking!.sameFile(entry.trace)})
    }
    for entry in entries {bind(entry,byPath[entry.trace.path]?.first)}
    // Cross-volume moves may change identity. Reuse only a unique, identical
    // extracted document whose original path has actually disappeared.
    let missing=managed.filter {doc in
      !claimed.contains(doc.id) && !seen.contains(doc.tracking!.path) && Inventory.absent(doc.tracking!.path)
    }
    for (i,item) in entries.enumerated() {
      let root=item.root,trace=item.trace
      if Task.isCancelled || stopRefresh {reports[root.id]?.stopped=true;return reports}
      let old=prior[trace.path]
      if old?.tracking==trace {
        if manual {reports[root.id]?.duplicates+=1}
        continue
      }
      if !manual && deferredFiles[trace.path]==trace.stamp {
        reports[root.id]?.skipped+=1
        continue
      }
      let label="\(i+1)/\(entries.count) · "+item.url.lastPathComponent
      progress(label)
      do {
        var doc=try await readForImport(item.url,trace:trace,label:label)
        doc.tracking=trace;doc.folderID=root.id;doc.origin=item.relative
        try Task.checkCancellation()
        if stopRefresh {throw CancellationError()}
        deferredFiles[trace.path]=nil
        let candidates=old==nil ? missing.filter{!claimed.contains($0.id) && $0.parts==doc.parts} : []
        let match=old ?? (candidates.count==1 ? candidates.first:nil)
          ?? books.first{$0.tracking==nil && $0.original==nil && $0.origin==item.relative && $0.parts==doc.parts}
        if let match,let index=books.firstIndex(where:{$0.id==match.id}) {
          claimed.insert(match.id)
          doc.id=match.id
          try shelf.save(doc)
          books[index]=doc
          if source?.id==match.id {source=doc}
          if let previous=match.tracking,previous.path != trace.path {reports[root.id]?.moved+=1}
          else if match.parts==doc.parts {reports[root.id]?.duplicates+=1}
          if match.parts != doc.parts {reports[root.id]?.updated+=1}
        } else {
          if books.contains(where:{$0.title==doc.title && $0.parts==doc.parts && !missing.contains($0)}) {
            reports[root.id]?.duplicates+=1;continue
          }
          try addBook(doc,category:root.category)
          reports[root.id]?.added+=1
        }
      } catch is CancellationError {reports[root.id]?.stopped=true;return reports}
      catch {
        deferredFiles[trace.path]=trace.stamp
        reports[root.id]?.failures.append((item.relative ?? item.url.lastPathComponent)+" · "+error.localizedDescription)
      }
    }
    // Only scheduled/full refreshes may retire entries. Never infer deletion
    // from an unreadable directory, a filtered entry or a changed mount.
    if !manual && !Task.isCancelled && !stopRefresh {
      for doc in missing where !claimed.contains(doc.id) {
        guard let root=owner(doc),let snapshot=snapshots[root.id],snapshot.failures.isEmpty,
              let file=doc.tracking, Inventory.absent(file.path),
              (try? LinkedFolder.identifier(root.path))==snapshot.identity,
              books.contains(doc), !Task.isCancelled else {continue}
        do {
          try removeBook(doc,exclude:false)
          reports[root.id]?.removed+=1
        } catch {reports[root.id]?.failures.append(error.localizedDescription)}
      }
    }
    for root in roots {if let report=reports[root.id] {displaySync(report,root)}}
    return reports
  }
}

extension LinkedFolder {
  static func identifier(_ path:String)throws->String {
    let u=URL(fileURLWithPath:path,isDirectory:true)
    var st=stat()
    guard lstat(path,&st)==0, (st.st_mode & S_IFMT)==S_IFDIR,
          u.resolvingSymlinksInPath().standardizedFileURL.path==path else {
      throw Problem("无法确认原目录。")
    }
    let volume=try u.resourceValues(forKeys:[.volumeUUIDStringKey]).volumeUUIDString ?? String(st.st_dev)
    return "\(volume):\(st.st_ino):\(st.st_birthtimespec.tv_sec):\(st.st_birthtimespec.tv_nsec)"
  }
}

private struct Inventory:Sendable {
  struct File:Sendable {
    let root:LinkedFolder
    let url:URL
    let relative:String?
    let trace:FileTrace
  }
  var files=[File]()
  let identity:String
  var skipped:Int
  var failures:[String]
  static func absent(_ path:String)->Bool {
    var st=stat()
    return lstat(path,&st) != 0 && errno==ENOENT
  }
  init(_ root:LinkedFolder)throws {
    identity=try LinkedFolder.identifier(root.path)
    guard root.identity==nil || root.identity==identity else {
      throw Problem("同名目录已更换，请确认后重新关联。")
    }
    let batch=try ImportList.scan([URL(fileURLWithPath:root.path,isDirectory:true)],folders:true)
    skipped=batch.skipped;failures=batch.failures
    for item in batch.files {
      try Task.checkCancellation()
      if root.excluded.contains(item.url.standardizedFileURL.path) {skipped+=1;continue}
      do {
        files.append(File(root:root,url:item.url,relative:item.relative,trace:try FileTrace(item.url)))
      } catch {failures.append(error.localizedDescription)}
    }
    guard try LinkedFolder.identifier(root.path)==identity else {throw Problem("目录已改变。")}
  }
}

struct FolderManager: View {
  @ObservedObject var e:Engine
  @Environment(\.dismiss) var dismiss
  @State var error=""
  @State var removal:LinkedFolder?
  var body:some View {
    VStack(alignment:.leading,spacing:15) {
      HStack {
        Label("文件夹同步",systemImage:"arrow.triangle.2.circlepath").font(.title2.bold()).foregroundStyle(accent)
        Spacer()
        if e.syncing {ProgressView().controlSize(.small)}
        Button("立即检查"){Task{await e.refreshFolders()}}.disabled(e.syncing || (e.categories.folders ?? []).allSatisfy(\.paused))
        Button("完成"){dismiss()}
      }
      Text("运行时约每 30 秒检查一次，启动时补查。改名或移动会更新路径。删除文件或移出同步范围会移除库内副本，历史引用仍保留。")
        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      ScrollView {
        LazyVStack(alignment:.leading,spacing:10) {
          ForEach(e.categories.folders ?? []) { root in
            VStack(alignment:.leading,spacing:7) {
              HStack {
                Image(systemName:"folder.fill").foregroundStyle(accent)
                Text(root.title).fontWeight(.medium).lineLimit(1)
                Spacer()
                Text(root.category.isEmpty ? "未分类" : root.category).font(.caption).lineLimit(1)
                Button(root.incomplete==true ? "待继续" : root.paused ? "恢复":"暂停") {
                  do {
                    try e.configureFolder(root.id,paused:!root.paused)
                    if root.paused {Task{await e.refreshFolders()}}
                  } catch {self.error=error.localizedDescription}
                }.disabled(e.syncing || root.incomplete==true)
                Button("解除"){removal=root}.disabled(e.syncing)
              }
              Text(root.path).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
              Text(root.incomplete==true ? "导入未完成，请回到资料库点击「继续导入」。" : root.paused ? "已暂停" : e.folderStatus[root.id] ?? "等待检查")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }.padding(12).background(.quaternary,in:RoundedRectangle(cornerRadius:10))
          }
        }
      }.overlay {
        if (e.categories.folders ?? []).isEmpty {
          ContentUnavailableView("尚未关联文件夹",systemImage:"folder.badge.plus",description:Text("在资料库选择分类后点击「导入文件夹」。"))
        }
      }
      if !error.isEmpty {Text(error).foregroundStyle(.orange)}
      Text("目录不可用时保留资料。暂停或解除同步不会删除资料，知识库不会修改原文件。").font(.caption).foregroundStyle(.secondary)
    }.padding(20).frame(width:600,height:385)
    .alert("解除此文件夹的同步？",isPresented:Binding(get:{removal != nil},set:{if !$0{removal=nil}}),presenting:removal){root in
      Button("取消",role:.cancel){}
      Button("解除同步"){do{try e.configureFolder(root.id,paused:nil)}catch{self.error=error.localizedDescription}}
    } message:{_ in Text("已导入的文件和原件均保留。")}
  }
}
