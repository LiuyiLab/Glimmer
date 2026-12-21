import SwiftUI
import PDFKit

// Only resolve IDs from the local library. File names and links in model
// output are never used to construct a file URL.
extension Reference {
  static func linked(_ text:String, refs:[Reference])->AttributedString {
    var result=AttributedString(text)
    guard !refs.isEmpty else {return result}
    let numbers=Set(refs.map(\.id))
    let pattern=try! NSRegularExpression(pattern:#"\[(\d+)\]"#)
    for m in pattern.matches(in:text,range:NSRange(text.startIndex...,in:text)).reversed() {
      guard let digits=Range(m.range(at:1),in:text),let id=Int(text[digits]),numbers.contains(id),
            let range=Range(m.range,in:result) else {continue}
      result[range].link=URL(string:"muse-citation://source/\(id)")
    }
    return result
  }
  static func target(_ url:URL,refs:[Reference])->Reference? {
    guard url.scheme=="muse-citation",url.host=="source",let id=Int(url.lastPathComponent) else {return nil}
    return refs.first{$0.id==id}
  }
}

struct Original:Sendable {
  let url:URL
  let trace:FileTrace
  let parts:[Passage]
  let index:Int
  let page:Int?
  var current:Bool {(try? FileTrace(url))==trace}
  static func resolve(_ ref:Reference,doc:SourceDoc?)throws->Original {
    guard let doc,doc.id==ref.document else {throw Problem("文档已移出知识库，以下为回答时的原文。")}
    guard let link=doc.tracking ?? doc.original else {
      throw Problem("没有关联原文件。旧版导入的文档可重新导入，粘贴的文字仅提供摘录。")
    }
    let url=URL(fileURLWithPath:link.path)
    guard SourceDoc.extensions.contains(url.pathExtension.lowercased()),
          let now=try? FileTrace(url) else {throw Problem("无法访问原文件，请检查磁盘、文件位置和权限。")}
    // A saved chat is a snapshot. Never assume an old page number still
    // describes the same passage after an edit.
    let parts=now==link ? doc.parts : try SourceDoc.read(url).parts
    guard try FileTrace(url)==now else {throw Problem("原文件正在变化，请稍后再打开。")}
    let matches=parts.indices.filter{parts[$0].text==ref.passage.text}
    guard let index=matches.first(where:{parts[$0].label==ref.passage.label}) ?? (matches.count==1 ? matches.first:nil) else {
      throw Problem("原文件已变化，无法确认引用位置。请核对以下历史摘录或重新提问。")
    }
    let part=parts[index]
    var page:Int?
    if url.pathExtension.lowercased()=="pdf" {
      guard part.label.hasPrefix("第"),let n=Int(part.label.dropFirst().prefix(while:\.isNumber)),
            n>0,part.label.hasPrefix("第\(n)页") else {throw Problem("无法确认 PDF 页码。")}
      page=n
    }
    return Original(url:url,trace:now,parts:parts,index:index,page:page)
  }
}

struct PageView:NSViewRepresentable {
  let pdf:PDFDocument
  let number:Int
  func makeNSView(context:Context)->PDFView {
    let view=PDFView()
    view.displayMode = .singlePage
    view.autoScales=true
    view.displaysPageBreaks=false
    view.document=pdf
    return view
  }
  static func show(_ view:PDFView,document:PDFDocument,number:Int) {
    guard let page=document.page(at:number-1) else {return}
    if view.currentPage !== page {view.go(to:page)}
  }
  func updateNSView(_ view:PDFView,context:Context) {
    Self.show(view,document:pdf,number:number)
  }
}

struct OriginalSheet:View {
  let ref:Reference
  let doc:SourceDoc?
  @Environment(\.dismiss) private var dismiss
  @State private var file:Original?
  @State private var pdf:PDFDocument?
  @State private var number=1
  @State private var problem=""
  var body:some View {
    VStack(alignment:.leading,spacing:12) {
      HStack {
        Image(systemName:"doc.text.magnifyingglass").foregroundStyle(accent)
        Text(file?.url.lastPathComponent ?? "核对原文").font(.headline).lineLimit(1).truncationMode(.middle)
        Spacer()
        if let pdf {
          Button {number-=1} label:{Image(systemName:"chevron.left")}.disabled(number<=1).help("上一页")
          Text("第 \(number) / \(pdf.pageCount) 页").monospacedDigit()
          Button {number+=1} label:{Image(systemName:"chevron.right")}.disabled(number>=pdf.pageCount).help("下一页")
        }
        Button("完成"){dismiss()}.keyboardShortcut(.cancelAction)
      }
      if let file {
        HStack {
          Text("引用 [\(ref.id)]  ·  "+file.parts[file.index].label).foregroundStyle(accent).fontWeight(.medium)
          if let n=file.page,number != n {Button("返回引用页"){number=n}}
          Spacer()
          Button("在访达中显示") {
            if file.current {NSWorkspace.shared.activateFileViewerSelecting([file.url])}
            else {problem="文件已变化，请重新打开出处。"}
          }
          Button("用默认应用打开") {
            if !file.current || !NSWorkspace.shared.open(file.url) {problem="无法打开，请检查原文件。"}
          }
        }.controlSize(.small)
        if let pdf {
          PageView(pdf:pdf,number:number).frame(maxWidth:.infinity,maxHeight:.infinity)
        } else {
          ScrollViewReader { reader in
            ScrollView {
              LazyVStack(alignment:.leading,spacing:10) {
                ForEach(file.parts.indices,id:\.self) { i in
                  VStack(alignment:.leading,spacing:5) {
                    Text(file.parts[i].label).font(.caption.bold()).foregroundStyle(accent)
                    Text(file.parts[i].text).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                  }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                    .background(i==file.index ? accent.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:9)).id(i)
                }
              }
            }.onAppear {DispatchQueue.main.async{reader.scrollTo(file.index,anchor:.top)}}
          }
        }
      } else if problem.isEmpty {
        ProgressView("正在定位原文…").frame(maxWidth:.infinity,maxHeight:.infinity)
      }
      if !problem.isEmpty {Text(problem).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)}
      if file==nil || pdf != nil {
        VStack(alignment:.leading,spacing:4) {
          Text("回答时的摘录  ·  "+ref.location).font(.caption.bold()).foregroundStyle(.secondary)
          ScrollView {Text(ref.passage.text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
            .frame(maxHeight:file==nil ? .infinity : 68)
        }.padding(10).background(.quaternary,in:RoundedRectangle(cornerRadius:9))
      }
    }.padding(18).frame(minWidth:650,idealWidth:790,minHeight:430,idealHeight:620)
    .task(id:ref) {
      do {
        let citation=ref,document=doc
        let source=try await Task.detached {try Original.resolve(citation,doc:document)}.value
        try Task.checkCancellation()
        if let n=source.page {
          guard let document=PDFDocument(url:source.url),!document.isLocked,document.page(at:n-1) != nil,source.current
          else {throw Problem("无法打开对应 PDF 页，请检查文件是否已变化。")}
          pdf=document;number=n
        }
        file=source
      } catch {problem=error.localizedDescription}
    }
  }
}

// On macOS a selectable SwiftUI Text can consume a link tap as selection.
// Handle just the glyphs bearing a local citation; leave normal selection,
// copying, keyboard navigation and accessibility to the text system.
final class CitationTextView:NSTextView {
  override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
  var follow:((URL)->Void)?
  override func clicked(onLink link:Any,at charIndex:Int) {
    if let url=link as? URL {follow?(url)}
  }
  override func mouseDown(with event:NSEvent) {
    let click=convert(event.locationInWindow,from:nil)
    let p=NSPoint(x:click.x-textContainerOrigin.x,y:click.y-textContainerOrigin.y)
    if let layout=layoutManager,let container=textContainer,let storage=textStorage {
      let glyph=layout.glyphIndex(for:p,in:container)
      if glyph<layout.numberOfGlyphs,
         layout.boundingRect(forGlyphRange:NSRange(location:glyph,length:1),in:container).contains(p) {
        let n=layout.characterIndexForGlyph(at:glyph)
        if n<storage.length,let url=storage.attribute(.link,at:n,effectiveRange:nil) as? URL {
          follow?(url);return
        }
      }
    }
    super.mouseDown(with:event)
  }
}

struct CitationText:NSViewRepresentable {
  let text:String
  let refs:[Reference]
  let open:(Reference)->Void
  func makeNSView(context:Context)->CitationTextView {
    let view=CitationTextView(frame:.zero)
    view.isEditable=false;view.isSelectable=true
    view.drawsBackground=false
    view.textContainerInset = .zero
    view.textContainer?.lineFragmentPadding=0
    view.textContainer?.widthTracksTextView=true
    view.isVerticallyResizable=true
    view.isHorizontallyResizable=false
    view.linkTextAttributes=[.foregroundColor:NSColor(accent),.cursor:NSCursor.pointingHand]
    view.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
    return view
  }
  func updateNSView(_ view:CitationTextView,context:Context) {
    view.follow={url in if let ref=Reference.target(url,refs:refs) {open(ref)}}
    guard view.string != text else {return}
    let body=NSMutableAttributedString(attributedString:NSAttributedString(Reference.linked(text,refs:refs)))
    let style=NSMutableParagraphStyle()
    style.lineSpacing=5
    body.addAttributes([.font:NSFont.systemFont(ofSize:16),.foregroundColor:NSColor.labelColor,.paragraphStyle:style],range:NSRange(location:0,length:body.length))
    view.textStorage?.setAttributedString(body)
  }
  func sizeThatFits(_ proposal:ProposedViewSize,nsView view:CitationTextView,context:Context)->CGSize? {
    guard let w=proposal.width,w.isFinite,w>0,let container=view.textContainer,
          let layout=view.layoutManager else {return nil}
    container.containerSize=NSSize(width:w,height:CGFloat.greatestFiniteMagnitude)
    layout.ensureLayout(for:container)
    return CGSize(width:w,height:ceil(layout.usedRect(for:container).height)+2)
  }
}

// All three browser actions resolve the same saved, authorized file.
// Do not follow a replacement symlink or open a different file at an old path.
enum LibraryFile {
  static func resolve(_ trace:FileTrace)throws->URL {
    let url=URL(fileURLWithPath:trace.path)
    guard SourceDoc.extensions.contains(url.pathExtension.lowercased()),
      url.resolvingSymlinksInPath().standardizedFileURL.path==trace.path,
      let current=try? FileTrace(url),current.sameFile(trace),current.contentStamp==trace.contentStamp
    else{throw Problem("原件已更改、移动或不可用，请同步文件夹后再试。")}
    return url
  }
}
