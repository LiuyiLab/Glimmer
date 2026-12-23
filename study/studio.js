// Scene composition uses only evidence selected in this session. Artwork is context, never evidence.
const english={'神经可塑性':'Neuroplasticity','皮层兴奋性':'Cortical excitability','疼痛缓解':'Pain relief','肌节结构':'Sarcomere','结缔组织':'Connective tissue','延展性下降':'Reduced extensibility','肌肉短缩位':'Shortened position','机械刺激':'Mechanical stimulus','组织重塑':'Tissue remodeling','突触强度':'Synaptic strength','皮质脊髓束':'Corticospinal tract','经颅磁刺激':'TMS','炎症反应':'Inflammation','氧化应激':'Oxidative stress','细胞凋亡':'Apoptosis','血管生成':'Angiogenesis','运动训练':'Exercise','运动功能':'Motor function','肌力':'Muscle strength','肌萎缩':'Muscle atrophy','同句':'Co-mention','假设':'Hypothesis','关联':'Association','促进':'Promotes','增强':'Enhances','降低':'Reduces','激活':'Activates','诱导':'Induces','抑制':'Inhibits','上调':'Upregulates','下调':'Downregulates'};
function initialArt(d){
 const symbols=profile(d).symbols;
 const order=['coil','brain','cord','ankle','muscle','walk','neuron','synapse','cell','membrane','factor','dna','scale'];
 const chosen=order.filter(id=>symbols.has(id)).sort((a,b)=>symbols.get(a).index-symbols.get(b).index);
 const top=chosen.slice(0,4).sort((a,b)=>order.indexOf(a)-order.indexOf(b));
 return top.map(id=>({id,source:symbols.get(id),dx:0,dy:0,label:''}));
}
function settings(d){
 return d.studio??={en:false,tone:'#107e81',art:initialArt(d),heading:''};
}
function plate(d,mode){
 const s=settings(d),en=s.en,local=(cn,eng)=>en?eng:cn,term=v=>en?english[v]||v:v;
 const ink='#153552',sub='#47637a',tone=s.tone,coral='#b65042';
 const mechanism=mode==='studio',flow=mode==='flow';
 const links=d.links.filter(l=>l.a&&l.b&&l.rel);
 const art=s.art,W=1120;
 let elements='';
 function rect(x,y,w,h,col,rad=0){elements+='<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+rad+'" fill="'+col+'"/>'}
 function text(x,y,v,sz=20,color=ink,bold=500,anchor='start'){
   elements+='<text x="'+x+'" y="'+y+'" font-size="'+sz+'" text-anchor="'+anchor+'" fill="'+color+'" font-weight="'+bold+'">'+escapeXML(v)+'</text>';
 }
 function lines(x,y,str,w,size,count){
   let row='',len=0,n=1;
   for(const a of str.match(/[a-zA-Z0-9.-]{1,16}|./gu)||[]){
     const delta=a.length*size*(/^[\x20-\x7f]+$/.test(a)?.59:1);
     if(len+delta>w&&row){text(x,y,row.trim()+(n===count?'…':''),size);if(n++===count)return;y+=size*1.32;row='';len=0}
     len+=delta;row+=a;
   }
   if(row)text(x,y,row.trim(),size);
 }
 function edge(x,y,u,v,col,width=2,attr=''){
   elements+='<path d="M'+x+' '+y+'L'+u+' '+v+'" fill="none" stroke="'+col+'" stroke-width="'+width+'" '+attr+'/>';
 }
 const title=flow?local('研究技术路线','Study workflow'):mechanism?local('医学示意图','Mechanistic overview'):local('图形摘要','Graphical abstract');
 rect(40,32,7,77,tone,3);
 text(65,52,'GLIMMER   /   '+title,20,tone,700);
 lines(65,84,s.heading||cleanText(d.title),1008,22,2);
 let y=142;
 if(art.length){
   rect(40,y,1040,284,'#f2f8f9',26);
   for(let i=0;i<art.length;i++){
     const a=art[i],x=40+(i+.5)*1040/art.length,cy=y+122;
     elements+='<g data-art="'+i+'" transform="translate('+a.dx+' '+a.dy+')"><circle cx="'+x+'" cy="'+cy+'" r="102" fill="#fff"/>'+
      illustration(a.id,x-102,cy-92,204,tone);
     const source=a.source?(a.source.index<0?local('题名','Title'):locator(a.source)):local('手工','Manual');
     text(x,cy+121,a.label||atlas[a.id][en?'en':'zh'],a.label.length>11?16:20,ink,650,'middle');
     text(x,cy+146,source,16,sub,500,'middle');
     elements+='</g>';
   }
   y+=324;
 }else{
   text(44,y+27,local('未匹配插图，可在图库添加。','No illustration matched.'),20,sub);y+=68;
 }
 if(mechanism){
   text(45,y,local('原文中的关系线索','Relations in the text'),23,tone,700);
   text(1070,y,local('背景插图仅标识概念，不说明作用部位','Illustrations denote concepts only'),17,sub,500,'end');
   y+=24;
   for(const [i,l] of links.entries()){
     const neg=/抑制|阻断|下调|降低|inhibit|block/i.test(l.rel),soft=/同句|关联|假设|相关|regulate|调节/i.test(l.rel);
     const col=soft?'#755995':neg?coral:tone;
     rect(40,y,1040,78,i%2?'#fff':'#f6f8fb',15);
     elements+='<g data-proof="'+l.index+'">';
     const mid=y+45;
     text(63,mid+2,String(i+1).padStart(2,'0'),17,sub);
     function entity(x,v){
       const icon=/神经可塑性|皮质脊髓束/.test(v)?'neuron':/肌节结构|肌肉短缩位/.test(v)?'muscle':Object.keys(atlas).find(k=>atlas[k].pattern.test(v));
       if(icon)elements+=illustration(icon,x-30,mid-31,60,tone);
       const label=term(v);
       lines(x+36,mid+(label.length>18?-9:2),label,245,19,2);
     }
     entity(137,l.a);entity(706,l.b);
     edge(433,mid+5,631,mid+5,col,3,soft?'stroke-dasharray="6 6"':'');
     if(neg)edge(631,mid-7,631,mid+17,col,4);
     else if(!soft)elements+='<path d="M617 '+(mid-3)+'l16 8 -16 8Z" fill="'+col+'"/>';
     text(532,mid-8,term(l.rel),17,col,650,'middle');
     text(1057,mid+2,(l.text?'':'*')+(l.index>=0?locator(l):'—'),16,sub,500,'end');
     elements+='</g>';y+=80;
   }
   if(!links.length){text(46,y+31,local('没有检出可定位的机制关系，未自动补入通路。','No supported relations extracted.'),20,sub);y+=60}
 }else{
   const labels=en?['Design','Population','Intervention','Comparison','Follow-up','Outcome','Findings','Limitations']:fields.map(x=>x[0]);
   const ids=flow?[0,1,2,3,4,5]:[1,2,6,7];
   ids.forEach((k,i)=>{
     const row=flow?i:Math.floor(i/2),x=flow?134:(i%2?575:44),ty=y+row*(flow?113:186);
     const r=d.cells[k],w=flow?936:500;
     if(flow){
       if(i<ids.length-1)edge(80,ty+12,80,ty+128,'#accdcd',4);
       elements+='<circle cx="80" cy="'+(ty+12)+'" r="24" fill="'+tone+'"/>';text(80,ty+19,i+1,19,'white',700,'middle');
     }
     elements+='<g data-proof="'+r.index+'">';
     text(x,ty+17,labels[k],21,tone,700);
     text(x+w,ty+17,(r.edited?'*':'')+(r.index>=0?locator(r):'—'),17,sub,500,'end');
     lines(x,ty+49,r.value||local('未提取','Not extracted'),w,19,flow?2:4);
     elements+='</g>';
   });
   y+=flow?675:370;
 }
 edge(42,y+9,1078,y+9,'#d9e4ea');
 text(45,y+42,mechanism?local('虚线为同句、关联或假设，箭头为原句方向，横杠为抑制或下降。* 手工编辑。','Dashed: possible links. Arrow: reported direction. Bar: inhibition or reduction. * Edited.'):local('长句节选，完整原文见精读。* 手工编辑。','Excerpts only. * Edited.'),17,sub);
 text(45,y+72,local('方括号为段号，引用及方向待核对。','Check paragraph references and direction.'),17,sub);
 text(1073,y+72,clip(cleanText(d.doi||''),47),17,tone,500,'end');
 const H=y+101;
 return '<svg xmlns="http://www.w3.org/2000/svg" width="'+W+'" height="'+H+'" viewBox="0 0 '+W+' '+H+'" font-family="Arial, PingFang SC, Microsoft YaHei, sans-serif"><rect width="100%" height="100%" fill="white"/>'+elements+'</svg>';
}
// Single page PDF from the same high-resolution canvas as PNG. Keep SVG for editing.
function imagePDF(canvas){
 const raw=atob(canvas.toDataURL('image/jpeg',.97).split(',')[1]);
 const {width:w,height:h}=canvas,W=560,H=Math.round(560*h/w);
 const chunks=[],offsets=[0];let size=0;
 function write(s){const a=Uint8Array.from(s,ch=>ch.charCodeAt(0));chunks.push(a);size+=a.length}
 function obj(n,data){offsets.push(size);write(n+' 0 obj\n'+data+'\nendobj\n')}
 write('%PDF-1.4\n');
 obj(1,'<< /Type /Catalog /Pages 2 0 R >>');
 obj(2,'<< /Type /Pages /Count 1 /Kids [3 0 R] >>');
 obj(3,'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 '+W+' '+H+'] /Resources << /XObject << /Pic 4 0 R >> >> /Contents 5 0 R >>');
 obj(4,'<< /Type /XObject /Subtype /Image /Width '+w+' /Height '+h+' /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length '+raw.length+' >>\nstream\n'+raw+'\nendstream');
 const ops='q '+W+' 0 0 '+H+' 0 0 cm /Pic Do Q';
 obj(5,'<< /Length '+ops.length+' >>\nstream\n'+ops+'\nendstream');
 const start=size;
 write('xref\n0 6\n0000000000 65535 f \n'+offsets.slice(1).map(n=>String(n).padStart(10,'0')+' 00000 n \n').join('')+'trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n'+start+'\n%%EOF\n');
 return new Blob(chunks,{type:'application/pdf'});
}

// Shared concept fans preserve individual statement directions. No inferred transitive links.
function synthesis(papers){
 const items=papers.flatMap((d,i)=>d.links.filter(l=>l.a&&l.b&&l.rel).map(l=>({...l,i})));
 const pool=items.slice(),width=1140,teal='#0b777a',ink='#19364f';
 let y=140,body='',n=0;
 const txt=(x,y,v,size,col=ink,weight=500,align='start')=>'<text x="'+x+'" y="'+y+'" font-size="'+size+'" fill="'+col+'" font-weight="'+weight+'" text-anchor="'+align+'">'+escapeXML(v)+'</text>';
 function icon(v,x,y,w){
   const key=/神经可塑性|皮质脊髓束/.test(v)?'neuron':/肌节|肌肉/.test(v)?'muscle':Object.keys(atlas).find(k=>atlas[k].pattern.test(v));
   return key?illustration(key,x-w/2,y-w*.45,w,teal):'<circle cx="'+x+'" cy="'+y+'" r="'+w*.32+'" fill="#d4eceb"/>'+txt(x,y+7,clip(v,2),20,teal,650,'middle');
 }
 body+=txt(50,48,'GLIMMER     /     EVIDENCE SYNTHESIS',18,teal,700)+txt(50,95,'跨文献机制线索',33,ink,700)+txt(1090,93,papers.length+' 篇　 ·　'+items.length+' 条关系',21,teal,650,'end');
 while(pool.length&&n<24){
   const counts=new Map();
   for(const row of pool)for(const v of [row.a,row.b])counts.set(v,(counts.get(v)||0)+1);
   const root=[...counts.keys()].sort((u,v)=>counts.get(v)-counts.get(u))[0];
   const fan=pool.filter(r=>r.a===root||r.b===root).slice(0,Math.min(5,24-n));
   const h=Math.max(fan.length*98,164),cy=y+h/2;
   body+='<rect x="36" y="'+y+'" width="1068" height="'+h+'" fill="#f3f8f9" rx="20"/>';
   body+=icon(root,200,cy-20,126)+txt(200,cy+61,clip(root,18)+(root.length>18?'…':''),root.length>14?14:21,ink,650,'middle');
   fan.forEach((r,j)=>{
     pool.splice(pool.indexOf(r),1);
     const rev=r.b===root,target=rev?r.a:r.b,ty=cy+(j-(fan.length-1)/2)*98;
     const soft=/同句|关联|假设|相关|regulate|调节/i.test(r.rel),neg=/抑制|阻断|下调|降低|inhibit|block/i.test(r.rel);
     const col=soft?'#775b96':neg?'#ad5043':teal;
     const x=rev?292:634;
     body+='<g data-paper="'+r.i+'" data-part="'+r.index+'"><path d="M292 '+cy+' C385 '+cy+' 380 '+ty+' 470 '+ty+' H634" fill="none" stroke="'+col+'" stroke-width="2.7" '+(soft?'stroke-dasharray="7 6"':'')+'/>';
     if(!soft)body+='<path d="M'+x+' '+(rev?cy:ty)+(neg?'m0 -10v20':rev?'l13 -6v12Z':'l-13 -6v12Z')+'" stroke="'+col+'" stroke-width="3" fill="'+col+'"/>';
     body+=txt(536,ty-12,r.rel,17,col,600,'middle')+icon(target,698,ty,84)+txt(751,ty+7,clip(target,15)+(target.length>15?'…':''),target.length>11?13:19,ink,600);
     body+=txt(1080,ty+6,(r.text?'':'*')+refNo(r.i)+' '+(r.index>=0?locator(r):'—'),16,teal,650,'end')+'</g>';n++;
   });
   y+=h+14;
 }
 if(!n){body+=txt(50,y+23,'没有可显示的机制线索，请查看研究设计或文献关系网。',21);y+=72}
 body+=txt(46,y+25,'同名概念合并展示。虚线为假设、关联或同句，横杠为抑制或下降，箭头按原句方向。',19,ink);
 body+=txt(46,y+56,'每条线独立核对，不推导跨研究因果链。* 手工编辑。'+(pool.length?'仅展示 '+n+' 条，还有 '+pool.length+' 条未绘制。':''),18,teal);
 y+=92;
 for(const [i,d] of papers.entries()){
   const title=cleanText(d.title),size=/[一-龥]/.test(title)?45:85;
   body+='<g data-paper="'+i+'">'+txt(45,y,refNo(i),17,teal,700)+txt(123,y,clip(title,size)+(title.length>size?'…':''),17)+'</g>';y+=29;
 }
 const height=y+20;
 return '<svg xmlns="http://www.w3.org/2000/svg" width="'+width+'" height="'+height+'" viewBox="0 0 '+width+' '+height+'" font-family="Arial, PingFang SC, Microsoft YaHei, sans-serif"><rect width="100%" height="100%" fill="white"/>'+body+'</svg>';
}
