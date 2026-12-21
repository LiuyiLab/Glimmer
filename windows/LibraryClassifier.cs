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
    static string[] Abstract(Book b){
        // Bounded extractive summary, including the middle and conclusion.
        int n=b.Pages.Count;
        if(n==0)return [];
        return new[]{0,1,n/3,n/2,2*n/3,n-1}.Distinct().Where(i=>i<n)
            .SelectMany(i=>{var s=b.Pages[i].Text;return Terms(s[..Math.Min(s.Length,150)],40);}).Distinct().Order(StringComparer.Ordinal).ToArray();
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
        Terms(Path.GetFileNameWithoutExtension(b.Title),60),Abstract(b));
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
        return (best.Key,query.Abstract.Length>=8 && share>=.82 && support>=3 && best.First().Score>=.39);
    }
}

