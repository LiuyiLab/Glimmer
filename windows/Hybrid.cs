using Windows.Storage;
using Windows.Storage.Search;
namespace Muse;

static class Office {
    public static bool Supports(string f)=>Path.GetExtension(f).ToLowerInvariant() is ".xls" or ".xlsx" or ".ppt" or ".pptx";
    public static async Task<List<PageText>> Read(string file,CancellationToken ct){
        var start=new ProcessStartInfo(Path.Combine(AppContext.BaseDirectory,"glimmer-office.exe")){
            UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,StandardOutputEncoding=Encoding.UTF8
        };
        start.ArgumentList.Add(file);
        using var proc=Process.Start(start)??throw new IOException("无法启动 Office 读取器。");
        using var deadline=CancellationTokenSource.CreateLinkedTokenSource(ct);
        deadline.CancelAfter(TimeSpan.FromSeconds(25));
        try{
            string raw=await proc.StandardOutput.ReadToEndAsync(deadline.Token);
            await proc.WaitForExitAsync(deadline.Token);
            if(proc.ExitCode!=0)throw new InvalidDataException("Office 文件无正文、已加密、过大或格式不受支持。");
            var rows=JsonSerializer.Deserialize<string[][]>(raw)??throw new InvalidDataException();
            return rows.Select((row,i)=>new PageText(i+1,row[0]+" · "+row[1])).ToList();
        }catch(OperationCanceledException) when (!ct.IsCancellationRequested){throw new IOException("Office 读取超时。");}
        finally{if(!proc.HasExited)proc.Kill(true);}
    }
}

static class Hybrid {
    public static bool Allowed(string path,Root root,ISet<string> excluded,bool original=false){
        try{
            string dir=Path.TrimEndingDirectorySeparator(Path.GetFullPath(root.Path));
            string full=Path.GetFullPath(path);
            if(!Path.IsPathFullyQualified(path)||!full.Equals(path,StringComparison.OrdinalIgnoreCase)||
               !Library.Under(dir,full)||full.StartsWith(@"\\")||full[2..].Contains(':')||
               excluded.Contains(full)||!Reader.Supported(full)||!File.Exists(full)||
               Path.GetFileName(full).StartsWith("~$")||(!original&&new FileInfo(full).Length>32*1024*1024))return false;
            for(string? current=full;current!=null;current=Path.GetDirectoryName(current)){
                if((File.GetAttributes(current)&(System.IO.FileAttributes.ReparsePoint|System.IO.FileAttributes.Offline|System.IO.FileAttributes.Hidden|System.IO.FileAttributes.System))!=0)return false;
                if(current.Equals(dir,StringComparison.OrdinalIgnoreCase))return true;
            }
        }catch(Exception ex) when(ex is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException){}
        return false;
    }
    static string[] Keywords(string query){
        var words=Regex.Matches(Regex.Replace(query,@"请问|查一下|帮我|查找|搜索|这学期|我的|资料库|有哪些|是什么|在哪|关于|的|和|请|找|里|中有"," "),@"[a-zA-Z0-9\u3400-\u9fff]{2,32}").Select(m=>m.Value).ToList();
        if(Regex.IsMatch(query,"课表|哪些课|教学安排|授课|课程表|课程安排"))words.AddRange(["课表","教学进度","授课安排","课程表","教学任务"]);
        return words.Distinct().Take(10).ToArray();
    }
    static async Task<string[]> Indexed(string dir,string[] words,CancellationToken ct){
        var folder=await StorageFolder.GetFolderFromPathAsync(dir).AsTask(ct);
        var opts=new QueryOptions(CommonFileQuery.DefaultQuery,Reader.Types){
            FolderDepth=FolderDepth.Deep,IndexerOption=IndexerOption.OnlyUseIndexer,
            ApplicationSearchFilter=string.Join(" OR ",words.Select(w=>$"(System.FileName:~\"{w}\" OR System.Search.Contents:~\"{w}\")"))
        };
        var results=folder.CreateFileQueryWithOptions(opts);
        var rows=await results.GetFilesAsync(0,120).AsTask(ct);
        return rows.Select(f=>f.Path).ToArray();
    }
    public static async Task<List<Passage>> Supplement(List<Passage> local,Dictionary<string,Book> books,
        Root[] roots,IEnumerable<string> removed,string query,CancellationToken ct){
        var words=Keywords(query);
        if(roots.Length==0||words.Length==0)return local;
        var excluded=new HashSet<string>(removed,StringComparer.OrdinalIgnoreCase);
        excluded.UnionWith(books.Keys);
        var options=new List<(string file,Root root,int rank)>();
        var clock=Stopwatch.StartNew();
        foreach(var root in roots){
            if(clock.ElapsedMilliseconds>2400)break;
            ct.ThrowIfCancellationRequested();
            try{
                if(!Path.IsPathFullyQualified(root.Path)||root.Path.StartsWith(@"\\")||
                   (File.GetAttributes(root.Path)&(System.IO.FileAttributes.ReparsePoint|System.IO.FileAttributes.Offline))!=0)continue;
                string[] paths=[];
                using var wait=CancellationTokenSource.CreateLinkedTokenSource(ct);
                wait.CancelAfter(1200);
                try{paths=await Indexed(root.Path,words,wait.Token);}
                catch(Exception) when(!ct.IsCancellationRequested){} // Windows Search can be disabled.
                void Add(string f,bool indexed){
                    int score=words.Where(w=>Path.GetFileName(f).Contains(w,StringComparison.OrdinalIgnoreCase)).Sum(w=>w.Length);
                    if((score>0||indexed)&&Allowed(f,root,excluded)){
                        excluded.Add(f);options.Add((f,root,score));
                    }
                }
                foreach(var f in paths)Add(f,true);
                if(options.Count<6)foreach(var f in Library.Files(root.Path).Take(16000)){
                    ct.ThrowIfCancellationRequested();
                    if(clock.ElapsedMilliseconds>2400)break;
                    Add(f,false);
                }
            }catch(Exception e) when(e is IOException or UnauthorizedAccessException or ArgumentException){}
        }
        var extra=new List<Book>();
        using var reader=new ImportWorker();
        var skip=removed.ToHashSet(StringComparer.OrdinalIgnoreCase);
        var hashes=books.Values.Select(b=>b.Digest).ToHashSet();
        foreach(var (path,root,score) in options.OrderByDescending(v=>v.rank).ThenByDescending(v=>Path.GetFileName(v.file),StringComparer.Ordinal).Take(6)){
            ct.ThrowIfCancellationRequested();
            if(clock.ElapsedMilliseconds>6500||!Allowed(path,root,skip))continue;
            try{
                string stamp=Library.Stamp(path);
                using var budget=CancellationTokenSource.CreateLinkedTokenSource(ct);
                budget.CancelAfter(3000);
                var result=await reader.Read(new(path,null),(_,_)=>{},budget.Token);
                if(result.Pages is not {Count:>0} pages||result.Digest is not string hash||!Allowed(path,root,skip)||
                   Library.Stamp(path)!=stamp||!hashes.Add(hash))continue;
                extra.Add(new(path,root.Category,stamp,hash,pages));
            }catch(Exception ex) when(!ct.IsCancellationRequested && (ex is IOException or UnauthorizedAccessException or OperationCanceledException or JsonException)){}
        }
        ct.ThrowIfCancellationRequested();
        var matches=Library.Search(extra,query+" "+string.Join(" ",words));
        return matches.Take(2).Concat(local.Take(4)).Concat(matches.Skip(2)).Concat(local.Skip(4)).Distinct().Take(9).ToList();
    }
}
