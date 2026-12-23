namespace Muse;
static class Checks
{
    static void Assert(bool ok,string message){
        if(!ok)throw new Exception("FAIL "+message);
        File.AppendAllText("checks.txt","PASS: "+message+"\n");
    }
    sealed class Mock : HttpMessageHandler {
        public bool Resumed;
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request,CancellationToken ct){
            Resumed=request.Headers.Range?.Ranges.Single().From==2;
            var res=new HttpResponseMessage(System.Net.HttpStatusCode.PartialContent){Content=new ByteArrayContent([99])};
            res.Content.Headers.ContentRange=new System.Net.Http.Headers.ContentRangeHeaderValue(2,2,3);
            return Task.FromResult(res);
        }
    }
    static void CheckIndex(string temp){
        string dir=Path.Combine(temp,"search");
        Directory.CreateDirectory(dir);
        Book Save(string name,string text){
            string path=Path.Combine(dir,name);
            File.WriteAllText(path,text);
            var info=new FileInfo(path);
            return new(path,"教学",$"{info.Length}/{info.LastWriteTimeUtc.Ticks}",Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(path))),[new(1,text)]);
        }
        var course=Save("秋季课程表.txt","周二上午有课，代号 781211");
        var paper=Save("课程试卷A.txt","第一题 832472");
        var books=new[]{course,paper}.ToDictionary(b=>b.File);
        var index=new LocalSearch();
        index.Update(books,default);
        Assert(index.Count==2 && index.Built==2 && index.Find(books,"这学期我有哪些课",null,default).First().File==course.File,"default timetable retrieval");
        var plan=QuestionPlan.Create("在个人专业知识库里，你看不到吗",[new(true,"逐题检查课程试卷"),new(false,"请上传")],0);
        Assert(plan.Enabled && plan.Required && plan.Follow && plan.Review && index.Find(books,plan.Query,null,default).First().File==paper.File,"follow-up exam review");
        Assert(!QuestionPlan.Create("我的试卷",[],2).Enabled && QuestionPlan.Create("你好",[],1).Required && !QuestionPlan.Create("你好",[],0).Enabled,"chat scope and mode");
        index=new LocalSearch();index.Update(books,default);
        Assert(index.Built==0 && index.Find(books,"832472","其他",default).Count==0 && index.Find(books,"832472",null,default).Count==1,"restart reuses cache and respects categories");
        books[paper.File]=Save(paper.Title,"第一题 832473");
        index.Update(books,default);
        Assert(index.Built==1 && index.Find(books,"832472",null,default).Count==0 && index.Find(books,"832473",null,default).Count==1,"incremental digest update");
        books.Remove(paper.File);index.Update(books,default);
        Assert(index.Find(books,"832473",null,default).Count==0 && File.Exists(paper.File),"index removal preserves original");
    }
    static async Task CheckImport(string temp,string pdf){
        string folder=Path.Combine(temp,"resume");
        Directory.CreateDirectory(folder);
        for(int i=0;i<750;i++)File.WriteAllText(Path.Combine(folder,$"{i:D4}.txt"),"示例文档编号 "+i);
        var db=Store.Load();
        db.Roots=[new(folder,"试验")];db.Save();
        var lib=new Library();
        bool progressive=false;
        using(var stop=new CancellationTokenSource()){
            try{
                await lib.Refresh(db.Roots.ToArray(),false,stop.Token,db.Excluded,(i,n,f,p,m)=>{if(i==741)stop.Cancel();},publish:(ready,queue)=>{if(ready.Length>=64 && queue.Length>0 && lib.Index.Count>=64)progressive=true;});
                throw new Exception("expected cancellation");
            }catch(OperationCanceledException){}
        }
        Assert(progressive && lib.Paused && lib.Books.Count==740,"pause after 740 complete records");
        db=Store.Load();lib=new Library();lib.Restore(db);
        var original=db.Current();
        var scope=new GlimmerMcp.Scope(db.ActiveId,db.ActiveName,db.Roots,db.Excluded);
        Assert(GlimmerMcp.Hits(scope,"示例文档").Count>0 && GlimmerMcp.Hits(scope with { Roots=[] },"示例文档").Count==0,"MCP scope isolation and indexed hits");
        db.Choose(new(Guid.NewGuid(),"科研",[],[],[]));
        var isolated=new Library(db.ActiveId);isolated.Restore(db);
        Assert(isolated.Books.Count==0&&!isolated.Paused&&db.Roots.Count==0,"separate index and import state");
        db=Store.Load();db.Choose(db.OtherLibraries.Single(x=>x.Id==original.Id));
        Assert(lib.Books.Count==740 && lib.Paused,"restart without resuming");
        int reads=0;
        await lib.Refresh(db.Roots.ToArray(),false,default,db.Excluded,(i,n,f,p,m)=>reads++);
        Assert(reads==10 && lib.Books.Count==750 && !lib.Paused,"resume reads only 10 unfinished files");
        var keep=lib.Books.Keys.Last();
        var selected=lib.Books.Keys.Where(f=>f!=keep).ToArray();
        db.Chats[0].Lines.Add(new(false,"answer",[Library.Pieces(lib.Books[selected[0]]).First()]));
        lib.Exclude(db,selected);
        db=Store.Load();lib=new Library();lib.Restore(db);
        await lib.Refresh(db.Roots.ToArray(),true,default,db.Excluded);
        Assert(lib.Books.Count==1 && lib.Books.ContainsKey(keep) && selected.All(File.Exists)
               && db.Chats[0].Lines[0].References?.Count==1,"batch excludes 749 on restart and deep sync; original files and chat retained");
        lib.Disconnect(db,db.Roots.Single());
        var detached=Store.Load();
        Assert(detached.Roots.Count==0 && detached.Excluded.Count==0 && File.Exists(keep)
               && Directory.GetFiles(folder).Length==750,"disconnect clears only this index and exclusion list");
        var trial=Path.Combine(temp,"mixed");
        Directory.CreateDirectory(trial);
        File.Copy(pdf,Path.Combine(trial,"a.pdf"));
        File.WriteAllText(Path.Combine(trial,"b.docx"),"not a docx");
        File.Copy(pdf,Path.Combine(trial,"c.pdf"));
        File.WriteAllText(Path.Combine(trial,"d.txt"),"last record");
        var mixed=new Library();
        int lastPage=0;
        await mixed.Refresh([new(trial,"mixed")],false,default,null,(i,n,f,p,m)=>{
            if(i==1 && p==1)mixed.Skip();
            if(i==3)lastPage=p;
        });
        Assert(mixed.Books.Count==2 && lastPage==2 && mixed.Errors.Count==2 && mixed.Errors[0].Contains("手动跳过"),
            "skip current PDF during read, corrupt document, next PDF page progress and tail text");
        var copies=Directory.CreateDirectory(Path.Combine(trial,"copies")).FullName;
        var duplicate=Path.Combine(copies,"d.txt");
        File.Copy(Path.Combine(trial,"d.txt"),duplicate);
        File.WriteAllText(Path.Combine(trial,"指南.txt"),"阅读安排");
        File.WriteAllText(Path.Combine(trial,"notes.txt"),"systematic review");
        var state=new Store{Roots=[new(trial,"未分类",true)]};
        var roots=state.Roots.ToArray();
        await mixed.Refresh(roots,true,default);
        Assert(mixed.Duplicates==1 && mixed.Failed==2 && mixed.Books.Count==4 &&
            mixed.Books.Values.Any(b=>b.Category=="指南与共识") && mixed.Books.Values.Any(b=>b.Category=="综述与荟萃分析"),"classification and duplicate paths");
        for(int pass=0;pass<3;pass++){
            mixed=new Library();mixed.Restore(state);reads=0;
            await mixed.Refresh(roots,true,default,null,(i,n,f,p,m)=>reads++);
            Assert(reads==0 && mixed.Duplicates==1 && mixed.Failed==2 && mixed.Remaining==0,"restart with no duplicate or failed file reads");
        }
        var broken=Path.Combine(trial,"b.docx");
        mixed.LabelFailure(broken,"手动指定");
        mixed=new Library();mixed.Restore(state);
        var review=mixed.ReviewFiles();
        Assert(review.Length==3 && review.Count(m=>m.Original!=null)==1 && !mixed.Books.ContainsKey(broken),"review snapshot isolated from books");
        var targets=new HashSet<string>{broken};
        await mixed.Refresh(roots,false,default,progress:(i,n,f,p,m)=>{Assert(n==1 && f=="b.docx","retry only selected");reads++;},only:targets);
        Assert(reads>0 && mixed.ReviewFiles().Single(m=>m.File==broken).ManualCategory=="手动指定" && mixed.Books.Count==4,"failed retry label and original index retained");
        reads=0;
        File.WriteAllText(duplicate,"changed copy");
        await mixed.Refresh(roots,false,default,null,(i,n,f,p,m)=>{Assert(n==1,"incremental total");reads++;});
        Assert(reads==1 && mixed.Books[duplicate].Category=="未分类","only changed duplicate reopens");
        await mixed.Refresh([new(trial,"教学")],true,default);
        Assert(mixed.Books.Values.All(b=>b.Category=="教学"),"explicit category wins");
        mixed.LabelFailure(Path.Combine(trial,"a.pdf"),"手动指定");
        await mixed.Refresh(roots,true,default,null,null,true);
        Assert(mixed.Books[Path.Combine(trial,"a.pdf")].Category=="手动指定","recover manual classification after successful retry");
        Assert(mixed.Failed==1 && mixed.Duplicates==0 && mixed.Books.Count==6,"explicit retry of failed and skipped items");
        File.Copy(Path.Combine(trial,"d.txt"),duplicate,true);
        // Existing records are never collapsed, even when their contents later converge.
        await mixed.Refresh(roots,false,default);
        Assert(mixed.Books.Count==6,"retain previously indexed records");
        using var reader=new ImportWorker();
        bool expired=false;
        try{await reader.Read(new(pdf,null),(_,_)=>{},default,TimeSpan.Zero);}
        catch(IOException){expired=true;}
        var good=await reader.Read(new(pdf,null),(_,_)=>{},default);
        Assert(expired && good.Pages?.Count==2,"timeout restarts parser without losing next file");
    }
    public static async Task Run(){
        string temp=Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString("N"));
        Store.Home=temp;
        try{
            var db=Store.Load();
            db.Chats[0].Draft="abc";db.Save();
            Assert(Store.Load().Chats[0].Draft=="abc","save and reload");
            Assert(StudyWindow.Endpoint("items/ABCD1234/fulltext",0).IsLoopback,"local Zotero endpoint");
            foreach(var path in new[]{"../items","http://example.invalid","items/ABCD1234/file","items/top?q=x","items/top\n"}){
                try{StudyWindow.Endpoint(path,0);throw new Exception("unsafe endpoint");}catch(InvalidDataException){}
            }
            var token=CancellationToken.None;
            var mock=new Mock();
            using var client=new HttpClient(mock);
            var a=new Asset("gguf","test.bin",3,Convert.ToHexString(SHA256.HashData("abc"u8)),"https://example.invalid/");
            File.WriteAllText(a.Target(temp)+".part","ab");
            await a.Fetch(temp,_=>{},token,client);
            Assert(mock.Resumed && await a.Valid(a.Target(temp),token),"range resume and SHA-256");
            File.WriteAllText(a.Target(temp),"xyz");
            bool caught=false;
            try{await a.Fetch(temp,_=>{},token,client);}catch(IOException){caught=true;}
            Assert(caught && File.ReadAllText(a.Target(temp))=="xyz","reject bad hash without overwriting");
            var local=Path.Combine(temp,"local");
            try{await a.InstallLocal(temp,local,token);throw new Exception("bad local hash accepted");}catch(IOException){}
            Assert(!File.Exists(a.Target(local)),"offline installation rejects bad file");
            File.WriteAllText(a.Target(temp),"abc");
            await a.InstallLocal(temp,local,token);
            File.WriteAllText(a.Target(temp),"xyz");
            await a.InstallLocal(temp,local,token);
            Assert(await a.Valid(a.Target(local),token),"offline verified install and no overwrite");
            var ready=false;
            string Query(string method,string args="{}",string? allow=null){
                string req=JsonSerializer.Serialize(new {jsonrpc="2.0",id=1,method,@params=JsonDocument.Parse(args).RootElement});
                return GlimmerMcp.Reply(req,ref ready,q=>allow)!;
            }
            const string query="""{"name":"glimmer_search","arguments":{"query":"PRIVATE"}}""";
            Assert(Query("initialize").Contains("protocolVersion")&&Query("tools/list").Contains("glimmer_search"),"MCP initialization");
            Assert(!Query("tools/call",query).Contains("PRIVATE") && Query("tools/call",query,"ok123").Contains("ok123")
                && !Query("tools/call",query,new string('x',361)).Contains("xxx")
                && Query("tools/call",query.Replace("\"PRIVATE\"","\"PRIVATE\",\"path\":\"..\"")).Contains("-32602"),"MCP approval, limit and path rejection");
            var qwen=Asset.Select("qwen",true,false);
            Assert(qwen.Length==3 && qwen[0].Name=="Qwen3.5-27B-Q4_K_M.gguf" && qwen[1].Name=="mmproj-F16.gguf" && qwen[2].Kind=="cpu" && Asset.Select("qwen",false,true)[2].Kind=="vulkan","Qwen assets, ordering and runtime selection");
            Assert(Engine.Prefer("查日期",false,false)==Engine.Qwen && Engine.Prefer("精读文献",false,false)==Engine.Model && Engine.Prefer("图",true,false)==Engine.Model && Engine.Choose(Engine.Model,false,true)==Engine.Qwen && Engine.Choose(Engine.Qwen,true,false)==Engine.Model,"automatic routing and single model fallback");
            Assert(Compute.Numbers("汇总：-1.2、3.1、0.1")!.Contains("合计 2 ") && Compute.Numbers("平均值：0.1 0.2")!.Contains("平均值 0.15") && Compute.Numbers("统计 1mg 20kg")==null,"decimal list and reject mixed units");
            Assert(Columns.Name("汇总「人数」列")=="人数" && Columns.Table("人数","Sheet · 第1行 · A=组 | C=人数\nSheet · 第2行 · A=甲 | C=4\nSheet · 第3行 · A=乙 | C=6\nSheet · 第4行 · A=总计 | C=10").Contains("合计 10 ") && Columns.Table("人数","组|人数\n甲|4\n乙|缺失").Contains("无法"),"named spreadsheet column and missing values");
            var timetable="日期|节次|学时\n9/1|1-3|3\n9/1|1-3|3\n10/8|5-6|2\n11/2|1-3|3\n合计8学时";
            Assert(Compute.Hours("9月和10月课表统计",timetable).Contains("2 次，小计 5 学时") && Compute.Hours("课表统计","每次3学时\n- 9/1、9/8 2–4 节").Contains("合计 6 学时"),"schedule filters, multi-date, duplicate and totals");
            var sets=Asset.Select("gguf",true,false);
            Assert(sets.Length==4 && Asset.Select("gguf",false,true).Length==3 && Asset.Select("bf16",false,false).Length==23 && Asset.Select("int4",false,false).Length==16,"three catalogs and both engines");
            var dir=Path.Combine(temp,"sample");
            Directory.CreateDirectory(dir);
            var file=Path.Combine(dir,"guide.txt");
            File.WriteAllText(file,"阅读活动在东门，编号 5821。");
            var file2=Path.Combine(dir,"rules.md");File.WriteAllText(file2,"阅读活动的时间是周六。");
            Root[] roots=[new(dir,"读书会")];
            var library=new Library();
            await library.Refresh(roots,true,token);
            Assert(library.Index.Find(library.Books,"阅读活动",null,token).Select(x=>x.File).Distinct().Count()==2,"automatic indexing after folder import");
            Assert(Library.Search(library.Books.Values,"综合阅读活动").Count==2,"two sources");
            File.Move(file,file+".txt");
            File.WriteAllText(file2,"新规定");
            await library.Refresh(roots,false,token);
            Assert(library.Index.Find(library.Books,"5821",null,token).Single().File==file+".txt" && library.Index.Find(library.Books,"周六",null,token).Count==0,"updated and moved files in live index");
            Assert(!library.Books.ContainsKey(file) && Library.Search(library.Books.Values,"5821").Single().File==file+".txt","move and edit");
            File.Delete(file+".txt");
            await library.Refresh(roots,false,token);
            Assert(library.Index.Find(library.Books,"5821",null,token).Count==0 && library.Index.Count==1,"deleted file removed from live index");
            Assert(library.Books.Count==1 && Library.Search(library.Books.Values,"5821").Count==0,"remove stale passages");
            string word=Path.Combine(dir,"guide.docx");
            using(var archive=ZipFile.Open(word,ZipArchiveMode.Create)){
                using var writer=new StreamWriter(archive.CreateEntry("word/document.xml").Open());
                writer.Write("<w:document xmlns:w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'><w:body><w:p><w:r><w:t>Example</w:t></w:r></w:p></w:body></w:document>");
            }
            Assert((await Reader.Pages(word,token)).Single().Text=="Example","DOCX");
            string pdf=Path.Combine(dir,"book.pdf");
            var builder=new UglyToad.PdfPig.Writer.PdfDocumentBuilder();
            var font=builder.AddStandard14Font(UglyToad.PdfPig.Fonts.Standard14Fonts.Standard14Font.Helvetica);
            foreach(var line in new[]{"First reference paragraph with a source number 4512","Second reference paragraph with a source number 7801"}){
                var page=builder.AddPage(UglyToad.PdfPig.Content.PageSize.A4);
                page.AddText(line,12,new UglyToad.PdfPig.Core.PdfPoint(55,640),font);
            }
            File.WriteAllBytes(pdf,builder.Build());
            var pages=await Reader.Pages(pdf,token);
            Assert(pages.Count==2 && pages[1].Text.Contains("7801") && pages[1].Number==2,"PDF text and page anchors");
            CheckIndex(temp);
            var automatic=new Root(temp,"未分类",true);
            Assert(Classification.Assign(automatic,"成立大会邀请函.docx",[new(1,"临床研究 doi: example")])=="会议与活动","invitation priority");
            Assert(Classification.Assign(automatic,"note.txt",[new(1,"doi: example")])=="未分类","avoid incidental citations");
            var samples=Enumerable.Range(1,3).Select(n=>new Book($"星云光谱测定{n}.txt",n==3?"未分类":"光谱","","d"+n,[new(1,"示例")])).ToArray();
            Assert(CategoryChoice.Plan(samples).Any(c=>c.After=="光谱"&&!c.Apply),"local category examples require review");
            Assert(Classification.Assess("活动工作汇报.docx",[new(1,"教学")]).Label=="行政与事务","genre before incidental text");
            var root21=new Root(temp,"未分类",true);
            Book Example(int i,string category,string folder,string content)=>new(Path.Combine(temp,folder,"记录"+i+".txt"),category,"","sample"+i,[new(1,"开头"),new(2,"附页"),new(3,content),new(4,"结束")]);
            const string body21="天体光谱测定 恒星距离估算 波长色散分析 多次采样结果 观测星图";
            var train=Enumerable.Range(1,5).Select(i=>Example(i,"观测数据","观星",body21)).ToArray();
            var query21=Example(9,"未分类","观星",body21);
            var unknown21=Example(10,"未分类","观星","江山");
            Assert(new LibraryClassifier([],[root21]).Genre(Example(12,"未分类","学术会议","请主讲老师到会场签到"))=="会议与活动","directory and summary corroborate");
            Assert(new LibraryClassifier([],[root21]).Genre(Example(13,"未分类","学术会议","其他内容"))==null,"a folder alone is not a topic");
            var group21=CategoryChoice.Plan([..train,query21,unknown21],[root21]);
            Assert(group21.Count==2&&group21.Single(x=>x.Apply).After=="观测数据"&&group21.Single(x=>x.IsFolder).After=="目录 · 观星","local trained model, folder fallback");
            Assert(CategoryChoice.Plan([query21],[root21]).Single().IsFolder,"isolated library and weak evidence");
            Assert(CategoryChoice.Plan(train.Select(b=>b with {Category="目录 · 观星"}).Append(query21),[root21]).Single().IsFolder,"directory groups are not training labels");
            Assert(!new LibraryClassifier(train.Concat(train.Select(b=>b with {Category="另一个类别"})),[root21]).Predict(query21).Strong,"conflicting labels");
            var categories=new Library();
            var invite=new Book("邀请函.txt","研究论文","","test1",[new(1,"文章")]);
            var schedule=new Book("课表.xlsx","未分类","","test2",[new(1,"教学任务")]);
            categories.Books[invite.File]=invite;categories.Books[schedule.File]=schedule;
            var options=CategoryChoice.Plan(categories.Books.Values);
            Assert(options.Count==2&&options.Single(o=>o.Apply).File==schedule.File,"existing category needs explicit selection");
            options.Single(o=>o.File==invite.File).Apply=true;
            var savedCategories=new Store();
            CategoryChoice.Commit(savedCategories,categories,options);
            categories.Books[invite.File]=invite;
            CategoryChoice.Restore(Store.Load(),categories);
            Assert(categories.Books[invite.File].Category=="会议与活动"&&CategoryChoice.Plan(categories.Books.Values).Count==0,"classification decisions survive restart");
            db.Save();
            var linked=Path.Combine(temp,"linked");
            Directory.CreateDirectory(linked);
            var sheet=Path.Combine(linked,"星云课表.xlsx");
            File.Copy(Path.Combine("fixtures","schedule.xlsx"),sheet);
            var slides=await Reader.Pages(Path.GetFullPath("fixtures/talk.pptx"),token);
            Assert(slides.Count==2 && slides[0].Text.Contains("ORBIT78") && slides[1].Text.Contains("TAIL42"),"slide order");
            var external=await Hybrid.Supplement([],new(StringComparer.OrdinalIgnoreCase),[new(linked,"未分类")],[],"星云课表",token);
            Assert(external.Any(p=>p.Text.Contains("STAR87")&&p.Text.Contains("第3行")),"authorized on demand workbook");
            Assert(!Hybrid.Allowed(sheet,new(linked,""),new HashSet<string>{sheet})&&!Hybrid.Allowed(sheet,new(linked+"2",""),new HashSet<string>()),"excluded and sibling rejection");
            Assert((await Hybrid.Supplement([],new(),[],[],"星云课表",token)).Count==0,"empty scope");
            await CheckImport(temp,pdf);
            var longBook=new Book(pdf,"","abc","hash",[new(1,new string('a',10000)+" code 5100")]);
            Assert(Library.Search([longBook],"5100").First().Text.Contains("5100"),"long material tail retrieval");
            var prefs=new LibraryMode{Address="http://192.168.4.2/v1/chat/completions",RemoteModel="demo"};
            Assert(!prefs.Allowed()&&!prefs.Mcp,"default offline");
            prefs.Policy="lan";Assert(prefs.Allowed(),"private model server");
            try{using var denied=prefs.Request("sample","test");throw new Exception("plaintext secret");}catch(InvalidDataException){}
            prefs.Address="http://192.168.4.2"+"@outside.invalid/v1/chat/completions";Assert(!prefs.Allowed(),"ambiguous host");
            prefs.Address="https://api.example.invalid/v1/chat/completions";Assert(!prefs.Allowed(),"public rejected for LAN");
            prefs.Policy="cloud";using var preview=prefs.Request("sample","test");
            Assert(preview.Headers.Authorization?.Scheme=="Bearer","HTTPS opt-in");
            Assert(Asset.Select("q4",true,false).Length==2&&Asset.Select("q9",true,true).Length==2,"compact weight plus runtime");
            using var engine=new Engine();
            var exe=Directory.GetFiles("runtime","llama-server.exe",SearchOption.AllDirectories).Single();
            using var limit=new CancellationTokenSource(TimeSpan.FromMinutes(2));
            await engine.Launch(Path.GetFullPath(exe),["-m",Path.GetFullPath("sample.gguf"),"-c","512","-np","1","-ngl","0"],limit.Token);
            var reply=await engine.Ask([new {role="user",content="Once upon a time"}],_=>{},limit.Token,22);
            Assert(!string.IsNullOrEmpty(reply),"authenticated loopback streaming inference with fixture");
            await engine.Launch(Path.GetFullPath(exe),["-m",Path.GetFullPath("sample.gguf"),"-c","512","-np","1","-ngl","0","--reasoning","off","--image-min-tokens","1024"],limit.Token,Engine.Qwen);
            var qAnswer=await engine.Ask([new {role="user",content="Once upon a time"}],_=>{},limit.Token,22);
            Assert(engine.Active==Engine.Qwen && qAnswer.Length>0,"switch alias and stream through second local process using small fixture");
            engine.InStudy=true;
            Assert(!engine.ReleaseIdle(1,DateTime.UtcNow.AddMinutes(2)),"reading retained");
            engine.InStudy=false;
            Assert(engine.ReleaseIdle(1,DateTime.UtcNow.AddMinutes(2))&&!engine.Ready,"idle release");
            await engine.Launch(Path.GetFullPath(exe),["-m",Path.GetFullPath("sample.gguf"),"-c","512","-np","1","-ngl","0","--reasoning","off"],limit.Token,Engine.Small);
            Assert((await engine.Ask([new {role="user",content="Once upon a time"}],_=>{},limit.Token,22)).Length>0,"compact text process after idle");
            engine.Stop();Assert(!engine.Ready,"shutdown");
        }finally{if(Directory.Exists(temp))Directory.Delete(temp,true);}
    }
}
