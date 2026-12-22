using System.Globalization;
namespace Muse;

static class Compute
{
    public static string? Numbers(string question){
        var m=Regex.Match(question.Trim(),@"^(?:请|帮我|算一下|计算|数字|求|对以下数字|这些数的|一下|做)*\s*(汇总|统计|合计|求和|相加|总和|平均值?|最大值?|最小值?)\s*[:：]?\s*([\s\S]+)$");
        if(!m.Success)return null;
        var fields=Regex.Split(m.Groups[2].Value,@"[,，、;；\s]+").Where(x=>x!="").ToArray();
        if(fields.Length is <2 or >1000 || fields.Any(x=>!Regex.IsMatch(x,@"^[+-]?[0-9]{1,14}(?:\.[0-9]{1,8})?$")))
            return Regex.IsMatch(m.Groups[2].Value,@"^[+\-0-9.,，、;；\s]+$")?"请用空格或顿号隔开至少两个十进制数。":null;
        var values=fields.Select(x=>decimal.Parse(x,CultureInfo.InvariantCulture)).ToArray();
        return FormattableString.Invariant($"本机计算 · 共 {values.Length} 个数\n合计 {values.Sum():0.########} · 平均值 {Math.Round(values.Average(),8,MidpointRounding.AwayFromZero):0.########}（最多 8 位小数）\n最小值 {values.Min():0.########} · 最大值 {values.Max():0.########}");
    }
    public static bool Schedule(string q)=>Regex.IsMatch(q,"学时|课时|几节课|几次课|多少节课|多少次课|课表统计|统计课表") && Regex.IsMatch(q,"统计|合计|一共|多少|总计|几节|几次|汇总|总学时|总课时|共计");
    public static bool Personal(string query,string name){
        var now=DateTime.Today;
        var first=now.Month>=8 || now.Month==1;
        var start=now.Month>=8?now.Year:now.Year-1;
        return Regex.IsMatch(query,"我|这学期|本学期") && !Regex.IsMatch(query,"20[0-9]{2}") &&
            Regex.IsMatch(name,"(我的|个人)(课程?表|授课安排|课程安排)") &&
            Regex.IsMatch(name.Replace(" ",""),$"{start}[-–—~至]{start+1}(学年)?[-_]?第?{(first?"[一1]":"[二2]")}学期|{(first?start:start+1)}年{(first?"秋季":"春季")}");
    }
    public static string Hours(string q,string body){
        const string help="未计算总数。请选定一份课表，提供逐行的日期、节次与学时，并核对扫描件或缺失行。";
        if(Regex.IsMatch(q,"之前|之后|以前|以后|截至|截止|上周|下周|本周|本月|上月|下月|周[一二三四五六日天]|星期|剩余|还剩|不含|排除|只算|仅算|班级|学分|上午|下午|晚上|线上|线下|年级|专业|某班|[0-9]班|理论|实验|实习|[0-9]日|[0-9]号"))return "当前支持整表、指定年份或月份合计。请先筛选其他条件，再按明细计算。";
        var years=Regex.Matches(q,@"20[0-9]{2}").Select(x=>x.Value).ToHashSet();
        var months=Regex.Matches(q,@"(?<![0-9])([0-9]{1,2})\s*月").Select(x=>int.Parse(x.Groups[1].Value)).ToHashSet();
        foreach(Match m in Regex.Matches(q,@"([0-9]{1,2})月?\s*[-至到~]\s*([0-9]{1,2})月")){
            int a=int.Parse(m.Groups[1].Value),b=int.Parse(m.Groups[2].Value);
            if(a<1 || b>12 || b<a)return help;
            for(int i=a;i<=b;i++)months.Add(i);
        }
        if((q.Contains("月") && months.Count==0)||months.Any(x=>x is <1 or >12))return help;
        var rows=new List<string>();var seen=new HashSet<string>();
        int total=0,skipped=0,column=-1,standard=0;
        foreach(string raw in body.Split('\n')){
            string line=Regex.Replace(Regex.Replace(raw,@"^.*?第[0-9]+行 · ",""),@"(?:^|(?<=\|))\s*[A-Z]{1,3}=","").Trim();
            if(line.StartsWith('#')){standard=0;column=-1;}
            if(Regex.IsMatch(line,"合计|总计|总学时|小计|学年|共计"))continue;
            var cells=line.Split('|',StringSplitOptions.TrimEntries);
            int index=Array.FindIndex(cells,x=>x is "学时" or "课时");
            if(cells.Length>1 && index>=0){column=index;continue;}
            var amounts=Regex.Matches(line,@"(?<![0-9.])([0-9]{1,2})\s*(?:学时|课时)");
            if(Regex.IsMatch(line,"每次|每课|均为") && amounts.Count>0)standard=int.Parse(amounts[0].Groups[1].Value);
            var dates=Regex.Matches(line,@"(?<![0-9])(?:(20[0-9]{2})[-./年])?([01]?[0-9])[/月-]([0-3]?[0-9])(?![0-9])").Where(d=>d.Value.Contains('/')||d.Value.Contains("月")||d.Groups[1].Success).ToArray();
            if(dates.Length==0)continue;
            string tail=line[(dates[0].Index+dates[0].Length)..];
            if(Regex.IsMatch(tail,@"^\s*[-至到~]\s*(?:20\d\d[-/])?\d+[/月]")){skipped++;continue;}
            var slots=Regex.Matches(tail,@"(?<![0-9])([1-9]|1[0-9])\s*[-–—~至]\s*([1-9]|1[0-9])(?![0-9])");
            int hours=amounts.Count==1?int.Parse(amounts[0].Groups[1].Value):0;
            if(column>=0 && column<cells.Length && int.TryParse(cells[column],out int v))hours=v;
            var printed=Regex.Match(tail,@"^\s*[一二三四五六日天]\s+\d+[-–—]\d+\s+.+?\s+([1-9])(?:\s+|$)");
            if(hours==0 && printed.Success)hours=int.Parse(printed.Groups[1].Value);
            if(hours==0)hours=standard;
            if(hours==0 && slots.Count==1)hours=int.Parse(slots[0].Groups[2].Value)-int.Parse(slots[0].Groups[1].Value)+1;
            if(hours is <1 or >24 || slots.Count>1){skipped++;continue;}
            string period=slots.Count==0?"":slots[0].Value+" 节";
            foreach(var d in dates){
                int month=int.Parse(d.Groups[2].Value),day=int.Parse(d.Groups[3].Value);
                string year=d.Groups[1].Value;
                if(month is <1 or >12 || day is <1 or >31){skipped++;continue;}
                if(months.Count>0 && !months.Contains(month))continue;
                if(years.Count>0 && year==""){skipped++;continue;}
                if(years.Count>0 && !years.Contains(year))continue;
                if(!seen.Add($"{year}/{month}/{day} {period}")){skipped++;continue;}
                total+=hours;rows.Add($"{d.Value}  {period} · {hours} 学时");
            }
        }
        if(rows.Count==0)return help;
        var note=skipped>0?$"仅计入可确认的记录，另有 {skipped} 条重复或不完整，请核对。":"按识别到的明细计算，缺学时时按连续节次折算。";
        return $"本机计算 · {rows.Count} 次，{(skipped>0?"小计":"合计")} {total} 学时\n{note}\n"+string.Join("\n",rows.Take(60))+(rows.Count>60?"\n仅展示前 60 次":"");
    }
}

static class Columns {
    public static string Name(string q)=>Regex.Match(q,@"^\s*(?:请|帮我)?(?:汇总|统计|合计|求和|计算平均值)[「“《]([^」”》\n]{1,40})[」”》]列[。？]?\s*$").Groups[1].Value;
    public static string Table(string name,string body){
        const string help="无法可靠汇总。请提供一份只有一个对应表头的表格，确保该列每行均为同一单位的数字，不含空值。";
        string? target=null;
        var values=new List<string>();
        foreach(string raw in body.Split('\n')){
            string line=Regex.Replace(raw.Trim(),@"^.*?第[0-9]+行 · ","");
            var cells=Regex.Split(line,@"[|\t]");
            var map=new Dictionary<string,string>();
            for(int i=0;i<cells.Length;i++){
                string field=cells[i].Trim();
                var pair=Regex.Match(field,@"^([A-Z]{1,3})=(.*)$");
                if(pair.Success)map[pair.Groups[1].Value]=pair.Groups[2].Value;
                else map[i.ToString()]=field;
            }
            var keys=map.Where(x=>x.Value==name).Select(x=>x.Key).ToArray();
            if(keys.Length>0){
                if(target!=null || keys.Length!=1)return help;
                target=keys[0];continue;
            }
            if(target==null || line=="")continue;
            if(map.Values.Any(x=>Regex.IsMatch(x,@"^(?:合计|总计|小计|总和)[：:]?$")))continue;
            if(!map.TryGetValue(target,out var v))return help;
            if(Regex.IsMatch(v,@"^:?-{3,}:?$"))continue;
            if(!Regex.IsMatch(v,@"^[+-]?[0-9]{1,14}(?:\.[0-9]{1,8})?$"))return help;
            values.Add(v);
        }
        if(values.Count is <2 or >1000)return help;
        return "「"+name+"」列 · "+Compute.Numbers("汇总："+string.Join("、",values));
    }
}
