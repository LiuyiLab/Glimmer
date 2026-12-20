using Microsoft.Win32;
namespace Muse;
public partial class Shell
{
    async Task RefreshBooks(bool deep,CancellationToken ct){
        var roots=db.Roots.ToArray();
        await Task.Run(()=>lib.Refresh(roots,deep,ct),ct);
        RenderLibrary();
    }
    Task Sync(bool deep)=>Run("同步知识库 · 正在检查文件夹…",ct=>RefreshBooks(deep,ct));
    async void Resync(object s,RoutedEventArgs e)=>await Sync(true);
    void AskBooks(object s,RoutedEventArgs e){NewChat(s,e);UseKB.IsChecked=true;}
    string? Category(string initial){
        var input=new TextBox{Text=initial,Padding=new Thickness(8),Margin=new Thickness(0,0,0,16)};
        var ok=new Button{Content="保存分类",IsDefault=true,HorizontalAlignment=HorizontalAlignment.Right};
        var panel=new StackPanel{Margin=new Thickness(22)};
        panel.Children.Add(input);panel.Children.Add(ok);
        var dlg=new Window{Title="设置分类名称",Width=365,SizeToContent=SizeToContent.Height,Content=panel,Owner=this,WindowStartupLocation=WindowStartupLocation.CenterOwner};
        ok.Click+=(_,_)=>{if(!string.IsNullOrWhiteSpace(input.Text)&&input.Text.Trim()!="全部分类")dlg.DialogResult=true;};
        input.SelectAll();input.Focus();
        return dlg.ShowDialog()==true?input.Text.Trim():null;
    }
    async void AddRoot(object s,RoutedEventArgs e){
        var dlg=new OpenFolderDialog{Title="选择资料文件夹，包含子目录"};
        if(dlg.ShowDialog(this)!=true)return;
        string dir=dlg.FolderName;
        static bool Under(string parent,string child)=>(child.TrimEnd('\\')+"\\").StartsWith(parent.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase);
        if(db.Roots.Any(r=>Under(dir,r.Path)||Under(r.Path,dir))||Under(dir,Store.Home)||Under(Store.Home,dir)){
            Warn("该目录与已有知识库或客户端数据目录重叠，请单独选择资料目录。");return;
        }
        var name=Category("我的资料");if(name==null)return;
        db.Roots.Add(new(dir,name));db.Save();RenderLibrary();await Sync(true);
    }
    void RenderLibrary(){
        string? old=Scope.SelectedItem as string;
        var categories=new[]{"全部分类"}.Concat(db.Roots.Select(r=>r.Category)).Distinct().ToArray();
        Scope.ItemsSource=categories;Scope.SelectedItem=old!=null&&categories.Contains(old)?old:categories[0];
        Sources.Children.Clear();
        Summary.Text=$"{db.Roots.Count} 个文件夹   ·   {lib.Books.Count} 份资料   ·   空闲时每分钟检查";
        if(db.Roots.Count==0)Summary.Text="支持 PDF、Word (.docx)、TXT、Markdown 和 CSV。请选择专门存放资料的文件夹。";
        foreach(var r in db.Roots){
            var panel=new StackPanel();var top=new DockPanel();
            var change=new Button{Content="更改分类",Padding=new Thickness(10,6,10,6)};
            var remove=new Button{Content="断开",Margin=new Thickness(7,0,0,0),Padding=new Thickness(10,6,10,6)};
            remove.Click+=async (_,_)=>{
                if(MessageBox.Show(this,"停止同步此文件夹？原文件和已保存对话不受影响。","断开文件夹",MessageBoxButton.YesNo)!=MessageBoxResult.Yes)return;
                db.Roots.Remove(r);db.Save();await Sync(false);
            };
            change.Click+=async (_,_)=>{
                if(Category(r.Category) is string name){db.Roots[db.Roots.IndexOf(r)]=new(r.Path,name);db.Save();await Sync(false);}
            };
            DockPanel.SetDock(remove,Dock.Right);DockPanel.SetDock(change,Dock.Right);
            top.Children.Add(remove);top.Children.Add(change);
            top.Children.Add(new TextBlock{Text=r.Category,FontSize=17,FontWeight=FontWeights.SemiBold,VerticalAlignment=VerticalAlignment.Center,TextTrimming=TextTrimming.CharacterEllipsis});
            panel.Children.Add(top);
            panel.Children.Add(new TextBlock{Text=r.Path,Style=(Style)FindResource("Muted"),Margin=new Thickness(0,3,0,10)});
            var books=lib.Books.Values.Where(b=>b.File.StartsWith(r.Path.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase)).OrderBy(b=>b.File).ToList();
            foreach(var b in books.Take(16)){
                var row=new Button{Content=Path.GetFileName(b.File),ToolTip=b.File,Style=(Style)FindResource("Nav"),Padding=new Thickness(1,4,1,4)};
                row.Click+=async (_,_)=>await Reveal(Library.Pieces(b).First());panel.Children.Add(row);
            }
            if(books.Count>16)panel.Children.Add(new TextBlock{Text=$"共 {books.Count} 份，显示前 16 份",Style=(Style)FindResource("Muted")});
            Sources.Children.Add(new Border{Style=(Style)FindResource("Card"),Child=panel});
        }
        if(lib.Errors.Count>0)Sources.Children.Insert(0,new TextBlock{Text=$"{lib.Errors.Count} 项未纳入检索\n"+string.Join("\n",lib.Errors.Take(8)),Foreground=ColorOf("#904713"),TextWrapping=TextWrapping.Wrap});
    }
    internal static void Preview(){
        Store.Home=Path.GetFullPath("preview-data");
        var db=new Store{Folder=Path.Combine(Store.Home,"demo")};
        db.Roots.Add(new(@"资料库\读书会","读书会"));
        db.Roots.Add(new(@"资料库\研究笔记","研究笔记"));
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
        shell.RenderLibrary();shell.Navigate(shell.LibraryView);Shot("library");
        shell.current.Name="两份资料里的集合时间";
        shell.current.Lines.Add(new(true,"对比活动安排和志愿者指南，大家分别几点到场？"));
        shell.current.Lines.Add(new(false,"读者 9:00 在东门签到 [1]。志愿者 8:30 在服务台集合 [2]，比读者早半小时。",[new(@"资料库\读书会\春季活动安排.pdf","1",3,"演示"),new(@"资料库\读书会\志愿者指南.docx","2",7,"演示")]));
        shell.UpdateHistory();shell.RenderChat();shell.Navigate(shell.Chat);
        shell.UseKB.IsChecked=true;shell.Scope.SelectedIndex=1;
        Shot("answer");
    }
}
