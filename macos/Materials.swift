import CoreML
import AVFoundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import Vision

struct Passage: Codable, Equatable, Sendable {
  let label: String
  let text: String
}

struct SourceDoc: Identifiable, Codable, Equatable, Sendable {
  var id: UUID
  var original: FileTrace? = nil
  var folderID: UUID? = nil
  var tracking: FileTrace? = nil
  let title: String
  let parts: [Passage]
  var origin: String? = nil
  var count: Int { parts.reduce(0) { $0 + $1.text.count } }
  init(_ title: String, _ pages: [(String, String)]) throws {
    self.title = String(title.prefix(100))
    id = UUID()
    var result = [Passage]()
    for (page, text) in pages {
      let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
      if value.isEmpty { continue }
      for block in Self.split(value, limit: 1500) {
        result.append(Passage(label: page + "第\(result.count+1)段", text: block))
      }
    }
    guard !result.isEmpty else { throw Problem("未提取到可读文字，请检查文件格式或加密状态。") }
    parts = result
  }
  static func split(_ s: String, limit: Int) -> [String] {
    var out = [String]()
    var buffer = ""
    var size = 0
    for c in s {
      let n = c.utf8.count
      if !buffer.isEmpty && size + n > limit {
        out.append(buffer)
        buffer = ""
        size = 0
      }
      buffer.append(c)
      size += n
      if size > limit * 3 / 4 && "。！？\n".contains(c) {
        out.append(buffer)
        buffer = ""
        size = 0
      }
    }
    if !buffer.isEmpty { out.append(buffer) }
    return out
  }
  static let extensions = ["pdf", "docx", "doc", "txt", "md"] + Office.extensions
  static let types = extensions.compactMap {
    UTType(filenameExtension: $0)
  }
  static func read(_ url: URL, pageProgress: (Int,Int)->Void = {_,_ in}) throws -> SourceDoc {
    let ext = url.pathExtension.lowercased()
    var pages = [(String, String)]()
    switch ext {
    case "pdf":
      guard let pdf = PDFDocument(url: url), !pdf.isLocked, pdf.allowsCopying else {
        throw Problem("PDF 无法读取、已加密或不允许复制。")
      }
      for i in 0..<pdf.pageCount {
        try Task.checkCancellation()
        pageProgress(i+1,pdf.pageCount)
        let text = try autoreleasepool { () throws -> String in
          guard let page = pdf.page(at: i) else { throw Problem("无法读取第 \(i+1) 页") }
          let s = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
          if !Scan.needsOCR(s) { return s }
          let value = try Scan.read(page)
          return value
        }
        pages.append(("第\(i+1)页 · ", text))
      }
    case "xls","xlsx","ppt","pptx": pages=try Office.read(url)
    case "docx", "doc":
      let task = Process()
      let pipe = Pipe()
      task.executableURL = URL(fileURLWithPath: "/usr/bin/textutil")
      task.arguments = [
        "-convert", "txt", "-format", ext, "-noload", "-encoding", "UTF-8", "-stdout", url.path,
      ]
      task.standardOutput = pipe
      task.standardError = FileHandle.nullDevice
      task.standardInput = FileHandle.nullDevice
      try task.run()
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      task.waitUntilExit()
      guard task.terminationStatus == 0, let text = String(data: data, encoding: .utf8) else {
        throw Problem("Word 读取失败，请另存为未加密的 DOCX。")
      }
      pages = [("", text)]
    case "txt", "md":
      pages = [("", try String(contentsOf: url, encoding: .utf8))]
    default: throw Problem("请选择 Excel、PPT、PDF、Word、TXT 或 Markdown 文件。")
    }
    return try SourceDoc(url.lastPathComponent, pages)
  }
}

struct Shelf {
  let url: URL
  func path(_ id: UUID) -> URL { url.appendingPathComponent(id.uuidString + ".json") }
  func save(_ doc: SourceDoc) throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    try JSONEncoder().encode(doc).write(to: path(doc.id), options: .atomic)
  }
  func load() throws -> [SourceDoc] {
    if !FileManager.default.fileExists(atPath: url.path) { return [] }
    try recoverRemoval()
    return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "json" }.map {
        try JSONDecoder().decode(SourceDoc.self, from: Data(contentsOf: $0))
      }
      .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }
  func remove(_ doc: SourceDoc) throws { try FileManager.default.removeItem(at: path(doc.id)) }
}

struct Match: Identifiable {
  let title: String
  let part: Passage
  let score: Int
  let id: String
  var ref: String { "\(title) · \(part.label)" }
  static func keywords(_ q: String) -> Set<String> {
    let words = q.split { !$0.isLetter && !$0.isNumber }
    var keys = Set<String>()
    for word in words {
      keys.insert(String(word))
      if word.contains(where: { !$0.isASCII }) {
        for (a, b) in zip(word, word.dropFirst()) { keys.insert(String([a, b])) }
      }
    }
    return keys
  }
  static func search(_ docs: [SourceDoc], _ question: String, limit: Int = 3) -> [Match] {
    let q = question.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    let keys = keywords(q)
    var hits = [Match]()
    for doc in docs {
      for part in doc.parts {
        let body = part.text.lowercased()
        var score = 0
        for key in keys where body.contains(key) { score += min(12, key.count) }
        if !q.isEmpty && body.contains(q) { score += 100 }
        if score > 0 || q.isEmpty {
          hits.append(
            Match(title: doc.title, part: part, score: score, id: doc.id.uuidString + part.label))
        }
      }
    }
    return Array(hits.sorted { $0.score > $1.score }.prefix(limit))
  }
}

struct Film {
  let jpeg: Data
  let times: [Double]
  static func sample(_ url: URL) async throws -> Film {
    let asset = AVURLAsset(url: url)
    let duration = try await asset.load(.duration).seconds
    guard duration.isFinite, duration > 0 else { throw Problem("无法读取视频时长。") }
    let gen = AVAssetImageGenerator(asset: asset)
    gen.appliesPreferredTrackTransform = true
    gen.maximumSize = CGSize(width: 540, height: 360)
    gen.requestedTimeToleranceBefore = CMTime(
      seconds: min(0.25, duration / 24), preferredTimescale: 600)
    gen.requestedTimeToleranceAfter = gen.requestedTimeToleranceBefore
    guard
      let ctx = CGContext(
        data: nil, width: 1620, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw Problem("无法创建视频预览。") }
    ctx.setFillColor(CGColor(gray: 0.07, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: 1620, height: 800))
    var times = [Double]()
    for i in 0..<6 {
      try Task.checkCancellation()
      let (img, time) = try await gen.image(
        at: CMTime(seconds: (Double(i) + 0.5) * duration / 6, preferredTimescale: 600))
      times.append(time.seconds)
      let x = CGFloat(i % 3) * 540
      let y = CGFloat(1 - i / 3) * 400
      let k = min(536 / CGFloat(img.width), 356 / CGFloat(img.height))
      let w = k * CGFloat(img.width)
      let h = k * CGFloat(img.height)
      ctx.draw(
        img, in: CGRect(x: x + (540 - w) / 2, y: y + 40 + (360 - h) / 2, width: w, height: h))
      let stamp = String(format: "%02d   %.2f s", i + 1, time.seconds)
      ctx.textPosition = CGPoint(x: x + 16, y: y + 11)
      CTLineDraw(
        CTLineCreateWithAttributedString(
          NSAttributedString(
            string: stamp,
            attributes: [
              .font: NSFont.monospacedSystemFont(ofSize: 24, weight: .medium),
              .foregroundColor: NSColor.white,
            ])), ctx)
    }
    guard let image = ctx.makeImage(),
      let data = NSBitmapImageRep(cgImage: image).representation(
        using: .jpeg, properties: [.compressionFactor: 0.9])
    else { throw Problem("无法生成视频抽帧图。") }
    return Film(jpeg: data, times: times)
  }
}

enum Scan {
  static func needsOCR(_ text:String)->Bool {
    if text.isEmpty {return true}
    guard text.utf8.count<=200 else{return false}
    let compact=text.lowercased().filter{!$0.isWhitespace}
    return compact.range(of:#"^(扫描全能王(创建|扫描)?|(scanned(by|with)?)?camscanner)+$"#,options:.regularExpression) != nil
  }

  private struct Row {
    let box: CGRect
    let text: String
    let confidence: Float
    var latin: Bool {
      text.contains { $0.isASCII && $0.isLetter } && !text.contains { !$0.isASCII && $0.isLetter }
    }
    func accepts(_ other: Row) -> Bool {
      let overlap = box.intersection(other.box)
      let area = max(box.width * box.height, other.box.width * other.box.height)
      return !overlap.isNull && overlap.width * overlap.height > 0.65 * area
        && other.confidence > confidence && other.latin == latin
        && text.filter(\.isNumber) == other.text.filter(\.isNumber)
    }
  }

  static func read(_ page: PDFPage) throws -> String {
    func render(_ width: CGFloat) throws -> CGImage {
      let image = page.thumbnail(of: NSSize(width: width, height: width * 1.25), for: .mediaBox)
      guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        throw Problem("无法生成扫描页预览。")
      }
      return cg
    }
    func recognize(_ image: CGImage, _ languages: [String], cpu: Bool = true) throws -> [Row] {
      try Task.checkCancellation()
      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      request.recognitionLanguages = languages
      request.usesLanguageCorrection = true
      if cpu, let device = MLComputeDevice.allComputeDevices.first(where: { if case .cpu = $0 { return true }; return false }) {
        request.setComputeDevice(device, for: .main)
      }
      try VNImageRequestHandler(cgImage: image).perform([request])
      return (request.results ?? []).compactMap { observation in
        observation.topCandidates(1).first.map {
          Row(box: observation.boundingBox, text: $0.string, confidence: $0.confidence)
        }
      }
    }
    let languages = ["zh-Hans", "en-US"]
    let image = try render(1600)
    var rows: [Row]
    do { rows = try recognize(image, languages) }
    catch { rows = try recognize(image, languages, cpu: false) }
    // Upscaling can distort larger Chinese glyphs. Compare uncertain rows at
    // a second scale and preserve row order, script and digits.
    if rows.isEmpty || rows.contains(where: { $0.latin || $0.confidence < 0.4 || $0.box.height < 0.015 }) {
      let large = try render(2400)
      if rows.isEmpty || rows.contains(where: { !$0.latin && ($0.confidence < 0.4 || $0.box.height < 0.015) }) {
        let second = (try? recognize(large, languages)) ?? []
        if rows.isEmpty { rows = second }
        else {
          rows = rows.map { row in
            row.latin ? row : (second.first(where: row.accepts) ?? row)
          }
        }
      }
      if rows.isEmpty || rows.contains(where: \.latin) {
        let english = (try? recognize(large, ["en-US"])) ?? []
        if rows.isEmpty { rows = english }
        else {
          rows = rows.map { row in
            row.latin ? (english.first(where: row.accepts) ?? row) : row
          }
        }
      }
    }
    try Task.checkCancellation()
    return rows.map(\.text).joined(separator: "\n")
  }
}

// PDFKit, Vision and textutil can block inside a single page. Use an isolated
// process for those formats so cancellation does not wait on a native call.
// Anonymous temporary handles never create a named copy in the library.
enum ImportReader {
  static func runWorkerIfNeeded() {
    let args=CommandLine.arguments
    guard args.count==3, args[1]=="--extract-library-pdf" else {return}
    let url=URL(fileURLWithPath:args[2])
    guard url.pathExtension.lowercased()=="pdf" else {exit(2)}
    let parent=getppid()
    do {
      let doc=try SourceDoc.read(url) { page,count in
        if getppid() != parent {exit(3)}
        FileHandle.standardError.write(Data("\n@page \(page) \(count)\n".utf8))
      }
      FileHandle.standardOutput.write(try JSONEncoder().encode(doc))
      exit(0)
    } catch {
      FileHandle.standardOutput.write(Data(error.localizedDescription.utf8))
      exit(2)
    }
  }

  static func extract(_ url:URL, trace:FileTrace, stall:TimeInterval=90,
                      update:@escaping @MainActor @Sendable (String)->Void) async throws -> SourceDoc {
    try Task.checkCancellation()
    guard try FileTrace(url)==trace else {throw Problem("文件已变化，请重试。")}
    let ext=url.pathExtension.lowercased()
    let doc:SourceDoc
    if Office.extensions.contains(ext) {
      let data=try await collect(Office.task(url),pdf:false,stall:min(stall,25),update:update)
      doc=try SourceDoc(url.lastPathComponent,Office.pages(data))
    } else if ["pdf","doc","docx"].contains(ext) {
      let pdf=ext=="pdf"
      let task=Process()
      if pdf {
        task.executableURL=Bundle.main.executableURL
        task.arguments=["--extract-library-pdf",url.path]
      } else {
        task.executableURL=URL(fileURLWithPath:"/usr/bin/textutil")
        task.arguments=["-convert","txt","-format",ext,"-noload","-encoding","UTF-8","-stdout",url.path]
      }
      let data=try await collect(task,pdf:pdf,stall:stall,update:update)
      try Task.checkCancellation()
      if pdf {
        doc=try JSONDecoder().decode(SourceDoc.self,from:data)
      } else {
        guard let text=String(data:data,encoding:.utf8) else {throw Problem("Word 文字解码失败。")}
        doc=try SourceDoc(url.lastPathComponent,[("",text)])
      }
    } else {
      doc=try SourceDoc.read(url)
    }
    try Task.checkCancellation()
    guard try FileTrace(url)==trace else {throw Problem("文件正在写入，请稍后重试。")}
    return doc
  }

  static func collect(_ task:Process,pdf:Bool,stall:TimeInterval,
                      update:@escaping @MainActor @Sendable (String)->Void) async throws -> Data {
    guard let raw=tmpfile() else {throw Problem("无法准备临时存储。")}
    defer {fclose(raw)}
    guard let log=tmpfile() else {throw Problem("无法准备进度记录。")}
    defer {fclose(log)}
    let output=FileHandle(fileDescriptor:fileno(raw),closeOnDealloc:false)
    task.standardOutput=output
    task.standardError=FileHandle(fileDescriptor:fileno(log),closeOnDealloc:false)
    task.standardInput=FileHandle.nullDevice
    try Task.checkCancellation()
    try task.run()
    var last=ProcessInfo.processInfo.systemUptime, position:off_t=0, page="", bytes:off_t=0
    do {
      while task.isRunning {
        try await Task.sleep(nanoseconds:100_000_000)
        let now=ProcessInfo.processInfo.systemUptime
        var st=stat()
        if fstat(fileno(raw),&st)==0 && st.st_size>bytes {bytes=st.st_size;last=now}
        if pdf, fstat(fileno(log),&st)==0, st.st_size>position {
          let start=max(0,st.st_size-4096)
          var chunk=[UInt8](repeating:0,count:Int(st.st_size-start))
          let n=pread(fileno(log),&chunk,chunk.count,start)
          if n>0 {
            position=start+off_t(n)
            let lines=String(decoding:chunk.prefix(n),as:UTF8.self).split(separator:"\n")
            if let line=lines.last(where:{$0.hasPrefix("@page ")}) {
              let parts=line.split(separator:" ")
              if parts.count==3,let a=Int(parts[1]),let b=Int(parts[2]) {
                let label="第 \(a)/\(b) 页"
                if label != page {page=label;last=now;await update(label)}
              }
            }
          }
        }
        if now-last>=stall {throw Problem("\(page) 读取超时，已跳过，请检查后重试。")}
      }
    } catch {
      if task.isRunning {
        task.terminate()
        for _ in 0..<10 where task.isRunning {
          await Task.detached {try? await Task.sleep(nanoseconds:20_000_000)}.value
        }
        if task.isRunning {kill(task.processIdentifier,SIGKILL)}
      }
      throw error
    }
    try Task.checkCancellation()
    try output.seek(toOffset:0)
    let data=try output.readToEnd() ?? Data()
    guard task.terminationReason == .exit && task.terminationStatus==0 else {
      if pdf && task.terminationStatus==2 && !data.isEmpty && data.count<512 {
        throw Problem(String(decoding:data,as:UTF8.self))
      }
      if task.executableURL?.lastPathComponent=="glimmer-office"{throw Problem("Office 文件无正文、已加密、超限或格式不受支持。")}
      throw Problem(pdf ? "PDF 解析失败，已跳过。" : "Word 读取失败，请另存为未加密的 DOCX。")
    }
    return data
  }
}

@MainActor extension Engine {
  func readForImport(_ url:URL,trace:FileTrace,label:String,prepared:Task<SourceDoc,Error>?=nil) async throws -> SourceDoc {
    try Task.checkCancellation()
    readProgress=label
    let reader=prepared ?? Task { [weak self] in try await ImportReader.extract(url,trace:trace) { page in
      self?.readProgress=label+" · "+page
    }}
    currentRead=reader
    defer {currentRead=nil;readProgress=""}
    do {
      let value=try await withTaskCancellationHandler(operation:{try await reader.value},onCancel:{reader.cancel()})
      try Task.checkCancellation()
      guard try FileTrace(url)==trace else{throw Problem("文件正在变化，请稍后重试。")}
      return value
    } catch is CancellationError {
      if Task.isCancelled || stopRefresh {throw CancellationError()}
      throw Problem("手动跳过，可在文件夹同步中重试失败项。")
    }
  }
}
