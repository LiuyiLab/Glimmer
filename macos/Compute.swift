import Foundation

// Only unambiguous values are operands. Never evaluate a generated expression.
enum Compute {
    static func matches(_ s:String,_ pattern:String)->[[String]] {
        let re=try! NSRegularExpression(pattern:pattern)
        return re.matches(in:s,range:NSRange(s.startIndex...,in:s)).map { m in
            (0..<m.numberOfRanges).map { i in Range(m.range(at:i),in:s).map{String(s[$0])} ?? "" }
        }
    }
    static func has(_ s:String,_ pattern:String)->Bool {s.range(of:pattern,options:.regularExpression) != nil}
    static func numbers(_ question:String)->String? {
        let q=question.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let first=matches(q,#"^(?:请|帮我|算一下|计算|数字|求|对以下数字|这些数的|一下|做)*\s*(汇总|统计|合计|求和|相加|总和|平均值?|最大值?|最小值?)\s*[:：]?\s*([\s\S]+)$"#).first else{return nil}
        let fields=first[2].components(separatedBy:CharacterSet(charactersIn:",，、;； \t\n")).filter{!$0.isEmpty}
        guard fields.count>1,fields.count<=1000,fields.allSatisfy({has($0,#"^[+-]?[0-9]{1,14}(?:\.[0-9]{1,8})?$"#)}) else {
            return has(first[2],#"^[+\-0-9.,，、;；\s]+$"#) ? "请用空格或顿号隔开至少两个十进制数。":nil
        }
        let a=fields.compactMap{Decimal(string:$0,locale:Locale(identifier:"en_US_POSIX"))}
        guard a.count==fields.count,let low=a.min(),let high=a.max() else{return nil}
        let sum=a.reduce(Decimal(0),+)
        var mean=sum/Decimal(a.count), rounded=Decimal()
        NSDecimalRound(&rounded,&mean,8,.plain)
        return "本机计算 · 共 \(a.count) 个数\n合计 \(sum) · 平均值 \(rounded)（最多 8 位小数）\n最小值 \(low) · 最大值 \(high)"
    }
    static func schedule(_ q:String)->Bool {
        has(q,"学时|课时|几节课|几次课|多少节课|多少次课|课表统计|统计课表") && has(q,"统计|合计|一共|多少|总计|几节|几次|汇总|总学时|总课时|共计")
    }
    static func hours(_ q:String,_ sources:[String])->String {
        let help="未计算总数。请选定一份课表，提供逐行的日期、节次与学时，并核对扫描件或缺失行。"
        guard sources.count==1 else{return "请先用「仅查此文」或附上一份课表，避免把不同版本重复相加。"}
        if has(q,"之前|之后|以前|以后|截至|截止|上周|下周|本周|本月|上月|下月|周[一二三四五六日天]|星期|剩余|还剩|不含|排除|只算|仅算|班级|学分|上午|下午|晚上|线上|线下|年级|专业|某班|[0-9]班|理论|实验|实习|[0-9]日|[0-9]号") {return "当前支持整表、指定年份或月份合计。请先筛选其他条件，再按明细计算。"}
        let years=Set(matches(q,#"20[0-9]{2}"#).map{$0[0]})
        var months=Set(matches(q,#"(?<![0-9])([0-9]{1,2})\s*月"#).compactMap{Int($0[1])})
        for m in matches(q,#"(\d{1,2})月?\s*[-至到~]\s*(\d{1,2})月"#) {
            guard let a=Int(m[1]),let b=Int(m[2]),(1...12).contains(a),b>=a,b<=12 else{return help}
            months.formUnion(a...b)
        }
        if has(q,"月") && months.isEmpty || !months.allSatisfy({(1...12).contains($0)}) {return help}
        let date=#"(?<![0-9])(?:(20[0-9]{2})[-./年])?([01]?[0-9])[/月-]([0-3]?[0-9])(?![0-9])"#
        let slot=#"(?<![0-9])([1-9]|1[0-9])\s*[-–—~至]\s*([1-9]|1[0-9])(?![0-9])"#
        var rows=[String](),seen=Set<String>(),total=0,skipped=0,defaultHours:Int?,column:Int?
        for raw in sources[0].components(separatedBy:.newlines) {
            let line=raw.replacingOccurrences(of:#"^.*?第[0-9]+行 · "#,with:"",options:.regularExpression).replacingOccurrences(of:#"(?:^|(?<=\|))\s*[A-Z]{1,3}="#,with:"",options:.regularExpression).trimmingCharacters(in:.whitespaces)
            if line.hasPrefix("#"){defaultHours=nil;column=nil}
            if has(line,"合计|总计|总学时|小计|学年|共计"){continue}
            let cells=line.split(separator:"|",omittingEmptySubsequences:false).map{$0.trimmingCharacters(in:.whitespaces)}
            if cells.count>1,let c=cells.firstIndex(where:{$0=="学时" || $0=="课时"}){column=c;continue}
            let amounts=matches(line,#"(?<![0-9.])([0-9]{1,2})\s*(?:学时|课时)"#)
            if has(line,"每次|每课|均为"),let a=amounts.first {defaultHours=Int(a[1])}
            let ds=matches(line,date)
            guard let first=ds.first else{continue}
            let tail=String(line[line.range(of:first[0])!.upperBound...])
            let periods=matches(tail,slot)
            let dates=ds.filter{$0[0].contains("/") || $0[0].contains("月") || !$0[1].isEmpty}
            if dates.isEmpty {continue}
            if has(tail,#"^\s*[-至到~]\s*(?:20\d\d[-/])?\d+[/月]"#) {skipped+=1;continue}
            var h=amounts.count==1 ? Int(amounts[0][1]):nil
            if let c=column,c<cells.count,let x=Int(cells[c]) {h=x}
            if h==nil,let x=matches(tail,#"^\s*[一二三四五六日天]\s+\d+[-–—]\d+\s+.+?\s+([1-9])(?:\s+|$)"#).first {h=Int(x[1])}
            if h==nil {h=defaultHours}
            if h==nil,periods.count==1,let a=Int(periods[0][1]),let b=Int(periods[0][2]),b>=a {h=b-a+1}
            guard let hours=h,(1...24).contains(hours),periods.count<=1 else {skipped+=1;continue}
            for d in dates {
                guard let month=Int(d[2]),let day=Int(d[3]),(1...12).contains(month),(1...31).contains(day) else{skipped+=1;continue}
                if !months.isEmpty && !months.contains(month){continue}
                if !years.isEmpty && d[1].isEmpty {skipped+=1;continue}
                if !years.isEmpty && !years.contains(d[1]){continue}
                let key=d[1]+"/"+String(month)+"/"+String(day)+" "+(periods.first?[0] ?? "")
                guard seen.insert(key).inserted else {skipped+=1;continue}
                total+=hours
                rows.append(d[0]+"  "+(periods.first.map{$0[0]+" 节  "} ?? "")+"· \(hours) 学时")
            }
        }
        if rows.isEmpty{return help}
        let note=skipped>0 ? "仅计入可确认的记录，另有 \(skipped) 条重复或不完整，请核对。":"按识别到的明细计算，缺学时时按连续节次折算。"
        return "本机计算 · \(rows.count) 次，\(skipped>0 ? "小计":"合计") \(total) 学时\n"+note+"\n"+rows.prefix(60).joined(separator:"\n")+(rows.count>60 ? "\n仅展示前 60 次":"")
    }
}

extension Compute {
    static func column(_ q:String)->String? {
        matches(q,#"^\s*(?:请|帮我)?(?:汇总|统计|合计|求和|计算平均值)[「“《]([^」”》\n]{1,40})[」”》]列[。？]?\s*$"#).first?[1]
    }
    static func table(_ name:String,_ body:String)->String {
        let help="无法可靠汇总。请提供一份只有一个对应表头的表格，确保该列每行均为同一单位的数字，不含空值。"
        var target:String?, values=[String]()
        for row in body.components(separatedBy:.newlines) {
            let line=row.replacingOccurrences(of:#"^.*?第[0-9]+行 · "#,with:"",options:.regularExpression)
            let cells=line.components(separatedBy:CharacterSet(charactersIn:"|\t"))
            var map=[String:String]()
            for (i,c) in cells.enumerated(){
                let field=c.trimmingCharacters(in:.whitespaces)
                if let m=matches(field,#"^([A-Z]{1,3})=(.*)$"#).first {map[m[1]]=m[2]}
                else {map[String(i)]=field}
            }
            let keys=map.filter{$0.value==name}.map(\.key)
            if !keys.isEmpty {
                guard target==nil,keys.count==1 else{return help}
                target=keys[0];continue
            }
            guard let key=target,!line.isEmpty else{continue}
            if map.values.contains(where:{has($0,#"^(?:合计|总计|小计|总和)[：:]?$"#)}) {continue}
            guard let v=map[key] else{return help}
            if has(v,#"^:?-{3,}:?$"#){continue}
            guard has(v,#"^[+-]?[0-9]{1,14}(?:\.[0-9]{1,8})?$"#) else{return help}
            values.append(v)
        }
        guard values.count>=2, values.count<=1000,let result=numbers("汇总："+values.joined(separator:"、")) else{return help}
        return "「"+name+"」列 · "+result
    }
}
