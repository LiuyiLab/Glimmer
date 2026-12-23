namespace Muse;

public partial class Shell {
    bool updatingCatalog;
    Book[] visibleFiles=[];
    int filterGeneration;
    Skipped[] reviewSnapshot=[];
    Book[] displayedBooks=[],queue=[];
    void PickView(object sender,RoutedEventArgs args){
        if(!initialized)return;
        QuickFind.Clear();AllFiles.UnselectAll();
        UpdateView();
    }
    void SelectFailures(object sender,RoutedEventArgs args)=>AllFiles.SelectAll();
    async void RetrySelection(object sender,RoutedEventArgs args){
        if(task!=null||selecting||FailedView.IsChecked!=true)return;
        if(Paused){Warn("请先继续导入。");return;}
        var chosen=AllFiles.SelectedItems.Cast<Book>().Select(b=>b.File).ToHashSet(StringComparer.OrdinalIgnoreCase);
        if(chosen.Count==0){Warn("请选择需要重新识别的文件。");return;}
        if(chosen.Count>1 && MessageBox.Show(this,$"仅重新读取所选 {chosen.Count} 份文件，保留原件。","重新识别",MessageBoxButton.OKCancel)!=MessageBoxResult.OK)return;
        await Run("重新识别所选文件…",ct=>RefreshBooks(false,ct,true,chosen));
    }
    void LabelSelection(object sender,RoutedEventArgs args){
        if(task!=null||selecting||FailedView.IsChecked!=true)return;
        if(AllFiles.SelectedItems.Count!=1 || AllFiles.SelectedItem is not Book b){Warn("请选择一份文件指定分类。");return;}
        try{lib.LabelFailure(b.File,ReviewCategory.Text);RenderLibrary();}
        catch(Exception ex){Warn(ex.Message);}
    }

    void NewLibrary(object sender,RoutedEventArgs args){
        if(task!=null||selecting)return;
        var input=new TextBox{MaxLength=32,Padding=new Thickness(8)};
        var create=new Button{Content="创建并切换",IsDefault=true,Margin=new Thickness(0,12,0,0)};
        var panel=new StackPanel{Margin=new Thickness(20)};
        panel.Children.Add(new TextBlock{Text="使用独立的资料、分类和索引。保留原库及对话。",Margin=new Thickness(0,0,0,12)});
        panel.Children.Add(input);panel.Children.Add(create);
        var dialog=new Window{Owner=this,Title="新建知识库",Width=400,SizeToContent=SizeToContent.Height,Content=panel,WindowStartupLocation=WindowStartupLocation.CenterOwner};
        create.Click+=(_,_)=>dialog.DialogResult=true;
        dialog.Loaded+=(_,_)=>input.Focus();
        if(dialog.ShowDialog()!=true)return;
        string name=input.Text.Trim();
        if(name.Length==0||db.OtherLibraries.Append(db.Current()).Any(c=>name.Equals(c.Name,StringComparison.OrdinalIgnoreCase))){
            Warn("请输入不重复的知识库名称。");return;
        }
        ActivateLibrary(new(Guid.NewGuid(),name,[],[],[]));
    }
    void PickLibrary(object sender,SelectionChangedEventArgs args){
        if(!updatingCatalog && Catalogs.SelectedItem is CollectionState value && value.Id!=db.ActiveId)ActivateLibrary(value);
    }
    async void ActivateLibrary(CollectionState value){
        if(task!=null||selecting){updatingCatalog=true;Catalogs.SelectedIndex=0;updatingCatalog=false;return;}
        var next=new Library(value.Id);
        await Run("打开知识库…",async ct=>{
            var state=new Store{Roots=value.Roots,Excluded=value.Excluded,Confirmed=value.Confirmed};
            await Task.Run(()=>next.Restore(state),ct);
            ct.ThrowIfCancellationRequested();
            engine.Stop();db.Choose(value);
            lib=next;reviewSnapshot=[];displayedBooks=[];queue=[];ReviewCategory.Text="";AllView.IsChecked=true;
            QuickFind.Clear();Mode.SelectedIndex=0;Scope.SelectedIndex=0;
            if(current.Lines.Count!=0||current.Draft.Length!=0){current=new();db.Chats.Insert(0,current);}
            Detach(this,new());UpdateHistory();RenderChat();
        });
        RenderLibrary();
        if(!Paused && db.Roots.Count>0)Interlocked.Exchange(ref dirty,1);
    }
    void PublishFiles(Book[] ready,string[] pending){
        var waiting=pending.ToHashSet(StringComparer.OrdinalIgnoreCase);
        displayedBooks=ready.Where(b=>!waiting.Contains(b.File)).OrderBy(b=>b.Title).ToArray();
        queue=pending.Select(f=>new Book(f,"正在排队","","",[])).ToArray();
        UpdateView();
    }
    void UpdateView(){
        var skip=displayedBooks.Concat(queue).Select(b=>b.File).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var rows=reviewSnapshot.Where(m=>!skip.Contains(m.File)).OrderBy(m=>Path.GetFileName(m.File)).ToArray();
        // Display placeholders stay outside Books, search and model context.
        var failed=rows.Where(m=>m.Original==null).Select(m=>new Book(m.File,
            "无法读取 · "+(m.ManualCategory==null?"":"「"+m.ManualCategory+"」 ")+(m.Reason??"未完成"),m.Stamp,"",[])).ToArray();
        var copies=rows.Where(m=>m.Original!=null).Select(m=>new Book(m.File,"重复文件 · 已收录 "+m.Original,m.Stamp,"",[])).ToArray();
        var unassigned=displayedBooks.Where(b=>b.Category is "" or "未分类").ToArray();
        AllView.Content=$"全部资料 {displayedBooks.Length+failed.Length+queue.Length}";
        IndexedView.Content=$"已建立索引 {displayedBooks.Length}";
        UnassignedView.Content=$"未分类 {unassigned.Length}";
        FailedView.Content=$"无法读取 {failed.Length}";
        DuplicateView.Content=$"重复文件 {copies.Length}";
        ReviewActions.Visibility=FailedView.IsChecked==true?Visibility.Visible:Visibility.Collapsed;
        ReviewCategory.ItemsSource=displayedBooks.Select(b=>b.Category).Concat(db.Roots.Select(r=>r.Category))
            .Where(c=>c!=""&&c!="未分类").Distinct().Order().ToArray();
        visibleFiles=FailedView.IsChecked==true?failed:DuplicateView.IsChecked==true?copies:
            IndexedView.IsChecked==true?displayedBooks:UnassignedView.IsChecked==true?unassigned:
            queue.Concat(failed).Concat(displayedBooks).ToArray();
        SearchFiles(this,null);
    }
    async void SearchFiles(object sender,TextChangedEventArgs? args){
        int id=++filterGeneration;
        string query=QuickFind.Text.Trim();
        var input=visibleFiles;
        var previous=(AllFiles.SelectedItem as Book)?.File;
        if(query.Length>0){
            await Task.Delay(150);
            if(id!=filterGeneration)return;
            input=await Task.Run(()=>input.Where(b=>b.Details.Contains(query,StringComparison.OrdinalIgnoreCase)
                || b.Pages.Any(p=>p.Text.Contains(query,StringComparison.OrdinalIgnoreCase))).ToArray());
            if(id!=filterGeneration)return;
        }
        AllFiles.ItemsSource=input;
        if(previous!=null)AllFiles.SelectedItem=input.FirstOrDefault(b=>b.File==previous);
        FileCount.Text=FailedView.IsChecked==true?$"{input.Length} 份 · Ctrl 或 Shift 多选重试，单选指定分类。读取成功后才可问答。":
            $"{input.Length} 份  ·  搜索文件名、分类或正文   /   选中后按空格预览，双击打开";
    }
    Book? PickSource(){
        if(AllFiles.SelectedItems.Count!=1 || AllFiles.SelectedItem is not Book b){Warn("请选中一份文件。");return null;}
        var excluded=db.Excluded.ToHashSet(StringComparer.OrdinalIgnoreCase);
        if(db.Roots.Any(r=>Hybrid.Allowed(b.File,r,excluded,true)) && (b.Stamp==""||Library.Current(b)))return b;
        Warn("文件已变化、已移除或不可访问，请同步后再试。");return null;
    }
    void OpenSource(object sender,RoutedEventArgs args){
        if(PickSource() is Book b)Open(b.File);
    }
    void ShowFolder(object sender,RoutedEventArgs args){
        if(PickSource() is not Book b)return;
        try{Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,"..","explorer.exe")){Arguments="/select,\""+b.File+"\"",UseShellExecute=false});}
        catch(Exception ex){Warn(ex.Message);}
    }
    void FileKey(object sender,KeyEventArgs e){
        if(e.Key==System.Windows.Input.Key.Space){e.Handled=true;PreviewSource(sender,e);}
        if(e.Key==System.Windows.Input.Key.Enter){e.Handled=true;OpenSource(sender,e);}
    }
    async void PreviewSource(object sender,RoutedEventArgs args){
        if(PickSource() is not Book b)return;
        var memo=reviewSnapshot.FirstOrDefault(m=>m.File==b.File);
        if(b.Pages.Count==0 && memo==null){Warn("正文还在排队，可以直接打开原件。");return;}
        var pages=memo?.Original is string source?displayedBooks.FirstOrDefault(x=>x.File==source && x.Digest==memo.Digest)?.Pages:b.Pages;
        var body=new TextBox{IsReadOnly=true,TextWrapping=TextWrapping.Wrap,FontSize=16,Padding=new Thickness(20),
            Text=pages is {Count:>0}?string.Join("\n\n",pages.Select(p=>p.Text)):b.Title+"\n\n"+b.Details+"\n\n暂无可预览的正文。可打开原件检查或修复。",
            VerticalScrollBarVisibility=ScrollBarVisibility.Auto};
        var dialog=new Window{Owner=this,Title=b.Title+" · 预览",Width=768,Height=610,Content=body,WindowStartupLocation=WindowStartupLocation.CenterOwner};
        if(pages is not {Count:>0}){
            try{
                string ext=Path.GetExtension(b.File).ToLowerInvariant();
                if(ext==".pdf"){
                    var first=await Reader.ShowPdf(b.File,1);
                    dialog.Content=new Image{Source=first,Stretch=Stretch.Uniform};
                }else if(ext is ".txt" or ".md" or ".csv"){
                    using var stream=File.OpenText(b.File);
                    char[] chars=new char[32768];
                    var sample=new string(chars,0,await stream.ReadAsync(chars.AsMemory()));
                    if(!string.IsNullOrWhiteSpace(sample))body.Text=sample;
                }
            }catch(Exception ex){body.Text+="\n"+ex.Message;}
            if(!IsLoaded || !Library.Current(b))return;
        }
        dialog.PreviewKeyDown+=(_,key)=>{if(key.Key==System.Windows.Input.Key.Escape||key.Key==System.Windows.Input.Key.Space){key.Handled=true;dialog.Close();}};
        dialog.ShowDialog();
    }
}
