// A graph is scoped to the current in-memory workspace. No DOI resolution, remote lookups or note mining.
const vocabulary=[
 [/脊髓损伤|spinal cord injur/i,'脊髓损伤'],[/神经病理性疼痛|neuropathic pain/i,'神经病理性疼痛'],
 [/痉挛|spasticity/i,'痉挛'],[/卒中|脑梗|\bstroke\b/i,'脑卒中'],[/踝关节|ankle/i,'踝关节'],
 [/步行|步态|\bgait\b|\bwalking\b/i,'步行与步态'],[/牵伸|拉伸|\bstretching\b/i,'牵伸'],
 [/下肢|lower (?:limb|extremit)/i,'下肢'],[/偏瘫|hemipleg/i,'偏瘫'],[/关节活动度|range of motion/i,'关节活动度'],
 [/截瘫|paraplegi/i,'截瘫'],[/四肢瘫|quadriplegi|tetraplegi/i,'四肢瘫'],
 [/随机.{0,5}对照|randomi[sz]ed.{0,22}controlled trial/i,'随机对照试验'],
 [/\bLEMS\b|下肢运动评分/i,'下肢运动评分'],[/\bNRS\b|数字疼痛评分/i,'NRS'],
 [/慢性腰痛|chronic low back pain/i,'慢性腰痛'],[/膝骨关节炎|knee osteoarthritis/i,'膝骨关节炎'],
 [/帕金森|parkinson/i,'帕金森病'],[/糖尿病|diabet(es|ic)/i,'糖尿病'],[/骨质疏松|osteoporosis/i,'骨质疏松'],...topics
];
const studyProfile=new WeakMap();
const refNo=i=>'R'+String(i+1).padStart(3,'0');
function profile(d){
 if(studyProfile.has(d))return studyProfile.get(d);
 const terms=new Map(),references=new Map(),symbols=new Map();
 const sentences=studySentences(d.parts);
 const source=[{text:cleanText(d.title),index:-1},...sentences];
 for(const [re,label] of vocabulary){
   const row=source.find(r=>re.test(r.text));if(row)terms.set(label,row);
 }
 // Recognise a DOI only in a labelled bibliography. Preserve the direction.
 let key,inRefs=false;
 d.parts.forEach((p,index)=>{
   if(p.kind!=='body')return;
   if(key!==p.key){key=p.key;inRefs=false}
   const start=p.text.search(/(?:^|\n|[。.])\s*(?:references|bibliography|参考文献)(?=\s|[:：.\d]|$)/i);
   if(start>=0)inRefs=true;
   if(!inRefs)return;
   const s=p.text.slice(Math.max(0,start));
   for(const m of s.matchAll(/\b10\.\d{4,9}\/[A-Z0-9._;()/:+-]+/ig)){
     const doi=m[0].toLowerCase().replace(/[.,;:]+$/,'');
     if(!references.has(doi))references.set(doi,{index,text:doi});
   }
 });
 for(const [name,{pattern}] of Object.entries(atlas)){
   const row=source.find(r=>pattern.test(r.text));if(row)symbols.set(name,row);
 }
 const data={terms,references,symbols};studyProfile.set(d,data);return data;
}
const manual=new WeakMap();
function toggleConnection(a,b){
 if(!a||!b||a===b)return;
 for(const [x,y] of [[a,b],[b,a]]){
   if(!manual.has(x))manual.set(x,new WeakSet());
   const set=manual.get(x);if(set.has(y))set.delete(y);else set.add(y);
 }
}
function network(papers,filter='all'){
 const links=[],frequency=new Map();
 for(const d of papers)for(const term of profile(d).terms.keys())frequency.set(term,(frequency.get(term)||0)+1);
 const rank=r=>r.type!=='topic'?-1000:(frequency.get(r.label)||0)*10+
   (r.left.index<0?0:3)+(r.right.index<0?0:3)+(r.label==='随机对照试验'?12:0);
 const meta={text:'题录',index:-1};
 for(let i=0;i<papers.length;i++)for(let j=i+1;j<papers.length;j++){
   const a=papers[i],b=papers[j],x=profile(a),y=profile(b),why=[];
   function add(type,label,left,right,dir=0){
     if(filter==='all'||filter===type)why.push({type,label,left,right,dir});
   }
   const cited=(p,d)=>d.doi&&p.references.get(identity(d).slice(4));
   if(cited(x,b))add('cite',refNo(i)+' → '+refNo(j)+' · 参考文献 DOI',cited(x,b),meta,1);
   if(cited(y,a))add('cite',refNo(j)+' → '+refNo(i)+' · 参考文献 DOI',meta,cited(y,a),-1);
   if((b.key&&a.related?.includes(b.key))||(a.key&&b.related?.includes(a.key)))add('related','Zotero 关联',meta,meta);
   if(manual.get(a)?.has(b)||(typeof related==='function'&&related(a,b)))add('related','手工双链',meta,meta);
   for(const [label,row] of x.terms)if(y.terms.has(label))add('topic',label,row,y.terms.get(label));
   if(why.length)links.push({i,j,why:why.sort((a,b)=>rank(a)-rank(b))});
 }
 return links;
}
function graphSVG(papers,links,center=0,page=0){
 const n=papers.length,ink='#153550',teal='#057870';
 const full=n<=9;
 const relevant=links.filter(l=>l.i===center||l.j===center);
 const ids=full?papers.map((_,i)=>i):[center,...relevant.slice(page*8,page*8+8).map(l=>l.i===center?l.j:l.i)];
 const points=new Map();
 const ring=ids.filter(i=>i!==center);
 points.set(center,[500,365]);
 ring.forEach((id,k)=>{
   const t=ring.length===2?Math.PI*(k+.5):Math.PI*2*k/ring.length-Math.PI/2;
   points.set(id,[500+352*Math.cos(t),365+265*Math.sin(t)]);
 });
 if(ids.length===4){[[205,150],[795,150],[795,505],[205,505]].forEach((xy,k)=>points.set(ids[k],xy))}
 if(ids.length===3){points.set(center,[500,141]);points.set(ring[0],[225,513]);points.set(ring[1],[775,513])}
 if(ids.length===2){points.set(center,[210,327]);points.set(ring[0],[790,327])}
 const txt=(x,y,v,size,color=ink,weight=500)=>'<text x="'+x+'" y="'+y+'" text-anchor="middle" font-size="'+size+'" fill="'+color+'" font-weight="'+weight+'">'+escapeXML(v)+'</text>';
 let lines='',labels='',nodes='';
 links.forEach(({i,j,why},k)=>{
   if(!points.has(i)||!points.has(j)||(!full&&center!==i&&center!==j))return;
   const [x,y]=points.get(i),[u,v]=points.get(j);
   const highlight=i===center||j===center;
   const col=why[0].type==='cite'?'#c7713a':why[0].type==='related'?'#69579b':teal;
   const line='M'+x+' '+y+'L'+u+' '+v;
   lines+='<g data-edge="'+k+'" role="button" tabindex="0"><title>'+escapeXML(why.map(r=>r.label).join(' · '))+'</title><path d="'+line+'" stroke="transparent" stroke-width="26"/><path d="'+line+'" stroke="'+col+'" stroke-width="'+(highlight?3:2)+'" opacity="'+(highlight?.88:.45)+'" '+(why[0].type==='topic'?'stroke-dasharray="7 5"':'')+'/></g>';
   if(ids.length<=3||(!full&&ring.length<=4)){
     const cx=(x+u)/2,cy=(y+v)/2;
     labels+='<g data-edge="'+k+'" role="button" tabindex="0"><rect x="'+(cx-112)+'" y="'+(cy-19)+'" width="224" height="38" rx="19" fill="#fff" stroke="'+col+'"/>'+txt(cx,cy+6,(why[0].type==='cite'?why[0].label.split(' · ')[0]:why[0].label)+(why.length>1?' +'+(why.length-1):''),17,col,650)+'</g>';
   }
 });
 for(const [id,[x,y]] of points){
   const d=papers[id],selected=id===center,r=selected?48:39;
   const title=cleanText(d.title);
   const max=/[一-龥]/.test(title)?12:21;
   const name=title.length>max?clip(title,max-1)+'…':title;
   nodes+='<g data-node="'+id+'" role="button" tabindex="0"><title>'+escapeXML(title)+'</title><circle cx="'+x+'" cy="'+y+'" r="'+(r+8)+'" fill="#ddf2f0"/><circle cx="'+x+'" cy="'+y+'" r="'+r+'" fill="'+(selected?ink:teal)+'"/>'+txt(x,y+6,refNo(id),20,'#fff',700)+
   '<rect x="'+(x-130)+'" y="'+(y+r+8)+'" width="260" height="32" rx="9" fill="white"/>'+txt(x,y+r+31,name,17,ink,600)+'</g>';
 }
 return '<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="772" viewBox="0 0 1000 772" font-family="Arial, PingFang SC, Microsoft YaHei, sans-serif"><rect width="1000" height="772" fill="#f7fbfb"/>'+txt(500,30,'文献关系网　 /　'+n+' 篇　·　'+links.length+' 对关联'+(full?'':'　·　当前文献邻接图 '+(page+1)),19,ink,650)+lines+labels+nodes+txt(500,753,'虚线为共同主题　 ·　 橙色为参考文献 DOI　 ·　 紫色为已建关联　 ·　 双向浏览不代表互引',16)+'</svg>';
}

// Portable two-way cross-links, no scripts, files, external URLs or Zotero identifiers.
function linkedReport(papers,links,center,page){
 const h=escapeXML;
 function destination(i){return '<a href="#r'+i+'">'+refNo(i)+'　'+h(cleanText(papers[i].title))+'</a>'}
 const svg=graphSVG(papers,links,center,page).replace(/<g data-(node|edge)="(\d+)"[^>]*>(.*?)<\/g>/gs,(_,kind,i,inside)=>'<a href="#'+(kind==='node'?'r':'e')+i+'">'+inside+'</a>');
 let html='<!DOCTYPE html><html lang="zh-CN"><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src &#39;none&#39;; style-src &#39;unsafe-inline&#39;; base-uri &#39;none&#39;; form-action &#39;none&#39;"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Glimmer · 文献关系网</title><style>body{max-width:940px;margin:auto;padding:20px;background:#f1f6f7;color:#193955;font:16px/1.65 system-ui;overflow-wrap:anywhere}svg{width:100%;height:auto}article,header{background:white;border-radius:15px;padding:24px;margin-bottom:18px}a{color:#086c69;text-decoration:none;font-weight:600}a:hover{text-decoration:underline}article:target{outline:3px solid #24918a}small{color:#46687d}section{border-top:1px solid #dbe7ed;margin-top:12px;padding:10px}article a{display:block;margin:9px 0}svg a:hover{opacity:.7}</style><header id="home"><b>GLIMMER　/　文献关系网</b><p>点击节点或连线查看题录与匹配依据。主题共现不代表互引或一致结论。图中显示当前视图，下方列出本次筛选的全部关联。</p>'+svg+'<nav>'+papers.map((_,i)=>'<p>'+destination(i)+'</p>').join('')+'</nav></header>';
 const back='<a href="#home">↑ 返回关系网</a>';
 papers.forEach((d,i)=>{
   html+='<article id="r'+i+'"><small>'+refNo(i)+'</small><h2>'+h(cleanText(d.title))+'</h2><p>'+h(cleanText(d.doi))+'</p>'+back;
   links.forEach(({i:a,j:b,why},k)=>{
     if(a!==i&&b!==i)return;
     html+='<section>'+destination(a===i?b:a)+'<a href="#e'+k+'">查看两端依据 · '+h(why.map(r=>r.label).join(' / '))+'</a></section>';
   });
   html+='</article>';
 });
 const item=(n,r)=>'<p>'+refNo(n)+' '+(r.index<0?'题录':locator(r))+'　'+h(cleanText(r.text==='题录'?papers[n].title:r.text))+'</p>';
 links.forEach(({i,j,why},k)=>{
   html+='<article id="e'+k+'">'+back+destination(i)+destination(j)+why.map(w=>'<section><b>'+h(w.label)+'</b>'+item(i,w.left)+item(j,w.right)+'</section>').join('')+'</article>';
 });
 return html+'</html>';
}
