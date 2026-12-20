namespace Muse;
class Program
{
    [STAThread]
    public static int Main(string[] args){
        if(!args.Contains("--check"))return 0;
        try{Checks.Run().GetAwaiter().GetResult();return 0;}
        catch(Exception e){File.AppendAllText("checks.txt",e.ToString());return 1;}
    }
}
