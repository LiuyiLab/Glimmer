// Pure SVG with the same geometry for screen, export and offline PNG rendering.
const plotNames={studio:'医学示意图',synthesis:'跨文献机制图',abstract:'图形摘要',flow:'技术路线图',map:'机制线索',design:'研究设计图',outcomes:'结局比较图',matrix:'跨文献证据矩阵'};
function comparisonText(r){
 return [r.name,r.scope,r.time,r.dir,r.stat,locator(r)].join(' · ');
}
function researchFigure(d,mode=d.figure){
 if(mode==='synthesis')return synthesis([...docs.values()]);
 if(['studio','abstract','flow'].includes(mode))return plate(d,mode);
 if(mode==='matrix')return coverageFigure(Array.from(docs.values()));
 if(mode==='map')return mechanism(d);
 const ink='#142e46',gray='#486178',teal='#006c61',purple='#5148a5';
 let body='';
 function rect(x,y,w,h,fill,rx=12){body+='<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+rx+'" fill="'+fill+'"/>'}
 function text(x,y,str,size=19,c=ink,weight=500){
   body+='<text x="'+x+'" y="'+y+'" font-size="'+size+'" font-weight="'+weight+'" fill="'+c+'">'+escapeXML(str)+'</text>';
 }
 function wrap(x,y,str,w,lines,size=19){
   let row='',len=0,n=0;
   for(const word of str.match(/[a-zA-Z0-9.-]+|./gu)||[]){
     const width=word.length*(/^[\x00-\x7f]+$/.test(word)?.59:1)*size;
     if(len+width>w&&row){
       n++;text(x,y,row+(n===lines?'…':''),size);
       if(n===lines)return;
       y+=size+9;row='';len=0;
     }
     row+=word;len+=width;
   }
   if(row)text(x,y,row,size);
 }
 rect(42,34,7,30,teal,3);text(65,58,'GLIMMER    /    '+(mode==='design'?'STUDY DESIGN':'OUTCOME REVIEW'),17,teal,700);
 text(42,111,plotNames[mode],35,ink,700);
 text(753,105,'自动摘录    /    [ ] 为原文段号',17,gray);
 wrap(42,151,cleanText(d.title),965,2,20);
 let y=210;
 if(mode==='design'){
   const items=[0,1,2,3,4,5];
   for(let j=0;j<items.length;j++){
     const x=j%2?551:42,c=d.cells[j];
     rect(x,y,487,178,j%2?'#f1f2fb':'#edf6f5');
     text(x+20,y+34,'0'+(j+1)+'    '+fields[j][0],19,j%2?purple:teal,700);
     text(x+370,y+34,c.index>=0?locator(c):'待核对',16,gray);
     wrap(x+20,y+71,c.value||'未提取到明确原句',437,4,18);
     if(j%2)y+=196;
   }
   if(d.population.length){
     text(42,y+26,'补充核对   /   分组、分析人群和测量时点',19,teal,700);y+=46;
     for(const r of d.population){rect(42,y,996,82,'#f5f7fa');text(56,y+32,locator(r),16,gray);wrap(154,y+32,r.text,855,2,17);y+=92}
   }
 }else{
   const cols=[60,230,345,525,721,941];
   rect(42,y,996,48,'#173952',8);
   ['指标','比较','时点','原文表述','统计值','段号'].forEach((s,j)=>text(cols[j],y+31,s,17,'white',600));y+=53;
   const list=d.observations;
   if(!list.length){text(54,y+50,'未提取到明确的比较记录，请回查原文。',20,gray);y+=90}
   for(const r of list){
     const caution=/待核|不自动|混合/.test(r.time+r.dir+r.scope+r.name);
     const h=r.stat.length>18?128:61;
     rect(42,y,996,h,caution?'#fff6e7':r.scope==='组间'?'#eef7f5':'#f2f3fa',6);
     [r.name,r.scope,r.time,r.dir].forEach((v,j)=>text(cols[j],y+37,v,17,j===1?(caution?'#935813':r.scope==='组间'?teal:purple):ink,j===1?700:500));
     wrap(cols[4],y+37,r.stat,200,4,16);text(cols[5],y+37,locator(r),16,gray);y+=h+5;
   }
 }
 text(42,y+31,mode==='design'?'长句节选，完整内容见证据表。未提取不代表原文未报告。':'不同量表、比较和时间点须分开核对。终点沿用原文措辞，不推算周数。',17,gray);
 text(42,y+64,clip(cleanText(d.doi||d.journal||'本机研究资料'),78),16,teal,600);
 return '<svg xmlns="http://www.w3.org/2000/svg" width="1080" height="'+(y+96)+'" viewBox="0 0 1080 '+(y+96)+'" font-family="Arial,PingFang SC,Microsoft YaHei,sans-serif"><rect width="100%" height="100%" fill="white"/>'+body+'</svg>';
}
function coverageFigure(documents){
 const h=287+documents.length*83;
 const txt=(x,y,t,size=16,fill='#1e384d',anchor='start')=>'<text x="'+x+'" y="'+y+'" text-anchor="'+anchor+'" font-size="'+size+'" fill="'+fill+'">'+escapeXML(t)+'</text>';
 let body=txt(42,48,'GLIMMER     /     EVIDENCE MATRIX',18,'#006c61')+txt(42,99,'跨文献证据矩阵',34)+txt(42,135,'按工作区导出顺序排列。数字是摘录的起始段号，横线表示未提取。',18);
 const labels=['设计','人群','干预','对照','随访','指标','结果','局限'];
 body+=txt(42,192,'编号  /  DOI 或题名',17);
 labels.forEach((v,i)=>body+=txt(441+i*76,192,v,17,'#215178','middle'));
 documents.forEach((d,i)=>{
   const y=211+83*i,id='R'+String(i+1).padStart(3,'0'),v=cleanText(d.doi||d.title);
   body+=txt(42,y+22,id,17,'#007467')+txt(42,y+47,clip(v,/[^\x00-\x7f]/.test(v)?19:38)+(v.length>(/[^\x00-\x7f]/.test(v)?19:38)?'…':''),15);
   d.cells.forEach((c,j)=>{
     const x=441+j*76;
     const desc=c.value?(c.index>=0?String(c.index+1):'?'):'—';
     body+='<rect x="'+(x-33)+'" y="'+y+'" width="66" height="59" rx="10" fill="'+(!c.value?'#f1f3f7':c.index<0?'#fff0d5':'#d9f1eb')+'"/>'+txt(x,y+36,desc,19,'#1e534c','middle');
   });
 });
 body+=txt(42,h-31,'? 表示尚未绑定来源。矩阵只显示字段覆盖情况，不衡量研究质量。',17,'#566577');
 return '<svg xmlns="http://www.w3.org/2000/svg" width="1080" height="'+h+'" viewBox="0 0 1080 '+h+'" font-family="Arial,PingFang SC,Microsoft YaHei,sans-serif"><rect width="100%" height="100%" fill="white"/>'+body+'</svg>';
}
