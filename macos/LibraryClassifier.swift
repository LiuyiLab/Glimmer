import Foundation

// A per-library, in-memory TF-IDF index. Each channel is normalised separately.
// Posting lists keep a review from comparing every pair of documents.
struct LibraryClassifier {
    static let prefix="目录 · "
    struct Features {
        let folders:[String],title:[String],summary:[String]
        var fields:[(String,[String],Double)] { [("d",folders,0.28),("t",title,0.34),("s",summary,0.38)] }
    }
    struct Hit {
        var folder=0.0,title=0.0,body=0.0
        var score:Double {folder+title+body}
    }
    private var labels=[String]()
    private var frequency=[String:Int]()
    private var postings=[String:[(Int,Double)]]()
    static func directories(_ doc:SourceDoc)->[String] {
        let dirs=(doc.origin ?? "").split(separator:"/").dropLast().map(String.init)
        if dirs.count>1 {return Array(dirs.dropFirst())}
        if let last=dirs.last {return [last]}
        if let url=(doc.tracking ?? doc.original)?.path {
            return [URL(fileURLWithPath:url).deletingLastPathComponent().lastPathComponent]
        }
        return []
    }
    static func group(_ doc:SourceDoc)->String? {
        guard let name=directories(doc).first?.trimmingCharacters(in:.whitespacesAndNewlines),!name.isEmpty else{return nil}
        return prefix+String(name.prefix(28))
    }
    // Require independent evidence from a path/title and an extract, not a bare folder.
    static let genres:[(String,[String],[String])]=[
        ("行政与事务",["简介","简历","履历","个人信息","人员信息"],["教授","医师","医生","从事","毕业","职称","工作单位","现任","专长"]),
        ("临床资料",["病例","病案","查房","病区","门诊记录"],["主诉","病史","查体","入院","诊断","现病史"]),
        ("会议与活动",["年会","会议","大会","分会场","研讨会","讲座","培训班","论坛"],["主持","会场","讲者","签到","参会","会务","举办","日程","主办","主讲","会议时间"]),
        ("科研项目",["课题","基金","项目申报","研究项目","项目申请"],["立项","负责人","经费","申报","预算","结题","研究内容","项目编号"]),
        ("教学资料",["课件","讲义","授课","教案","备课","教学设计"],["学习目标","教学目标","重点难点","本章","思考题","掌握","熟悉","教学内容","第一节"]),
        ("课表与教务",["排班","课程","考核","监考","教务","排课"],["周次","节次","课程编号","学时","授课教师","开课学期","任课教师","课程名称"]),
        ("研究论文",["期刊","文献","论文","journal","article"],["doi.org/","doi:","received:","accepted:","abstract","abstracts","收稿日期"]),
        ("行政与事务",["职称","通知","聘任","考评","评审","申报材料"],["人事","申报条件","工作安排","聘任","公示","任职","申报人","申报表","附件","申报材料"]),
        ("书籍与教材",["书籍","教材","教科书","专著","电子书"],["出版社","前言","目录","出版发行","编委会","版权","第二章"])
    ]
    static func genre(_ doc:SourceDoc)->String? {
        let context=(directories(doc).suffix(3)+[doc.title]).joined(separator:" ").lowercased()
        let n=doc.parts.count
        let text=Set([0,1,n/3,n/2,2*n/3,n-1]).sorted().compactMap{ i in
            doc.parts.indices.contains(i) ? String(doc.parts[i].text.prefix(150)):nil
        }.joined(separator:" ").lowercased()
        let candidates=Set(genres.compactMap{label,a,b in
            a.contains(where:context.contains) && b.contains(where:text.contains) ? label:nil
        })
        return candidates.count==1 ? candidates.first:nil
    }
    static func terms(_ text:String,limit:Int)->[String] {
        var set=Set<String>(),word="",prev:Unicode.Scalar?
        func flush(){if word.utf8.count>=3 {set.insert(word)};word=""}
        for c in text.lowercased().unicodeScalars {
            if (97...122).contains(c.value) {word.unicodeScalars.append(c);prev=nil}
            else {
                flush()
                if (0x3400...0x9fff).contains(c.value) {
                    if let prev {set.insert(String(prev)+String(c))}
                    prev=c
                }else{prev=nil}
            }
            if set.count>=limit {return set.sorted()}
        }
        flush()
        return set.sorted()
    }
    static func features(_ doc:SourceDoc)->Features {
        let n=doc.parts.count
        var sampled=Set<Int>(),summary=Set<String>()
        for i in [0,1,n/3,n/2,2*n/3,n-1] where doc.parts.indices.contains(i) && sampled.insert(i).inserted {
            summary.formUnion(terms(String(doc.parts[i].text.prefix(150)),limit:40))
        }
        let folders=Set(directories(doc).suffix(3).map{$0.lowercased()})
        return Features(folders:folders.sorted(),title:terms((doc.title as NSString).deletingPathExtension,limit:60),summary:summary.sorted())
    }
    private func vector(_ f:Features)->[(String,Double)] {
        var result=[(String,Double)]()
        for (tag,terms,weight) in f.fields {
            let start=result.count
            var norm=0.0
            for term in terms {
                let key=tag+term,n=frequency[key,default:0]
                guard n<=max(30,labels.count/4) else{continue}
                let w=1+log(Double(labels.count+1)/Double(n+1))
                result.append((key,w));norm+=w*w
            }
            if norm>0 {
                let scale=sqrt(weight/norm)
                for i in start..<result.count { result[i].1 *= scale }
            }
        }
        return result
    }
    init(_ docs:[SourceDoc],labels:[String:String]){
        var examples=[Features]()
        for doc in docs.sorted(by:{$0.id.uuidString<$1.id.uuidString}) {
            guard let label=labels[doc.id.uuidString],!label.isEmpty,!label.hasPrefix(Self.prefix) else{continue}
            let data=Self.features(doc)
            examples.append(data);self.labels.append(label)
            for (tag,terms,_) in data.fields {
                for term in terms {frequency[tag+term,default:0]+=1}
            }
        }
        for (i,data) in examples.enumerated(){
            for (key,w) in vector(data){postings[key,default:[]].append((i,w))}
        }
    }
    func predict(_ doc:SourceDoc)->(label:String,strong:Bool)? {
        let query=Self.features(doc)
        var hits=[Int:Hit]()
        for (key,w) in vector(query) {
            guard let items=postings[key] else{continue}
            for (i,v) in items{
                switch key.first {
                case "d":hits[i,default:Hit()].folder+=v*w
                case "t":hits[i,default:Hit()].title+=v*w
                default:hits[i,default:Hit()].body+=v*w
                }
            }
        }
        let matches=hits.filter{$0.value.score>=0.17 && $0.value.title+$0.value.body>=0.08}
        let top=matches.sorted {a,b in
            a.value.score==b.value.score ? a.key<b.key : a.value.score>b.value.score
        }.prefix(7)
        guard top.count>=2 else{return nil}
        var scores=[String:Double](),total=0.0
        for (i,h) in top {scores[labels[i],default:0]+=h.score*h.score;total+=h.score*h.score}
        guard let best=scores.max(by:{$0.value<$1.value}),best.value>=0.64*total else{return nil}
        let votes=top.filter{labels[$0.key]==best.key}.map(\.value)
        guard votes.count>=2 else{return nil}
        let support=votes.filter{$0.score>=0.30 && $0.body>=0.065 && ($0.folder>=0.07 || $0.title>=0.065)}
        let corroborated=votes.filter{$0.score>=0.20 && $0.body>=0.04 && ($0.folder>=0.07 || $0.title>=0.05)}
        let strong=best.value>=0.82*total && support.count>=3 && votes[0].score>=0.39
        let consensus=corroborated.count>=3 && best.value>=0.87*total && (votes[0].score>=0.30 || best.value>=0.94*total)
        return (best.key,query.summary.count>=8 && (strong || consensus))
    }
}
