import QuickLook
import SwiftUI
import UniformTypeIdentifiers

enum LibraryEntry:String,Identifiable {
  case browse,create,organize
  var id:String {rawValue}
}

struct LibraryPanel: View {
  let entry:LibraryEntry
  @State private var creating=false
  @State private var libraryTitle=""
  @State private var started=false
  static let formats="PDF、Word（DOC / DOCX）、Excel（XLS / XLSX）、PPT / PPTX、TXT、Markdown（MD）"
  static let media="不支持音频入库或转写。图片和视频可在对话中添加，视频仅读取画面。"

  @ObservedObject var e: Engine
  @Environment(\.dismiss) var dismiss
  @State private var opened:Reference?
  @State private var previewURL:URL?
  @State private var textPreview:SourceDoc?
  @FocusState private var rowFocus:UUID?
  @State private var query = ""
  @State private var pasted = ""
  @State private var selected: UUID?
  enum Section {case all,indexed,failed,duplicates}
  @State private var section:Section = .all
  @State private var reviewQuery=""
  @State private var category: String?
  var failures:[String] {e.deferredFiles.compactMap{$0.value.kind == .failed ? $0.key:nil}}
  var duplicates:[String] {e.deferredFiles.compactMap{$0.value.kind == .duplicate ? $0.key:nil}}
  var allFiles:Bool {category==nil && section == .all && !bulk}
  @State private var semantic = true
  @State private var editing = false
  @State private var renaming = false
  @State private var deleting = false
  @State private var name = ""
  @State private var removing: SourceDoc?
  @State private var bulk = false
  @State private var reviewPlan:ClassificationPlan?
  @State private var hybrid = true
  @State private var classifying = false
  @State private var marked = Set<UUID>()
  @State private var confirmBatch = false
  @State private var nameFilter = ""
  @State private var notice = ""
  @State private var error = ""
  @State private var loading = false
  @State private var progress = ""
  @State private var report: ImportReport?
  @State private var showingReport = false
  @State private var manageSync = false
  @State private var importTask: Task<Void,Never>?
  @State private var mode = 0
  @State private var searching = false
  @State private var result = SearchResults(hits:[],semantic:false)

  init(e:Engine,entry:LibraryEntry = .browse) {
    self.entry=entry
    self.e=e
    let initial=e.useLibrary ? e.scope : nil
    _category=State(initialValue:initial)
    _selected=State(initialValue:e.categories.filter(e.availableBooks,initial).first?.id)
    _semantic=State(initialValue:e.useSemantic)
    _hybrid=State(initialValue:e.queryMode == .smart)
  }
  var documents:[SourceDoc] { e.categories.filter(e.availableBooks,category) }
  var doc:SourceDoc? { documents.first{$0.id==selected} }
  var filter:String { query.trimmingCharacters(in:.whitespacesAndNewlines) }
  var target:String { category==nil || category=="" ? "未分类" : category! }
  var canEdit:Bool { category != nil && category != "" }
  func select(_ value:String?,_ group:Section = .all) {
    section=group
    if group == .failed || group == .duplicates {query="";bulk=false;mode=0}
    marked=[];nameFilter="";notice=""
    category=value
    selected=e.categories.filter(e.availableBooks,value).first?.id
    error="";report=nil
  }
  func choose(folder:Bool) {
    let panel=NSOpenPanel()
    panel.canChooseDirectories=folder
    panel.canChooseFiles = !folder
    panel.allowsMultipleSelection=true
    panel.resolvesAliases=false
    if !folder {panel.allowedContentTypes=SourceDoc.types}
    panel.message="导入到「"+e.libraryName+"」"+(canEdit ? " · "+target:"")+"。"+(folder ? "包含子目录，自动同步新增、修改、移动和删除。":"")+"\n支持 "+Self.formats+"。"+Self.media
    guard panel.runModal() == .OK else {return}
    beginImport(panel.urls,folder:folder,into:category ?? "")
  }
  func beginImport(_ urls:[URL],folder:Bool,into destination:String) {
    guard !loading && !e.syncing else {return}
    error="";report=nil;loading=true;query="";progress="准备导入…";notice=""
    bulk=false;marked=[];nameFilter=""
    importTask=Task {
      defer { loading=false;importTask=nil }
      report=await e.importFiles(urls,folders:folder,category:destination) { progress=$0 }
      selected=documents.first?.id
    }
  }
  func categoryRow(_ value:String?, _ title:String, _ icon:String,_ group:Section = .all,_ count:Int?=nil) -> some View {
    let active=category==value && section==group
    return Button {reviewQuery="";select(value,group)} label:{
      HStack(spacing:7) {
        Image(systemName:icon).frame(width:16)
        Text(title).lineLimit(1)
        Spacer(minLength:3)
        Text("\(count ?? e.categories.filter(e.availableBooks,value).count)").monospacedDigit().font(.caption)
      }.padding(.horizontal,7).padding(.vertical,5).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .foregroundStyle(active ? accent : Color.primary)
      .background(active ? accent.opacity(0.13) : .clear,in:RoundedRectangle(cornerRadius:8))
      .help(title)
  }
  var sidebar:some View {
    let available=e.availableBooks
    let counts=available.reduce(into:[String:Int]()){$0[e.categories.name($1),default:0]+=1}
    return VStack(alignment:.leading,spacing:6){
      Button("新建知识库",systemImage:"plus"){libraryTitle="";creating=true}
        .frame(maxWidth:.infinity).disabled(!canSwitch)
      Divider().padding(.vertical,3)
      categoryRow(nil,"全部资料","square.grid.2x2",.all,available.count+failures.count)
      categoryRow(nil,"已建立索引","checkmark.circle",.indexed,available.count)
      categoryRow("","未分类","tray",.all,counts[""] ?? 0)
      categoryRow(nil,"无法读取","exclamationmark.triangle",.failed,failures.count)
      categoryRow(nil,"重复文件","doc.on.doc",.duplicates,duplicates.count)
      Divider().padding(.vertical,4)
      HStack {
        Text("我的分类").font(.caption.bold()).foregroundStyle(.secondary)
        Spacer()
        Button {renaming=false;name="";editing=true} label:{Image(systemName:"plus.circle")}.buttonStyle(.plain).help("新建分类")
      }.padding(.horizontal,6)
      ScrollView {
        VStack(spacing:3){
          ForEach(e.categories.names,id:\.self){value in categoryRow(value,value,"folder",.all,counts[value] ?? 0)}
          if e.categories.names.isEmpty {
            Button("新建分类"){renaming=false;name="";editing=true}.padding(.top,12)
          }
        }
      }
      Toggle("导入时自动分类",isOn:Binding(get:{e.categories.autoClassify != false},set:{value in
        var next=e.categories;next.autoClassify=value
        do{try e.shelf.saveCategories(next);e.categories=next}catch{self.error=error.localizedDescription}
      })).toggleStyle(.switch).controlSize(.small).help("只对未指定分类的新导入文件生效")
      HStack {
        Button("重命名"){renaming=true;name=category ?? "";editing=true}
        Button("删除分类"){deleting=true}
      }.controlSize(.small).disabled(!canEdit)
    }.frame(width:157).padding(12).background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:12))
  }
  var listed:[SourceDoc] {
    guard bulk && !nameFilter.isEmpty else {return documents}
    return documents.filter { ($0.origin ?? $0.title).localizedCaseInsensitiveContains(nameFilter) }
  }
  func toggle(_ id:UUID) {
    if !marked.insert(id).inserted {marked.remove(id)}
  }
  var batchBar:some View {
    HStack(spacing:8) {
      TextField("按文件名或路径筛选",text:$nameFilter).textFieldStyle(.roundedBorder)
        .onChange(of:nameFilter){marked=[]}
      Button("全选当前列表"){marked=Set(listed.map(\.id))}
      Button("取消全选"){marked=[]}.disabled(marked.isEmpty)
      Button("移除所选（\(marked.count)）",role:.destructive){confirmBatch=true}
        .disabled(marked.isEmpty)
    }.controlSize(.small)
  }
  enum FileAction { case preview,open,locate }
  func access(_ trace:FileTrace?,_ action:FileAction) {
    guard let trace else{return}
    do{
      let url=try LibraryFile.resolve(trace)
      error=""
      switch action {
      case .preview: previewURL=url
      case .open: if !NSWorkspace.shared.open(url){throw Problem("无法打开此文件。")}
      case .locate: NSWorkspace.shared.activateFileViewerSelecting([url])
      }
    }catch{self.error=error.localizedDescription}
  }
  func preview(_ book:SourceDoc){
    if let trace=book.tracking ?? book.original {access(trace,.preview)}
    else{textPreview=book}
  }
  @ViewBuilder func fileButtons(_ trace:FileTrace?) -> some View {
    if let trace {
      Button("打开原件",systemImage:"arrow.up.forward.square"){access(trace,.open)}
        .labelStyle(.iconOnly).help("用默认应用打开原件")
      Button("所在文件夹",systemImage:"folder"){access(trace,.locate)}
        .labelStyle(.iconOnly).help("在访达中选中原件")
    }
  }
  var waiting:[FileTrace]{
    guard category==nil,!bulk else{return []}
    let paths=e.queuedFiles.dropFirst(e.queueOffset)
    if filter.isEmpty {return Array(paths.prefix(4))}
    return Array(paths.lazy.filter{$0.path.localizedCaseInsensitiveContains(filter)}.prefix(20))
  }
  var queueView:some View {
    ForEach(waiting,id:\.path){trace in
      HStack{
        Image(systemName:"clock").foregroundStyle(.secondary)
        Text(URL(fileURLWithPath:trace.path).lastPathComponent).lineLimit(1).truncationMode(.middle)
        Spacer()
        Text("待解析").font(.caption).foregroundStyle(.secondary)
        Button("预览"){access(trace,.preview)}
        fileButtons(trace)
      }.controlSize(.small).padding(.horizontal,8)
    }
  }
  func bookRow(_ item:SourceDoc) -> some View {
    HStack {
      if bulk {
        Toggle("选择资料",isOn:Binding(get:{marked.contains(item.id)},set:{ on in
          if on {marked.insert(item.id)} else {marked.remove(item.id)}
        })).toggleStyle(.checkbox).labelsHidden()
      }
      HStack(spacing:10){
          Image(systemName:"doc.text").font(.title2).foregroundStyle(accent)
          VStack(alignment:.leading,spacing:4){
            Text(item.origin ?? item.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
            let group=e.categories.name(item)
            Text("\(group.isEmpty ? "未分类":group)  ·  \(item.count) 字  ·  \(item.parts.count) 段")
              .font(.caption).foregroundStyle(.secondary).lineLimit(1)
          }
          Spacer()
        }.contentShape(Rectangle())
        .accessibilityAddTraits(.isButton)
        .focusable().focusEffectDisabled().focused($rowFocus,equals:item.id)
        .onKeyPress(.space){if bulk {toggle(item.id)}else{preview(item)};return .handled}
        .onKeyPress(.return){guard !bulk else{return .ignored};access(item.tracking ?? item.original,.open);return .handled}
        .onTapGesture(count:2){if !bulk{access(item.tracking ?? item.original,.open)}}
        .onTapGesture{selected=item.id;rowFocus=item.id;if bulk {toggle(item.id)}}
      if !bulk {
      fileButtons(item.tracking ?? item.original)
      Menu("移动到"){
        if let suggestion=LocalClassification.suggest(item),suggestion != e.categories.name(item) {
          Button("建议 · "+suggestion){
            do{
              if !e.categories.names.contains(suggestion){try e.editCategory(nil,to:suggestion)}
              try e.move(item,to:suggestion)
              if !documents.contains(where:{$0.id==selected}){selected=documents.first?.id}
            }catch{self.error=error.localizedDescription}
          }
          Divider()
        }
        ForEach([""]+e.categories.names,id:\.self){value in
          Button(value.isEmpty ? "未分类":value){
            do {
              try e.move(item,to:value)
              if !documents.contains(where:{$0.id==selected}) {selected=documents.first?.id}
            } catch {self.error=error.localizedDescription}
          }.disabled(e.categories.name(item)==value)
        }
      }.fixedSize().controlSize(.small).disabled(e.syncing || loading)
      Button("移除",systemImage:"trash"){removing=item}.labelStyle(.iconOnly).buttonStyle(.plain).help("从知识库移除").disabled(e.syncing || loading)
      }
    }.padding(10).background(selected==item.id ? accent.opacity(0.1) : Color.gray.opacity(0.055),in:RoundedRectangle(cornerRadius:9))
  }
  @ViewBuilder var failedLink:some View {
    let matches=failures.filter{filter.isEmpty || $0.localizedCaseInsensitiveContains(filter)}
    if !matches.isEmpty {
      Button {reviewQuery=filter;select(nil,.failed)} label:{
        Label("另有 \(matches.count) 份无法读取 · 查看文件和原因",systemImage:"exclamationmark.triangle")
      }.controlSize(.small)
    }
  }
  func handleMemo(_ path:String,_ action:FileAction){
    do{access(try e.reviewTrace(path),action)}catch{self.error=error.localizedDescription}
  }
  var browser:some View {
    VStack(alignment:.leading,spacing:11){
      HStack {
        Button("导入文档",systemImage:"doc.badge.plus"){choose(folder:false)}
        Button("导入文件夹",systemImage:"folder.badge.plus"){choose(folder:true)}
        Spacer()
        Button(classifying ? "分析中…":"自动分类",systemImage:"wand.and.stars"){review()}
          .buttonStyle(.borderedProminent).disabled(bulk || classifying || e.books.isEmpty)
          .help("预览当前知识库的分类建议，确认后生效")
        Button(bulk ? "退出多选":"批量移除"){
          bulk.toggle();marked=[];nameFilter="";query="";notice="";report=nil;error=""
        }.disabled(documents.isEmpty && !bulk)
      }
      .disabled(e.syncing || loading)
      if !bulk {
        VStack(alignment:.leading,spacing:5){
          Text("支持 "+Self.formats).fixedSize(horizontal:false,vertical:true)
          Text(Self.media).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.font(.caption)
      }
      if !loading,!e.syncing, !bulk,let pending=e.categories.folders?.first(where:{$0.incomplete==true}) {
        HStack {
          Image(systemName:"pause.circle.fill").foregroundStyle(accent)
          Text("导入已暂停 · "+pending.title).lineLimit(1).truncationMode(.middle).help(pending.path)
          Spacer()
          Button("继续导入"){
            select(pending.category.isEmpty ? nil:pending.category)
            beginImport([URL(fileURLWithPath:pending.path,isDirectory:true)],folder:true,into:pending.category)
          }.buttonStyle(.borderedProminent).controlSize(.small).help("核对原目录，只处理新增或有变化的文件，完成后恢复同步。")
        }
      }
      if bulk {batchBar.disabled(e.syncing)} else {
      HStack {
        if allFiles{Toggle("混合检索",isOn:$hybrid).fixedSize().help("使用 Spotlight 补查已关联的文件夹")}
        TextField("输入问题、关键词或编号",text:$query).textFieldStyle(.roundedBorder)
        if !query.isEmpty {Button("清空"){query=""}.controlSize(.small)}
        Picker("",selection:$semantic) {
          Text("语义检索").tag(true)
          Text("关键词").tag(false)
        }.labelsHidden().pickerStyle(.segmented).frame(width:160)
      }
      }
      if filter.isEmpty {
        ScrollView {
          LazyVStack(alignment:.leading,spacing:6) {
            if allFiles {failedLink}
            if section != .indexed {queueView}
            ForEach(listed){bookRow($0)}
          }
        }.overlay {
          if bulk && listed.isEmpty {Text("当前列表没有匹配的资料").foregroundStyle(.secondary)} else if documents.isEmpty && waiting.isEmpty && !(allFiles && !failures.isEmpty) {
            VStack(spacing:8){
              Image(systemName:"books.vertical").font(.largeTitle).foregroundStyle(accent)
              Text(category == nil ? "从上方导入文档或文件夹":"这个分类还没有资料").font(.headline)
              Text("仅在当前知识库内检索和同步。").font(.callout).foregroundStyle(.secondary)
            }
          }
        }
        if !bulk, !loading,let doc,let p=doc.parts.first {
          VStack(alignment:.leading,spacing:6){
            Text("单击选中 · 空格预览 · 双击打开原件     "+p.label).font(.caption.bold()).foregroundStyle(.secondary)
            Text(p.text).lineLimit(3).textSelection(.enabled)
          }.frame(maxWidth:.infinity,alignment:.leading).padding(10).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
        }
      } else {
        HStack {
          Text(searching ? "正在检索…" : "匹配 \(result.hits.count) 段 · 最多显示 12 段").font(.caption).foregroundStyle(.secondary)
          if !searching && semantic && !result.semantic {Text("本次使用关键词").font(.caption).foregroundStyle(.orange)}
        }
        ScrollView {
          LazyVStack(alignment:.leading,spacing:8){
            if allFiles {failedLink}
            if section != .indexed {queueView}
            ForEach(result.hits){ hit in
              VStack(alignment:.leading,spacing:6){
                HStack {
                  Button(hit.location){opened=hit}.buttonStyle(.plain).foregroundStyle(accent).fontWeight(.medium)
                  Spacer()
                  if let source=e.sourceFor(hit){
                    Button("预览"){preview(source)}.controlSize(.small)
                    fileButtons(source.tracking ?? source.original)
                  }
                  if hit.external==nil {Button("选中文档"){selected=hit.document;query=""}.controlSize(.small)} else {Text("授权文件夹").font(.caption)}
                }
                Text(hit.passage.text).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
              }.frame(maxWidth:.infinity,alignment:.leading).padding(10).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
            }
          }
        }.overlay{ if !searching && result.hits.isEmpty && waiting.isEmpty {Text("未找到匹配内容，请调整问题或分类。").foregroundStyle(.secondary)} }
      }
      if bulk {
        Text("当前列表 \(listed.count) 份 · 只移除库内副本，保留原文件和历史引用。").font(.caption).foregroundStyle(.secondary)
      } else {
      HStack{
        if filter.isEmpty,let doc {
          Button("空格预览",systemImage:"eye"){preview(doc)}
          Button("仅查此文"){e.useSemantic=semantic;e.attach(doc,full:false);dismiss()}
          Button("处理全文"){e.attach(doc,full:true);dismiss()}
        }
        Spacer()
        Button(category==nil ? "全库问答":"分类问答"){
          if allFiles && hybrid {e.chooseMode(.smart);e.useSemantic=semantic} else {e.askLibrary(category,semantic:semantic)}
          if !filter.isEmpty && e.draft.isEmpty {e.draft=filter}
          dismiss()
        }.buttonStyle(.borderedProminent).disabled(documents.isEmpty && !(allFiles && hybrid && e.categories.folders?.isEmpty==false))
      }.disabled(loading || e.syncing)
    }
    }
  }

  var paste:some View {
    VStack {
      TextEditor(text:$pasted).font(.body).padding(8).background(.background,in:RoundedRectangle(cornerRadius:10))
      HStack {
        Text("\(pasted.count) 字").foregroundStyle(.secondary)
        Spacer()
        Button("保存到「\(target)」"){
          do {
            let b=try SourceDoc(String(pasted.prefix(24)),[("",pasted)])
            try e.addBook(b,category:category ?? "")
            selected=b.id;mode=0;pasted="";query="";error=""
          } catch {self.error=error.localizedDescription}
        }.lineLimit(1)
        Button("本次处理全文"){
          do {e.attach(try SourceDoc("粘贴长文",[("",pasted)]),full:true);dismiss()}
          catch {self.error=error.localizedDescription}
        }.buttonStyle(.borderedProminent)
      }
    }
  }
  var canSwitch:Bool { !loading && !classifying && !bulk && !e.syncing && !e.changingLibrary && pasted.isEmpty }
  func review(){
    guard !classifying else{return}
    classifying=true
    Task {reviewPlan=await e.classificationPlan();classifying=false}
  }
  func changeLibrary(_ id:UUID?=nil,name:String?=nil) {
    Task{
      do{
        try await e.openLibrary(id,creating:name)
        query="";result=SearchResults(hits:[],semantic:false);searching=false
        mode=0;select(nil);semantic=true;hybrid=true
        notice="当前知识库 · "+e.libraryName+"　切换后已开启新对话，可在历史中查看之前的对话。"
      }catch{self.error=error.localizedDescription}
    }
  }
  var libraryPicker:some View {
    Menu {
      ForEach(e.libraries.items){item in
        Button{changeLibrary(item.id)}label:{
          if item.id==e.libraries.selected {Label(item.name,systemImage:"checkmark")} else {Text(item.name)}
        }
      }
      Divider()
      Button("新建知识库…"){libraryTitle="";creating=true}
    } label:{
      Label(e.libraryName,systemImage:"books.vertical.fill").font(.headline).foregroundStyle(accent).lineLimit(1)
    }.frame(width:224).help("切换知识库 · "+e.libraryName).disabled(!canSwitch)
  }
  struct SearchKey: Equatable {
    let text:String
    let category:String?
    let semantic:Bool
    let ids:[UUID]
    let revisions:[String?]
  }
  var body:some View {
    VStack(alignment:.leading,spacing:15) {
      HStack{
        libraryPicker
        if e.changingLibrary {ProgressView().controlSize(.small)}
        Spacer()
        Picker("",selection:$mode) {Text("资料库").tag(0);Text("粘贴长文").tag(1)}
          .labelsHidden().pickerStyle(.segmented).frame(width:175).disabled(loading)
        Button("文件夹同步",systemImage:"arrow.triangle.2.circlepath"){manageSync=true}.disabled(loading || !e.libraryError.isEmpty)
        Button("完成"){dismiss()}.disabled(loading || classifying)
      }
      HStack(spacing:18){
        sidebar.disabled(loading || e.syncing)
        if mode != 0 {paste.disabled(loading || e.syncing)}
        else if section == .failed || section == .duplicates {
          ImportReview(e:e,failed:section == .failed,paths:section == .failed ? failures:duplicates,
                       access:handleMemo,error:$error,query:$reviewQuery).id(section)
        } else {browser}
      }.disabled(!e.libraryError.isEmpty)
      if loading || e.syncing {
        HStack {
          ProgressView().controlSize(.small)
          let value=e.readProgress.isEmpty ? (loading ? progress:e.syncSummary):e.readProgress
          Text(value).lineLimit(1).truncationMode(.middle).help(value).monospacedDigit()
          Spacer()
          if !e.readProgress.isEmpty {Button("跳过此文件"){e.currentRead?.cancel()}}
          if loading {Button("停止并保留进度"){importTask?.cancel()}}
          else {Button("停止本次同步"){e.stopRefresh=true;e.currentRead?.cancel()}}
        }
      } else if !e.libraryError.isEmpty || !error.isEmpty {
        Text(e.libraryError.isEmpty ? error:e.libraryError).foregroundStyle(.orange).lineLimit(2)
      } else if !notice.isEmpty {Text(notice).foregroundStyle(.secondary)
      } else if let report {
        HStack{
          Text(report.summary)
          if !report.failures.isEmpty {Button("查看失败详情"){showingReport=true}}
        }
      } else {
        Text(e.memoCounts+(e.syncSummary.hasSuffix("剩余 0") ? " · 剩余 0":"")).help(e.lastSync).lineLimit(1)
          .font(.caption).foregroundStyle(.secondary)
      }
    }.padding(20).frame(width:850,height:596).disabled(e.changingLibrary)
      .interactiveDismissDisabled(loading || e.changingLibrary)
      .quickLookPreview($previewURL)
      .sheet(item:$textPreview){item in
        VStack(alignment:.leading){
          Text(item.title).font(.headline)
          ScrollView{Text(item.parts.map(\.text).joined(separator:"\n")).textSelection(.enabled)}
          Button("关闭"){textPreview=nil}.keyboardShortcut(.cancelAction)
        }.padding().frame(width:620,height:480)
      }
      .onAppear{
        guard !started else{return}
        started=true
        if entry == .create {creating=true}
        if entry == .organize {review()}
      }
      .alert("新建知识库",isPresented:$creating){
        TextField("例如 医学文献、教学资料",text:$libraryTitle)
        Button("取消",role:.cancel){}
        Button("创建并切换"){changeLibrary(name:libraryTitle)}
          .disabled(libraryTitle.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
      }message:{Text("新库有独立的资料、分类和同步文件夹。切换后开启新对话，原库和历史记录保留。")}
      .task(id:SearchKey(text:(hybrid && allFiles ? "H":"L")+filter,category:category,semantic:semantic,ids:filter.isEmpty ? [] : documents.map(\.id), revisions:filter.isEmpty ? [] : documents.map{$0.tracking?.stamp})) {
        guard !filter.isEmpty else {return}
        searching=true;result=SearchResults(hits:[],semantic:false)
        do{
          try await Task.sleep(nanoseconds:300_000_000)
          let found:SearchResults
          if hybrid && allFiles && !e.syncing {found=try await e.hybridLookup(filter,category:nil,semantic:semantic,limit:12)}
          else{found=try await e.lookup(filter,category:category,semantic:semantic,limit:12)}
          try Task.checkCancellation()
          result=found;searching=false
        } catch {if !Task.isCancelled {searching=false;self.error=error.localizedDescription}}
      }
      .sheet(item:$opened){ref in OriginalSheet(ref:ref,doc:e.sourceFor(ref)).tint(accent)}
      .sheet(isPresented:$manageSync){ FolderManager(e:e).tint(accent) }
      .sheet(isPresented:$showingReport){
        VStack(alignment:.leading) {
          Text("未导入的文件").font(.headline)
          ScrollView { Text(report?.failures.joined(separator:"\n") ?? "").textSelection(.enabled) }
          Button("完成"){showingReport=false}
        }.padding().frame(width:500,height:300)
      }
      .sheet(item:$reviewPlan){plan in
        ClassificationReview(plan:plan,library:e.libraryName){picked in
          let n=try e.applyClassification(plan,selected:picked)
          select(nil);notice="已在本机更新 "+String(n)+" 份资料的分类。"
        }.tint(accent)
      }
      .alert(renaming ? "重命名分类":"新建分类",isPresented:$editing){
        TextField("分类名称",text:$name)
        Button("取消",role:.cancel){}
        Button("保存"){
          let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
          do{try e.editCategory(renaming ? category:nil,to:clean);select(clean)}
          catch {self.error=error.localizedDescription}
        }
      }
      .alert("删除分类？",isPresented:$deleting){
        Button("取消",role:.cancel){}
        Button("删除分类",role:.destructive){
          do{try e.editCategory(category,to:nil);select("")}
          catch {self.error=error.localizedDescription}
        }
      } message:{Text("分类中的资料将移回「未分类」，文件和历史问答均会保留。")}
      .onChange(of:e.books.map(\.id)){_,ids in
        if !marked.isEmpty {marked.formIntersection(ids)}
      }
      .alert("从知识库移除选中的 \(marked.count) 份资料？",isPresented:$confirmBatch){
        Button("取消",role:.cancel){}
        Button("移除所选",role:.destructive){
          do {
            let count=marked.count
            try e.removeBooks(marked)
            marked=[];bulk=false;nameFilter="";selected=documents.first?.id
            error="";notice="已移除 \(count) 份库内副本，原文件和历史引用已保留。"
          } catch {self.error=error.localizedDescription}
        }
      } message:{Text("只会移除选中的库内副本。原文件和历史引用保留，已关联文件夹中的这些路径将不再自动导入。")}
      .alert("从知识库移除此文档？",isPresented:Binding(get:{removing != nil},set:{if !$0{removing=nil}}),presenting:removing){item in
        Button("取消",role:.cancel){}
        Button("移除",role:.destructive){
          do{try e.removeBook(item);selected=documents.first?.id}
          catch {self.error=error.localizedDescription}
        }
      } message:{_ in Text("原文件和历史引用保留。从同步目录移除的资料会停止自动导入。")}
  }
}
struct EvidenceList: View {
  let refs:[Reference]
  let answer:String
  let open:(Reference)->Void
  @ViewBuilder func row(_ ref:Reference) -> some View {
    DisclosureGroup {
      ScrollView {
        Text(ref.passage.text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
          .fixedSize(horizontal:false,vertical:true).padding(6)
      }.frame(maxHeight:165)
    } label: {
      Button{open(ref)} label:{
        HStack(spacing:5) {
          Text(ref.location).fixedSize(horizontal:false,vertical:true)
          Image(systemName:"arrow.up.right.square").imageScale(.small)
        }
      }.buttonStyle(.plain).font(.callout).foregroundStyle(accent).help("打开原文件并定位引用")
    }
  }
  var body:some View {
    let cited=refs.filter{answer.contains("[\($0.id)]")}
    let extra=refs.filter{!answer.contains("[\($0.id)]")}
    VStack(alignment:.leading,spacing:7) {
      Text(cited.isEmpty ? "检索原文 · 回答未标注对应段落" : "原文出处 · 引用 \(cited.count) 段 · 点出处打开原件，点箭头看摘录")
        .font(.caption).foregroundStyle(.secondary)
      ForEach(cited.prefix(6)){row($0)}
      if cited.count>6 {
        DisclosureGroup("其余 \(cited.count-6) 条引用"){ForEach(cited.dropFirst(6)){row($0)}}
      }
      if !extra.isEmpty {
        DisclosureGroup("备查原文（\(extra.count) 段）"){ForEach(extra){row($0)}}.font(.callout)
      }
    }.padding(10).background(accent.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
  }
}

struct ClassificationReview:View {
  let library:String
  let plan:ClassificationPlan
  let apply:(Set<UUID>)throws->Void
  @Environment(\.dismiss) private var dismiss
  @State private var selected:Set<UUID>
  @State private var prior:Bool
  @State private var search=""
  @State private var category=""
  @State private var issue=""
  init(plan:ClassificationPlan,library:String,apply:@escaping(Set<UUID>)throws->Void) {
    self.plan=plan;self.library=library;self.apply=apply
    _selected=State(initialValue:plan.defaults)
    _prior=State(initialValue:!plan.choices.contains{$0.before.isEmpty})
  }
  var body:some View {
    let rows=plan.choices.filter{prior != $0.before.isEmpty}
    let grouped=Dictionary(grouping:rows,by:\.after)
    let visible=rows.filter{(category.isEmpty || $0.after==category) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))}
    let n=plan.choices.filter{$0.before.isEmpty}.count
    VStack(alignment:.leading,spacing:14) {
      Text("自动分类 · "+library).font(.title2.bold()).lineLimit(1)
      Text("本机模型参考文件夹、文件名、正文摘要和已有分类。只更新库内标签，原文件保持原位。").foregroundStyle(.secondary)
      Picker("范围",selection:$prior) {
        Text("未分类建议  \(n)").tag(false)
        Text("复核已有分类  \(plan.choices.count-n)").tag(true)
      }.labelsHidden().pickerStyle(.segmented).onChange(of:prior){_,_ in category="";search=""}
      HStack{
        TextField("筛选文件名或路径",text:$search).textFieldStyle(.roundedBorder)
        Picker("",selection:$category){
          Text("全部建议").tag("")
          ForEach(grouped.keys.sorted(),id:\.self){key in Text("\(key) · \(grouped[key]!.count)").tag(key)}
        }.labelsHidden().frame(width:190)
        Button("选中当前列表"){selected.formUnion(visible.map(\.id))}.disabled(visible.isEmpty)
        Button("取消本列表"){selected.subtract(visible.map(\.id))}.disabled(visible.isEmpty)
      }
      ScrollView {
        LazyVStack(spacing:5){
          ForEach(visible){item in
            HStack {
              Toggle("",isOn:Binding(get:{selected.contains(item.id)},set:{on in
                if on{selected.insert(item.id)}else{selected.remove(item.id)}
              })).labelsHidden().toggleStyle(.checkbox)
              VStack(alignment:.leading,spacing:4){
                Text(item.title).lineLimit(1).truncationMode(.middle).help(item.title)
                Text((item.before.isEmpty ? "未分类":item.before)+" → "+item.after).fontWeight(.medium).foregroundStyle(accent)
              }
              Spacer()
              Text(item.reason).foregroundStyle(.secondary).font(.caption).lineLimit(1)
            }.padding(10).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
          }
        }
      }.overlay{if visible.isEmpty{Text("当前没有匹配的建议").foregroundStyle(.secondary)}}
      Text(issue.isEmpty ? "两个列表合计已选 \(selected.count) 份。已有分类和目录归组默认不勾选，另有 \(plan.remaining) 份依据不足，保留未分类。":issue)
        .font(.callout).foregroundStyle(issue.isEmpty ? Color.secondary:Color.orange)
      HStack {
        if !plan.folders.isEmpty {
          Button("选中目录归组（\(plan.folders.count)）"){selected.formUnion(plan.folders);prior=false;category="";search=""}
            .help("将其余有来源的资料按导入目录下的第一层文件夹归组。不会移动文件。")
        }
        Button("全部取消选择"){selected.removeAll()}
        Spacer()
        Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
        Button("应用 \(selected.count) 项分类"){
          do{try apply(selected);dismiss()}catch{issue=error.localizedDescription}
        }.buttonStyle(.borderedProminent).disabled(selected.isEmpty)
      }
    }.padding(22).frame(width:744,height:512)
  }
}

private struct ImportReview:View {
  @ObservedObject var e:Engine
  let failed:Bool
  let paths:[String]
  let access:(String,LibraryPanel.FileAction)->Void
  @Binding var error:String
  @Binding var query:String
  @State private var selection=Set<String>()
  @State private var result=""
  @State private var confirm=false
  @FocusState private var focused:Bool
  var visible:[String] {
    paths.filter{query.isEmpty || $0.localizedCaseInsensitiveContains(query) ||
      (e.deferredFiles[$0]?.reason ?? "").localizedCaseInsensitiveContains(query) ||
      (e.deferredFiles[$0]?.manualCategory ?? "").localizedCaseInsensitiveContains(query)}.sorted()
  }
  func retry(_ chosen:Set<String>) {
    let active=Set((e.categories.folders ?? []).filter{!$0.paused && $0.incomplete != true}.map(\.id))
    let targets=chosen.filter{path in
      guard let m=e.deferredFiles[path] else{return false}
      return m.kind == .failed && active.contains(m.root)
    }
    guard !targets.isEmpty else{error="请先在文件夹同步中恢复对应目录。";return}
    result="";error=""
    Task {
      await e.refreshFolders(only:targets)
      let indexed=Set(e.availableBooks.compactMap{$0.tracking?.path}).intersection(targets).count
      let duplicate=targets.filter{e.deferredFiles[$0]?.kind == .duplicate}.count
      selection=chosen.intersection(paths).filter{e.deferredFiles[$0]?.kind == .failed}
      result="已收录 \(indexed) · 重复 \(duplicate) · 仍未收录 \(chosen.count-indexed-duplicate)"
    }
  }
  func failureLine(_ memo:ImportMemo)->some View {
    let reason:String=memo.reason ?? "读取未完成"
    let message:String
    if let name=memo.manualCategory {message="「\(name)」 \(reason)"}
    else {message=reason}
    return Text(verbatim:message).lineLimit(2).help(reason)
  }
  func rowText(_ path:String,_ memo:ImportMemo)->some View {
    let title=URL(fileURLWithPath:path).lastPathComponent
    return VStack(alignment:.leading,spacing:3){
      Text(verbatim:title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
      if failed {failureLine(memo)}
      Text(verbatim:path).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(path)
    }.font(.callout).padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading)
  }
  @ViewBuilder func row(_ path:String)->some View {
    if let memo=e.deferredFiles[path] {
      rowText(path,memo).contentShape(Rectangle()).contextMenu {
        Button("预览"){access(path,.preview)}
        Button("打开原件"){access(path,.open)}
        Button("所在文件夹"){access(path,.locate)}
      }
    }
  }
  var body:some View {
    let list=visible
    let chosen=selection.intersection(list)
    let one=chosen.count==1 ? chosen.first:nil
    VStack(alignment:.leading,spacing:10){
      Text(failed ? "无法读取":"重复文件").font(.headline)
      Text(failed ? "正文读取成功后才进入索引和问答。修复原件后会随文件夹同步重试，已指定的分类会保留。":"这里只列出重复副本，不重复索引。打开和定位操作针对所选副本。")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      HStack {
        TextField(failed ? "搜索文件名、路径、原因或分类":"搜索文件名或路径",text:$query).textFieldStyle(.roundedBorder)
        Text("\(list.count) 份 · 已选 \(chosen.count)").font(.caption)
        if failed {Button("全选列表"){selection=Set(list)}.disabled(list.isEmpty)}
      }
      List(list,id:\.self,selection:$selection){path in row(path).tag(path)}
        .focused($focused).onKeyPress(.space){
          guard focused,let one else{return .ignored}
          access(one,.preview);return .handled
        }.onKeyPress(.return){
          guard focused,let one else{return .ignored}
          access(one,.open);return .handled
        }.overlay{if list.isEmpty {Text("此列表暂无文件").foregroundStyle(.secondary)}}
      if let one,let m=e.deferredFiles[one] {
        if failed {Text(m.reason ?? "读取未完成").lineLimit(3).textSelection(.enabled)}
        else if let original=e.books.first(where:{$0.id==m.original}) {
          Text("已收录原件 · "+(original.tracking?.path ?? original.title)).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
        }
      }
      HStack {
        Group {
          Button("空格预览"){if let one {access(one,.preview)}}
          Button("打开原件"){if let one {access(one,.open)}}
          Button("所在文件夹"){if let one {access(one,.locate)}}
        }.disabled(one==nil)
        Spacer()
        if failed {
          Menu("指定分类"){
            Button("取消指定"){if let one {label(one,nil)}}
            ForEach(e.categories.names,id:\.self){name in Button(name){if let one {label(one,name)}}}
          }.fixedSize().disabled(one==nil || e.syncing)
          Button(chosen.count>1 ? "批量重新识别":"重新识别"){
            if chosen.count>1 {confirm=true}else{retry(chosen)}
          }.buttonStyle(.borderedProminent).disabled(chosen.isEmpty || e.syncing)
        }
      }.controlSize(.small)
      if !result.isEmpty {Text(result).font(.caption).foregroundStyle(.secondary)}
    }.alert("重新识别选中的 \(chosen.count) 份文件？",isPresented:$confirm){
      Button("取消",role:.cancel){}
      Button("重新识别"){retry(chosen)}
    }message:{Text("只读取已启用目录中的所选文件，不会修改原件。")}
  }
  func label(_ path:String,_ name:String?){
    do{try e.labelFailure(path,as:name);error="";result=name.map{"已指定 · "+$0} ?? "已取消指定"}
    catch{self.error=error.localizedDescription}
  }
}
