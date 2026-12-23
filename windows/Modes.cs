using Microsoft.Win32;
using System.Net.Http.Headers;
namespace Muse;

sealed class LibraryMode {
    public string Policy {get;set;}="local";
    public string Address {get;set;}="";
    public string RemoteModel {get;set;}="";
    public bool Mcp {get;set;}
    public string Choice {get;set;}="auto";
    public int Idle {get;set;}=5;
    public List<string[]> Links {get;set;}=[];
    public bool Compact=>Choice is "q4" or "q9";
    static string FileFor(Guid scope)=>Path.Combine(Store.Home,"Modes",scope.ToString("N")+".settings");
    public static LibraryMode Load(Guid scope){
        try{return JsonSerializer.Deserialize<LibraryMode>(File.ReadAllBytes(FileFor(scope)))??new();}
        catch(Exception e) when(e is IOException or UnauthorizedAccessException or JsonException){return new();}
    }
    public void Save(Guid scope){
        var file=FileFor(scope);Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        string tmp=file+"."+Guid.NewGuid().ToString("N");
        try{File.WriteAllBytes(tmp,JsonSerializer.SerializeToUtf8Bytes(this));File.Move(tmp,file,true);}
        finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    public bool Allowed(){
        if(Policy is not ("lan" or "cloud")||Address.Length>400||
            !Regex.IsMatch(RemoteModel,@"\A[A-Za-z0-9][A-Za-z0-9_./:+-]{0,119}\z"))return false;
        var match=Regex.Match(Address,@"\A(https?)://([A-Za-z0-9.-]+)(:[0-9]{1,5})?(/[a-zA-Z0-9_-]+)*/v1/chat/completions\z");
        if(!match.Success||!Uri.TryCreate(Address,UriKind.Absolute,out var uri)||uri.Port<1)return false;
        var host=match.Groups[2].Value;
        if(Policy=="cloud")return uri.Scheme=="https"&&Regex.IsMatch(host,@"\.[A-Za-z]{2,63}$")&&uri.HostNameType==UriHostNameType.Dns;
        if(!System.Net.IPAddress.TryParse(host,out var ip)||ip.ToString()!=host)return false;
        var b=ip.GetAddressBytes();
        return b.Length==4&&(host=="127.0.0.1"||b[0]==10||(b[0]==172&&b[1]>=16&&b[1]<=31)||(b[0]==192&&b[1]==168));
    }
    public HttpRequestMessage Request(string text,string secret){
        if(!Allowed()||Encoding.UTF8.GetByteCount(text) is 0 or >24000||secret.Length>1024||
           secret.Any(c=>c<=32||c>=127)||(secret.Length>0&&!Address.StartsWith("https://")))throw new InvalidDataException();
        var json=JsonSerializer.Serialize(new {model=RemoteModel,messages=new[]{new{role="user",content=text}},stream=false});
        var r=new HttpRequestMessage(HttpMethod.Post,Address){Content=new StringContent(json,Encoding.UTF8,"application/json")};
        if(secret!="")r.Headers.Authorization=new AuthenticationHeaderValue("Bearer",secret);
        return r;
    }
}

sealed partial class StudyWindow {
    readonly Store state;
    readonly Guid scopeId;
    static readonly HttpClient Remote=new(new HttpClientHandler{UseCookies=false,AllowAutoRedirect=false,UseProxy=false}){
        Timeout=TimeSpan.FromSeconds(90),MaxResponseContentBufferSize=2000000
    };
    object Options(){
        var m=LibraryMode.Load(scopeId);
        return new {name=state.ActiveName,policy=m.Policy,address=m.Address,remoteModel=m.RemoteModel,mcp=m.Mcp,
            choice=m.Choice,idle=m.Idle,links=m.Links,state=engine.Ready?engine.Active:"本机 · 按需加载",
            q4=Engine.Installed("q4",state.Folder,false,state.Gpu),q9=Engine.Installed("q9",state.Folder,false,state.Gpu)};
    }
    bool Confirm(LibraryMode m,string text){
        var window=new Window{Title="仅向此服务发送一次？",Owner=this,Width=610,Height=510,WindowStartupLocation=WindowStartupLocation.CenterOwner};
        var panel=new DockPanel{Margin=new Thickness(16)};
        window.Content=panel;
        var warning=new TextBlock{TextWrapping=TextWrapping.Wrap,Text="当前库："+state.ActiveName+"\n"+m.Address+"\n模型："+m.RemoteModel+
            (m.Address.StartsWith("http:")?"\nHTTP 为明文，局域网服务也可能转发。":"\n对方可能保留内容。请勿发送敏感信息。")};
        DockPanel.SetDock(warning,Dock.Top);panel.Children.Add(warning);
        var buttons=new StackPanel{Orientation=Orientation.Horizontal,HorizontalAlignment=HorizontalAlignment.Right};
        DockPanel.SetDock(buttons,Dock.Bottom);panel.Children.Add(buttons);
        buttons.Children.Add(new Button{Content="取消",IsCancel=true,IsDefault=true,Padding=new Thickness(12,6,12,6)});
        var yes=new Button{Content="确认发送一次",Padding=new Thickness(12,6,12,6)};
        yes.Click+=(_,_)=>window.DialogResult=true;buttons.Children.Add(yes);
        panel.Children.Add(new TextBox{Text=text,IsReadOnly=true,TextWrapping=TextWrapping.Wrap,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,Margin=new Thickness(0,10,0,10)});
        return window.ShowDialog()==true;
    }
    async Task<object> ModeAction(string op,JsonElement req){
        string Field(string name)=>req.GetProperty(name).GetString()!;
        var m=LibraryMode.Load(scopeId);
        var ct=stop.Token;
        ct.ThrowIfCancellationRequested();
        switch(op){
          case "modes":return Options();
          case "pair":{
            var a=Field("a");var b=Field("b");
            bool Valid(string id)=>records.ContainsKey(id)||Regex.IsMatch(id,@"\Az:[A-Z0-9]{8}\z");
            if(!Valid(a)||!Valid(b)||a==b||a.StartsWith("z:")!=b.StartsWith("z:"))break;
            m.Links.RemoveAll(x=>x.Contains(a)&&x.Contains(b));
            if(req.GetProperty("add").GetBoolean())m.Links.Add([a,b]);
            m.Save(scopeId);return m.Links;
          }
          case "preferences":{
            m.Policy=Field("policy");m.Address=m.Policy=="local"?"":Field("address");
            m.RemoteModel=m.Policy=="local"?"":Field("remoteModel");
            m.Mcp=m.Policy=="cloud"&&req.GetProperty("mcp").GetBoolean();
            var choice=Field("choice");m.Idle=req.GetProperty("idle").GetInt32();
            if(choice is not ("auto" or "off" or "q4" or "q9")||m.Idle is not (1 or 5 or 15 or 30)||m.Policy!="local"&&!m.Allowed())break;
            if(m.Choice!=choice)engine.Stop();
            m.Choice=choice;m.Save(scopeId);return Options();
          }
          case "release":engine.Stop();return Options();
          case "compact":{
            string group=Field("choice");if(group is not ("q4" or "q9"))break;
            var assets=Asset.Select(group,false,state.Gpu);
            if(Field("how")=="offline"){
                var dialog=new OpenFolderDialog{Title="选择小模型与对应引擎压缩包所在目录"};
                if(dialog.ShowDialog(this)!=true)break;
                foreach(var a in assets)await a.InstallLocal(dialog.FolderName,state.Folder,ct);
            }else{
                if(MessageBox.Show(this,"从 Hugging Face 下载 "+assets[0].Name+" 和对应 GitHub 引擎？请先核对许可。不会上传资料。","确认联网下载",MessageBoxButton.OKCancel,MessageBoxImage.Question,MessageBoxResult.Cancel)!=MessageBoxResult.OK)break;
                foreach(var a in assets)await a.Fetch(state.Folder,_=>{},ct);
            }
            return Options();
          }
          case "remote":{
            if(m.Policy!=Field("policy")||m.Address!=Field("address")||m.RemoteModel!=Field("remoteModel"))break;
            var text=Field("text");
            using var request=m.Request(text,Field("secret"));
            if(!Confirm(m,text))return "未发送";
            var current=LibraryMode.Load(scopeId);
            if(scopeId!=state.ActiveId||current.Policy!=m.Policy||current.Address!=m.Address||current.RemoteModel!=m.RemoteModel)break;
            using var result=await Remote.SendAsync(request,ct);
            if(result.StatusCode!=System.Net.HttpStatusCode.OK)break;
            using var json=JsonDocument.Parse(await result.Content.ReadAsByteArrayAsync(ct));
            return json.RootElement.GetProperty("choices")[0].GetProperty("message").GetProperty("content").GetString()??"无内容";
          }
        }
        throw new InvalidDataException();
    }
}
