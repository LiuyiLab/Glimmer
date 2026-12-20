import Darwin
import Foundation
import SwiftUI

struct LinkedFolder: Codable, Identifiable, Equatable, Sendable {
  var id=UUID()
  var path:String
  var category:String
  var paused=false
  var excluded=Set<String>()
  var title:String { URL(fileURLWithPath:path).lastPathComponent }
}

struct FileTrace:Codable, Equatable, Sendable {
  let path:String
  let stamp:String

  init(_ url:URL) throws {
    path=url.standardizedFileURL.path
    var info=stat()
    guard lstat(path,&info)==0, (info.st_mode & S_IFMT)==S_IFREG,
          url.resolvingSymlinksInPath().standardizedFileURL.path==path else {
      throw Problem("文件不可用或路径已改变。")
    }
    stamp="\(info.st_dev):\(info.st_ino):\(info.st_size):\(info.st_mtimespec.tv_sec):\(info.st_mtimespec.tv_nsec):\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec)"
  }
}

@MainActor extension Engine {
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
    syncing=true
    defer {syncing=false}
    for folder in roots where !folder.paused {
      if Task.isCancelled {break}
      let report=await scanLinked(folder,manual:false){_ in}
      displaySync(report,folder)
    }
  }

  private func displaySync(_ report:ImportReport,_ root:LinkedFolder) {
    let time=Date().formatted(date:.omitted,time:.standard)
    let state=report.failures.isEmpty ?
      "已检查 \(time) · 新增 \(report.added) · 更新 \(report.updated)" :
      "检查异常 \(time) · "+report.failures[0]
    folderStatus[root.id]=state
    if report.added+report.updated>0 || !report.failures.isEmpty {
      lastSync=root.title+" · "+state
    }
  }

  func linkFolders(_ urls:[URL],category:String,progress:(String)->Void) async -> ImportReport {
    var report=ImportReport()
    guard !syncing,libraryError.isEmpty else {
      report.failures.append("正在同步或资料库暂不可用。");return report
    }
    syncing=true
    defer {syncing=false}
    for url in urls {
      if Task.isCancelled { report.stopped=true; break }
      do {
        let path=url.resolvingSymlinksInPath().standardizedFileURL.path
        let roots=categories.folders ?? []
        let root=roots.first{$0.path==path} ?? LinkedFolder(path:path,category:category)
        let isNew = !roots.contains{$0.id==root.id}
        let batch=await scanLinked(root,manual:true,progress:progress)
        report.added+=batch.added;report.updated+=batch.updated;report.skipped+=batch.skipped
        report.duplicates+=batch.duplicates;report.failures+=batch.failures
        if batch.stopped {report.stopped=true;break}
        if isNew && !batch.unavailable {
          try storeFolders((categories.folders ?? [])+[root])
        }
        displaySync(batch,root)
      } catch {report.failures.append(error.localizedDescription)}
    }
    return report
  }

  private func scanLinked(_ root:LinkedFolder,manual:Bool,progress:(String)->Void) async -> ImportReport {
    var report=ImportReport()
    let directory=URL(fileURLWithPath:root.path,isDirectory:true)
    do {
      progress("正在检查「"+root.title+"」及其子目录…")
      let known=Dictionary(books.compactMap { doc -> (String,FileTrace)? in
        guard let file=doc.tracking else{return nil}
        return (file.path,file)
      },uniquingKeysWith:{a,_ in a})
      let batch=try await withThrowingTaskGroup(of:ImportList.self) { group in
        group.addTask {
          let flags=try directory.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
          guard flags.isDirectory==true,flags.isSymbolicLink != true,
                directory.resolvingSymlinksInPath().standardizedFileURL.path==root.path else {
            throw Problem("目录不可用或路径已改变。")
          }
          var batch=try ImportList.scan([directory],folders:true)
          var changed=[ImportList.Entry]()
          for file in batch.files {
            try Task.checkCancellation()
            if root.excluded.contains(file.url.standardizedFileURL.path) {batch.skipped+=1;continue}
            if !manual,let prior=known[file.url.standardizedFileURL.path],prior == (try? FileTrace(file.url)) {continue}
            changed.append(file)
          }
          batch.files=changed
          return batch
        }
        return try await group.next()!
      }
      report.skipped=batch.skipped;report.failures=batch.failures
      if batch.files.isEmpty && !batch.failures.isEmpty {report.unavailable=true}
      for (i,item) in batch.files.enumerated() {
        try Task.checkCancellation()
        progress("\(i+1)/\(batch.files.count) · "+item.url.lastPathComponent)
        do {
          let prior=books.first{$0.tracking?.path==item.url.standardizedFileURL.path}
          let fresh=try await withThrowingTaskGroup(of:SourceDoc?.self) { group in
            group.addTask {
              let start=try FileTrace(item.url)
              if start==prior?.tracking {return nil}
              var doc=try SourceDoc.read(item.url)
              try Task.checkCancellation()
              guard try FileTrace(item.url)==start else {throw Problem("文件正在写入，下次再试。")}
              doc.origin=item.relative
              doc.tracking=start
              return doc
            }
            return try await group.next()!
          }
          try Task.checkCancellation()
          guard var doc=fresh else {report.duplicates+=1;continue}
          let old=prior ?? books.first{$0.tracking==nil && $0.origin==item.relative && $0.parts==doc.parts}
          if let old,let index=books.firstIndex(where:{$0.id==old.id}) {
            doc.id=old.id
            try shelf.save(doc)
            books[index]=doc
            if source?.id==old.id {source=doc}
            if old.parts==doc.parts {report.duplicates+=1} else {report.updated+=1}
          } else {
            if books.contains(where:{$0.title==doc.title && $0.parts==doc.parts}) {report.duplicates+=1;continue}
            try addBook(doc,category:root.category)
            report.added+=1
          }
        } catch is CancellationError {throw CancellationError()}
        catch {report.failures.append((item.relative ?? item.url.lastPathComponent)+" · "+error.localizedDescription)}
      }
    } catch is CancellationError {report.stopped=true}
    catch {
      report.unavailable=true
      report.failures.append("目录不可用，保留上次内容。"+error.localizedDescription)
    }
    return report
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
      Text("应用打开时每 30 秒检查新增和修改，启动时补查。原件删除或目录不可用时，已入库的内容仍会保留。")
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
                Button(root.paused ? "恢复":"暂停") {
                  do {
                    try e.configureFolder(root.id,paused:!root.paused)
                    if root.paused {Task{await e.refreshFolders()}}
                  } catch {self.error=error.localizedDescription}
                }.disabled(e.syncing)
                Button("解除"){removal=root}.disabled(e.syncing)
              }
              Text(root.path).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
              Text(root.paused ? "已暂停" : e.folderStatus[root.id] ?? "等待检查")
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
      Text("暂停或解除同步都不会删除资料。已移动的文档保留原分类，新文件进入文件夹所关联的分类。").font(.caption).foregroundStyle(.secondary)
    }.padding(20).frame(width:600,height:385)
    .alert("解除此文件夹的同步？",isPresented:Binding(get:{removal != nil},set:{if !$0{removal=nil}}),presenting:removal){root in
      Button("取消",role:.cancel){}
      Button("解除同步"){do{try e.configureFolder(root.id,paused:nil)}catch{self.error=error.localizedDescription}}
    } message:{_ in Text("已导入的文件和原件均保留。")}
  }
}
