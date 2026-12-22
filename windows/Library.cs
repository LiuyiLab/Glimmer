using Windows.Data.Pdf;
using Windows.Graphics.Imaging;
using Windows.Media.Editing;
using Windows.Media.Ocr;
using Windows.Storage;
using Windows.Storage.Streams;
using System.Xml.Linq;
using System.Xml;
namespace Muse;

record Root(string Path,string Category,bool Auto=false,bool OfficeSync=false);
record Skipped(string File,string Stamp,string? Original,string? Digest,string? Reason,string? ManualCategory=null);
record PageText(int Number,string Text,bool Scanned=false);
record Book(string File,string Category,string Stamp,string Digest,List<PageText> Pages,string? ManualCategory=null){
    [System.Text.Json.Serialization.JsonIgnore] public string Title=>Path.GetFileName(File);
    [System.Text.Json.Serialization.JsonIgnore] public string Details=>Category+"    ·    "+File;
}
record Passage(string File,string Digest,int Page,string Text);
record ChatLine(bool User,string Text,List<Passage>? References=null);
class ThreadLog {
    public string Name {get;set;}="新对话";
    public List<ChatLine> Lines {get;set;}=[];
    public string Draft {get;set;}="";
    public override string ToString()=>Name;
}
record CollectionState(Guid Id,string Name,List<Root> Roots,List<string> Excluded,List<SavedCategory> Confirmed);
class Store
{
    public static string Home=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"MuseGlimmer");
    public string Folder {get;set;}=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),"Models",Engine.Model+"-GGUF");
    public bool Fast {get;set;}
    public bool Gpu {get;set;}
    public List<SavedCategory> Confirmed {get;set;}=[];
    public List<string> Excluded {get;set;}=[];
    public List<Root> Roots {get;set;}=[];
    public List<ThreadLog> Chats {get;set;}=[new()];
    public Guid ActiveId {get;set;}
    public string ActiveName {get;set;}="个人知识库";
    public List<CollectionState> OtherLibraries {get;set;}=[];
    public CollectionState Current()=>new(ActiveId,ActiveName,Roots,Excluded,Confirmed);
    public void Choose(CollectionState to){
        if(to.Id==ActiveId)return;
        var prior=Current();
        var others=OtherLibraries;
        void Assign(CollectionState c){
            ActiveId=c.Id;ActiveName=c.Name;Roots=c.Roots;Excluded=c.Excluded;Confirmed=c.Confirmed;
        }
        OtherLibraries=others.Where(x=>x.Id!=to.Id).Append(prior).ToList();
        Assign(to);
        try{Save();}catch{Assign(prior);OtherLibraries=others;throw;}
    }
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
    public static readonly string[] Types=[".txt",".md",".docx",".pdf",".csv",".xls",".xlsx",".ppt",".pptx"];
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
    public static async Task<List<PageText>> Pages(string file,CancellationToken ct,Action<int,int>? pageProgress=null){
        if(new FileInfo(file).Length>180L*1024*1024) throw new InvalidDataException("单个文档上限 180 MB。");
        if(Office.Supports(file))return await Office.Read(file,ct);
        var pages=new List<PageText>();
        switch(Path.GetExtension(file).ToLowerInvariant()){
        case ".pdf":{
            using var source=UglyToad.PdfPig.PdfDocument.Open(file);
            PdfDocument? pdf=null;
            if(source.NumberOfPages>450) throw new InvalidDataException("请先把 PDF 拆分到每份 450 页以下。");
            OcrEngine? ocr=null;
            for(uint i=0;i<source.NumberOfPages;i++){
                ct.ThrowIfCancellationRequested();
                pageProgress?.Invoke((int)i+1,source.NumberOfPages);
                string text=UglyToad.PdfPig.DocumentLayoutAnalysis.TextExtractor.ContentOrderTextExtractor.GetText(source.GetPage((int)i+1));
                bool scanned=text.Trim().Length<26;
                if(scanned){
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
                if(text.Trim().Length>0) pages.Add(new((int)i+1,text.Trim(),scanned));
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
            if(!Supported(file))throw new NotSupportedException("请选择 Excel、PPT、PDF、DOCX、TXT、CSV 或 Markdown。");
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
    public readonly LocalSearch Index;
    readonly string Cache;
    public Library(Guid id=default){
        Cache=id==Guid.Empty?Path.Combine(Store.Home,"Index"):Path.Combine(Store.Home,"Libraries",id.ToString("N"),"Index");
        Index=new LocalSearch(Cache);
    }
    public Dictionary<string,Book> Books=new(StringComparer.OrdinalIgnoreCase);
    public List<string> Errors=[];
    public static bool Current(Book book){
        try{return Stamp(book.File)==book.Stamp;}catch{return false;}
    }
    internal static string Stamp(string path){
        var info=new FileInfo(path);return $"{info.Length}/{info.LastWriteTimeUtc.Ticks}";
    }
    public static IEnumerable<string> Files(string dir){
        var opts=new EnumerationOptions{RecurseSubdirectories=true,IgnoreInaccessible=true,AttributesToSkip=System.IO.FileAttributes.ReparsePoint|System.IO.FileAttributes.Hidden|System.IO.FileAttributes.System};
        return Directory.EnumerateFiles(dir,"*",opts).Where(f=>Reader.Supported(f)&&!Path.GetFileName(f).StartsWith("~$"));
    }
    readonly object gate=new();
    CancellationTokenSource? active;
    readonly Dictionary<string,Skipped> deferred=new(StringComparer.OrdinalIgnoreCase);
    public Skipped[] ReviewFiles()=>deferred.Values.Where(m=>!Books.ContainsKey(m.File)).ToArray();
    public void LabelFailure(string file,string? category){
        if(!deferred.TryGetValue(file,out var m)||m.Original!=null||category is {Length:>32})
            throw new IOException("记录已变化或分类名超过 32 字。");
        Remember(m with{ManualCategory=string.IsNullOrWhiteSpace(category)?null:category.Trim()});
    }
    public int Duplicates,Failed,Remaining;
    public string Phase="检查重复文件";
    string Memo(string path)=>Entry(path)+".skip";
    void Remember(Skipped record){
        string dest=Memo(record.File);
        File.WriteAllBytes(dest+".part",JsonSerializer.SerializeToUtf8Bytes(record));
        File.Move(dest+".part",dest,true);
        deferred[record.File]=record;
    }
    void Forget(string file){
        if(deferred.Remove(file))File.Delete(Memo(file));
    }
    static Book Classified(Book b,Root root)=>b with{Category=b.ManualCategory??Classification.Assign(root,b.Title,b.Pages)};
    string Marker=>Path.Combine(Cache,"paused");
    public bool Paused=>File.Exists(Marker);
    string Entry(string file)=>Path.Combine(Cache,Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(file.ToUpperInvariant())))+".json");
    public static bool Under(string root,string path)=>path.StartsWith(root.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase);
    public void Skip(){lock(gate)active?.Cancel();}
    void SaveBook(Book b){
        string dest=Entry(b.File),tmp=dest+".part";
        using(var f=File.Create(tmp)){JsonSerializer.Serialize(f,b);f.Flush(true);}
        File.Move(tmp,dest,true);
    }
    public void Restore(Store db){
        var ignored=db.Excluded.ToHashSet(StringComparer.OrdinalIgnoreCase);
        if(!Directory.Exists(Cache))return;
        foreach(string path in Directory.EnumerateFiles(Cache,"*.skip")){
            try{
                var m=JsonSerializer.Deserialize<Skipped>(File.ReadAllBytes(path));
                if(m!=null && !ignored.Contains(m.File) && Reader.Supported(m.File) && Memo(m.File)==path && db.Roots.Any(r=>Under(r.Path,m.File)))deferred[m.File]=m;
            }catch(Exception e) when(e is IOException or UnauthorizedAccessException or JsonException){
                Errors.Add("跳过记录无法读取，将重新核对。");
            }
        }
        foreach(string path in Directory.EnumerateFiles(Cache,"*.json")){
            try{
                using var stream=File.OpenRead(path);
                var b=JsonSerializer.Deserialize<Book>(stream);
                if(b==null || deferred.ContainsKey(b.File) || !Reader.Supported(b.File) || b.Pages is not {Count:>0} || ignored.Contains(b.File) || Entry(b.File)!=path)continue;
                if(db.Roots.FirstOrDefault(r=>Under(r.Path,b.File)) is Root root)
                    Books[b.File]=b;
            }catch(Exception e) when(e is IOException or UnauthorizedAccessException or JsonException){
                Errors.Add("一份本地索引受损，可重新同步。");
            }
        }
        Failed=deferred.Values.Count(m=>m.Original==null);
        Duplicates=deferred.Count-Failed;
        CategoryChoice.Restore(db,this);
        Index.Update(Books,default);
    }
    public void Disconnect(Store db,Root root){
        var original=db.Roots;
        var ignored=db.Excluded;
        db.Roots=original.Where(r=>r!=root).ToList();
        db.Excluded=ignored.Where(f=>!Under(root.Path,f)).ToList();
        var prev=db.Confirmed;db.Confirmed=prev.Where(c=>!Under(root.Path,c.File)).ToList();
        try{db.Save();}catch{db.Confirmed=prev;db.Roots=original;db.Excluded=ignored;throw;}
        foreach(string file in deferred.Keys.Where(f=>Under(root.Path,f)).ToArray())Forget(file);
        foreach(string file in Books.Keys.Where(f=>Under(root.Path,f)).ToArray()){
            Books.Remove(file);Drop(file);
        }
    }
    public void Exclude(Store db,IEnumerable<string> selected){
        var files=selected.Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
        if(files.Any(f=>!Books.ContainsKey(f)))throw new IOException("列表已变化，请重新选择。");
        var old=db.Excluded;
        db.Excluded=old.Union(files,StringComparer.OrdinalIgnoreCase).ToList();
        var prev=db.Confirmed;db.Confirmed=prev.Where(c=>!files.Contains(c.File,StringComparer.OrdinalIgnoreCase)).ToList();
        try{db.Save();}catch{db.Confirmed=prev;db.Excluded=old;throw;}
        foreach(string file in files){Books.Remove(file);Drop(file);}
    }
    void Drop(string file){
        try{Forget(file);File.Delete(Entry(file));Index.Remove(file);}
        catch(Exception e) when(e is IOException or UnauthorizedAccessException){Errors.Add("本地缓存清理失败，请检查目录权限。");}
    }
    public async Task Refresh(Root[] roots,bool deep,CancellationToken ct,IEnumerable<string>? excluded=null,
                              Action<int,int,string,int,int>? progress=null,bool retry=false,Action<Book[],string[]>? publish=null,IReadOnlySet<string>? only=null){
        Directory.CreateDirectory(Cache);
        bool resuming=Paused;
        if(only==null)File.WriteAllText(Marker,"1");
        var ignored=(excluded??[]).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var seen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var failedRoots=new List<string>();
        var files=new List<(string file,Root root)>();
        Errors=[];
        Duplicates=Failed=Remaining=0;
        Phase="检查重复文件";
        foreach(var root in roots){
            try{
                var candidates=only==null?Files(root.Path):only.Where(path=>
                    deferred.TryGetValue(path,out var m)&&m.Original==null&&Hybrid.Allowed(path,root,ignored,true));
                foreach(var path in candidates){
                    ct.ThrowIfCancellationRequested();
                    if((root.OfficeSync||!Office.Supports(path))&&!ignored.Contains(path)&&seen.Add(path))files.Add((path,root));
                }
            }catch(Exception e) when(e is IOException or UnauthorizedAccessException){
                failedRoots.Add(root.Path);Errors.Add(Path.GetFileName(root.Path)+" · 目录不可用，保留索引");
            }
        }
        files.Sort((a,b)=>StringComparer.OrdinalIgnoreCase.Compare(a.file,b.file));
        var pending=new List<(string file,Root root,string stamp)>();
        var originals=new Dictionary<(string,string),Book>();
        if(only!=null){
            foreach(var b in Books.Values)originals.TryAdd((b.Title,b.Digest),b);
        }
        foreach(var (path,root) in files){
            ct.ThrowIfCancellationRequested();
            try{
                string stamp=Stamp(path);
                if(Books.TryGetValue(path,out var b) && b.Stamp==stamp){
                    if(!root.Auto && b.Category!=root.Category || root.Auto && deep)Books[path]=Classified(b,root);
                    originals.TryAdd((b.Title,b.Digest),b);
                    Forget(path);
                    continue;
                }
                if(deferred.TryGetValue(path,out var m) && m.Stamp==stamp){
                    if(m.Original==null && !retry && only==null){
                        Failed++;Errors.Add(Path.GetFileName(path)+" · "+m.Reason);continue;
                    }
                    if(m.Original!=null && seen.Contains(m.Original) && Books.TryGetValue(m.Original,out var source)
                       && source.Digest==m.Digest && Current(source)){Duplicates++;continue;}
                }
                pending.Add((path,root,stamp));
            }catch(Exception e) when(e is IOException or UnauthorizedAccessException){
                Failed++;Errors.Add(Path.GetFileName(path)+" · "+e.Message);
            }
        }
        Phase=retry||only!=null?"重试失败项":resuming?"断点续导":Books.Count==0?"首次导入":"增量同步";
        Remaining=pending.Count;
        // Keep the commit order stable even if one parser finishes early.
        var queued=pending.Select(x=>x.file).ToArray();
        if(pending.Count>0)publish?.Invoke(Books.Values.ToArray(),queued);
        using var reader=new ImportWorker();
        using var second=new ImportWorker();
        CancellationTokenSource? nextToken=null;
        Task<ReadResult>? ahead=null;
        int foreground=-1;
        async Task<ReadResult> Prepare(int n,ImportWorker worker,CancellationToken token){
            try{
                var file=pending[n].file;
                string? hash=Books.GetValueOrDefault(file)?.Digest;
                return await worker.Read(new(file,hash),(page,total)=>{if(Volatile.Read(ref foreground)==n)progress?.Invoke(n+1,pending.Count,Path.GetFileName(file),page,total);},token);
            }catch(Exception ex){return new(Error:ex.Message);}
        }
        var batch=new List<Book>();
        try{
        for(int i=0;i<pending.Count;i++){
            ct.ThrowIfCancellationRequested();
            var (path,root,stamp)=pending[i];
            using var item=nextToken??CancellationTokenSource.CreateLinkedTokenSource(ct);
            nextToken=null;
            Volatile.Write(ref foreground,i);
            try{
                Books.TryGetValue(path,out var old);
                lock(gate)active=item;
                void Report(int page,int count)=>progress?.Invoke(i+1,pending.Count,Path.GetFileName(path),page,count);
                Report(0,0);
                ct.ThrowIfCancellationRequested();
                var ready=ahead;
                ahead=null;
                if(pending.Count>=16 && i+1<pending.Count){
                    nextToken=CancellationTokenSource.CreateLinkedTokenSource(ct);
                    ahead=Prepare(i+1,i%2==0?second:reader,nextToken.Token);
                }
                var value=await (ready??reader.Read(new(path,old?.Digest),Report,item.Token));
                item.Token.ThrowIfCancellationRequested();
                if(value.Error!=null)throw new IOException(value.Error);
                if(Stamp(path)!=stamp)throw new IOException("文件正在修改，稍后重试。");
                var pages=value.Pages??old?.Pages??throw new IOException("缺少解析内容。");
                var manual=deferred.GetValueOrDefault(path)?.ManualCategory;
                var book=new Book(path,root.Category,stamp,value.Digest!,pages,manual);
                if(old==null && originals.TryGetValue((book.Title,book.Digest),out var source)){
                    Remember(new(path,stamp,source.File,book.Digest,null));Duplicates++;continue;
                }
                book=Classified(book,root);
                SaveBook(book);
                originals.TryAdd((book.Title,book.Digest),book);
                Books[path]=book;batch.Add(book);
                Forget(path);
            }catch(Exception e) when(!ct.IsCancellationRequested){
                Failed++;
                if(e is OperationCanceledException && !item.IsCancellationRequested)throw;
                Remember(new(path,stamp,null,null,item.IsCancellationRequested?"已手动跳过":e.Message,deferred.GetValueOrDefault(path)?.ManualCategory));
                Errors.Add(Path.GetFileName(path)+" · "+(item.IsCancellationRequested?"已手动跳过":e.Message));
                Books.Remove(path);
            }finally{lock(gate)active=null;if(!ct.IsCancellationRequested)Remaining--;}
            if(batch.Count>=64){
                Index.Append(batch,ct);batch.Clear();
                if((i+1)%256<64 || i==63)publish?.Invoke(Books.Values.ToArray(),queued[(i+1)..]);
            }
        }
        }finally{nextToken?.Cancel();if(ahead!=null)await ahead;nextToken?.Dispose();}
        ct.ThrowIfCancellationRequested();
        if(only!=null){
            Failed=deferred.Values.Count(m=>m.Original==null);
            Duplicates=deferred.Count-Failed;
            Index.Update(Books,ct);
            return;
        }
        foreach(string file in Books.Keys.Where(f=>!seen.Contains(f)).ToArray()){
            if(failedRoots.Any(root=>Under(root,file)))continue;
            Books.Remove(file);Drop(file);
        }
        foreach(string file in deferred.Keys.Where(f=>!seen.Contains(f)&&!failedRoots.Any(root=>Under(root,f))).ToArray())Forget(file);
        Index.Update(Books,ct);
        File.Delete(Marker);
    }
    public static IEnumerable<Passage> Pieces(Book b){
        var sb=new StringBuilder();int start=0;
        foreach(var page in b.Pages){
            if(sb.Length>0 && (Office.Supports(b.File)||Path.GetExtension(b.File).Equals(".pdf",StringComparison.OrdinalIgnoreCase)||sb.Length+page.Text.Length>520)){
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
