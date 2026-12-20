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
    public static async Task Run(){
        string temp=Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString("N"));
        Store.Home=temp;
        try{
            var db=Store.Load();
            db.Chats[0].Draft="abc";db.Save();
            Assert(Store.Load().Chats[0].Draft=="abc","save and reload");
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
            Assert(Library.Search(library.Books.Values,"综合阅读活动").Count==2,"two sources");
            File.Move(file,file+".txt");
            File.WriteAllText(file2,"新规定");
            await library.Refresh(roots,false,token);
            Assert(!library.Books.ContainsKey(file) && Library.Search(library.Books.Values,"5821").Single().File==file+".txt","move and edit");
            File.Delete(file+".txt");
            await library.Refresh(roots,false,token);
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
            var longBook=new Book(pdf,"","abc","hash",[new(1,new string('a',10000)+" code 5100")]);
            Assert(Library.Search([longBook],"5100").First().Text.Contains("5100"),"long material tail retrieval");
            using var engine=new Engine();
            var exe=Directory.GetFiles("runtime","llama-server.exe",SearchOption.AllDirectories).Single();
            using var limit=new CancellationTokenSource(TimeSpan.FromMinutes(2));
            await engine.Launch(Path.GetFullPath(exe),["-m",Path.GetFullPath("sample.gguf"),"-c","512","-np","1","-ngl","0"],limit.Token);
            var reply=await engine.Ask([new {role="user",content="Once upon a time"}],_=>{},limit.Token,22);
            Assert(!string.IsNullOrEmpty(reply),"authenticated loopback streaming inference with fixture");
            engine.Stop();Assert(!engine.Ready,"shutdown");
        }finally{if(Directory.Exists(temp))Directory.Delete(temp,true);}
    }
}
