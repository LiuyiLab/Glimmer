using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;
using Microsoft.Win32;
using System.Reflection;
namespace Muse;

public partial class Shell {
    void StudyClick(object sender,RoutedEventArgs args){
        if(task!=null||selecting){Warn("请等待当前操作结束。");return;}
        string tab=(sender as FrameworkElement)?.Tag as string??"read";
        new StudyWindow(lib,engine,false,db,tab){Owner=this}.ShowDialog();
        Inspect();
    }
}

sealed partial class StudyWindow:Window {
    static readonly HttpClient Local=new(new HttpClientHandler{UseProxy=false,UseCookies=false,AllowAutoRedirect=false}){
        Timeout=TimeSpan.FromSeconds(15),MaxResponseContentBufferSize=24000000
    };
    readonly WebView2 view=new();
    readonly Library lib;
    readonly Engine engine;
    readonly Dictionary<string,Book> records=new();
    readonly CancellationTokenSource stop=new();
    readonly string profile=Path.Combine(Path.GetTempPath(),"GlimmerStudy-"+Guid.NewGuid().ToString("N"));
    readonly bool check;
    public bool Passed;
    public StudyWindow(Library library,Engine model,bool test=false,Store? store=null,string tab="read"){
        state=store??new Store();scopeId=state.ActiveId;
        lib=library;engine=model;check=test;
        Title="Glimmer  /  文献研究    ·    关闭后清空工作区，请先导出";
        Width=1110;Height=780;MinWidth=850;MinHeight=530;
        WindowStartupLocation=WindowStartupLocation.CenterOwner;
        Content=view;
        Loaded+=async (_,_)=>{
            try{
                view.CreationProperties=new CoreWebView2CreationProperties{UserDataFolder=profile,IsInPrivateModeEnabled=true};
                await view.EnsureCoreWebView2Async();
                var core=view.CoreWebView2;
                core.Settings.AreDevToolsEnabled=false;
                core.Settings.AreDefaultContextMenusEnabled=false;
                core.Settings.AreHostObjectsAllowed=false;
                core.Settings.IsPasswordAutosaveEnabled=false;
                core.Settings.IsGeneralAutofillEnabled=false;
                core.Settings.AreBrowserAcceleratorKeysEnabled=false;
                core.NavigationStarting+=(_,a)=>a.Cancel=a.Uri!="about:blank"&&!a.Uri.StartsWith("data:text/html",StringComparison.OrdinalIgnoreCase);
                core.NewWindowRequested+=(_,a)=>a.Handled=true;
                core.DownloadStarting+=(_,a)=>a.Cancel=true;
                core.PermissionRequested+=(_,a)=>a.State=CoreWebView2PermissionState.Deny;
                core.WebMessageReceived+=Receive;
                view.NavigateToString(Html().Replace("__INITIAL_TAB__",tab));
                if(check){
                    for(int i=0;i<150&&!stop.IsCancellationRequested;i++){
                        await Task.Delay(100,stop.Token);
                        if(await core.ExecuteScriptAsync("document.getElementById('status')?.textContent.includes('已读取') && typeof researchFigure==='function' && typeof guidedReading==='function' && typeof workbook==='function'")=="true"){
                            const string smoke = @"(()=>{
                              const d=assemble({title:'Demo',parts:[{kind:'body',label:'1',text:'共纳入36名患者。第2周与对照组相比，步行功能差异不显著（P = 0.751）。因素甲促进因素乙。'}]});
                              const a=assemble({id:'alpha',title:'运动训练',parts:[{kind:'body',text:'脊髓损伤与神经元。'}]});
                              const b=assemble({id:'beta',title:'步行训练',parts:[{kind:'body',text:'脊髓损伤与步态。'}]});
                              list=[a,b].map(d=>({id:d.id,title:d.title,sample:d.parts[0].text.slice(0,240)}));tab='modes';render();
                              if(!document.getElementById('remoteBox').hidden || document.getElementById('policy').value!=='local')return false;
                              tab='library';render();
                              if(directory.byId.size!==2 || !document.querySelector('[data-link]') || !document.getElementById('whyList').textContent.includes('脊髓损伤'))return false;
                              docs.set(a.id,a);docs.set(b.id,b);active=a;tab='network';render();
                              if(!document.querySelector('[data-edge]'))return false;
                              document.querySelector('[data-node]').dispatchEvent(new MouseEvent('click'));
                              if(!document.querySelector('[data-back]'))return false;
                              active=a;tab='map';render();
                              return document.querySelectorAll('[data-symbol]').length===13 && plate(a,'studio').includes('神经元') &&
                                linkedReport([a,b],network([a,b]),0,0).includes('#r1') && d.observations.length===1 && d.links.length===1 &&
                                researchFigure(d,'outcomes').includes('0.751') && researchFigure(d,'design').includes('36') &&
                                researchFigure(d,'map').includes('因素乙') && coverageFigure([d]).includes('R001') &&
                                workbook(evidence([d])).size>5000;
                            })()";
                            Passed=await core.ExecuteScriptAsync(smoke)=="true";break;
                        }
                    }
                    Close();
                }
            }catch(Exception e){
                if(stop.IsCancellationRequested)return;
                if(check)File.WriteAllText("study-error.txt",e.GetType().Name);
                else MessageBox.Show("无法加载离线工作区。请检查 Microsoft Edge WebView2 运行时。","Glimmer");
                Close();
            }
        };
        Closed+=(_,_)=>{
            stop.Cancel();view.Dispose();
            try{Directory.Delete(profile,true);}catch(IOException){}catch(UnauthorizedAccessException){}
        };
    }
    static string Html(){
        string Resource(string name){
            using var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Study."+name)!;
            using var reader=new StreamReader(stream);
            return reader.ReadToEnd();
        }
        return Resource("study.html").Replace("/*CORE*/",Resource("core.js")).Replace("/*RESEARCH*/",Resource("research.js")).Replace("/*FIGURES*/",Resource("figures.js")).Replace("/*ATLAS*/",Resource("atlas.js")).Replace("/*NETWORK*/",Resource("network.js")).Replace("/*STUDIO*/",Resource("studio.js")).Replace("/*WORKSPACE*/",Resource("workspace.js")).Replace("/*LIBRARY*/",Resource("library.js")).Replace("/*APP*/",Resource("app.js"));
    }
    internal static Uri Endpoint(string path,int start){
        if(start is <0 or >50000||!Regex.IsMatch(path,@"\A(?:collections|(?:collections/[A-Z0-9]{8}/)?items/top|items/[A-Z0-9]{8}/(?:children|fulltext))\z"))
            throw new InvalidDataException();
        var api=new Uri("http://127.0.0.1:23119/api/");
        var personal=new Uri(api,"users/0/");
        return new Uri(personal,$"{path}?limit=100&start={start}");
    }
    async void Receive(object? sender,CoreWebView2WebMessageReceivedEventArgs args){
        if(stop.IsCancellationRequested||args.Source!="about:blank")return;
        int id=0;
        object reply;
        try{
            using var msg=JsonDocument.Parse(args.WebMessageAsJson);
            var request=msg.RootElement;id=request.GetProperty("id").GetInt32();
            reply=new {id,value=await Handle(request)};
        }catch(OperationCanceledException){reply=new {id,error="请求超时或已取消"};}
        catch(Exception){reply=new {id,error="操作未完成，请检查本库授权、接口、模型或保存位置。不会自动切换到其他服务。"};}
        if(!stop.IsCancellationRequested)view.CoreWebView2.PostWebMessageAsJson(JsonSerializer.Serialize(reply));
    }
    async Task<object> Handle(JsonElement req){
        string Field(string name)=>req.GetProperty(name).GetString()!;
        var ct=stop.Token;
        if(state.ActiveId!=scopeId)throw new InvalidDataException();
        switch(Field("op")){
            case "modes":case "preferences":case "remote":case "pair":case "compact":case "release":
                return await ModeAction(Field("op"),req);
            case "list":
                records.Clear();
                foreach(var b in lib.Books.Values)records.Add(Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(b.File.ToUpperInvariant()))),b);
                return records.Select(k=>{
                    string text=k.Value.Pages.FirstOrDefault()?.Text??"";
                    return new {id=k.Key,title=k.Value.Title,category=k.Value.Category,sample=text[..Math.Min(240,text.Length)]};
                }).ToArray();
            case "read":{
                var b=records[Field("key")];
                if(!lib.Books.TryGetValue(b.File,out var current)||current.Digest!=b.Digest)throw new InvalidDataException();
                return Library.Pieces(b).Select(p=>new {text=p.Text,label=$"第 {p.Page} 页",kind="body"}).ToArray();
            }
            case "zot":{
                using var get=new HttpRequestMessage(HttpMethod.Get,Endpoint(Field("path"),req.GetProperty("start").GetInt32()));
                get.Headers.Add("Zotero-API-Version","3");
                using var response=await Local.SendAsync(get,ct);
                response.EnsureSuccessStatusCode();
                return JsonSerializer.Deserialize<JsonElement>(await response.Content.ReadAsByteArrayAsync(ct));
            }
            case "jump":{
                string key=Field("key");int page=req.GetProperty("page").GetInt32();
                if(!Regex.IsMatch(key,@"\A[A-Z0-9]{8}\z")||page is <0 or >1000000)throw new InvalidDataException();
                string mode=req.GetProperty("pdf").GetBoolean()?"open-pdf":"select";
                Process.Start(new ProcessStartInfo($"zotero://{mode}/library/items/{key}"+(page>0?"?page="+page:"")){UseShellExecute=true});
                return true;
            }
            case "analyze":{
                string prompt=Field("text");
                if(engine.InStudy||prompt.Length>10000)throw new InvalidOperationException();
                engine.InStudy=true;
                try{
                    await engine.Route(state,Engine.Model,_=>{},ct);
                    return await engine.Ask([new {role="user",content=prompt}],_=>{},ct,1400);
                }finally{engine.Touch();engine.InStudy=false;}
            }
            case "save":{
                var ext=Field("format");
                if(ext is not ("xlsx" or "svg" or "png" or "pdf" or "html")||Field("data").Length>64000000)throw new InvalidDataException();
                var bytes=Convert.FromBase64String(Field("data"));
                var dialog=new SaveFileDialog{Title="含原文或文献题名，请保存至私有目录",FileName=(ext=="xlsx"?"医学证据表":(ext=="html" ? "文献关系网" : "科研图"))+"."+ext,
                    Filter=$"{ext} |*.{ext}",DefaultExt="."+ext,AddExtension=true};
                if(dialog.ShowDialog(this)!=true)return false;
                if(!Path.GetExtension(dialog.FileName).Equals("."+ext,StringComparison.OrdinalIgnoreCase))throw new InvalidDataException();
                string tmp=dialog.FileName+"."+Guid.NewGuid().ToString("N")+".tmp";
                try{await File.WriteAllBytesAsync(tmp,bytes,ct);File.Move(tmp,dialog.FileName,true);}
                finally{File.Delete(tmp);}
                return true;
            }
            default:throw new InvalidDataException();
        }
    }
}
