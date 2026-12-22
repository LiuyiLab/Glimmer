namespace Muse;

record QuestionPlan(string Query,bool Enabled,bool Required,bool Review,bool Follow){
    public static QuestionPlan Create(string text,IEnumerable<ChatLine> history,int mode){
        var last=history.LastOrDefault();
        bool hadSources=last?.References is { Count:>0 };
        bool follow=Regex.IsMatch(text,"刚才|上面|前面|看不到|继续|这两|这几|这份|这篇|它们|其中|上一|再查|这套|呢？|这些|分别|那篇") ||
                    (hadSources && text.Length<=24 && Regex.IsMatch(text,"时间|几点|地点|哪里|周几|哪天|第几|第1题|第二题|答案呢|是谁|为什么|还有|哪页|出处|哪一页"));
        string? prior=follow?history.LastOrDefault(l=>l.User && !l.Text.Contains("看不到"))?.Text:null;
        string q=(prior==null?text:prior[..Math.Min(prior.Length,160)]+" "+text)
            .Replace("个人专业知识库","知识库").Replace("今年",DateTime.Today.Year.ToString()).Replace("去年",(DateTime.Today.Year-1).ToString());
        bool review=Regex.IsMatch(q,"逐题|审阅|审稿|逐条检查|重复题|有无错误|有没有错误|错误答案|全文分析|阅读全文|通读|核对全文|逐段|校对全文|检查.*(试卷|论文|考试卷|考卷)|(试卷|论文|考试卷|考卷).*检查");
        bool needs=mode==1 || review || (hadSources&&follow) || Regex.IsMatch(text,"知识库|资料库|我的资料|我有哪些|哪些课|本地文件|我上传|我导入|我保存|我收藏|我以前|课表|查找|找出|帮我找|检索|原文|我的课|这学期|我的论文|我的文档|我的试卷");
        bool direct=Regex.IsMatch(text,"^(你好|谢谢|你是谁|早上好|再见|翻译|润色|写一篇|帮我写|改写|创作|编写代码)");
        return new(q,mode!=2 && (needs || (!direct && text.Length>=2 && text.Any(char.IsLetter))),needs,review,prior!=null);
    }
}

// Each file has a persisted sparse term vector per passage. The inverted lists
// are assembled once on load. Identical digests never need re-tokenization.
sealed class LocalSearch {
    static readonly string[][] Concepts=[
        ["课表","课程表","哪些课","课程安排","授课计划","上课时间","排课","教学任务","课表安排","课程教学进度","教学进度表","授课安排"],
        ["考题","考试题","试题","试卷","考卷","考试卷"],
        ["中风","脑卒中","stroke"],["高血压","hypertension"],["糖尿病","diabetes"],
        ["脊髓损伤","spinal cord injury"],["随机对照","随机试验","randomized controlled trial"],
        ["综述","系统评价","systematic review"],["图书","书籍","借阅","归还"],["文献","期刊","论文"]
    ];
    internal static IEnumerable<string> Tokens(string s){
        s=s.ToLowerInvariant();
        foreach(Match m in Regex.Matches(s,@"[a-z0-9]+|[\u3400-\u9fff]+")){
            string word=m.Value;
            if(word[0]<128 || word.Length<2)yield return word;
            else for(int i=0;i<word.Length-1;i++)yield return word.Substring(i,2);
        }
        for(int i=0;i<Concepts.Length;i++)if(Concepts[i].Any(s.Contains))yield return "#"+i;
    }
    sealed record Entry(int Id,Passage Piece);
    readonly Dictionary<string,List<Entry>> byFile=new(StringComparer.OrdinalIgnoreCase);
    readonly Dictionary<int,Passage> rows=[];
    readonly Dictionary<string,List<int>> postings=new(StringComparer.Ordinal);
    int serial,retired;
    public int Built {get;private set;}
    public int Count=>byFile.Count;
    readonly string directory;
    public LocalSearch(string? dir=null){directory=dir??Path.Combine(Store.Home,"Index");}
    string Cache(string path)=>Path.Combine(directory,Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(path.ToUpperInvariant())))+".fts18");
    public void Remove(string file,bool delete=true){
        if(byFile.Remove(file,out var list))foreach(var item in list){rows.Remove(item.Id);retired++;}
        if(delete)File.Delete(Cache(file));
    }
    public void Update(Dictionary<string,Book> books,CancellationToken ct){
        Directory.CreateDirectory(directory);
        foreach(string old in byFile.Keys.Where(f=>!books.ContainsKey(f)).ToArray())Remove(old);
        if(retired>Math.Max(500,rows.Count/4)){
            foreach(var pair in postings.ToArray()){
                pair.Value.RemoveAll(id=>!rows.ContainsKey(id));
                if(pair.Value.Count==0)postings.Remove(pair.Key);
            }
            retired=0;
        }
        Append(books.Values,ct);
    }
    public void Append(IEnumerable<Book> batch,CancellationToken ct){
        Directory.CreateDirectory(directory);
        foreach(var b in batch){
            ct.ThrowIfCancellationRequested();
            if(byFile.TryGetValue(b.File,out var saved) && saved.Count>0 && saved[0].Piece.Digest==b.Digest)continue;
            var parts=Library.Pieces(b).ToArray();
            string path=Cache(b.File);
            List<string[]> vectors=[];
            if(File.Exists(path)){
                try{
                    using var input=new BinaryReader(File.OpenRead(path));
                    if(input.ReadString()==b.Digest && input.ReadInt32()==parts.Length){
                        foreach(var piece in parts)vectors.Add(input.ReadString().Split(' ',StringSplitOptions.RemoveEmptyEntries));
                    }
                }catch(Exception e) when(e is IOException or FormatException){vectors.Clear();}
            }
            if(vectors.Count!=parts.Length){
                using(var output=new BinaryWriter(File.Create(path+".part"))){
                    output.Write(b.Digest);output.Write(parts.Length);
                    foreach(var p in parts){
                        ct.ThrowIfCancellationRequested();
                        var features=Tokens(Path.GetFileNameWithoutExtension(b.File)+" "+p.Text).Distinct().ToArray();
                        vectors.Add(features);output.Write(string.Join(" ",features));
                    }
                }
                File.Move(path+".part",path,true);Built++;
            }
            Remove(b.File,false);
            List<Entry> entries=[];
            for(int i=0;i<parts.Length;i++){
                int id=++serial;rows[id]=parts[i];entries.Add(new(id,parts[i]));
                foreach(string term in vectors[i]){
                    if(!postings.TryGetValue(term,out var ids))postings[term]=ids=[];
                    ids.Add(id);
                }
            }
            byFile[b.File]=entries;
        }
    }
    public List<Passage> Find(Dictionary<string,Book> books,string query,string? category,CancellationToken ct){
        var cleaned=Regex.Replace(query,"在个人专业知识库里|你看不到吗|专业知识库|知识库|资料库|请问|请帮我|帮我|检索|你能|是否|给我|查一下|一下|能够|什么|怎么|这个|我的|需要|请你|能不能|标注出处|简短回答|哪里|应该|多少|资料中|我保存的|我上传的|请根据|检查|告诉我|有没有|错误"," ");
        var terms=Tokens(cleaned).Where(t=>t.Length>1 || cleaned.Length==1).Distinct().Take(64).ToArray();
        var scores=new Dictionary<int,(double score,int count,bool alias)>();
        foreach(string term in terms){
            ct.ThrowIfCancellationRequested();
            if(!postings.TryGetValue(term,out var ids))continue;
            bool alias=term.StartsWith('#');
            double weight=(alias?2:1)*Math.Log(1.0+(double)(rows.Count+1)/(ids.Count+1));
            foreach(int id in ids){
                if(!rows.TryGetValue(id,out var p) || !books.TryGetValue(p.File,out var book) || p.Digest!=book.Digest ||
                     (category!=null && category!="全部分类" && category!=book.Category))continue;
                var old=scores.GetValueOrDefault(id);
                scores[id]=(old.score+weight*(book.Title.Contains(term,StringComparison.OrdinalIgnoreCase)?5:1),old.count+1,old.alias||alias);
            }
        }
        int min=terms.Length<3?1:Math.Clamp((terms.Length+2)/3,2,4);
        string exact=cleaned.Trim();
        if(exact.Length>=2){
            foreach(int id in scores.Keys.ToArray()){
                var old=scores[id];var row=rows[id];
                double bonus=(Path.GetFileNameWithoutExtension(row.File).Contains(exact,StringComparison.OrdinalIgnoreCase)?18:0)
                    +(row.Text.Contains(exact,StringComparison.OrdinalIgnoreCase)?8:0);
                scores[id]=(old.score+bonus,old.count,old.alias);
            }
        }
        var codes=Regex.Matches(query,"[A-Za-z]{2,}[0-9]{3,}").Select(m=>m.Value).ToArray();
        if(Regex.IsMatch(query,"课表|课程表|授课|教学进度|排课|课程安排|上课|学时|哪些课")){
            var focus=terms.Except(Tokens("教学进度表 授课安排 课程安排 课程表 课表 计划 上课 日期 时间 学时")).ToHashSet();
            foreach(int id in scores.Keys.ToArray()){
                var old=scores[id];var row=rows[id];string name=Path.GetFileName(row.File);
                if(!Regex.IsMatch(name,"课表|课程表|授课|教学进度|排课|课程安排"))continue;
                int n=Tokens(row.Text.Normalize(NormalizationForm.FormKC)).Intersect(focus).Count();
                scores[id]=(old.score+(Compute.Personal(query,name)?100:0)+6*n,old.count,old.alias);
            }
        }
        var candidates=scores.Where(p=>p.Value.count>=min||p.Value.alias)
            .Where(p=>codes.Length==0 || codes.Any(c=>Regex.IsMatch(Path.GetFileName(rows[p.Key].File)+" "+rows[p.Key].Text,"(?<![a-z0-9])"+c+"(?![a-z0-9])",RegexOptions.IgnoreCase)))
            .OrderByDescending(p=>p.Value.score).Select(p=>rows[p.Key]).Take(240).ToArray();
        var current=candidates.Select(p=>p.File).Distinct().Where(path=>Library.Current(books[path])).ToHashSet();
        var valid=candidates.Where(p=>current.Contains(p.File)).ToList();
        if(valid.Count==0 && Regex.IsMatch(query,"全部资料|所有文档|本分类|全部文件"))
            valid.AddRange(books.Values.Where(b=>(category is null or "全部分类" || b.Category==category)&&Library.Current(b)).Take(9).Select(b=>Library.Pieces(b).First()));
        return valid.DistinctBy(p=>p.File).Concat(valid).Distinct().Take(9).ToList();
    }
}
