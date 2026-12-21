using Microsoft.Win32;
namespace Muse;
public partial class Shell
{
    bool selecting,demoPause;
    bool Paused=>preview?demoPause:lib.Paused;
    void SkipCurrent(object s,RoutedEventArgs e){lib.Skip();}
    void ShowImport(int i,int total,string file,int page,int pages){
        SkipFile.Visibility=Visibility.Visible;
        Meter.IsIndeterminate=false;Meter.Value=100.0*(i-1)/total;
        Note($"{lib.Phase}  {i}/{total} · 剩余 {total-i+1}  "+(pages>0?$"·  第 {page}/{pages} 页  ":"")+"·  "+file);
    }
    async Task RefreshBooks(bool deep,CancellationToken ct,bool retry=false,IReadOnlySet<string>? only=null){
        var roots=db.Roots.ToArray();
        var excluded=db.Excluded.ToArray();
        Note("检查文件变动与重复记录…");
        Abort.Content="停止并保留进度";
        bool ended=false;
        var change=new Progress<(int,int,string,int,int)>(p=>{
            if(!ended && !ct.IsCancellationRequested)ShowImport(p.Item1,p.Item2,p.Item3,p.Item4,p.Item5);
        });
        var batches=new Progress<(Book[] ready,string[] pending)>(p=>{
            if(!ended && !ct.IsCancellationRequested)PublishFiles(p.ready,p.pending);
        });
        try{
            await Task.Run(()=>lib.Refresh(roots,deep,ct,excluded,(i,n,f,p,m)=>
                ((IProgress<(int,int,string,int,int)>)change).Report((i,n,f,p,m)),retry,(ready,pending)=>((IProgress<(Book[],string[])>)batches).Report((ready,pending)),only),ct);
        }finally{
            ended=true;SkipFile.Visibility=Visibility.Collapsed;Abort.Content="停止";
            Meter.IsIndeterminate=true;
            if(ct.IsCancellationRequested)await Task.Run(()=>lib.Index.Update(lib.Books,default));
            CategoryChoice.Restore(db,lib);
            RenderLibrary();
        }
    }
    Task Sync(bool deep,bool retry=false)=>Run("检查文件变动与重复记录…",ct=>RefreshBooks(deep,ct,retry));
    async void Resync(object s,RoutedEventArgs e){

        if(selecting)SetBatch(false);
        await Sync(false);
    }
    async void RetryFailed(object s,RoutedEventArgs e){
        if(!Paused && !selecting)await Sync(false,true);
    }
    void SetBatch(bool value){
        selecting=value;BatchSwitch.Content=value?"退出多选":"批量移除";
        Batch.Visibility=value?Visibility.Visible:Visibility.Collapsed;
        NormalList.Visibility=value?Visibility.Collapsed:Visibility.Visible;
        NameFilter.Clear();
        FilterList();
        AddDir.IsEnabled=!value&&!Paused;Retry.IsEnabled=!Paused&&!value&&reviewSnapshot.Any(m=>m.Original==null);
    }
    void ToggleBatch(object s,RoutedEventArgs e)=>SetBatch(!selecting);
    void FilterBooks(object s,TextChangedEventArgs e){if(initialized)FilterList();}
    void FilterList(){
        BookList.UnselectAll();
        var key=NameFilter.Text.Trim();
        BookList.ItemsSource=selecting?lib.Books.Values.Where(b=>b.Details.Contains(key,StringComparison.OrdinalIgnoreCase))
            .OrderBy(b=>b.File).ToArray():Array.Empty<Book>();
        UpdatePicked();
    }
    void UpdatePicked(){
        int n=BookList.SelectedItems.Count;
        PickedCount.Text=$"当前列表 {BookList.Items.Count} 份     ·     已选择 {n} 份";
        RemoveSelected.IsEnabled=n>0;
    }
    void CountPicked(object s,SelectionChangedEventArgs e){if(initialized)UpdatePicked();}
    void SelectBooks(object s,RoutedEventArgs e)=>BookList.SelectAll();
    void ClearBooks(object s,RoutedEventArgs e)=>BookList.UnselectAll();
    void RemoveBooks(object s,RoutedEventArgs e){
        var chosen=BookList.SelectedItems.Cast<Book>().Select(b=>b.File).ToArray();
        if(task!=null||chosen.Length==0)return;
        if(MessageBox.Show(this,$"从知识库移除选中的 {chosen.Length} 份资料？\n\n原文件和历史引用保留。同步时将跳过这些路径。","移除所选",MessageBoxButton.YesNo,MessageBoxImage.Warning,MessageBoxResult.No)!=MessageBoxResult.Yes)return;
        try{lib.Exclude(db,chosen);SetBatch(false);RenderLibrary();}
        catch(Exception ex){Warn("移除失败，请检查本地存储。"+ex.Message);}
    }
    void AskBooks(object s,RoutedEventArgs e){NewChat(s,e);Mode.SelectedIndex=0;}
    (string name,bool auto)? Category(string initial,bool automatic){
        var input=new TextBox{Text=initial,Padding=new Thickness(8),Margin=new Thickness(0,0,0,16)};
        var ok=new Button{Content="保存分类",IsDefault=true,HorizontalAlignment=HorizontalAlignment.Right};
        var panel=new StackPanel{Margin=new Thickness(22)};
        var auto=new CheckBox{Content="本地自动分类（上方名称用于未识别资料）",IsChecked=automatic,Margin=new Thickness(0,0,0,16)};
        panel.Children.Add(input);panel.Children.Add(auto);panel.Children.Add(ok);
        var dlg=new Window{Title="设置分类名称",Width=365,SizeToContent=SizeToContent.Height,Content=panel,Owner=this,WindowStartupLocation=WindowStartupLocation.CenterOwner};
        ok.Click+=(_,_)=>{if(!string.IsNullOrWhiteSpace(input.Text)&&input.Text.Trim()!="全部分类")dlg.DialogResult=true;};
        input.SelectAll();input.Focus();
        return dlg.ShowDialog()==true?(input.Text.Trim(), auto.IsChecked==true):null;
    }
    async void AddRoot(object s,RoutedEventArgs e){
        var dlg=new OpenFolderDialog{Title="选择资料文件夹，包含子目录"};
        if(dlg.ShowDialog(this)!=true)return;
        string dir=dlg.FolderName;
        static bool Under(string parent,string child)=>(child.TrimEnd('\\')+"\\").StartsWith(parent.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase);
        if(db.Roots.Any(r=>Under(dir,r.Path)||Under(r.Path,dir))||Under(dir,Store.Home)||Under(Store.Home,dir)){
            Warn("该目录与已有知识库或客户端数据目录重叠，请单独选择资料目录。");return;
        }
        var name=Category("未分类",true);if(name==null)return;
        db.Roots.Add(new(dir,name.Value.name,name.Value.auto,true));db.Save();RenderLibrary();await Sync(false);
    }
    void RenderLibrary(){
        WatchFolders();
        updatingCatalog=true;
        Catalogs.ItemsSource=db.OtherLibraries.Prepend(db.Current()).ToArray();
        Catalogs.SelectedIndex=0;updatingCatalog=false;
        reviewSnapshot=lib.ReviewFiles();
        PublishFiles(lib.Books.Values.ToArray(),[]);
        string? old=Scope.SelectedItem as string;
        var categories=new[]{"全部分类"}.Concat(db.Roots.Select(r=>r.Category)).Concat(lib.Books.Values.Select(b=>b.Category)).Distinct().ToArray();
        Scope.ItemsSource=categories;Scope.SelectedItem=old!=null&&categories.Contains(old)?old:categories[0];
        Sources.Children.Clear();
        AddDir.IsEnabled=!Paused && !selecting;
        BatchSwitch.IsEnabled=selecting||lib.Books.Count>0;
        Retry.IsEnabled=!Paused&&!selecting&&reviewSnapshot.Any(m=>m.Original==null);
        SyncNow.Content=Paused?"继续导入":"立即同步";
        if(selecting)FilterList();
        int unreadable=reviewSnapshot.Count(m=>m.Original==null);
        Summary.Text=$"已收录 {lib.Books.Count}  ·  重复 {reviewSnapshot.Length-unreadable}  ·  无法读取 {unreadable}  ·  "+(Paused?"已暂停，继续时核对剩余项":$"剩余 {lib.Remaining}  ·  监听变动并定期补查");
        if(db.Roots.Count==0)Summary.Text="支持 Excel、PPT、PDF、Word (.docx)、TXT、Markdown 和 CSV。请选择专门存放资料的文件夹。";
        foreach(var r in db.Roots){
            var panel=new StackPanel();var top=new DockPanel();
            var change=new Button{Content="更改分类",Padding=new Thickness(10,6,10,6)};
            var remove=new Button{Content="断开",Margin=new Thickness(7,0,0,0),Padding=new Thickness(10,6,10,6)};
            remove.IsEnabled=change.IsEnabled=!Paused;
            remove.Click+=async (_,_)=>{
                if(MessageBox.Show(this,"断开后会清除该目录的索引与排除记录。原文件和已保存对话不受影响。","断开文件夹",MessageBoxButton.YesNo)!=MessageBoxResult.Yes)return;
                try{lib.Disconnect(db,r);RenderLibrary();await Sync(false);}catch(Exception ex){Warn(ex.Message);}
            };
            change.Click+=async (_,_)=>{
                if(Category(r.Category,r.Auto) is {} name){db.Roots[db.Roots.IndexOf(r)]=r with{Category=name.name,Auto=name.auto};db.Save();await Sync(true);}
            };
            DockPanel.SetDock(remove,Dock.Right);DockPanel.SetDock(change,Dock.Right);
            top.Children.Add(remove);top.Children.Add(change);
            if(!r.OfficeSync){
                var office=new Button{Content="同步表格与幻灯片",IsEnabled=!Paused,Padding=new Thickness(8,5,8,5)};
                office.Click+=async (_,_)=>{
                    if(MessageBox.Show(this,"将开始导入此目录已有和新增的 Excel、PPT。继续吗？","启用同步",MessageBoxButton.YesNo)!=MessageBoxResult.Yes)return;
                    db.Roots[db.Roots.IndexOf(r)]=r with{OfficeSync=true};db.Save();await Sync(false);
                };
                DockPanel.SetDock(office,Dock.Right);top.Children.Add(office);
            }
            top.Children.Add(new TextBlock{Text=r.Auto?"自动分类 · 默认 "+r.Category:r.Category,FontSize=17,FontWeight=FontWeights.SemiBold,VerticalAlignment=VerticalAlignment.Center,TextTrimming=TextTrimming.CharacterEllipsis});
            panel.Children.Add(top);
            panel.Children.Add(new TextBlock{Text=r.Path,Style=(Style)FindResource("Muted"),Margin=new Thickness(0,3,0,10)});
            Sources.Children.Add(new Border{Style=(Style)FindResource("Card"),Child=panel});
        }
        if(lib.Errors.Count>0)Sources.Children.Insert(0,new TextBlock{Text=$"{lib.Errors.Count} 项未纳入检索\n"+string.Join("\n",lib.Errors.Take(8)),Foreground=ColorOf("#904713"),TextWrapping=TextWrapping.Wrap});
    }
    internal static void Preview(){
        Store.Home=Path.GetFullPath("preview-data");
        var db=new Store{Folder=Path.Combine(Store.Home,"demo")};
        db.Roots.Add(new(@"资料库\读书会","读书会"));
        db.Roots.Add(new(@"资料库\研究笔记","研究笔记",true));
        var shell=new Shell(db,true);
        shell.FontFamily=new FontFamily(new Uri(Path.GetFullPath(".")+Path.DirectorySeparatorChar),"./#Noto Sans CJK SC");
        var panel=shell.CanvasRoot;
        Directory.CreateDirectory("shots");
        void Shot(string name){
            var size=new Size(1100,760);
            panel.Measure(size);panel.Arrange(new Rect(size));panel.UpdateLayout();
            var bitmap=new RenderTargetBitmap(1375,950,120,120,PixelFormats.Pbgra32);
            bitmap.Render(panel);
            var encoder=new PngBitmapEncoder();encoder.Frames.Add(BitmapFrame.Create(bitmap));
            using var dest=File.Create("shots/"+name+".png");encoder.Save(dest);
        }
        shell.Consent.IsChecked=true;shell.Inspect();
        Shot("setup");
        shell.Status.Text="本地就绪";shell.Light.Fill=ColorOf("#18A77A");shell.Connection.Content="断开连接";
        shell.Navigate(shell.Chat);
        Shot("home");
        int n=0;
        foreach(var file in new[]{@"资料库\读书会\春季活动安排.pdf",@"资料库\读书会\志愿者指南.docx",@"资料库\研究笔记\阅读情况汇总.md",@"资料库\研究笔记\问卷设计.txt"}){
            shell.lib.Books[file]=new(file,n<2?"读书会":"研究笔记","",(++n).ToString(),[new(1,"演示")]);
        }
        shell.RenderLibrary();shell.Navigate(shell.LibraryView);
        if(shell.AllFiles.Items.Count!=4)throw new Exception("Missing files in browser");
        if(!shell.Summary.Text.Contains("重复 0") || shell.DuplicateView.Content?.ToString()!="重复文件 0")
            throw new Exception("Duplicate count mismatch");
        shell.AllFiles.SelectedIndex=0;Shot("library");
        shell.WorkBar.Visibility=Visibility.Visible;shell.Abort.Content="停止并保留进度";
        shell.lib.Phase="增量同步";shell.ShowImport(5,12,"春季活动手册.pdf",16,48);Shot("import");
        shell.WorkBar.Visibility=Visibility.Collapsed;shell.demoPause=true;shell.RenderLibrary();Shot("resume");
        shell.SetBatch(true);
        shell.BookList.SelectedItems.Add(shell.BookList.Items[0]);shell.BookList.SelectedItems.Add(shell.BookList.Items[1]);
        Shot("bulk");shell.SetBatch(false);
        shell.current.Name="两份资料里的集合时间";
        shell.current.Lines.Add(new(true,"对比活动安排和志愿者指南，大家分别几点到场？"));
        shell.current.Lines.Add(new(false,"读者 9:00 在东门签到 [1]。志愿者 8:30 在服务台集合 [2]，比读者早半小时。",[new(@"资料库\读书会\春季活动安排.pdf","1",3,"演示"),new(@"资料库\读书会\志愿者指南.docx","2",7,"演示")]));
        shell.UpdateHistory();shell.RenderChat();shell.Navigate(shell.Chat);
        if(shell.Mode.SelectedIndex!=0 || shell.Scope.SelectedIndex!=0)throw new InvalidOperationException("Smart search should default to all categories.");
        Shot("answer");
    }
}
