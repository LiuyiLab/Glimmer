using Microsoft.Win32;
using System.Windows.Threading;
using System.Runtime.InteropServices;
namespace Muse;
public partial class Shell : Window
{
    readonly Store db;
    readonly Engine engine=new();
    Library lib;
    readonly DispatcherTimer timer=new(){Interval=TimeSpan.FromSeconds(3)};
    readonly List<FileSystemWatcher> watchers=[];
    string[] watched=[];
    int dirty;
    DateTime checkDue=DateTime.UtcNow.AddMinutes(5);
    void WatchFolders(){
        if(preview)return;
        var paths=db.Roots.Select(r=>r.Path).ToArray();
        if(paths.SequenceEqual(watched)&&watchers.Count==paths.Length)return;
        foreach(var w in watchers)w.Dispose();
        watchers.Clear();watched=paths;
        foreach(var dir in paths){
            try{
                if(!Directory.Exists(dir))continue;
                var w=new FileSystemWatcher(dir){IncludeSubdirectories=true,
                    NotifyFilter=NotifyFilters.FileName|NotifyFilters.DirectoryName|NotifyFilters.LastWrite|NotifyFilters.Size};
                void Flag(object sender,FileSystemEventArgs args)=>Interlocked.Exchange(ref dirty,1);
                w.Created+=Flag;w.Changed+=Flag;w.Deleted+=Flag;w.Renamed+=Flag;
                w.Error+=(_,_)=>Interlocked.Exchange(ref dirty,1);
                w.EnableRaisingEvents=true;watchers.Add(w);
            }catch(Exception e) when(e is IOException or ArgumentException or UnauthorizedAccessException){}
        }
    }
    CancellationTokenSource? task;
    ThreadLog current;
    string? attachment;
    bool initialized,closing,preview;
    readonly int ram=(int)Math.Round(GC.GetGCMemoryInfo().TotalAvailableMemoryBytes/1073741824.0);
    static Brush ColorOf(string color)=>(Brush)new BrushConverter().ConvertFromString(color)!;
    static string GB(long bytes)=>$"{bytes/1e9:0.0} GB";
    static readonly string[] groups=["gguf","int4","bf16","qwen"];
    string Group=>groups[Math.Max(0,Edition.SelectedIndex)];
    bool Runnable=>Group is "gguf" or "qwen";
    Asset[] Plan=>Asset.Select(Group,db.Fast,db.Gpu);
    internal Shell(Store state,bool demo=false){
        db=state;lib=new Library(db.ActiveId);preview=demo;current=db.Chats[0];
        InitializeComponent();
        Fast.IsChecked=db.Fast; GPU.IsChecked=db.Gpu;
        initialized=true;UpdateHistory();RenderChat();RenderLibrary();Inspect();Navigate(Setup);
        if(preview)return;
        timer.Tick+=async (_,_)=>{
            if(task==null && engine.Ready && engine.ReleaseIdle(LibraryMode.Load(db.ActiveId).Idle,DateTime.UtcNow))Inspect();
            if(task!=null||Paused||selecting||db.Roots.Count==0)return;
            if(Interlocked.Exchange(ref dirty,0)==0 && DateTime.UtcNow<checkDue)return;
            checkDue=DateTime.UtcNow.AddMinutes(watchers.Count==db.Roots.Count?5:1);
            await Sync(false);
        };
        Loaded+=async (_,_)=>{
            if(db.Roots.Count>0){
                await Run("读取已保存的本机索引…",async ct=>{
                    await Task.Run(()=>lib.Restore(db),ct);
                    RenderLibrary();
                    if(!Paused)await RefreshBooks(false,ct);
                });
            }
            if(!closing)timer.Start();
        };
        Closing+=(_,e)=>{
            if(task!=null){e.Cancel=true;closing=true;task.Cancel();return;}
            try{db.Save();}catch(Exception ex){e.Cancel=true;Warn(ex.Message);return;}
            timer.Stop();foreach(var watcher in watchers)watcher.Dispose();engine.Dispose();CleanSession();
        };
        CleanSession();
    }
    static void CleanSession(){
        var dir=Path.Combine(Store.Home,"engine");
        if(!Directory.Exists(dir))return;
        foreach(var s in Directory.EnumerateDirectories(dir,"session-*")){
            if(!Guid.TryParseExact(Path.GetFileName(s)[8..],"N",out _))continue;
            try{if(!File.GetAttributes(s).HasFlag(FileAttributes.ReparsePoint)) Directory.Delete(s,true);}catch(IOException){}catch(UnauthorizedAccessException){}
        }
    }
    void Warn(string msg)=>MessageBox.Show(this,msg,"Glimmer",MessageBoxButton.OK,MessageBoxImage.Information);
    void Navigate(UIElement panel){
        foreach(var pair in new (UIElement page,Button btn)[]{(Chat,ChatNav),(Setup,SetupNav),(LibraryView,LibNav)}){
            bool show=pair.page==panel;
            pair.page.Visibility=show?Visibility.Visible:Visibility.Collapsed;
            pair.btn.Background=show?ColorOf("#E1E7FC"):Brushes.Transparent;
            pair.btn.FontWeight=show?FontWeights.SemiBold:FontWeights.Normal;
        }
    }
    void ChatView(object sender,RoutedEventArgs e)=>Navigate(Chat);
    void LibView(object sender,RoutedEventArgs e)=>Navigate(LibraryView);
    void SetupView(object sender,RoutedEventArgs e)=>Navigate(Setup);
    void Cancel(object sender,RoutedEventArgs e)=>task?.Cancel();
    void Note(string s){ if(!closing)WorkNote.Text=s; }
    async Task Run(string title,Func<CancellationToken,Task> action,bool download=false){
        if(task!=null){Warn("当前任务进行中，请等待完成或先停止。");return;}
        using var cts=new CancellationTokenSource();task=cts;
        WorkBar.Visibility=Visibility.Visible;
        Abort.Content=download?"暂停":"停止";Meter.IsIndeterminate=!download;Meter.Value=0;
        History.IsEnabled=Setup.IsEnabled=AddFile.IsEnabled=SendBtn.IsEnabled=Connection.IsEnabled=Sources.IsEnabled=CatalogBar.IsEnabled=LibraryTools.IsEnabled=Batch.IsEnabled=false;
        Note(title);
        try{await action(cts.Token);}
        catch(OperationCanceledException){if(!closing)Status.Text=download?"已暂停，可续传":"任务已停止";}
        catch(Exception ex){if(!closing)Warn(ex.Message);}
        finally{
            WorkBar.Visibility=Visibility.Collapsed;task=null;
            History.IsEnabled=Setup.IsEnabled=AddFile.IsEnabled=SendBtn.IsEnabled=Connection.IsEnabled=Sources.IsEnabled=CatalogBar.IsEnabled=LibraryTools.IsEnabled=Batch.IsEnabled=true;
            Inspect();
            if(closing) Close();
        }
    }
    bool Supported=>CpuSupported && ram>=20;
    bool CpuSupported=>OperatingSystem.IsWindowsVersionAtLeast(10,0,19041)&&RuntimeInformation.OSArchitecture==Architecture.X64 && System.Runtime.Intrinsics.X86.Avx2.IsSupported;
    bool Complete=>Engine.Installed(Group,db.Folder,db.Fast,db.Gpu);
    void Inspect(){
        if(!initialized)return;
        var set=Plan;
        long total=set.Sum(x=>x.Bytes),left=set.Sum(x=>x.Remaining(db.Folder));
        string storage="空间待检测";
        try{storage=GB(new DriveInfo(Path.GetPathRoot(db.Folder)!).AvailableFreeSpace)+" 可用";}catch{}
        Machine.Text=preview?"Windows x64    ·    设备与空间检测示例":$"Windows {RuntimeInformation.OSArchitecture}    ·    {ram} GB 内存    ·    {storage}";
        Advice.Text=preview?"推荐 GGUF 4bit，先用 CPU 连接。首次完整下载建议预留 23 GB。":
            !Supported?"需要 Windows 10 2004 或更新版、x64、AVX2、至少 20 GB 内存。此限制针对大模型。轻量与隐私可用小模型或无模型。":
            ram<32?"内存偏紧。推荐 GGUF 标准版，关闭 DFlash，先退出其他大型应用。":"推荐 GGUF 4bit，先用 CPU 连接。独立显卡可尝试 Vulkan，速度取决于驱动和显存。";
        Location.Text=preview?"模型文件夹  /  Muse-Glimmer-1.5-30B-GGUF":db.Folder;
        Options.Visibility=Runnable?Visibility.Visible:Visibility.Collapsed;
        SizeInfo.Text=preview?"完整下载约 17.4 GB，包含 Windows CPU 引擎和视觉组件。":$"完整大小 {GB(total)}   ·   待下载 {GB(left)}   ·   "+(Runnable?(Complete?"组件已找到，连接时校验":"同步下载 Windows 引擎"):"仅下载权重与配套文件");
        Download.Content=left==0?"校验文件":left<total?"继续下载":"开始下载";
        Download.IsEnabled=Consent.IsChecked==true;
        LoadModel.IsEnabled=Runnable&&Complete&&Supported&&!engine.Ready;
        Status.Text=engine.Ready?engine.Active==Engine.Model?"Muse 就绪":engine.Active:Complete?"组件已找到":"等待配置";
        Light.Fill=ColorOf(engine.Ready?"#18A77A":"#E1A054");
        Connection.Content=engine.Ready?"断开连接":"连接模型";
        GPU.IsEnabled=!engine.Ready; Fast.IsEnabled=!engine.Ready && Group=="gguf";
        Fast.Visibility=Group=="gguf"?Visibility.Visible:Visibility.Collapsed;
    }
    void ChangeEdition(object s,SelectionChangedEventArgs e){if(initialized){Consent.IsChecked=false;Inspect();}}
    void ChangeConsent(object s,RoutedEventArgs e)=>Inspect();
    void OptionsChanged(object s,RoutedEventArgs e){
        db.Gpu=GPU.IsChecked==true;db.Fast=Fast.IsChecked==true;Inspect();
    }
    void Recheck(object s,RoutedEventArgs e)=>Inspect();
    void ChooseFolder(object s,RoutedEventArgs e){
        if(engine.Ready){Warn("请先断开当前模型。");return;}
        var picker=new OpenFolderDialog{Title="选择保存模型或已有 GGUF 文件的文件夹"};
        if(picker.ShowDialog(this)==true){db.Folder=picker.FolderName;db.Save();Inspect();}
    }
    void Help(object s,RoutedEventArgs e){
        var local=Path.Combine(AppContext.BaseDirectory,"Guide.html");
        Open(File.Exists(local)?local:"https://github.com/LiuyiLab/Glimmer");
    }
    void Open(string path){try{Process.Start(new ProcessStartInfo(path){UseShellExecute=true});}catch(Exception ex){Warn(ex.Message);}}
    void License(object s,RoutedEventArgs e)=>Open(Group=="qwen"?"https://huggingface.co/unsloth/Qwen3.5-27B-GGUF":"https://huggingface.co/meta-models/"+Engine.Model+(Group=="bf16"?"":"-"+Group.ToUpperInvariant()));
    void ManualLinks(object s,RoutedEventArgs e)=>Open("https://github.com/LiuyiLab/Glimmer/blob/main/docs/models.md");
    async void ManualInstall(object s,RoutedEventArgs e){
        if(Consent.IsChecked!=true){Warn("请先阅读并同意模型许可。");return;}
        if(engine.Ready){Warn("请先断开当前模型。");return;}
        var picker=new OpenFolderDialog{Title="选择含模型、视觉组件和对应引擎压缩包的下载文件夹"};
        if(picker.ShowDialog(this)!=true)return;
        var plan=Plan;string path=db.Folder,source=picker.FolderName;db.Save();
        bool ok=false;
        await Run("正在本机安装…",async ct=>{
            foreach(var a in plan){
                Note("正在本机复制与校验 · "+a.Name);
                await a.InstallLocal(source,path,ct);
            }
            ok=true;
        });
        if(ok&&!closing)Warn(Runnable?"本机安装通过校验，点击「连接模型」即可使用。":"已校验文件，此格式需其他推理环境。");
    }
    async void DownloadClick(object s,RoutedEventArgs e){
        if(Consent.IsChecked!=true)return;
        if(Runnable&&!Supported){Warn(Advice.Text);return;}
        var plan=Plan; string path=db.Folder; db.Save();
        bool ok=false;
        await Run("正在核验已有文件…",async ct=>{
            foreach(var drive in plan.GroupBy(a=>Path.GetPathRoot(a.Target(path))!)){
                if(new DriveInfo(drive.Key).AvailableFreeSpace<drive.Sum(x=>x.Remaining(path))+1_000_000_000)
                    throw new IOException($"磁盘 {drive.Key} 空间不足，请更换位置或清理空间。");
            }
            long total=plan.Sum(a=>a.Bytes),start=total-plan.Sum(a=>a.Remaining(path)),done=start;
            var clock=Stopwatch.StartNew();
            var tick=new DispatcherTimer{Interval=TimeSpan.FromMilliseconds(400)};
            tick.Tick+=(_,_)=>{
                long val=Interlocked.Read(ref done);
                Meter.Value=100.0*val/total;
                Note($"下载与校验   {GB(val)} / {GB(total)}     ·     {Math.Max(0,val-start)/1e6/Math.Max(1,clock.Elapsed.TotalSeconds):0.0} MB/s     ·     {Meter.Value:0.0}%");
            };
            tick.Start();
            try{
                await Parallel.ForEachAsync(plan,new ParallelOptions{MaxDegreeOfParallelism=3,CancellationToken=ct},(a,t)=>new ValueTask(a.Fetch(path,n=>Interlocked.Add(ref done,n),t)));
                ok=true;
            }finally{tick.Stop();}
        },true);
        if(ok&&!closing)Warn(Runnable?"文件校验通过。点击「连接模型」开始使用。":"文件已校验。此格式需配合其他推理环境使用。");
    }
    void ConnectClick(object s,RoutedEventArgs e){
        if(engine.Ready){engine.Stop();CleanSession();Inspect();return;}
        if(!Runnable)Edition.SelectedIndex=0;
        if(!Complete && Engine.Installed("qwen",db.Folder,false,db.Gpu))Edition.SelectedIndex=3;
        if(!Complete||!Supported){Navigate(Setup);Inspect();return;}
        StartModel(s,e);
    }
    async void StartModel(object s,RoutedEventArgs e){
        if(LibraryMode.Load(db.ActiveId).Choice!="auto"){Warn("本库选择了轻量或无模型模式，请在「轻量与隐私」中切回自动后再手动加载大模型。");return;}
        if(!Runnable||!Supported||!Complete||engine.Ready)return;
        db.Save();
        await Run("检查本地组件…",async ct=>{
            await engine.Start(db.Folder,db.Fast,db.Gpu,Note,ct,Group=="qwen"?Engine.Qwen:Engine.Model);
            Navigate(Chat);Prompt.Focus();
        });
    }
}
