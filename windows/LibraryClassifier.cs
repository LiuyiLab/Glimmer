namespace Muse;

// Sparse, library-local TF-IDF nearest neighbours. No learned state crosses a review.
sealed class LibraryClassifier {
    internal const string DirectoryPrefix="目录 · ";
    internal sealed record Features(string[] Folder,string[] Title,string[] Abstract);
    record Sample(string Label,Features Data);
    readonly List<Sample> training=[];
    readonly Dictionary<string,List<(int Id,double Weight)>> postings=new();
    readonly Dictionary<string,int> frequency=new();
    readonly string[] roots;
    static readonly Regex pieces=new(@"[\u3400-\u9fff]{2,}|[a-z]{3,}",RegexOptions.CultureInvariant);
    static string[] Terms(string text,int limit){
        var set=new HashSet<string>();
        foreach(Match m in pieces.Matches(text.ToLowerInvariant())){
            string word=m.Value;
            if(word[0]<128)set.Add(word);
            else for(int i=1;i<word.Length&&set.Count<limit;i++)set.Add(word.Substring(i-1,2));
            if(set.Count>=limit)break;
        }
        return set.OrderBy(s=>s,StringComparer.Ordinal).ToArray();
    }
    static readonly (string Label,string[] Context,string[] Evidence)[] genres=[
        ("行政与事务",["简介","简历","履历","个人信息","人员信息"],["教授","医师","医生","从事","毕业","职称","工作单位","现任","专长"]),
        ("临床资料",["病例","病案","查房","病区","门诊记录"],["主诉","病史","查体","入院","诊断","现病史"]),
        ("会议与活动",["年会","会议","大会","分会场","研讨会","讲座","培训班","论坛"],["主持","会场","讲者","签到","参会","会务","举办","日程","主办","主讲","会议时间"]),
        ("科研项目",["课题","基金","项目申报","研究项目","项目申请"],["立项","负责人","经费","申报","预算","结题","研究内容","项目编号"]),
        ("教学资料",["课件","讲义","授课","教案","备课","教学设计"],["学习目标","教学目标","重点难点","本章","思考题","掌握","熟悉","教学内容","第一节"]),
        ("课表与教务",["排班","课程","考核","监考","教务","排课"],["周次","节次","课程编号","学时","授课教师","开课学期","任课教师","课程名称"]),
        ("研究论文",["期刊","文献","论文","journal","article"],["doi.org/","doi:","received:","accepted:","abstract","abstracts","收稿日期"]),
        ("行政与事务",["职称","通知","聘任","考评","评审","申报材料"],["人事","申报条件","工作安排","聘任","公示","任职","申报人","申报表","附件","申报材料"]),
        ("书籍与教材",["书籍","教材","教科书","专著","电子书"],["出版社","前言","目录","出版发行","编委会","版权","第二章"])
    ];
    public string? Genre(Book b){
        var context=string.Join(" ",Folders(b).TakeLast(3).Append(b.Title)).ToLowerInvariant();
        var text=string.Join(" ",Excerpts(b)).ToLowerInvariant();
        var choices=genres.Where(r=>r.Context.Any(context.Contains)&&r.Evidence.Any(text.Contains)).Select(r=>r.Label).Distinct().ToList();
        return choices.Count==1?choices[0]:null;
    }
    static string[] Excerpts(Book b){
        // Bounded extractive summary, including the middle and conclusion.
        int n=b.Pages.Count;
        if(n==0)return [];
        return new[]{0,1,n/3,n/2,2*n/3,n-1}.Distinct().Where(i=>i<n)
            .Select(i=>{var s=b.Pages[i].Text;return s[..Math.Min(s.Length,150)];}).ToArray();
    }
    public string[] Folders(Book b){
        foreach(var root in roots){
            if(!b.File.StartsWith(root,StringComparison.OrdinalIgnoreCase))continue;
            var parts=b.File[root.Length..].Split(new[]{'\\','/'},StringSplitOptions.RemoveEmptyEntries).SkipLast(1).ToArray();
            return parts.Length>0?parts:[Path.GetFileName(root.TrimEnd('\\','/'))];
        }
        return [];
    }
    internal static string Group(string[] dirs){
        var name=dirs.FirstOrDefault()?.Trim()??"";
        if(name.Length==0)return "";
        return DirectoryPrefix+string.Concat(name.EnumerateRunes().Take(28).Select(r=>r.ToString()));
    }
    Features Make(Book b)=>new(Folders(b).TakeLast(3).Select(s=>s.ToLowerInvariant()).Distinct().Order(StringComparer.Ordinal).ToArray(),
        Terms(Path.GetFileNameWithoutExtension(b.Title),60),Excerpts(b).SelectMany(t=>Terms(t,40)).Distinct().Order(StringComparer.Ordinal).ToArray());
    static IEnumerable<(string Prefix,string[] Terms,double Weight)> Fields(Features f){
        yield return ("d",f.Folder,.28);
        yield return ("t",f.Title,.34);
        yield return ("s",f.Abstract,.38);
    }
    IEnumerable<(string Key,double Value)> Vector(Features data){
        foreach(var (prefix,terms,weight) in Fields(data)){
            var keys=terms.Select(t=>prefix+t).Select(k=>(Key:k,N:frequency.GetValueOrDefault(k)))
                .Where(p=>p.N<=Math.Max(30,training.Count*.25))
                .Select(p=>(p.Key,W:1+Math.Log((training.Count+1.0)/(p.N+1)))).ToArray();
            double norm=Math.Sqrt(keys.Sum(p=>p.W*p.W));
            foreach(var pair in keys)yield return (pair.Key,pair.W/norm*Math.Sqrt(weight));
        }
    }
    public LibraryClassifier(IEnumerable<Book> books,IEnumerable<Root>? scope=null){
        roots=(scope??[]).Select(r=>r.Path.TrimEnd('\\','/')+Path.DirectorySeparatorChar).OrderByDescending(r=>r.Length).ToArray();
        foreach(var b in books.OrderBy(b=>b.File,StringComparer.Ordinal)){
            if(b.Category is "" or "未分类"||b.Category.StartsWith(DirectoryPrefix,StringComparison.Ordinal))continue;
            var data=Make(b);
            training.Add(new(b.Category,data));
            foreach(var (prefix,terms,_) in Fields(data))foreach(var t in terms){
                string k=prefix+t;frequency[k]=frequency.GetValueOrDefault(k)+1;
            }
        }
        for(int i=0;i<training.Count;i++)foreach(var (key,w) in Vector(training[i].Data)){
            if(!postings.TryGetValue(key,out var list))postings[key]=list=[];
            list.Add((i,w));
        }
    }
    public (string Label,bool Strong) Predict(Book b){
        var query=Make(b);
        var hits=new Dictionary<int,(double Dir,double Title,double Body)>();
        foreach(var (key,w) in Vector(query)){
            if(!postings.TryGetValue(key,out var list))continue;
            foreach(var (i,v) in list){
                var h=hits.GetValueOrDefault(i);
                if(key[0]=='d')h.Dir+=w*v;else if(key[0]=='t')h.Title+=w*v;else h.Body+=w*v;
                hits[i]=h;
            }
        }
        var nearest=hits.Select(p=>(Id:p.Key,Label:training[p.Key].Label,H:p.Value,Score:p.Value.Dir+p.Value.Title+p.Value.Body))
            .Where(p=>p.Score>=.17 && p.H.Title+p.H.Body>=.08)
            .OrderByDescending(p=>p.Score).ThenBy(p=>p.Id).Take(7).ToArray();
        if(nearest.Length<2)return ("",false);
        var best=nearest.GroupBy(p=>p.Label).OrderByDescending(g=>g.Sum(p=>p.Score*p.Score)).First();
        double share=best.Sum(p=>p.Score*p.Score)/nearest.Sum(p=>p.Score*p.Score);
        if(best.Count()<2||share<.64)return ("",false);
        int support=best.Count(p=>p.Score>=.30 && p.H.Body>=.065 && (p.H.Dir>=.07||p.H.Title>=.065));
        int corroborated=best.Count(p=>p.Score>=.20 && p.H.Body>=.04 && (p.H.Dir>=.07||p.H.Title>=.05));
        bool strong=share>=.82 && support>=3 && best.First().Score>=.39;
        bool consensus=corroborated>=3 && share>=.87 && (best.First().Score>=.30 || share>=.94);
        return (best.Key,query.Abstract.Length>=8 && (strong||consensus));
    }
}

