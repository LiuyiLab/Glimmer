import SwiftUI
import UniformTypeIdentifiers

struct LibraryPanel: View {
  @ObservedObject var e: Engine
  @Environment(\.dismiss) var dismiss
  @State private var opened:Reference?
  @State private var query = ""
  @State private var pasted = ""
  @State private var selected: UUID?
  @State private var category: String?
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

  init(e:Engine) {
    self.e=e
    let initial=e.useLibrary ? e.scope : nil
    _category=State(initialValue:initial)
    _selected=State(initialValue:e.categories.filter(e.books,initial).first?.id)
    _semantic=State(initialValue:e.useSemantic)
    _hybrid=State(initialValue:e.queryMode == .smart)
  }
  var documents:[SourceDoc] { e.categories.filter(e.books,category) }
  var doc:SourceDoc? { documents.first{$0.id==selected} }
  var filter:String { query.trimmingCharacters(in:.whitespacesAndNewlines) }
  var target:String { category==nil || category=="" ? "未分类" : category! }
  var canEdit:Bool { category != nil && category != "" }
  func select(_ value:String?) {
    marked=[];nameFilter="";notice=""
    category=value
    selected=e.categories.filter(e.books,value).first?.id
    error="";report=nil
  }
  func choose(folder:Bool) {
    let panel=NSOpenPanel()
    panel.canChooseDirectories=folder
    panel.canChooseFiles = !folder
    panel.allowsMultipleSelection=true
    panel.resolvesAliases=false
    if !folder {panel.allowedContentTypes=SourceDoc.types}
    panel.message="导入到「\(target)」"+(folder ? "，包含子目录，自动同步新增、修改、移动和删除。移出同步范围会移除库内副本。":"。")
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
  func categoryRow(_ value:String?, _ title:String, _ icon:String) -> some View {
    Button {select(value)} label:{
      HStack(spacing:7) {
        Image(systemName:icon).frame(width:16)
        Text(title).lineLimit(1)
        Spacer(minLength:3)
        Text("\(e.categories.filter(e.books,value).count)").monospacedDigit().font(.caption)
      }.padding(8).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .foregroundStyle(category==value ? accent : Color.primary)
      .background(category==value ? accent.opacity(0.13) : .clear,in:RoundedRectangle(cornerRadius:8))
      .help(title)
  }
  var sidebar:some View {
    VStack(alignment:.leading,spacing:6){
      categoryRow(nil,"全部资料","square.grid.2x2")
      categoryRow("","未分类","tray")
      Divider().padding(.vertical,4)
      HStack {
        Text("我的分类").font(.caption.bold()).foregroundStyle(.secondary)
        Spacer()
        Button {renaming=false;name="";editing=true} label:{Image(systemName:"plus.circle")}.buttonStyle(.plain).help("新建分类")
      }.padding(.horizontal,6)
      ScrollView {
        VStack(spacing:3){
          ForEach(e.categories.names,id:\.self){value in categoryRow(value,value,"folder")}
          if e.categories.names.isEmpty {
            Button("新建分类"){renaming=false;name="";editing=true}.padding(.top,12)
          }
        }
      }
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
  func bookRow(_ item:SourceDoc) -> some View {
    HStack {
      if bulk {
        Toggle("选择资料",isOn:Binding(get:{marked.contains(item.id)},set:{ on in
          if on {marked.insert(item.id)} else {marked.remove(item.id)}
        })).toggleStyle(.checkbox).labelsHidden()
      }
      Button {selected=item.id;if bulk {toggle(item.id)}} label:{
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
      }.buttonStyle(.plain)
      if !bulk {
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
      }.fixedSize().controlSize(.small)
      Button("移除",systemImage:"trash"){removing=item}.labelStyle(.iconOnly).buttonStyle(.plain).help("从知识库移除")
      }
    }.padding(10).background(selected==item.id ? accent.opacity(0.1) : Color.gray.opacity(0.055),in:RoundedRectangle(cornerRadius:9))
  }
  var browser:some View {
    VStack(alignment:.leading,spacing:11){
      HStack {
        Button("导入文档",systemImage:"doc.badge.plus"){choose(folder:false)}
        Button("导入文件夹",systemImage:"folder.badge.plus"){choose(folder:true)}
        Spacer()
        Menu("自动分类"){
          Toggle("新导入的未分类资料",isOn:Binding(get:{e.categories.autoClassify != false},set:{value in
            var next=e.categories;next.autoClassify=value
            do{try e.shelf.saveCategories(next);e.categories=next}catch{self.error=error.localizedDescription}
          }))
          Button("整理与复核分类…"){
            classifying=true
            Task{reviewPlan=await e.classificationPlan();classifying=false}
          }
        }.fixedSize().disabled(bulk || classifying)
        Button(bulk ? "退出多选":"批量移除"){
          bulk.toggle();marked=[];nameFilter="";query="";notice="";report=nil;error=""
        }.disabled(documents.isEmpty && !bulk)
      }
      if !loading, !bulk,let pending=e.categories.folders?.first(where:{$0.incomplete==true}) {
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
      if bulk {batchBar} else {
      HStack {
        if category==nil{Toggle("混合检索",isOn:$hybrid).fixedSize().help("使用 Spotlight 补查已关联的文件夹")}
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
            ForEach(listed){bookRow($0)}
          }
        }.overlay {
          if bulk && listed.isEmpty {Text("当前列表没有匹配的资料").foregroundStyle(.secondary)} else if documents.isEmpty {
            ContentUnavailableView("暂无资料",systemImage:"books.vertical",description:Text("可导入 Excel、PPT、PDF、Word、TXT 和 Markdown，或粘贴长文。"))
          }
        }
        if !bulk, !loading,let doc,let p=doc.parts.first {
          VStack(alignment:.leading,spacing:6){
            Text("原文预览  ·  "+p.label).font(.caption.bold()).foregroundStyle(.secondary)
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
            ForEach(result.hits){ hit in
              VStack(alignment:.leading,spacing:6){
                HStack {
                  Button(hit.location){opened=hit}.buttonStyle(.plain).foregroundStyle(accent).fontWeight(.medium)
                  Spacer()
                  if hit.external==nil {Button("选中文档"){selected=hit.document;query=""}.controlSize(.small)} else {Text("授权文件夹").font(.caption)}
                }
                Text(hit.passage.text).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
              }.frame(maxWidth:.infinity,alignment:.leading).padding(10).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
            }
          }
        }.overlay{ if !searching && result.hits.isEmpty {Text("未找到匹配内容，请调整问题或分类。").foregroundStyle(.secondary)} }
      }
      if bulk {
        Text("当前列表 \(listed.count) 份 · 只移除库内副本，保留原文件和历史引用。").font(.caption).foregroundStyle(.secondary)
      } else {
      HStack{
        if filter.isEmpty,let doc {
          Button("仅查此文"){e.useSemantic=semantic;e.attach(doc,full:false);dismiss()}
          Button("处理全文"){e.attach(doc,full:true);dismiss()}
        }
        Spacer()
        Button(category==nil ? "全库问答":"分类问答"){
          if category==nil && hybrid {e.chooseMode(.smart);e.useSemantic=semantic} else {e.askLibrary(category,semantic:semantic)}
          if !filter.isEmpty && e.draft.isEmpty {e.draft=filter}
          dismiss()
        }.buttonStyle(.borderedProminent).disabled(documents.isEmpty && !(category==nil && hybrid && e.categories.folders?.isEmpty==false))
      }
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
        Label("个人专业知识库",systemImage:"books.vertical.fill").font(.title2.bold()).foregroundStyle(accent)
        Spacer()
        Picker("",selection:$mode) {Text("资料库").tag(0);Text("粘贴长文").tag(1)}
          .labelsHidden().pickerStyle(.segmented).frame(width:175).disabled(loading)
        Button("文件夹同步",systemImage:"arrow.triangle.2.circlepath"){manageSync=true}.disabled(loading || !e.libraryError.isEmpty)
        Button("完成"){dismiss()}.disabled(loading)
      }
      HStack(spacing:18){
        sidebar
        if mode==0 {browser} else {paste}
      }.disabled(loading || e.syncing || !e.libraryError.isEmpty)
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
    }.padding(20).frame(width:838,height:552).interactiveDismissDisabled(loading)
      .task(id:SearchKey(text:(hybrid ? "H":"L")+filter,category:category,semantic:semantic,ids:filter.isEmpty ? [] : documents.map(\.id), revisions:filter.isEmpty ? [] : documents.map{$0.tracking?.stamp})) {
        guard !filter.isEmpty else {return}
        searching=true;result=SearchResults(hits:[],semantic:false)
        do{
          try await Task.sleep(nanoseconds:300_000_000)
          let found:SearchResults
          if hybrid && category==nil {found=try await e.hybridLookup(filter,category:nil,semantic:semantic,limit:12)}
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
        ClassificationReview(plan:plan){picked in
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
  let plan:ClassificationPlan
  let apply:(Set<UUID>)throws->Void
  @Environment(\.dismiss) private var dismiss
  @State private var selected:Set<UUID>
  @State private var prior:Bool
  @State private var search=""
  @State private var category=""
  @State private var issue=""
  init(plan:ClassificationPlan,apply:@escaping(Set<UUID>)throws->Void) {
    self.plan=plan;self.apply=apply
    _selected=State(initialValue:plan.defaults)
    _prior=State(initialValue:plan.defaults.isEmpty)
  }
  var body:some View {
    let rows=plan.choices.filter{prior != $0.before.isEmpty}
    let grouped=Dictionary(grouping:rows,by:\.after)
    let visible=rows.filter{(category.isEmpty || $0.after==category) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))}
    let n=plan.defaults.count
    VStack(alignment:.leading,spacing:14) {
      Text("整理资料库").font(.title2.bold())
      Text("根据文件名和已保存的正文建议分类。只修改库内分类，原文件保持原位。").foregroundStyle(.secondary)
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
      Text(issue.isEmpty ? "两个列表合计已选 \(selected.count) 份。已有分类默认不勾选，另有 \(plan.remaining) 份依据不足，保留未分类。":issue)
        .font(.callout).foregroundStyle(issue.isEmpty ? Color.secondary:Color.orange)
      HStack {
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
