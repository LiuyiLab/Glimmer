using System.Net;
using System.Net.Http.Headers;
using System.Net.Sockets;
using System.Reflection;

namespace Muse;

record Asset(string Kind, string Name, long Bytes, string Digest, string Url)
{
    public static readonly Asset[] All = Read();
    static Asset[] Read()
    {
        using var sr = new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream("MuseGlimmer.models.tsv")!);
        return sr.ReadToEnd().Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(line =>
        {
            var a = line.TrimEnd('\r').Split('\t');
            return new Asset(a[0], a[1], long.Parse(a[2].Replace("_","")), a[3], a[4]);
        }).ToArray();
    }
    public static Asset[] Select(string group,bool fast,bool gpu) => All.Where(a =>
        (group is "gguf" or "qwen" or "q4" or "q9") ? (a.Kind==group && (fast || !a.Name.StartsWith("dflash-"))) ||
        a.Kind==(gpu?"vulkan":"cpu") : a.Kind==group).OrderBy(x=>x.Kind is "cpu" or "vulkan").ToArray();
    public string Target(string folder) => Path.Combine(Kind switch {
        "cpu" or "vulkan" => Path.Combine(Store.Home,"engine"),
        "gguf" => folder, _ => Path.Combine(folder,Kind.ToUpperInvariant())
    }, Name);
    public long Remaining(string folder)
    {
        var name=Target(folder);
        if(File.Exists(name)) return new FileInfo(name).Length==Bytes ? 0 : Bytes;
        var tmp=new FileInfo(name+".part");
        return tmp.Exists && tmp.Length<=Bytes ? Bytes-tmp.Length : Bytes;
    }
    public async Task<bool> Valid(string path,CancellationToken ct)
    {
        using var stream=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.Read,524288,true);
        if(stream.Length!=Bytes) return false;
        using var hash=IncrementalHash.CreateHash(Digest.Length==64 ? HashAlgorithmName.SHA256 : HashAlgorithmName.SHA1);
        if(Digest.Length==40) hash.AppendData(Encoding.ASCII.GetBytes($"blob {Bytes}\0"));
        byte[] buf=new byte[524288];
        int n;
        while((n=await stream.ReadAsync(buf,ct))>0) hash.AppendData(buf,0,n);
        return Convert.ToHexString(hash.GetHashAndReset()).Equals(Digest,StringComparison.OrdinalIgnoreCase);
    }
    public async Task InstallLocal(string source,string folder,CancellationToken ct){
        string dest=Target(folder),input=Path.Combine(source,Name);
        if(File.Exists(dest)){
            if(!await Valid(dest,ct))throw new IOException("已有文件未通过校验，未覆盖 "+Name);
            return;
        }
        if(!File.Exists(input)||File.GetAttributes(input).HasFlag(FileAttributes.ReparsePoint)||new FileInfo(input).Length!=Bytes)
            throw new IOException("文件缺失或长度错误 "+Name);
        Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
        string tmp=dest+"."+Guid.NewGuid().ToString("N")+".manual";
        try{
            await using(var read=File.OpenRead(input))
            await using(var write=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None,524288,true)){
                await read.CopyToAsync(write,ct);
            }
            if(!await Valid(tmp,ct))throw new IOException("文件校验失败 "+Name);
            ct.ThrowIfCancellationRequested();
            File.Move(tmp,dest);
        }finally{File.Delete(tmp);}
    }
    static readonly HttpClient Net=new(){Timeout=TimeSpan.FromMinutes(3)};
    public async Task Fetch(string folder,Action<long> add,CancellationToken ct,HttpClient? client=null)
    {
        string path=Target(folder),partial=path+".part";
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        if(File.Exists(path)){
            if(!await Valid(path,ct)) throw new IOException($"已有 {Name} 校验失败。请移走该文件后重试，原文件已保留。");
            return;
        }
        for(int attempt=0;;attempt++){
            ct.ThrowIfCancellationRequested();
            long offset=File.Exists(partial)?new FileInfo(partial).Length:0;
            if(offset>Bytes) throw new IOException($"请移走过大的 {Name}.part 后重试。");
            if(offset==Bytes) break;
            try{
                using var req=new HttpRequestMessage(HttpMethod.Get,Url);
                if(offset>0) req.Headers.Range=new RangeHeaderValue(offset,null);
                using var response=await (client??Net).SendAsync(req,HttpCompletionOption.ResponseHeadersRead,ct);
                response.EnsureSuccessStatusCode();
                if(response.RequestMessage?.RequestUri?.Scheme=="http") throw new InvalidDataException("下载连接不安全。");
                if(response.StatusCode==HttpStatusCode.PartialContent){
                    var range=response.Content.Headers.ContentRange;
                    if(range?.From!=offset || range.Length!=Bytes) throw new InvalidDataException("服务器续传范围不匹配。");
                } else { add(-offset); offset=0; }
                await using var input=await response.Content.ReadAsStreamAsync(ct);
                await using var file=new FileStream(partial,offset>0?FileMode.Append:FileMode.Create,FileAccess.Write,FileShare.None,262144,true);
                byte[] buf=new byte[262144];
                using var idle=CancellationTokenSource.CreateLinkedTokenSource(ct);
                while(true){
                    idle.CancelAfter(TimeSpan.FromSeconds(75));
                    int n=await input.ReadAsync(buf,idle.Token);
                    if(n==0) break;
                    if(file.Length+n>Bytes) throw new InvalidDataException("下载文件超出预期大小。");
                    await file.WriteAsync(buf.AsMemory(0,n),ct);
                    add(n);
                }
                if(file.Length!=Bytes) throw new IOException("下载中断");
                break;
            } catch(Exception e) when (!ct.IsCancellationRequested && attempt<3 && e is HttpRequestException or IOException or OperationCanceledException){
                await Task.Delay(1200<<attempt,ct);
            }
        }
        if(!await Valid(partial,ct)){
            File.Move(partial,partial+".invalid-"+Guid.NewGuid().ToString("N"));
            throw new IOException($"{Name} 校验失败，已隔离，请重新下载。");
        }
        File.Move(partial,path);
    }
}
sealed class Engine : IDisposable
{
    public const string Model="Muse-Glimmer-1.5-30B";
    public const string Qwen="Qwen3.5-27B";
    public string Active {get;private set;}=Model;
    public static bool Installed(string group,string folder,bool fast,bool gpu)=>
        Asset.Select(group,fast,gpu).All(a=>File.Exists(a.Target(folder)) && new FileInfo(a.Target(folder)).Length==a.Bytes);
    public static string Prefer(string question,bool visual,bool review)=>
        visual || review || Regex.IsMatch(question,"精读|看图|图片|图表|扫描|影像|逐页|文献|论文|研究方法|样本量|临床试验|系统评价|循证|交叉核对|跨文档|全文") ? Model : Qwen;
    public static string Choose(string requested,bool muse,bool qwen)=>
        requested==Qwen && !qwen && muse ? Model:requested==Model && !muse && qwen ? Qwen:requested;
    public const string Small="Qwen3.5-4B", Medium="Qwen3.5-9B";
    public static string CompactName(string key)=>key=="q4"?Small:Medium;
    DateTime lastUse=DateTime.UtcNow;
    public bool InStudy {get;set;}
    public void Touch()=>lastUse=DateTime.UtcNow;
    public bool ReleaseIdle(int minutes,DateTime now){
        if(!Ready||InStudy||now-lastUse<TimeSpan.FromMinutes(minutes))return false;
        Stop();return true;
    }
    public Task Route(Store db,string desired,Action<string> status,CancellationToken ct){
        ct.ThrowIfCancellationRequested();
        var selected=Choose(desired,Installed("gguf",db.Folder,db.Fast,db.Gpu),Installed("qwen",db.Folder,false,db.Gpu));
        var preference=LibraryMode.Load(db.ActiveId);
        if(preference.Choice=="off")throw new IOException("本库为无模型模式。请在轻量与隐私选择模型。");
        if(preference.Compact)selected=CompactName(preference.Choice);
        if(Ready && Active==selected)return Task.CompletedTask;
        return Start(db.Folder,db.Fast,db.Gpu,status,ct,selected);
    }
    string? session;
    Process? child;
    readonly HttpClient http=new(new HttpClientHandler{UseProxy=false,AllowAutoRedirect=false}){Timeout=Timeout.InfiniteTimeSpan};
    public bool Ready => child!=null && !child.HasExited && ready;
    bool ready;
    public void Stop(){
        ready=false;
        if(child!=null){
            try{if(!child.HasExited){child.Kill(true);if(!child.WaitForExit(10000))throw new IOException("模型仍在退出，请稍后重试。");}}catch(InvalidOperationException){}
            child.Dispose(); child=null;
            if(session!=null){
                try { Directory.Delete(session,true); } catch(IOException){}catch(UnauthorizedAccessException){}
                session=null;
            }
        }
    }
    public void Dispose(){ Stop();http.Dispose(); }
    public async Task Start(string folder,bool fast,bool gpu,Action<string> status,CancellationToken ct,string selected=Model)
    {
        Stop();
        Active=selected;
        if(Active!=Model)fast=false;
        var assets=Asset.Select(Active switch {Small=>"q4",Medium=>"q9",Qwen=>"qwen",_=>"gguf"},fast,gpu);
        foreach(var a in assets){
            status("核验文件 · "+a.Name);
            if(!File.Exists(a.Target(folder)) || !await a.Valid(a.Target(folder),ct))
                throw new InvalidDataException("请先在模型向导中下载或检查 "+a.Name);
        }
        string zip=assets.Single(x=>x.Kind is "cpu" or "vulkan").Target(folder);
        string dir=Path.Combine(Store.Home,"engine","session-"+Guid.NewGuid().ToString("N"));
        session=dir;
        ZipFile.ExtractToDirectory(zip,dir);
        string exe=Directory.EnumerateFiles(dir,"llama-server.exe",SearchOption.AllDirectories).Single();
        var args=Active is Small or Medium ? new List<string>{"-m",assets[0].Target(folder),"-ngl",gpu?"999":"0","-c","8192","-np","1","--reasoning","off"}:new List<string>{"-m",assets[0].Target(folder),"--mmproj",assets[1].Target(folder),"--image-max-tokens","4096","-ngl",gpu?"999":"0","-c","8192","-np","1"};
        if(Active==Qwen) args.AddRange(["--reasoning","off","--image-min-tokens","1024"]);
        else if(Active==Model) args.AddRange(["--chat-template-kwargs","{\"reasoning_effort\":\"low\"}"]);
        if(fast) args.AddRange(["--model-draft",assets[2].Target(folder),"--spec-type","draft-dflash","--spec-draft-n-max","15","-ngld",gpu?"999":"0"]);
        status("正在加载 "+Active+"…");
        await Launch(exe,args,ct,selected);
    }
    public async Task Launch(string exe,IEnumerable<string> arguments,CancellationToken ct,string selected=Model)
    {
        if(child!=null) Stop();
        Active=selected;
        using var listener=new TcpListener(IPAddress.Loopback,0);
        listener.Start();
        int port=((IPEndPoint)listener.LocalEndpoint).Port;
        listener.Stop();
        string auth=Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        host=$"http://127.0.0.1:{port}";
        http.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",auth);
        var info=new ProcessStartInfo(exe){UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=Path.GetDirectoryName(exe)!};
        foreach(var arg in new[]{"--offline","--host","127.0.0.1","--port",port.ToString(),"--cors-origins","localhost","--no-webui","--alias",Active,"--api-key",auth}.Concat(arguments))
            info.ArgumentList.Add(arg);
        ct.ThrowIfCancellationRequested();
        child=Process.Start(info)??throw new IOException("无法启动本机引擎。");
        try{
            for(int i=0;i<900;i++){
                ct.ThrowIfCancellationRequested();
                if(child.HasExited) throw new IOException("引擎启动失败。请检查内存、VC++ x64 运行库，切回 CPU 并关闭 DFlash 后重试。");
                try{
                    using var resp=await http.GetAsync(host+"/health",ct);
                    if(resp.IsSuccessStatusCode){
                        var models=await http.GetStringAsync(host+"/v1/models",ct);
                        if(models.Contains(Active)){ready=true;Touch();return;}
                    }
                }catch(HttpRequestException){}
                await Task.Delay(500,ct);
            }
            throw new TimeoutException("模型载入超时，请检查可用内存。");
        }catch{Stop();throw;}
    }
    string host="";
    public async Task<string> Ask(IEnumerable<object> messages,Action<string> delta,CancellationToken ct,int budget=1800)
    {
        if(!Ready) throw new InvalidOperationException("请先连接模型。");
        var json=JsonSerializer.Serialize(new {model=Active,messages,stream=true,temperature=0.25,max_tokens=budget,chat_template_kwargs=Active!=Model ? (object)new {enable_thinking=false}:new {reasoning_effort="low"}});
        using var req=new HttpRequestMessage(HttpMethod.Post,host+"/v1/chat/completions"){Content=new StringContent(json,Encoding.UTF8,"application/json")};
        using var res=await http.SendAsync(req,HttpCompletionOption.ResponseHeadersRead,ct);
        if(!res.IsSuccessStatusCode) throw new IOException($"本机引擎返回 {(int)res.StatusCode}，请缩短对话或减少图片后重试。");
        using var reader=new StreamReader(await res.Content.ReadAsStreamAsync(ct));
        var answer=new StringBuilder();
        while(await reader.ReadLineAsync(ct) is string line){
            if(!line.StartsWith("data:")) continue;
            var item=line[5..].Trim();
            if(item=="[DONE]") break;
            using var data=JsonDocument.Parse(item);
            if(data.RootElement.TryGetProperty("error",out _)) throw new IOException("引擎生成中断，请重新提问。");
            if(!data.RootElement.TryGetProperty("choices",out var choices) || choices.GetArrayLength()==0)continue;
            if(choices[0].GetProperty("delta").TryGetProperty("content",out var content) && content.GetString() is string part){
                answer.Append(part);delta(part);
            }
        }
        if(answer.Length==0) throw new IOException("模型没有返回正文，请重试。");
        Touch();return answer.ToString();
    }
}
