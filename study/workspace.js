// Manual links are kept separately from the ephemeral evidence workspace.
let relationType='all',graphPage=0,selectedEdge=-1;
function inspectPaper(d,pos=-1){
 active=d;graphPage=0;selectedEdge=-1;
 if(pos>=0)focusPart(pos);else{tab='read';render()}
}
function backlinks(d){
 const papers=Array.from(docs.values()),id=papers.indexOf(d);
 const near=network(papers).filter(r=>r.i===id||r.j===id);
 const section=document.createElement('section');section.className='card';
 section.innerHTML='<div class="row split"><h3>双向链接 · '+near.length+'</h3><button id="toGraph">查看文献关系网</button></div><div class="backs">'+near.map(r=>{
   const j=r.i===id?r.j:r.i;
   return '<button class="tiny" data-back="'+j+'" title="'+esc(papers[j].title)+'">'+refNo(j)+' · '+esc(clip(papers[j].title,32))+'　'+esc(r.why[0].label)+'</button>';
 }).join('')+'</div>';
 $('content').prepend(section);
 if(!d.key){
   const go=document.createElement('button');go.className='tiny';go.textContent='查看全库关联';
   go.onclick=()=>{centerId=d.id;pageNo=0;graphFilter='all';tab='library';render()};
   section.querySelector('.row').append(go);
 }
 $('toGraph').onclick=()=>{tab='network';relationType='all';graphPage=0;selectedEdge=-1;render()};
 section.querySelectorAll('[data-back]').forEach(el=>el.onclick=()=>inspectPaper(papers[+el.dataset.back]));
}
function bindProof(root,papers){
 root.querySelectorAll('[data-paper]').forEach(b=>b.onclick=()=>inspectPaper(papers[+b.dataset.paper],Number(b.dataset.part??-1)));
}
function showNetwork(d){
 const papers=[...docs.values()],center=papers.indexOf(d);
 const links=network(papers,relationType);
 const near=links.filter(l=>l.i===center||l.j===center);
 const pages=papers.length<=9?1:Math.max(1,Math.ceil(near.length/8));
 if(graphPage>=pages)graphPage=0;
 const svg=graphSVG(papers,links,center,graphPage);
 $('content').innerHTML='<section class="card"><div class="row"><h3>文献关系网</h3>'+chooser(d)+'<select id="relation" aria-label="关系筛选"><option value="all">全部关系</option><option value="topic">共同主题</option><option value="cite">参考文献 DOI</option><option value="related">已建关联</option></select><button id="netSVG">SVG</button><button id="report">导出双链网页</button></div>'+
 '<small>点节点进入精读，点线看两端出处。共同主题按中英文关键词匹配，不推断结论一致、互引或因果。</small>'+
 (papers.length<2?'<p class="warn">再打开一篇或勾选多篇后批量提取，即可查看关联。</p>':'')+
 '<div id="webgraph">'+svg+'</div><div class="row split"><span>当前文献 · '+near.length+' 篇相邻文献</span>'+(pages>1?'<button id="prevPage">上一页</button><button id="nextPage">下一页</button>':'')+'<button id="openCenter">打开当前精读</button></div><div id="pair"></div>'+
 '<details open><summary>相邻文献与双向链接</summary><div class="backs">'+near.map(l=>{
   const j=l.i===center?l.j:l.i;
   return '<button data-pair="'+links.indexOf(l)+'">'+refNo(j)+'　'+esc(clip(papers[j].title,52))+' · '+esc(l.why[0].label)+'</button>';
 }).join('')+'</div></details>'+
 '<div class="row"><select class="grow" aria-label="手工关联文献" id="linkTarget">'+papers.map((p,i)=>i===center?'':'<option value="'+i+'">'+refNo(i)+' · '+esc(p.title)+'</option>').join('')+'</select><button id="pairToggle">建立双链</button></div><small>手工双链保存在本机当前库，重新选读两篇即可查看。双链网页包含原文片段与题录，请在私有目录保存。SVG 为静态快照，只显示当前图中的节点。文献超过 9 篇时按中心文献分页浏览。</small></section>';
 $('pick').onchange=()=>{active=papers[+$('pick').value];graphPage=0;selectedEdge=-1;render()};
 $('openCenter').onclick=()=>inspectPaper(d);
 $('relation').value=relationType;
 $('relation').onchange=e=>{relationType=e.target.value;graphPage=0;selectedEdge=-1;showNetwork(d)};
 if(pages>1){
   $('prevPage').disabled=graphPage===0;$('nextPage').disabled=graphPage+1===pages;
   for(const [id,step] of [['prevPage',-1],['nextPage',1]])$(id).onclick=()=>{graphPage+=step;selectedEdge=-1;showNetwork(d)};
 }
 $('report').onclick=()=>run('正在生成离线关系网…',async()=>{
   if(links.length>800)throw Error('关联过多，请先筛选关系或减少篇数后导出。');
   const html=linkedReport(papers,links,center,graphPage);
   if(html.length>14000000)throw Error('网页过大，请减少关联后导出。');
   const bytes=new TextEncoder().encode(html);
   const data=await new Promise((resolve,reject)=>{const r=new FileReader();r.onload=()=>resolve(r.result.split(',')[1]);r.onerror=reject;r.readAsDataURL(new Blob([bytes]))});
   msg(await nativeRequest('save',{format:'html',data})?'已保存，可离线点击查看题录和原句。':'已取消导出');
 });
 $('netSVG').onclick=()=>save('svg',new Blob([svg],{type:'image/svg+xml'}));
 const target=()=>papers[+$('linkTarget').value];
 $('pairToggle').disabled=papers.length<2;
 $('linkTarget').onchange=()=>{$('pairToggle').textContent=related(d,target())?'解除手工双链':'建立双链'};
 $('linkTarget').onchange();
 $('pairToggle').onclick=()=>run('正在保存…',async()=>{await persistPair(d,target());relationType='all';graphPage=0;selectedEdge=-1;showNetwork(d)});
 function reveal(k,jump=true){
   const edge=links[k];if(!edge)return;
   selectedEdge=k;
   const {i,j,why}=edge;
   function source(n,r){
     const place=r.index<0?(r.text==='题录'?'题录':'题名'):locator(r);
     return '<div><button class="tiny" data-paper="'+n+'" data-part="'+r.index+'">'+refNo(n)+' · '+place+' ↗</button> '+esc(clip(r.text==='题录'?papers[n].title:r.text,204))+'</div>';
   }
   $('pair').innerHTML='<div class="reasonPanel"><div class="row"><b>'+refNo(i)+' ↔ '+refNo(j)+'</b><button data-paper="'+i+'">打开左篇</button><button data-paper="'+j+'">打开右篇</button></div>'+why.map(w=>'<div class="reason"><b>'+esc(w.label)+'</b>'+source(i,w.left)+source(j,w.right)+'</div>').join('')+'</div>';
   bindProof($('pair'),papers);
   if(jump)$('pair').scrollIntoView({block:'start'});
 }
 if(selectedEdge>=0)reveal(selectedEdge,false);
 $('content').querySelectorAll('[data-node],[data-edge],[data-pair]').forEach(el=>{
   el.onclick=()=>el.hasAttribute('data-node')?inspectPaper(papers[+el.dataset.node]):reveal(+(el.dataset.edge??el.dataset.pair));
   if(el.tagName.toLowerCase()==='g')el.onkeydown=e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();el.onclick()}};
 });
}
function studioControls(d){
 const host=$('tools'),s=settings(d);
 const open=host.querySelector('details')?.open;
 if(!['studio','abstract','flow'].includes(d.figure)){host.replaceChildren();return}
 function renderPlate(){$('art').innerHTML=researchFigure(d);wire()}
 function update(){renderPlate();studioControls(d)}
 host.innerHTML='<div class="row"><button id="language">'+(s.en?'中文图注':'英文图注')+'</button><label>主色 <input aria-label="主色" type="color" id="tone" value="'+s.tone+'"></label><input id="caption" maxlength="80" placeholder="自定义图题" class="grow"><button id="restore">恢复自动布局</button></div>'+
 '<details '+(open?'open':'')+'><summary>离线医学矢量图库 · '+Object.keys(atlas).length+'　/　已用 '+s.art.length+' 个</summary><small>添加最多四幅插图，可拖动图中插图、编辑名称。图注语言仅切换内置标签，保留原文。</small>'+
 '<div id="gallery">'+Object.entries(atlas).map(([id,a])=>'<button data-symbol="'+id+'" '+(s.art.length>=4?'disabled':'')+'><svg viewBox="0 0 200 180">'+illustration(id,0,0,200,s.tone)+'</svg>＋ '+a.zh+'</button>').join('')+'</div></details>'+
 '<div id="labels">'+s.art.map((a,i)=>'<div class="row"><input class="grow" aria-label="插图名称 '+(i+1)+'" maxlength="14" placeholder="'+atlas[a.id][s.en?'en':'zh']+'"><button class="tiny" title="移除插图" aria-label="移除插图 '+(i+1)+'">×</button></div>').join('')+'</div>'+
 '<small>插图为 Glimmer 原创示意素材，按题名及原文概念选取。点图内关系查看出处，关系编辑见「机制线索」。PDF 为高清位图，SVG 可继续编辑。</small>';
 $('language').onclick=()=>{s.en=!s.en;update()};
 $('caption').value=s.heading;$('caption').oninput=e=>{s.heading=e.target.value;renderPlate()};
 $('tone').oninput=e=>{s.tone=e.target.value;renderPlate()};
 $('restore').onclick=()=>{s.art=initialArt(d);update()};
 $('labels').querySelectorAll('.row').forEach((el,i)=>{
   const field=el.querySelector('input');
   field.value=s.art[i].label;
   field.oninput=()=>{s.art[i].label=field.value;renderPlate()};
   el.querySelector('button').onclick=()=>{s.art.splice(i,1);update()};
 });
 host.querySelectorAll('[data-symbol]').forEach(btn=>btn.onclick=()=>{
   if(s.art.length<4){s.art.push({id:btn.dataset.symbol,dx:0,dy:0,label:''});update()}
 });
 function wire(){
   const svg=$('art').querySelector('svg');
   svg.querySelectorAll('[data-proof]').forEach(g=>g.onclick=()=>{if(+g.dataset.proof>=0)focusPart(+g.dataset.proof)});
   svg.querySelectorAll('[data-art]').forEach(g=>{
     const a=s.art[+g.dataset.art];
     g.onpointerdown=e=>{
       const startX=e.clientX,startY=e.clientY,x=a.dx,y=a.dy,scale=1120/svg.getBoundingClientRect().width;
       g.setPointerCapture(e.pointerId);
       g.onpointermove=move=>{
         const cx=40+(+g.dataset.art+.5)*1040/s.art.length;
         a.dx=Math.round(Math.max(106-cx,Math.min(1014-cx,x+(move.clientX-startX)*scale)));
         a.dy=Math.round(Math.max(-110,Math.min(svg.viewBox.baseVal.height-431,y+(move.clientY-startY)*scale)));
         g.setAttribute('transform','translate('+a.dx+' '+a.dy+')');
       };
       g.onlostpointercapture=()=>{g.onpointermove=null};
     };
   });
 }
 wire();
}
