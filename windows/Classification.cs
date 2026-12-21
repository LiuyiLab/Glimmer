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
        var label=Assess(title,pages).Label;
        return label.Length==0?root.Category:label;
    }
    public static (string Label,string Reason) Assess(string title,List<PageText> pages){
        var intro=string.Join(" ",pages.Take(3).Select(p=>p.Text[..Math.Min(450,p.Text.Length)])).ToLowerInvariant();
        var heading=intro[..Math.Min(120,intro.Length)];
        title=title.ToLowerInvariant();
        if(rules[0].Words.FirstOrDefault(w=>title.Contains(w)||heading.Contains(w)) is string kind)return (rules[0].Label,"文种 · "+kind);
        if(Regex.IsMatch(title,"工作汇报|活动总结|个人简介|专家简介|人员名单|申请审批|履历"))return ("行政与事务","文种 · 汇报或人员资料");
        if(Regex.IsMatch(title,"课程标准|教学设计|授课提纲"))return ("教学资料","文种 · 课程材料");
        var evidence=intro+" "+string.Join(" ",pages.Skip(3).Take(4).Concat(pages.TakeLast(1)).Select(p=>p.Text[..Math.Min(300,p.Text.Length)])).ToLowerInvariant();
        string[][] structure=[["doi:","doi.org/"],["摘要","abstract"],["关键词","keywords"],["方法","methods"],["结果","results"],["参考文献","references"]];
        if(!rules.Take(4).Any(r=>r.Words.Any(title.Contains))&&!Regex.IsMatch(title,"综述|指南|共识|meta-analysis|systematic review") &&
           structure.Count(group=>group.Any(evidence.Contains))>=3)return ("研究论文","跨段论文结构");
        foreach(string sample in new[]{title,heading,intro})
            foreach(var (label,words) in rules)
                if((sample==title||label!="研究论文")&&words.FirstOrDefault(sample.Contains) is string hit)return (label,(sample==title?"文件名 · ":"正文 · ")+hit);
        var votes=rules.Select(r=>(r.Label,N:r.Words.Count(evidence.Contains))).OrderByDescending(x=>x.N).ToArray();
        if(votes[0].N>=2 && votes[0].N>votes[1].N)return (votes[0].Label,"多段文种特征");
        string[][] signals=[["doi:","doi.org/"],["摘要","abstract"],["关键词","keywords"],["方法","methods"],["结果","results"]];
        return signals.Count(group=>group.Any(intro.Contains))>=3?("研究论文","多项论文结构特征"):("","");
    }
}

record SavedCategory(string File,string Digest,string Name);
sealed class CategoryChoice {
    public bool Apply { get;set; }
    public string File {get;init;}="";
    public string Digest {get;init;}="";
    public string Before {get;init;}="";
    public string After {get;init;}="";
    public string Reason {get;init;}="";
    public string Title=>Path.GetFileName(File);
    public bool IsFolder=>After.StartsWith(LibraryClassifier.DirectoryPrefix,StringComparison.Ordinal);
    public static List<CategoryChoice> Plan(IEnumerable<Book> books,IEnumerable<Root>? roots=null){
        var all=books.ToArray();
        var model=new LibraryClassifier(all,roots);
        var plan=new List<CategoryChoice>();
        foreach(var b in all){
            var (label,reason)=Classification.Assess(b.Title,b.Pages);
            bool apply=b.Category=="未分类";
            if(b.Category.StartsWith(LibraryClassifier.DirectoryPrefix,StringComparison.Ordinal))continue;
            if(label.Length==0 && apply){
                var guess=model.Predict(b);
                var group=LibraryClassifier.Group(model.Folders(b));
                var genre=model.Genre(b);
                if(genre!=null&&(!guess.Strong||guess.Label==genre)){label=genre;reason="目录或文件名 · 正文佐证";}
                else if(guess.Strong&&genre==null){label=guess.Label;reason="本机模型 · 多项吻合";}
                else if(group.Length>0){label=group;reason="按来源目录归组";apply=false;}
                else{label=guess.Label;reason="本机模型 · 请复核";apply=false;}
            }
            if(label.Length==0 || label==b.Category)continue;
            plan.Add(new(){File=b.File,Digest=b.Digest,Before=b.Category,After=label,Reason=reason,Apply=apply});
        }
        return plan.OrderByDescending(r=>r.Apply).ThenBy(r=>r.IsFolder).ToList();
    }
    public static void Restore(Store db,Library library){
        foreach(var item in db.Confirmed)
            if(library.Books.TryGetValue(item.File,out var b)&&b.Digest==item.Digest)
                library.Books[item.File]=b with{Category=item.Name};
    }
    public static void Commit(Store db,Library library,IEnumerable<CategoryChoice> plan){
        var next=db.Confirmed.ToDictionary(r=>r.File,StringComparer.OrdinalIgnoreCase);
        foreach(var row in plan.Where(r=>r.Apply)){
            if(!library.Books.TryGetValue(row.File,out var b)||row.Digest!=b.Digest||row.Before!=b.Category)
                throw new IOException("资料已改变，请重新预览。");
            next[row.File]=new(row.File,row.Digest,row.After);
        }
        var old=db.Confirmed;
        db.Confirmed=next.Values.Where(r=>library.Books.ContainsKey(r.File)).ToList();
        try{db.Save();}catch{db.Confirmed=old;throw;}
        Restore(db,library);
    }
}

public partial class Shell {
    async void OrganizeLibrary(object s,RoutedEventArgs e){
        if(selecting){Warn("请先退出多选。");return;}
        await Run("正在本机整理分类建议…",async ct=>{
            var plan=await Task.Run(()=>CategoryChoice.Plan(lib.Books.Values,db.Roots),ct);
            ct.ThrowIfCancellationRequested();
            if(plan.Count==0){Warn("没有新的分类建议。文件和分类均未改变。");return;}
            var panel=new DockPanel{Margin=new Thickness(18)};
            var dialog=new Window{Owner=this,Title="整理与复核分类",Width=820,Height=560,Content=panel,WindowStartupLocation=WindowStartupLocation.CenterOwner};
            var summary=new TextBlock{Text="本机模型参考文件夹、文件名、正文摘要和已有分类。高把握的未分类建议已勾选，目录归组需单独选择。",TextWrapping=TextWrapping.Wrap,Margin=new Thickness(0,0,0,12)};
            var bar=new WrapPanel{Margin=new Thickness(0,12,0,0)};
            var pick=new Button{Content="选中当前列表"};
            var folders=new Button{Content=$"选中目录归组（{plan.Count(r=>r.IsFolder)}）",Margin=new Thickness(8,0,0,0),IsEnabled=plan.Any(r=>r.IsFolder)};
            var clear=new Button{Content="取消本列表",Margin=new Thickness(8,0,18,0)};
            var cancel=new Button{Content="取消",IsCancel=true};
            var save=new Button{Content="应用勾选项",Margin=new Thickness(8,0,0,0)};
            var scope=new ComboBox{ItemsSource=new[]{"未分类建议","复核已有分类"},SelectedIndex=plan.Any(x=>x.Before=="未分类")?0:1,Margin=new Thickness(0,0,0,8)};
            var grid=new DataGrid{AutoGenerateColumns=false,CanUserAddRows=false,CanUserDeleteRows=false,EnableRowVirtualization=true,RowHeight=31,HeadersVisibility=DataGridHeadersVisibility.Column};
            grid.Columns.Add(new DataGridCheckBoxColumn{Header="采用",Binding=new System.Windows.Data.Binding("Apply"){UpdateSourceTrigger=System.Windows.Data.UpdateSourceTrigger.PropertyChanged},Width=60});
            foreach(var (title,field,width) in new[]{("文件","Title",250),("当前","Before",120),("建议","After",130),("依据","Reason",170)})
                grid.Columns.Add(new DataGridTextColumn{Header=title,Binding=new System.Windows.Data.Binding(field),Width=width,IsReadOnly=true});
            void Display(){grid.ItemsSource=plan.Where(x=>(x.Before=="未分类")== (scope.SelectedIndex==0)).ToList();}
            void SelectRows(bool flag){
                grid.CommitEdit();
                foreach(var row in grid.Items.Cast<CategoryChoice>())row.Apply=flag;
                grid.Items.Refresh();
            }
            folders.Click+=(_,_)=>{
                grid.CommitEdit();grid.CommitEdit();
                foreach(var row in plan.Where(r=>r.IsFolder&&r.Before=="未分类"))row.Apply=true;
                scope.SelectedIndex=0;grid.Items.Refresh();
            };
            pick.Click+=(_,_)=>SelectRows(true);clear.Click+=(_,_)=>SelectRows(false);
            save.Click+=(_,_)=>{
                grid.CommitEdit();grid.CommitEdit();
                var n=plan.Count(x=>x.Apply);
                if(n>0 && MessageBox.Show(dialog,$"应用两个列表中勾选的 {n} 项分类？原文件不移动。","确认整理",MessageBoxButton.YesNo)==MessageBoxResult.Yes)dialog.DialogResult=true;
            };
            scope.SelectionChanged+=(_,_)=>Display();
            foreach(var btn in new[]{pick,folders,clear,cancel,save})bar.Children.Add(btn);
            DockPanel.SetDock(summary,Dock.Top);DockPanel.SetDock(scope,Dock.Top);DockPanel.SetDock(bar,Dock.Bottom);
            panel.Children.Add(summary);panel.Children.Add(scope);panel.Children.Add(bar);panel.Children.Add(grid);
            Display();
            if(dialog.ShowDialog()!=true)return;
            CategoryChoice.Commit(db,lib,plan);
            RenderLibrary();
        });
    }
}
