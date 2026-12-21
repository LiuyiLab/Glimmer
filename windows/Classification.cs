namespace Muse;

// The same local title-first rules are used in the Mac client. No model requests.
static class Classification {
    static readonly (string Label,string[] Words)[] rules=[
        ("指南与共识",["指南","专家共识","临床路径","guideline","expert consensus"]),
        ("综述与荟萃分析",["综述","系统评价","荟萃分析","meta-analysis","systematic review","scoping review"]),
        ("量表与评估",["量表","评分表","评定表","评估表","questionnaire","rating scale"]),
        ("科研项目",["课题申报","申请书","开题报告","研究方案","伦理审查","研究计划","study protocol"]),
        ("教学资料",["课件","教案","教学大纲","讲义","授课","lecture notes"]),
        ("书籍与教材",["教材","专著","教科书","手册","isbn","textbook","handbook"]),
        ("研究论文",["研究论文","临床研究","随机对照","队列研究","original article","randomized trial","doi:","doi.org/"])
    ];
    public static string Assign(Root root,string title,List<PageText> pages){
        if(!root.Auto)return root.Category;
        foreach(string sample in new[]{title,string.Join(" ",pages.Take(4).Select(p=>p.Text[..Math.Min(500,p.Text.Length)]))})
            foreach(var (label,words) in rules)
                if(words.Any(w=>sample.Contains(w,StringComparison.OrdinalIgnoreCase)))return label;
        return root.Category;
    }
}
