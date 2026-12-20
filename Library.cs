using Windows.Data.Pdf;
using Windows.Graphics.Imaging;
using Windows.Media.Editing;
using Windows.Media.Ocr;
using Windows.Storage;
using Windows.Storage.Streams;
using System.Xml.Linq;
using System.Xml;
namespace Muse;

record Root(string Path,string Category);
record PageText(int Number,string Text);
record Book(string File,string Category,string Stamp,string Digest,List<PageText> Pages);
record Passage(string File,string Digest,int Page,string Text);
record ChatLine(bool User,string Text,List<Passage>? References=null);
class ThreadLog {
    public string Name {get;set;}="新对话";
    public List<ChatLine> Lines {get;set;}=[];
    public string Draft {get;set;}="";
    public override string ToString()=>Name;
}
class Store
{
    public static string Home=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"MuseGlimmer");
    public string Folder {get;set;}=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),"Models",Engine.Model+"-GGUF");
    public bool Fast {get;set;}
    public bool Gpu {get;set;}
    public List<Root> Roots {get;set;}=[];
    public List<ThreadLog> Chats {get;set;}=[new()];
    static string FileName=>Path.Combine(Home,"library.json");
    public static Store Load(){
        Directory.CreateDirectory(Home);
        if(!File.Exists(FileName)) return new();
        return JsonSerializer.Deserialize<Store>(File.ReadAllBytes(FileName))??throw new InvalidDataException("本地记录无法读取。");
    }
    public void Save(){
        string temp=FileName+".new";
        File.WriteAllBytes(temp,JsonSerializer.SerializeToUtf8Bytes(this));
        if(File.Exists(FileName)) File.Replace(temp,FileName,FileName+".bak",true);
        else File.Move(temp,FileName);
    }
}
static class Reader
{
    public static readonly string[] Types=[".txt",".md",".docx",".pdf",".csv"];
    public static bool Supported(string file)=>Types.Contains(Path.GetExtension(file).ToLowerInvariant());
    public static async Task<string> Hash(string file,CancellationToken ct){
        await using var stream=File.OpenRead(file);
        return Convert.ToHexString(await SHA256.HashDataAsync(stream,ct));
    }
    static async Task<InMemoryRandomAccessStream> Raster(PdfPage page,int size){
        var s=new InMemoryRandomAccessStream();
        await page.RenderToStreamAsync(s,new PdfPageRenderOptions{DestinationWidth=(uint)Math.Min(size,Math.Max(1,size*page.Size.Width/page.Size.Height))});
        s.Seek(0);return s;
    }
    public static async Task<BitmapImage> ShowPdf(string file,int number){
        var pdf=await PdfDocument.LoadFromFileAsync(await StorageFile.GetFileFromPathAsync(file));
        using var page=pdf.GetPage((uint)(number-1));
        using var s=await Raster(page,2000);
        using var input=s.AsStreamForRead();
        return Bitmap(input,1450);
    }
    public static BitmapImage Bitmap(Stream input,int width){
        var img=new BitmapImage();
        img.BeginInit();img.CacheOption=BitmapCacheOption.OnLoad;img.StreamSource=input;
        img.DecodePixelWidth=width;img.EndInit();img.Freeze();return img;
    }
    static string Jpeg(Stream input,int width){
        var encoder=new JpegBitmapEncoder{QualityLevel=86};
        encoder.Frames.Add(System.Windows.Media.Imaging.BitmapFrame.Create(Bitmap(input,width)));
        using var ms=new MemoryStream();encoder.Save(ms);
        return "data:image/jpeg;base64,"+Convert.ToBase64String(ms.ToArray());
    }
    public static async Task<List<string>> Media(string file){
        var data=new List<string>();
        if(new[]{".mp4",".mov",".m4v",".wmv"}.Contains(Path.GetExtension(file).ToLowerInvariant())){
            var mix=new MediaComposition();
            mix.Clips.Add(await MediaClip.CreateFromFileAsync(await StorageFile.GetFileFromPathAsync(file)));
            for(int i=0;i<5;i++){
                using var thumb=await mix.GetThumbnailAsync(TimeSpan.FromTicks(mix.Duration.Ticks*(2*i+1)/10),512,0,VideoFramePrecision.NearestFrame);
                using var stream=thumb.AsStreamForRead();
                data.Add(Jpeg(stream,512));
            }
        }else{
            using var input=File.OpenRead(file);data.Add(Jpeg(input,1040));
        }
        return data;
    }
    public static async Task<List<PageText>> Pages(string file,CancellationToken ct){
        if(new FileInfo(file).Length>180L*1024*1024) throw new InvalidDataException("单个文档上限 180 MB。");
        var pages=new List<PageText>();
        switch(Path.GetExtension(file).ToLowerInvariant()){
        case ".pdf":{
            using var source=UglyToad.PdfPig.PdfDocument.Open(file);
            PdfDocument? pdf=null;
            if(source.NumberOfPages>450) throw new InvalidDataException("请先把 PDF 拆分到每份 450 页以下。");
            OcrEngine? ocr=null;
            for(uint i=0;i<source.NumberOfPages;i++){
                ct.ThrowIfCancellationRequested();
                string text=UglyToad.PdfPig.DocumentLayoutAnalysis.TextExtractor.ContentOrderTextExtractor.GetText(source.GetPage((int)i+1));
                if(text.Trim().Length<26){
                    try{
                        ocr??=OcrEngine.TryCreateFromLanguage(new Windows.Globalization.Language("zh-Hans"))??OcrEngine.TryCreateFromUserProfileLanguages();
                        if(ocr==null) throw new IOException();
                        pdf??=await PdfDocument.LoadFromFileAsync(await StorageFile.GetFileFromPathAsync(file));
                        using var page=pdf.GetPage(i);
                        using var s=await Raster(page,2450);
                        var decoder=await Windows.Graphics.Imaging.BitmapDecoder.CreateAsync(s);
                        using var bitmap=await decoder.GetSoftwareBitmapAsync(BitmapPixelFormat.Bgra8,BitmapAlphaMode.Premultiplied);
                        var lines=(await ocr.RecognizeAsync(bitmap)).Lines;
                        var seen=Regex.Replace(string.Join("\n",lines.Select(l=>l.Text)),@"(?<=[\u4e00-\u9fff]) +(?=[\u4e00-\u9fff])","");
                        if(seen.Length>text.Length) text=seen;
                    }catch(Exception) when(text.Trim().Length>0){}
                    catch(Exception){throw new IOException($"第 {i+1} 页需要 Windows OCR，请安装对应语言识别组件，或导入已带文字层的 PDF。");}
                }
                if(text.Trim().Length>0) pages.Add(new((int)i+1,text.Trim()));
            }
            break;
        }
        case ".docx":{
            using var zip=ZipFile.OpenRead(file);
            var xml=zip.GetEntry("word/document.xml")??throw new InvalidDataException("无法读取 Word 正文。");
            if(xml.Length>32000000)throw new InvalidDataException("文档展开后过大。");
            using var stream=xml.Open();
            using var safe=XmlReader.Create(stream,new XmlReaderSettings{DtdProcessing=DtdProcessing.Prohibit,XmlResolver=null,MaxCharactersInDocument=32000000});
            XNamespace w="http://schemas.openxmlformats.org/wordprocessingml/2006/main";
            var doc=XDocument.Load(safe);
            pages=doc.Descendants(w+"p").Select((p,i)=>new PageText(i+1,string.Concat(p.Descendants(w+"t").Select(x=>x.Value)))).Where(x=>x.Text.Trim().Length>0).ToList();
            break;
        }
        default:
            if(!Supported(file))throw new NotSupportedException("请选择 PDF、DOCX、TXT、CSV 或 Markdown。");
            var raw=await File.ReadAllTextAsync(file,ct);
            pages=raw.Split('\n').Select((s,i)=>new PageText(i+1,s.Trim())).Where(x=>x.Text.Length>0).ToList();
            break;
        }
        if(pages.Count==0) throw new InvalidDataException("没有读到可用正文。");
        return pages;
    }
}
class Library
{
    public Dictionary<string,Book> Books=new(StringComparer.OrdinalIgnoreCase);
    public List<string> Errors=[];
    static string Stamp(string path){
        var info=new FileInfo(path);return $"{info.Length}/{info.LastWriteTimeUtc.Ticks}";
    }
    public static IEnumerable<string> Files(string dir){
        var opts=new EnumerationOptions{RecurseSubdirectories=true,IgnoreInaccessible=true,AttributesToSkip=System.IO.FileAttributes.ReparsePoint|System.IO.FileAttributes.Hidden|System.IO.FileAttributes.System};
        return Directory.EnumerateFiles(dir,"*",opts).Where(f=>Reader.Supported(f)&&!Path.GetFileName(f).StartsWith("~$"));
    }
    public async Task Refresh(Root[] roots,bool deep,CancellationToken ct){
        var next=new Dictionary<string,Book>(StringComparer.OrdinalIgnoreCase);
        var errors=new List<string>();
        var known=Books.Values.GroupBy(b=>b.Digest).ToDictionary(g=>g.Key,g=>g.First().Pages);
        foreach(var root in roots){
            try{
                foreach(var path in Files(root.Path)){
                    ct.ThrowIfCancellationRequested();
                    if(next.ContainsKey(path)) continue;
                    try{
                        var stamp=Stamp(path);
                        if(!deep && Books.TryGetValue(path,out var old) && old.Stamp==stamp){ next[path]=old with{Category=root.Category};continue; }
                        string digest=await Reader.Hash(path,ct);
                        if(!known.TryGetValue(digest,out var pages)) known[digest]=pages=await Reader.Pages(path,ct);
                        if(Stamp(path)!=stamp)throw new IOException("文件正在修改，稍后重试。");
                        next[path]=new(path,root.Category,stamp,digest,pages);
                    }catch(Exception e) when(e is not OperationCanceledException){errors.Add(Path.GetFileName(path)+" · "+e.Message);}
                }
            }catch(Exception e) when(e is not OperationCanceledException){errors.Add(Path.GetFileName(root.Path)+" · 目录不可用");}
        }
        Books=next;Errors=errors;
    }
    public static IEnumerable<Passage> Pieces(Book b){
        var sb=new StringBuilder();int start=0;
        foreach(var page in b.Pages){
            if(sb.Length>0 && (Path.GetExtension(b.File).Equals(".pdf",StringComparison.OrdinalIgnoreCase)||sb.Length+page.Text.Length>520)){
                yield return new(b.File,b.Digest,start,sb.ToString());sb.Clear();
            }
            if(sb.Length==0)start=page.Number;
            sb.AppendLine(page.Text);
            while(sb.Length>570){
                yield return new(b.File,b.Digest,start,sb.ToString(0,520));
                sb.Remove(0,465);
            }
        }
        if(sb.Length>0)yield return new(b.File,b.Digest,start,sb.ToString());
    }
    public static List<Passage> Search(IEnumerable<Book> books,string query){
        var terms=Regex.Matches(query.ToLowerInvariant(),@"[a-z0-9]+|[\u4e00-\u9fff]+")
            .SelectMany(m=>m.Length<2 || m.Value[0]<128 ? new[]{m.Value} : Enumerable.Range(0,m.Length-1).Select(i=>m.Value.Substring(i,2)))
            .Distinct().Take(96).ToList();
        bool overview=Regex.IsMatch(query,"综述|比较|概括|汇总|所有|总结|全部|对比|整理|跨文档|梳理|综合|概述");
        var rows=books.DistinctBy(b=>b.Digest).SelectMany(Pieces).Select(p=>{
            var t=(Path.GetFileNameWithoutExtension(p.File)+" "+p.Text).ToLowerInvariant();
            return (p,score:terms.Where(t.Contains).Sum(w=>w.Any(char.IsDigit)?5:1));
        }).Where(x=>overview||x.score>0).OrderByDescending(x=>x.score).Select(x=>x.p).ToList();
        var ordered=rows.DistinctBy(p=>p.File).Concat(rows).Distinct();
        return ordered.Take(overview?9:Math.Clamp(terms.Count+1,4,8)).ToList();
    }
}
