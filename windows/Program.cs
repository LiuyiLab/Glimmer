namespace Muse;
class Program
{
    [STAThread]
    public static int Main(string[] args){
        if(args is ["--mcp"])return GlimmerMcp.Serve();
        if(args is ["--library-reader"]){
            try{return ImportWorker.Serve().GetAwaiter().GetResult();}catch{return 2;}
        }
        if(args.Contains("--check")){
            try{Checks.Run().GetAwaiter().GetResult();return 0;}
            catch(Exception e){File.AppendAllText("checks.txt",e.ToString());return 1;}
        }
        if(args is ["--check-study"]){
            var app=new Application();
            using var engine=new Engine();
            var window=new StudyWindow(new Library(),engine,true);
            app.Run(window);
            return window.Passed?0:1;
        }
        using var mutex=new Mutex(true,@"Local\MuseGlimmer.Windows.16",out var first);
        if(!first){MessageBox.Show("Glimmer 已在运行，请切回已打开的窗口。");return 0;}
        try{
            var app=new Application();
            if(args.Contains("--preview")){Shell.Preview();return 0;}
            return app.Run(new Shell(Store.Load()));
        }catch(Exception e){
            if(args.Contains("--preview"))File.WriteAllText("preview-error.txt",e.ToString());
            else MessageBox.Show("无法启动。请检查本地记录与存储权限。\n"+e.Message,"Glimmer");
            return 1;
        }
    }
}
