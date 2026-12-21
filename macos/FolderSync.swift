import Darwin
import CoreServices

// The callback only invalidates the inventory. Reconcile still validates root
// identity, exclusions, moves and changes across all linked folders.
final class FolderEvents {
  private final class Signal {var dirty=false}
  private let signal=Signal()
  private var stream:FSEventStreamRef?
  private var paths=[String]()
  func watch(_ active:[String])->Bool {
    guard paths != active else{return false}
    close()
    paths=active
    guard !paths.isEmpty else{return true}
    var context=FSEventStreamContext(version:0,info:Unmanaged.passUnretained(signal).toOpaque(),retain:{p in
      _=Unmanaged<Signal>.fromOpaque(p!).retain();return p
    },release:{p in Unmanaged<Signal>.fromOpaque(p!).release()},copyDescription:nil)
    let flags=FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagNoDefer)
    guard let next=FSEventStreamCreate(nil,{_,info,_,_,_,_ in
      if let info {Unmanaged<Signal>.fromOpaque(info).takeUnretainedValue().dirty=true}
    },&context,paths as CFArray,FSEventStreamEventId(kFSEventStreamEventIdSinceNow),1,flags) else{return true}
    FSEventStreamSetDispatchQueue(next,DispatchQueue.main)
    if FSEventStreamStart(next){stream=next}
    else {FSEventStreamInvalidate(next);FSEventStreamRelease(next)}
    return true
  }
  func due(_ elapsed:UInt64,_ interval:UInt64)->Bool {
    if signal.dirty || elapsed >= (stream==nil ? min(interval,30):interval) {
      signal.dirty=false;return true
    }
    return false
  }
  private func close(){
    if let stream {FSEventStreamStop(stream);FSEventStreamInvalidate(stream);FSEventStreamRelease(stream)}
    stream=nil
  }
  deinit {close()}
}

import Foundation
import SwiftUI

struct LinkedFolder: Codable, Identifiable, Equatable, Sendable {
  var id=UUID()
  var path:String
  var category:String
  var identity:String?
  var paused=false
  var officeSync:Bool?
  var incomplete:Bool?
  var excluded=Set<String>()
  var title:String { URL(fileURLWithPath:path).lastPathComponent }
}

struct FileTrace:Codable, Equatable, Sendable {
  let path:String
  let stamp:String
  var birth:String?
  // Finder tags and permission updates change ctime without changing the document.
  // Keep the stricter stamp for checking files while reading or opening a citation.
  var contentStamp:String {stamp.split(separator:":").prefix(5).joined(separator:":")+":"+(birth ?? "")}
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

struct ImportMemo:Codable,Equatable {
  enum Kind:String,Codable {case duplicate,failed,pending}
  let root:UUID
  let stamp:String
  let kind:Kind
  var original:UUID?
  var sourceStamp:String?
  var reason:String?
  var manualCategory:String?
}

@MainActor extension Engine {
  var memoURL:URL {shelf.catalog.deletingLastPathComponent().appendingPathComponent("import-state.json")}
  func loadMemos(){
    guard FileManager.default.fileExists(atPath:memoURL.path) else{return}
    do {deferredFiles=try JSONDecoder().decode([String:ImportMemo].self,from:Data(contentsOf:memoURL))}
    catch {libraryError="导入记录读取失败，已暂停同步，请检查备份。"}
  }
  func saveMemos(){
    do {
      try FileManager.default.createDirectory(at:memoURL.deletingLastPathComponent(),withIntermediateDirectories:true)
      try JSONEncoder().encode(deferredFiles).write(to:memoURL,options:.atomic)
    } catch {libraryError="导入进度保存失败，已暂停同步。"+error.localizedDescription}
  }
  // Keep the last good copy on disk for recovery, but do not answer from
  // its stale text while the current revision cannot be read.
  var availableBooks:[SourceDoc] {
    guard !deferredFiles.isEmpty else{return books}
    return books.filter{doc in
      guard let path=doc.tracking?.path else{return true}
      return deferredFiles[path]?.kind != .failed
    }
  }
  func reviewTrace(_ path:String)throws->FileTrace {
    guard let memo=deferredFiles[path],
          let root=categories.folders?.first(where:{$0.id==memo.root}),
          path.hasPrefix(root.path+"/"),!root.excluded.contains(path),
          try LinkedFolder.identifier(root.path)==root.identity else {
      throw Problem("原目录不可用或已解除关联。")
    }
    let trace=try FileTrace(URL(fileURLWithPath:path))
    guard trace.contentStamp==memo.stamp else {throw Problem("原件已变化，请同步或重新识别。")}
    return trace
  }
  func labelFailure(_ path:String,as name:String?)throws {
    guard !syncing,!changingLibrary,libraryError.isEmpty,var memo=deferredFiles[path],memo.kind == .failed,
          name.map(categories.names.contains) ?? true else {throw Problem("记录已变化，请刷新后再试。")}
    let original=memo
    memo.manualCategory=name
    deferredFiles[path]=memo
    saveMemos()
    if !libraryError.isEmpty {deferredFiles[path]=original;throw Problem(libraryError)}
    objectWillChange.send()
  }
  var memoCounts:String {
    let dup=deferredFiles.values.filter{$0.kind == .duplicate}.count
    let failed=deferredFiles.values.filter{$0.kind == .failed}.count
    let pending=deferredFiles.count-dup-failed
    return "已收录 \(availableBooks.count) · 重复 \(dup) · 失败或跳过 \(failed)"+(pending==0 ? "":" · 待核对 \(pending)")
  }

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
    if paused==nil {deferredFiles=deferredFiles.filter{$0.value.root != id};saveMemos()}
    folderStatus[id]=nil
  }

  func startSync(seconds:UInt64=300) {
    guard syncTask==nil else {return}
    syncTask=Task { [weak self] in
      let changes=FolderEvents()
      var elapsed=seconds
      while !Task.isCancelled {
        if let self,!self.syncing,!self.changingLibrary {
          let active=(self.categories.folders ?? []).filter{!$0.paused && $0.incomplete != true}.map(\.path).sorted()
          let changed=changes.watch(active)
          if changed || changes.due(elapsed,seconds) {
            await self.refreshFolders()
            elapsed=0
          }
        }
        do {try await Task.sleep(nanoseconds:1_000_000_000)} catch {break}
        elapsed+=1
      }
    }
  }

  func refreshFolders(retry:ImportMemo.Kind?=nil,only:Set<String>?=nil) async {
    guard !changingLibrary,!syncing,libraryError.isEmpty,let roots=categories.folders,roots.contains(where:{!$0.paused}) else {return}
    syncing=true;stopRefresh=false
    defer {syncing=false;stopRefresh=false}
    if let only {
      let paths=only.filter{deferredFiles[$0]?.kind == .failed}
      let ids=Set(paths.compactMap{deferredFiles[$0]?.root})
      let active=roots.filter{ids.contains($0.id) && !$0.paused && $0.incomplete != true}
      guard !active.isEmpty else{return}
      _=await reconcile(active,manual:true,retry:.failed,only:paths){_ in}
    }else{
      _=await reconcile(roots.filter{!$0.paused},manual:false,retry:retry){_ in}
    }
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
        var root=roots.first{$0.path==path} ?? LinkedFolder(path:path,category:category,officeSync:true)
        if root.identity==nil {root.identity=try LinkedFolder.identifier(path)}
        let phase=root.incomplete==true ? "断点续导":roots.contains(where:{$0.id==root.id}) ? "增量同步":"首次导入"
        let keepPaused=root.paused && root.incomplete != true
        root.paused=true; root.incomplete=true
        try storeFolders(roots.filter{$0.id != root.id}+[root])
        let batch=await reconcile([root],manual:true,phase:phase,progress:progress)[root.id] ?? ImportReport()
        report.unchanged+=batch.unchanged;report.pending+=batch.pending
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
  private func reconcile(_ roots:[LinkedFolder],manual:Bool,retry:ImportMemo.Kind?=nil,only:Set<String>?=nil,phase:String="增量同步",progress:(String)->Void) async -> [UUID:ImportReport] {
    importReads=0;syncSummary="正在核对文件变动与重复记录…"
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
          let paths=only?.filter{deferredFiles[$0]?.root==root.id}
          group.addTask {try Inventory(root,only:paths)}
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
    let missing=only == nil ? managed.filter {doc in
      !claimed.contains(doc.id) && !seen.contains(doc.tracking!.path) && Inventory.absent(doc.tracking!.path)
    } : []
    let previous=deferredFiles
    var changes=0
    defer {
      if previous != deferredFiles {saveMemos()}
      syncSummary=memoCounts+(reports.values.contains(where:{$0.stopped}) ? " · 已停止":" · 剩余 0")
    }
    // Only retire a memo after a complete scan of its own folder.
    if only==nil {deferredFiles=deferredFiles.filter{path,m in seen.contains(path) || snapshots[m.root]?.failures.isEmpty != true}}
    let originals=Dictionary(uniqueKeysWithValues:before.map{($0.id,$0)})
    let traces=Dictionary(uniqueKeysWithValues:entries.map{($0.trace.path,$0.trace.contentStamp)})
    var work=[Inventory.File]()
    for item in entries {
      let root=item.root,trace=item.trace
      if Task.isCancelled || stopRefresh {reports[root.id]?.stopped=true;return reports}
      if let saved=prior[trace.path]?.tracking,saved.path==trace.path,saved.contentStamp==trace.contentStamp {
        reports[root.id]?.unchanged+=1
        deferredFiles[trace.path]=nil
        continue
      }
      if let m=deferredFiles[trace.path],m.root==root.id,m.stamp==trace.contentStamp,m.kind != retry {
        switch m.kind {
        case .duplicate:
          if let id=m.original,let source=originals[id],source.tracking?.contentStamp==m.sourceStamp,
             source.tracking.map({traces[$0.path]==$0.contentStamp || (try? FileTrace(URL(fileURLWithPath:$0.path)))==$0}) ?? true {
            reports[root.id]?.duplicates+=1;continue
          }
        case .failed:
          reports[root.id]?.failures.append(item.url.lastPathComponent+" · "+(m.reason ?? "已跳过"));continue
        case .pending:reports[root.id]?.pending+=1;continue
        }
      }
      work.append(item)
    }
    let stage=retry == .pending ? "核对旧记录":retry == .failed ? "重试失败项":phase
    // Publish names first. Keep extraction bounded, commit in inventory order,
    // and never use speculative results as a resume checkpoint.
    if work.count>=16 {
      work=work.filter{$0.url.pathExtension.lowercased() != "pdf"}+work.filter{$0.url.pathExtension.lowercased()=="pdf"}
    }
    var reads=[Int:Task<SourceDoc,Error>]()
    let parallel=work.count<8 ? 1 : (ProcessInfo.processInfo.physicalMemory>=24_000_000_000 ? 3:2)
    let legacy=Dictionary(grouping:before.filter{$0.tracking==nil && $0.original==nil},by:{$0.origin ?? ""})
    var named=Dictionary(grouping:before,by:{$0.title})
    var staged=[SourceDoc]()
    var groups=categories
    var relabeled=false
    func flushBatch(){
      guard !staged.isEmpty || relabeled else{return}
      relabeled=false
      if groups != categories {
        do{try shelf.saveCategories(groups);categories=groups}
        catch{libraryError="分类写入失败，已保留正文。请检查可用空间。";stopRefresh=true}
      }
      guard !staged.isEmpty else{return}
      books.append(contentsOf:staged)
      staged.removeAll(keepingCapacity:true)
    }
    if !work.isEmpty {queuedFiles=work.map(\.trace);queueOffset=0}
    defer {
      for task in reads.values {task.cancel()}
      flushBatch()
      if !work.isEmpty {queuedFiles=[];queueOffset=0}
    }
    let workCount=work.count
    var lastBatch=ProcessInfo.processInfo.systemUptime
    for (i,item) in work.enumerated() {
      let root=item.root,trace=item.trace,old=prior[trace.path]
      if Task.isCancelled || stopRefresh {reports[root.id]?.stopped=true;return reports}
      let label="\(stage) \(i+1)/\(work.count) · 剩余 \(work.count-i) · "+item.url.lastPathComponent
      defer {
        if deferredFiles[trace.path] != previous[trace.path] {
          changes+=1
          if changes%32==0 {saveMemos()}
        }
      }
      if i>0 && (i%64==0 || ProcessInfo.processInfo.systemUptime-lastBatch>1.5) {
        let added=staged
        flushBatch()
        queueOffset=i
        if indexEnabled && !added.isEmpty {
          do{
            try await localIndex.update(added,generation:libraryRevision,partial:true)
            indexStatus="后台索引 · 已收录 "+String(books.count)+" 份"
          }catch is CancellationError {reports[root.id]?.stopped=true;return reports}
          catch{indexStatus="导入完成后将重新核对索引"}
        }
        lastBatch=ProcessInfo.processInfo.systemUptime
      }
      progress(label)
      if Task.isCancelled || stopRefresh {reports[root.id]?.stopped=true;return reports}
      importReads+=1
      for j in i..<min(i+parallel,work.count) where reads[j]==nil {
        let pair=work[j],n=j
        reads[j]=Task(priority:.utility){[weak self] in
          try await ImportReader.extract(pair.url,trace:pair.trace){page in
            guard let self,self.currentRead != nil,self.readProgress.hasPrefix(stage+" "+String(n+1)+"/") else{return}
            self.readProgress=stage+" "+String(n+1)+"/"+String(workCount)+" · "+pair.url.lastPathComponent+" · "+page
          }
        }
      }
      do {
        var doc=try await readForImport(item.url,trace:trace,label:label,prepared:reads.removeValue(forKey:i))
        doc.tracking=trace;doc.folderID=root.id;doc.origin=item.relative
        try Task.checkCancellation()
        if stopRefresh {throw CancellationError()}
        deferredFiles[trace.path]=nil
        let candidates=old==nil ? missing.filter{!claimed.contains($0.id) && $0.parts==doc.parts} : []
        let match=old ?? (candidates.count==1 ? candidates.first:nil)
          ?? legacy[item.relative ?? ""]?.first{!claimed.contains($0.id) && $0.origin==item.relative && $0.parts==doc.parts}
        if let match,let index=books.firstIndex(where:{$0.id==match.id}) {
          claimed.insert(match.id)
          doc.id=match.id
          try shelf.save(doc)
          if let label=previous[trace.path]?.manualCategory,groups.names.contains(label) {
            groups.assignments[doc.id.uuidString]=label;relabeled=true
          }
          named[match.title]?.removeAll{$0.id==match.id}
          named[doc.title,default:[]].append(doc)
          books[index]=doc
          if source?.id==match.id {source=doc}
          if let previous=match.tracking,previous.path != trace.path {reports[root.id]?.moved+=1}
          else if match.parts==doc.parts {reports[root.id]?.duplicates+=1}
          if match.parts != doc.parts {reports[root.id]?.updated+=1}
        } else {
          if let original=named[doc.title]?.first(where:{$0.parts==doc.parts && !missing.contains($0)}) {
            deferredFiles[trace.path]=ImportMemo(root:root.id,stamp:trace.contentStamp,kind:.duplicate,original:original.id,sourceStamp:original.tracking?.contentStamp)
            reports[root.id]?.duplicates+=1;continue
          }
          var category=previous[trace.path]?.manualCategory.flatMap{groups.names.contains($0) ? $0:nil} ?? root.category
          if category.isEmpty,groups.autoClassify != false,let suggested=LocalClassification.suggest(doc) {
            if !groups.names.contains(suggested){try groups.edit(nil,to:suggested)}
            category=suggested
          }
          try shelf.save(doc)
          if !category.isEmpty {groups.assignments[doc.id.uuidString]=category}
          named[doc.title,default:[]].append(doc)
          staged.append(doc)
          reports[root.id]?.added+=1
        }
      } catch is CancellationError {reports[root.id]?.stopped=true;return reports}
      catch {
        deferredFiles[trace.path]=ImportMemo(root:root.id,stamp:trace.contentStamp,kind:.failed,reason:error.localizedDescription,manualCategory:previous[trace.path]?.manualCategory)
        reports[root.id]?.failures.append((item.relative ?? item.url.lastPathComponent)+" · "+error.localizedDescription)
      }
    }
    flushBatch()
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
  init(_ root:LinkedFolder,only:Set<String>?=nil)throws {
    identity=try LinkedFolder.identifier(root.path)
    guard root.identity==nil || root.identity==identity else {
      throw Problem("同名目录已更换，请确认后重新关联。")
    }
    let batch:ImportList
    if let only {
      guard root.identity==identity else {throw Problem("请先确认原目录。")}
      let urls=only.sorted().compactMap { path -> URL? in
        guard path.hasPrefix(root.path+"/"),!root.excluded.contains(path) else{return nil}
        let url=URL(fileURLWithPath:path)
        guard url.standardizedFileURL.path==path,url.resolvingSymlinksInPath().path==path else{return nil}
        return url
      }
      batch=try ImportList.scan(urls,folders:false)
    }else{
      batch=try ImportList.scan([URL(fileURLWithPath:root.path,isDirectory:true)],folders:true)
    }
    skipped=batch.skipped;failures=batch.failures
    for item in batch.files {
      try Task.checkCancellation()
      if root.officeSync != true && Office.extensions.contains(item.url.pathExtension.lowercased()){continue}
      if root.excluded.contains(item.url.standardizedFileURL.path) {skipped+=1;continue}
      do {
        let relative=item.relative ?? root.title+String(item.url.path.dropFirst(root.path.count))
        files.append(File(root:root,url:item.url,relative:relative,trace:try FileTrace(item.url)))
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
  @State var confirmPending=false
  func canRetry(_ kind:ImportMemo.Kind)->Bool {
    let active=Set((e.categories.folders ?? []).filter{!$0.paused}.map(\.id))
    return e.deferredFiles.values.contains{$0.kind==kind && active.contains($0.root)}
  }
  var body:some View {
    VStack(alignment:.leading,spacing:15) {
      HStack {
        Label("文件夹同步",systemImage:"arrow.triangle.2.circlepath").font(.title2.bold()).foregroundStyle(accent)
        Spacer()
        if e.syncing {ProgressView().controlSize(.small)}
        Button("重试失败项"){dismiss();Task{await e.refreshFolders(retry:.failed)}}.disabled(e.syncing || !canRetry(.failed))
        if e.deferredFiles.values.contains(where:{$0.kind == .pending}) {
          Button("核对旧记录"){confirmPending=true}.disabled(e.syncing || !canRetry(.pending))
        }
        Button("立即检查"){Task{await e.refreshFolders()}}.disabled(e.syncing || (e.categories.folders ?? []).allSatisfy(\.paused))
        Button("完成"){dismiss()}
      }
      Text(e.memoCounts).font(.callout).monospacedDigit()
      if e.deferredFiles.values.contains(where:{$0.kind == .pending}) {
        Text("待核对是旧版未收录的路径。仅点击「核对旧记录」或文件变化时才会读取。").font(.caption)
      }
      Text("监听已关联目录，启动时和运行期间定时补查。改名或移动会更新路径。删除文件或移出同步范围会移除库内副本，历史引用仍保留。")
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
                if root.officeSync != true {
                  Button("同步表格与幻灯片"){
                    do{
                      var items=e.categories.folders ?? []
                      guard let i=items.firstIndex(where:{$0.id==root.id}) else{return}
                      items[i].officeSync=true;try e.storeFolders(items)
                      Task{await e.refreshFolders()}
                    }catch{self.error=error.localizedDescription}
                  }.disabled(e.syncing || root.paused).help("导入此文件夹已有及新增的 Excel 与 PPT")
                }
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
    }.padding(20).frame(width:716,height:430)
    .alert("读取旧版未收录的原文件？",isPresented:$confirmPending){
      Button("取消",role:.cancel){}
      Button("开始核对"){dismiss();Task{await e.refreshFolders(retry:.pending)}}
    } message:{Text("将读取启用目录中的待核对文件，可能耗时较长。已经收录且未修改的文件会跳过。")}
    .alert("解除此文件夹的同步？",isPresented:Binding(get:{removal != nil},set:{if !$0{removal=nil}}),presenting:removal){root in
      Button("取消",role:.cancel){}
      Button("解除同步"){do{try e.configureFolder(root.id,paused:nil)}catch{self.error=error.localizedDescription}}
    } message:{_ in Text("已导入的文件和原件均保留。")}
  }
}
