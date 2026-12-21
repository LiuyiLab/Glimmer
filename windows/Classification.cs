namespace Muse;

// The same local title-first rules are used in the Mac client. No model requests.
static class Classification {
    static readonly (string Label,string[] Words)[] rules=[
        ("会议与活动",["邀请函","邀请信","请柬","会议通知","会议议程","会议纪要","会议日程","成立大会","参会回执","会议手册","活动方案","invitation"]),
        ("课表与教务",["课程教学进度","教学进度","课程表","课表","授课安排","教学任务","排课","教学安排","调课","教学日历","监考安排"]),
        ("考试与题库",["试卷","试题","考卷","考题","题库","模拟题","答题卡","参考答案","选择题","评分标准"]),
        ("科研项目",["课题申报","项目申报","申请书","开题报告","研究方案","伦理审查","研究计划","结题报告","知情同意书","study protocol"]),
        ("教学资料",["课件","教案","教学大纲","讲义","授课","课堂","课程设计","教学查房","备课","lecture notes"]),
        ("指南与共识",["指南","专家共识","临床路径","guideline","expert consensus"]),
        ("综述与荟萃分析",["综述","系统评价","荟萃分析","meta-analysis","systematic review","scoping review"]),
        ("量表与评估",["量表","评分表","评定表","评估表","questionnaire","rating scale"]),
        ("书籍与教材",["教材","专著","教科书","手册","isbn","textbook","handbook"]),
        ("行政与事务",["工作总结","工作计划","工作报告","登记表","审批表","申请表","推荐表","报名表","公示","通知书"]),
        ("临床资料",["病历","病程记录","出院小结","出院记录","入院记录","检查报告","康复处方"]),
        ("研究论文",["研究论文","临床研究","随机对照","队列研究","original article","randomized trial"])
    ];
    public static string Assign(Root root,string title,List<PageText> pages){
        if(!root.Auto)return root.Category;
        var intro=string.Join(" ",pages.Take(3).Select(p=>p.Text[..Math.Min(450,p.Text.Length)])).ToLowerInvariant();
        var heading=intro[..Math.Min(120,intro.Length)];
        title=title.ToLowerInvariant();
        if(rules[0].Words.Any(w=>title.Contains(w)||heading.Contains(w)))return rules[0].Label;
        foreach(string sample in new[]{title,heading,intro})
            foreach(var (label,words) in rules)
                if((sample==title||label!="研究论文")&&words.Any(sample.Contains))return label;
        string[][] signals=[["doi:","doi.org/"],["摘要","abstract"],["关键词","keywords"],["方法","methods"],["结果","results"]];
        return signals.Count(group=>group.Any(intro.Contains))>=3?"研究论文":root.Category;
    }
}
