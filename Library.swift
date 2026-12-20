import SwiftUI
import UniformTypeIdentifiers

struct LibraryPanel: View {
  @ObservedObject var e: Engine
  @Environment(\.dismiss) var dismiss
  @State private var query = ""
  @State private var pasted = ""
  @State private var doc: SourceDoc?
  @State private var removing: SourceDoc?
  @State private var error = ""
  @State private var loading = false
  @State private var importTask: Task<Void, Never>?
  @State private var mode = 0
  init(e: Engine) {
    self.e = e
    _doc = State(initialValue: e.books.first)
  }
  var results: [Match] { Match.search(e.books, query, limit: 12) }
  func choose() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = SourceDoc.types
    panel.allowsMultipleSelection = true
    guard panel.runModal() == .OK else { return }
    let urls = panel.urls
    loading = true
    error = ""
    importTask = Task {
      defer { loading = false }
      for url in urls {
        do {
          let item = try await withThrowingTaskGroup(of: SourceDoc.self) { group in
            group.addTask { try SourceDoc.read(url) }
            return try await group.next()!
          }
          try Task.checkCancellation()
          try e.addBook(item)
          doc = item
          query = ""
        } catch {
          if !Task.isCancelled {
            self.error = url.lastPathComponent + " · " + error.localizedDescription
          }
          return
        }
      }
    }
  }
  func bookRow(_ item: SourceDoc) -> some View {
    let bg: Color = doc?.id == item.id ? accent.opacity(0.13) : Color.gray.opacity(0.06)
    return HStack {
      Button(action: { self.doc = item }) {
        VStack(alignment: .leading, spacing: 5) {
          Text(item.title).fontWeight(.semibold)
          Text("\(item.count) 字 · \(item.parts.count) 段").font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.buttonStyle(.plain)
      Button("移除", systemImage: "trash") { removing = item }.labelStyle(.iconOnly)
    }.padding(10).background(bg, in: RoundedRectangle(cornerRadius: 9))
  }
  @ViewBuilder var listing: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 8) {
        if query.isEmpty {
          if e.books.isEmpty {
            ContentUnavailableView(
              "还没有资料", systemImage: "books.vertical", description: Text("导入后可跨对话查找、引用或分段处理全文。"))
          }
          ForEach(e.books) { (item: SourceDoc) in bookRow(item) }
          if let doc {
            Text(doc.parts.first?.text ?? "").lineLimit(5).textSelection(.enabled).padding(8)
          }
        } else {
          let matches = results
          if matches.isEmpty { Text("未找到匹配内容，试试更短的关键词。") }
          ForEach(matches) { hit in
            VStack(alignment: .leading, spacing: 5) {
              Text(hit.ref).bold().foregroundStyle(accent)
              Text(hit.part.text).textSelection(.enabled)
            }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
          }
        }
      }
    }
  }
  @ViewBuilder var browse: some View {
    HStack {
      Button("导入文档", systemImage: "doc.badge.plus") { choose() }.disabled(loading)
      Text("PDF、Word、TXT、MD").font(.caption).foregroundStyle(.secondary)
      Spacer()
      if loading {
        ProgressView().controlSize(.small)
        Button("停止") { importTask?.cancel() }
      } else {
        Button("全库问答") {
          e.useLibrary = true
          e.source = nil
          e.picture = nil
          dismiss()
        }.disabled(e.books.isEmpty)
      }
    }
    TextField("输入关键词查找原文，例如「交付日期」", text: $query)
    listing.disabled(loading)
    if query.isEmpty, let doc {
      HStack {
        Button("仅查此文") {
          e.attach(doc, full: false)
          dismiss()
        }
        Button("处理全文") {
          e.attach(doc, full: true)
          dismiss()
        }.buttonStyle(.borderedProminent)
      }.disabled(loading)
    }
  }
  @ViewBuilder var pastePanel: some View {
    TextEditor(text: $pasted).font(.body).padding(8).background(
      .background, in: RoundedRectangle(cornerRadius: 10))
    HStack {
      Text("\(pasted.count) 字")
      Spacer()
      Button("保存到知识库") {
        do {
          let b = try SourceDoc(String(pasted.prefix(24)), [("", pasted)])
          try e.addBook(b)
          doc = b
          mode = 0
          pasted = ""
        } catch { self.error = error.localizedDescription }
      }
      Button("本次处理全文") {
        do {
          e.attach(try SourceDoc("粘贴长文", [("", pasted)]), full: true)
          dismiss()
        } catch { self.error = error.localizedDescription }
      }.buttonStyle(.borderedProminent)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Label("本地知识库", systemImage: "books.vertical.fill").font(.title2.bold()).foregroundStyle(
          accent)
        Spacer()
        Button("完成") { dismiss() }.disabled(loading)
      }
      Picker("", selection: $mode) {
        Text("资料库 · \(e.books.count)").tag(0)
        Text("粘贴长文").tag(1)
      }
      .pickerStyle(.segmented).labelsHidden().disabled(loading)
      if mode == 0 {
        browse
      } else {
        pastePanel
      }
      if !error.isEmpty { Text(error).foregroundStyle(.orange) }
      Text("库中保存提取的文字，不改动原文件。问答按关键词检索最多 3 段。全文会逐段分析后汇总，耗时较长。").font(.caption).foregroundStyle(
        .secondary)
    }.padding(22).frame(width: 580, height: 510).interactiveDismissDisabled(loading)
      .alert(
        "从知识库移除此文档？",
        isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
        presenting: removing
      ) { item in
        Button("取消", role: .cancel) {}
        Button("移除", role: .destructive) {
          do {
            try e.removeBook(item)
            doc = nil
          } catch { self.error = error.localizedDescription }
        }
      } message: { _ in
        Text("原文件和已经写入历史对话的内容不受影响。")
      }
  }
}
