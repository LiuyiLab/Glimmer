//! Offline text extraction only. Never execute macros, resolve external links or recalculate formulas.
use calamine::{open_workbook_auto, Data, DataType, Reader, SheetVisible};
use std::{collections::HashMap, fs::File, io::Read, path::Path};
use zip::ZipArchive;
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
const MAX:u64 = 180*1024*1024;
#[derive(Default)]
struct Pages { rows:Vec<(String,String)>, size:usize }
impl Pages {
    fn add(&mut self,label:String,s:String)->Result<()>{
        if s.trim().is_empty(){return Ok(())}
        self.size+=label.len()+s.len();
        if self.size>24_000_000 || self.rows.len()>=120000 {return Err("large".into())}
        self.rows.push((label,s)); Ok(())
    }
}
fn col(mut i:u32)->String {
    let mut out=String::new();
    loop{out.insert(0,(b'A'+(i%26) as u8) as char); if i<26 {return out} i=i/26-1;}
}
fn sheets(path:&Path,out:&mut Pages)->Result<()>{
    let mut book=open_workbook_auto(path)?;
    let names=book.sheets_metadata().iter().filter(|s|s.visible==SheetVisible::Visible).map(|s|s.name.clone()).collect::<Vec<_>>();
    for name in names {
        let range=book.worksheet_range(&name)?;
        let (r,c)=range.start().unwrap_or_default();
        for (i,row) in range.rows().enumerate(){
            let mut line=Vec::new();
            for (j,v) in row.iter().enumerate(){
                if v.is_empty() {continue}
                let s=match v {
                    Data::DateTime(n) if n.is_datetime()=>v.as_datetime().map(|d|d.to_string()).unwrap_or_else(||v.to_string()),
                    _=>v.to_string()
                };
                if !s.trim().is_empty(){line.push(format!("{}={}",col(c+j as u32),s.trim()));}
            }
            out.add(format!("{} · 第{}行",name,r+i as u32+1),line.join(" | "))?;
        }
    }
    Ok(())
}
fn xml(zip:&mut ZipArchive<File>,name:&str)->Result<String>{
    let mut s=String::new();
    zip.by_name(name)?.take(16_000_001).read_to_string(&mut s)?;
    if s.len()>16_000_000{return Err("large xml".into())}
    Ok(s)
}
fn slides(mut zip:ZipArchive<File>,out:&mut Pages)->Result<()>{
    let rels=xml(&mut zip,"ppt/_rels/presentation.xml.rels")?;
    let pres=xml(&mut zip,"ppt/presentation.xml")?;
    let rel=roxmltree::Document::parse(&rels)?;
    let order=roxmltree::Document::parse(&pres)?;
    let mut paths=HashMap::new();
    for link in rel.descendants().filter(|n|n.has_tag_name("Relationship")){
        if link.attribute("TargetMode")==Some("External") {continue}
        if let (Some(id),Some(path))=(link.attribute("Id"),link.attribute("Target")){
            let target=path.strip_prefix("/ppt/").unwrap_or(path);
            if target.starts_with("slides/")&&!target.contains(".."){paths.insert(id,format!("ppt/{}",target));}
        }
    }
    for (i,node) in order.descendants().filter(|n|n.has_tag_name("sldId")).enumerate(){
        let id=node.attributes().find(|a|a.name()=="id"&&a.namespace().is_some()).ok_or("slide id")?.value();
        let body=xml(&mut zip,paths.get(id).ok_or("missing slide")?)?;
        let doc=roxmltree::Document::parse(&body)?;
        if doc.root_element().attribute("show")==Some("0"){continue}
        let lines=doc.descendants().filter(|n|n.has_tag_name("p")).map(|p|p.descendants().filter(|n|n.has_tag_name("t")).filter_map(|n|n.text()).collect::<String>()).collect::<Vec<_>>();
        out.add(format!("幻灯片 {}",i+1),lines.join("\n"))?;
    }
    Ok(())
}
// Binary PowerPoint 97–2003. Follow the current edit's persist directory,
// not a raw string scan, which could expose deleted slides or private notes.
fn u32at(b:&[u8],i:usize)->Result<usize>{
    Ok(u32::from_le_bytes(b.get(i..i+4).ok_or("truncated")?.try_into()?) as usize)
}
fn record(b:&[u8],i:usize)->Result<(usize,usize,&[u8])>{
    let tag=u32at(b,i)?;
    let size=u32at(b,i+4)?;
    Ok((tag>>16,tag&65535,b.get(i+8..i+8+size).ok_or("bounds")?))
}
fn each(mut b:&[u8],mut visit:impl FnMut(usize,usize,&[u8])->Result<()>)->Result<()>{
    while !b.is_empty(){
        let (kind,tag,body)=record(b,0)?;
        visit(kind,tag,body)?;
        b=&b[8+body.len()..];
    }
    Ok(())
}
fn shape(kind:usize,tag:usize,b:&[u8],depth:u8,text:&mut Vec<String>)->Result<()>{
    if depth>32{return Err("depth".into())}
    match kind{
        4000=>text.push(String::from_utf16_lossy(&b.chunks_exact(2).map(|p|u16::from_le_bytes([p[0],p[1]])).collect::<Vec<_>>())),
        4008=>text.push(b.iter().map(|v|char::from(*v)).collect()),
        _ if tag&15==15=>each(b,|k,t,v|shape(k,t,v,depth+1,text))?,
        _=>()
    }
    Ok(())
}
fn legacy(path:&Path,out:&mut Pages)->Result<()>{
    let mut file=cfb::open(path)?;
    let mut current=Vec::new(); let mut data=Vec::new();
    file.open_stream("/Current User")?.take(1024).read_to_end(&mut current)?;
    file.open_stream("/PowerPoint Document")?.take(MAX).read_to_end(&mut data)?;
    let mut edit=u32at(&current,16)?;
    let mut lookup=HashMap::new();
    let mut doc=None;
    for _ in 0..4096{
        let (k,_,atom)=record(&data,edit)?;
        if k!=4085{return Err("user edit".into())}
        doc.get_or_insert(u32at(atom,16)?);
        let (pk,_,mut block)=record(&data,u32at(atom,12)?)?;
        if pk!=6002&&pk!=6001{return Err("persist".into())}
        while !block.is_empty(){
            let value=u32at(block,0)?;block=&block[4..];
            for j in 0..(value>>20){
                lookup.entry((value&0xfffff)+j).or_insert(u32at(block,0)?);block=&block[4..];
            }
        }
        let prev=u32at(atom,8)?;
        if prev==0{break}
        if prev>=edit{return Err("edit chain".into())}
        edit=prev;
    }
    let (kind,_,body)=record(&data,*lookup.get(&doc.ok_or("doc")?).ok_or("directory")?)?;
    if kind!=1000{return Err("not a presentation".into())}
    let mut pages:Vec<Vec<String>>=Vec::new();
    each(body,|k,t,list|{
        if k!=4080||t>>4!=0{return Ok(())}
        each(list,|n,flags,part|{
            if n==1011{
                let (sk,st,s)=record(&data,*lookup.get(&u32at(part,0)?).ok_or("slide")?)?;
                if sk!=1006{return Err("wrong slide".into())}
                pages.push(Vec::new());shape(sk,st,s,0,pages.last_mut().unwrap())?;
            }else if let Some(lines)=pages.last_mut(){shape(n,flags,part,0,lines)?}
            Ok(())
        })
    })?;
    for (i,lines) in pages.into_iter().enumerate(){out.add(format!("幻灯片 {}",i+1),lines.join("\n"))?}
    Ok(())
}
fn extract(path:&Path)->Result<Pages>{
    if !path.is_file() || path.metadata()?.len()>MAX {return Err("size".into())}
    let ext=path.extension().and_then(|s|s.to_str()).ok_or("type")?.to_ascii_lowercase();
    let mut pages=Pages::default();
    if ext=="xlsx" || ext=="pptx"{
        let mut zip=ZipArchive::new(File::open(path)?)?;
        if zip.len()>32000{return Err("entries".into())}
        let mut total=0u64;
        for i in 0..zip.len(){
            total=total.saturating_add(zip.by_index_raw(i)?.size());
            if total>320_000_000{return Err("expanded size".into())}
        }
        if ext=="pptx"{slides(zip,&mut pages)?}else{sheets(path,&mut pages)?}
    } else if ext=="xls"{sheets(path,&mut pages)?}
    else if ext=="ppt"{legacy(path,&mut pages)?}
    else{return Err("type".into())}
    if pages.rows.is_empty(){return Err("empty".into())}
    Ok(pages)
}
fn main(){
    let Some(path)=std::env::args_os().nth(1) else {std::process::exit(2)};
    let Ok(pages)=extract(Path::new(&path)) else {std::process::exit(2)};
    if serde_json::to_writer(std::io::stdout().lock(),&pages.rows).is_err(){std::process::exit(1)}
}
#[test]
fn bounds(){assert_eq!(col(26),"AA");assert!(record(&[0;4],0).is_err());assert!(each(&[1,2,3],|_,_,_|Ok(())).is_err());}
