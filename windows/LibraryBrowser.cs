namespace Muse;

public partial class Shell {
    bool updatingCatalog;
    Book[] visibleFiles=[];
    int filterGeneration;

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
            db.Choose(value);
            lib=next;
            QuickFind.Clear();Mode.SelectedIndex=0;Scope.SelectedIndex=0;
            if(current.Lines.Count!=0||current.Draft.Length!=0){current=new();db.Chats.Insert(0,current);}
            Detach(this,new());UpdateHistory();RenderChat();
        });
        RenderLibrary();
        if(!Paused && db.Roots.Count>0)Interlocked.Exchange(ref dirty,1);
    }
    void PublishFiles(Book[] ready,string[] pending){
        var waiting=pending.ToHashSet(StringComparer.OrdinalIgnoreCase);
        visibleFiles=ready.Where(b=>!waiting.Contains(b.File)).Concat(pending.Select(f=>new Book(f,"正在排队","","",[]))).OrderBy(b=>b.Title).ToArray();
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
        FileCount.Text=$"{input.Length} 份  ·  搜索文件名、分类或正文   /   选中后按空格预览，双击打开";
    }
    Book? PickSource(){
        if(AllFiles.SelectedItem is not Book b)return null;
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
    void PreviewSource(object sender,RoutedEventArgs args){
        if(PickSource() is not Book b)return;
        if(b.Pages.Count==0){Warn("正文还在排队，可以直接打开原件。");return;}
        var body=new TextBox{IsReadOnly=true,TextWrapping=TextWrapping.Wrap,FontSize=16,Padding=new Thickness(20),
            Text=string.Join("\n\n",b.Pages.Select(p=>p.Text)),VerticalScrollBarVisibility=ScrollBarVisibility.Auto};
        var dialog=new Window{Owner=this,Title=b.Title+" · 已收录正文",Width=768,Height=610,Content=body,WindowStartupLocation=WindowStartupLocation.CenterOwner};
        dialog.PreviewKeyDown+=(_,key)=>{if(key.Key==System.Windows.Input.Key.Escape||key.Key==System.Windows.Input.Key.Space){key.Handled=true;dialog.Close();}};
        dialog.ShowDialog();
    }
}
