namespace Muse;

// Reuse one isolated reader per scan. A stalled parser or native OCR call can
// be stopped without abandoning the rest of the folder or blocking WPF.
record ReadRequest(string File,string? KnownHash);
record ReadResult(int Page=0,int Count=0,string? Digest=null,List<PageText>? Pages=null,string? Error=null);
sealed class ImportWorker : IDisposable
{
    Process? worker;
    public static async Task<int> Serve(){
        using var input=new StreamReader(Console.OpenStandardInput(),Encoding.UTF8);
        using var output=new StreamWriter(Console.OpenStandardOutput(),new UTF8Encoding(false)){AutoFlush=true};
        void Send(ReadResult value)=>output.WriteLine(JsonSerializer.Serialize(value));
        while(await input.ReadLineAsync() is string line){
            try{
                var req=JsonSerializer.Deserialize<ReadRequest>(line)!;
                if(!Reader.Supported(req.File) || !Path.IsPathFullyQualified(req.File))throw new IOException("不支持的资料路径。");
                if(new FileInfo(req.File).Length>180L*1024*1024)throw new IOException("单个文档上限 180 MB。");
                string hash=await Reader.Hash(req.File,default);
                if(hash==req.KnownHash){Send(new(Digest:hash));continue;}
                var pages=await Reader.Pages(req.File,default,(i,n)=>Send(new(i,n)));
                Send(new(Digest:hash,Pages:pages));
            }catch(Exception ex){Send(new(Error:ex.Message));}
        }
        return 0;
    }
    static Process Start(){
        var info=new ProcessStartInfo(Environment.ProcessPath!){
            UseShellExecute=false,CreateNoWindow=true,RedirectStandardInput=true,RedirectStandardOutput=true,
            StandardInputEncoding=new UTF8Encoding(false),StandardOutputEncoding=Encoding.UTF8
        };
        info.ArgumentList.Add("--library-reader");
        return Process.Start(info)??throw new IOException("无法启动文档解析进程。");
    }
    public void Dispose(){
        var p=worker;worker=null;
        if(p==null)return;
        try{if(!p.HasExited)p.Kill(true);}catch(InvalidOperationException){}
        finally{p.Dispose();}
    }
    public async Task<ReadResult> Read(ReadRequest req,Action<int,int> progress,CancellationToken ct,TimeSpan? timeout=null){
        ct.ThrowIfCancellationRequested();
        worker??=Start();
        var wait=timeout??TimeSpan.FromSeconds(90);
        try{
            await worker.StandardInput.WriteLineAsync(JsonSerializer.Serialize(req)).WaitAsync(wait,ct);
            while(true){
                var line=await worker.StandardOutput.ReadLineAsync().WaitAsync(wait,ct);
                if(line==null)throw new IOException("文档读取意外中断。");
                var answer=JsonSerializer.Deserialize<ReadResult>(line)??throw new IOException("无效的读取结果。");
                if(answer.Page==0)return answer;
                progress(answer.Page,answer.Count);
            }
        }catch(TimeoutException){Dispose();throw new IOException("连续 90 秒无进展，已跳过。");}
        catch{Dispose();throw;}
    }
}
