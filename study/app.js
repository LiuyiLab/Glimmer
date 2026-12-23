'use strict';
const $=id=>document.getElementById(id), esc=escapeXML;
let token=0,working=false,mode='local',tab='read',list=[],visible=[],limit=80,active=null;
const pending=new Map(),docs=new Map(),checked=new Set();
function nativeRequest(op,data={}){
 const id=++token;
 return new Promise((resolve,reject)=>{
    pending.set(id,{resolve,reject});
    const message={op,id,...data};
    if(window.webkit?.messageHandlers?.study)window.webkit.messageHandlers.study.postMessage(message);
    else if(window.chrome?.webview)window.chrome.webview.postMessage(message);
    else reject(Error('请在 Glimmer 中打开文献研究'));
 });
}
function receive(res){
 const item=pending.get(res.id);if(!item)return;
 pending.delete(res.id);
 if(res.error)item.reject(Error(res.error));else item.resolve(res.value);
}
window.chrome?.webview?.addEventListener('message',event=>receive(event.data));
const msg=s=>$('status').textContent=s;
async function run(label,fn){
 if(working)return;
 working=true;document.body.setAttribute('aria-busy','true');$('work').inert=true;$('list').inert=true;msg(label);
 try{await fn()}catch(e){msg(e.message||'未完成，请重试')}
 finally{working=false;$('work').inert=false;$('list').inert=false;document.body.removeAttribute('aria-busy')}
}
const zget=(path,start=0)=>nativeRequest('zot',{path,start});
function results(){
 const q=$('filter').value.trim().toLowerCase();
 visible=list.filter(d=>!q||[d.title,d.authors,d.year,d.tags,d.journal,d.doi,d.category].join(' ').toLowerCase().includes(q));
 const root=$('list');root.replaceChildren();
 for(const d of visible.slice(0,limit)){
   const el=document.createElement('div');el.className='entry'+(d.id===active?.id?' active':'');
   el.innerHTML='<input type="checkbox" aria-label="勾选文献" '+(checked.has(d.id)?'checked':'')+'><button><span>'+esc(d.title)+'</span><small>'+esc([docs.has(d.id)?'已提取':'',d.year,d.authors||d.category].filter(Boolean).join(' · ')||'已收录')+'</small></button>';
   el.querySelector('button').onclick=()=>run('正在读取文献…',async()=>{if(tab==='library'&&mode==='local'){centerId=d.id;pageNo=0;libraryGraph();msg('已切换中心文档');return}active=await read(d);tab='read';render();msg('自动摘录仅供核对。请核实研究对象、分母及统计口径。')});
   el.querySelector('input').onchange=e=>{
     if(e.target.checked&&checked.size>=50){e.target.checked=false;msg('每次最多选择 50 篇');return}
     if(e.target.checked)checked.add(d.id);else checked.delete(d.id);counts();
   };
   root.append(el);
 }
 $('next').hidden=limit>=visible.length;counts();
}
function counts(){
 $('count').textContent=visible.length+' 篇 · 勾选 '+checked.size;
 $('xlsx').textContent='导出 Excel · '+docs.size;$('xlsx').disabled=!docs.size;
 $('batch').disabled=!checked.size;
}
function welcome(){
 $('work').innerHTML='<section class="card empty"><span class="tag">只读原文 · 手工双链另存本机</span><h2>从一篇文献开始</h2>'+
 '<div class="step"><h3>01　选择来源</h3><p>从左侧打开已有资料，或启动 Zotero 并允许本机应用访问，再点「连接 Zotero」选分类。只读个人库，不复制 PDF。</p></div>'+
 '<div class="step"><h3>02　核对证据</h3><p>选文献后按原文摘录研究设计、人群、干预、对照和结局。段号可回查。已配置本地模型时，还可以对选段做 AI 精读。</p></div>'+
 '<div class="step"><h3>03　科研绘图工作室与文献关系网</h3><p>批量提取后点文献关系网，点击连线核对两端的出处。绘图工作室可自动选取医学插图，绘制图形摘要和技术路线。可手动补充路径，导出 SVG 矢量图或 PNG 图片。没有支持的因果证据时，请选「关联」。</p></div>'+
 '<p class="warn">切换来源或分类、刷新列表会清空当前工作区。导出包含题名和原文，请保存到私有位置。</p></section>';
}
function reset(){
 directory=null;centerId='';pageNo=0;graphFilter='all';docs.clear();relationType="all";selectedEdge=-1;graphPage=0;checked.clear();list=[];active=null;$('filter').value='';limit=80;tab='read';render();
}
let lastCollection='';
function change(next,refresh=false){
 if(working)return;
 const collection=$('collection').value;
 if(docs.size){
   $('collection').value=lastCollection;
   $('status').innerHTML='切换或刷新会清空本窗口的摘录和修改。请先导出。 <button id="confirm" class="tiny">确认清空并切换</button> <button id="stay" class="tiny">取消</button>';
   $('stay').onclick=()=>msg('保留当前工作区');
   $('confirm').onclick=()=>{docs.clear();$('collection').value=collection;change(next,refresh)};
   return;
 }
 run('正在加载目录…',async()=>{
   mode=next;reset();
   $('local').classList.toggle('on',mode==='local');$('zot').classList.toggle('on',mode==='zot');
   $('collection').hidden=next==='local';
   if(mode==='local'){list=await nativeRequest('list');lastCollection='';const prefs=await nativeRequest('modes');if(Array.isArray(prefs?.links))config=prefs;scopeTagLabel();if(['library','modes'].includes(initial)){tab=initial;initial='';render()}}
   else if(refresh){
     const el=$('collection');el.replaceChildren(new Option('选择分类后读取题录',''));
     lastCollection='';
     const sets=await pages(zget,'collections');
     const names=new Map(sets.map(x=>[x.key,x.data]));
     for(const {key,data} of sets){
       let label=data.name,parent=data.parentCollection,depth=0;
       while(names.has(parent)&&depth++<12){const up=names.get(parent);label=up.name+' / '+label;parent=up.parentCollection}
       el.add(new Option(label,key));
     }
     el.add(new Option('全部个人文献（显式选择）','all'));
     msg('已连接本机 Zotero。选择分类读取该层题录，子分类请单独选择。');return;
   }else{
     if(!collection)return;
     lastCollection=collection;
     list=(await pages(zget,(collection==='all'?'':'collections/'+collection+'/')+'items/top')).filter(x=>!['note','annotation'].includes(x.data.itemType)).map(zotMeta);
   }
   results();msg('已读取 '+list.length+' 条目录记录 · 未导入新文件')
 });
}
async function read(item){
 if(docs.has(item.id))return docs.get(item.id);
 const dup=Array.from(docs.values()).find(x=>identity(x)===identity(item));
 if(dup)return dup;
 if(docs.size>=100)throw Error('工作区已达 100 篇，请先导出再刷新。');
 const doc=item.key?await readZot(zget,item):assemble({...item,parts:await nativeRequest('read',{key:item.id})});
 if(!doc.parts.length)doc.issues=['暂无可用正文或摘要'];
 docs.set(item.id,doc);return doc;
}
$('local').onclick=()=>change('local');$('zot').onclick=()=>change('zot',true);
$('collection').onchange=()=>change('zot');
$('filter').oninput=()=>{limit=80;results()};
$('refresh').onclick=()=>change(mode,mode==='zot'&&!$('collection').value);
$('next').onclick=()=>{limit+=80;results()};
$('clear').onclick=()=>{checked.clear();results()};
$('batch').onclick=()=>run('正在提取…',async()=>{
 let failed=0,n=0;
 for(const item of list.filter(x=>checked.has(x.id))){
   msg('正在核对 '+(++n)+' / '+checked.size);
   try{active=await read(item)}catch{failed++}
 }
 tab='table';render();msg('工作区 '+docs.size+' 篇，按条目或 DOI 去重 · 读取失败 '+failed+' 篇。请核实每篇来源。')
});
document.querySelectorAll('[data-tab]').forEach(b=>b.onclick=()=>{if(working)return;tab=b.dataset.tab;if(tab==='library'){centerId=active?.id||centerId;pageNo=0;}selectedEdge=-1;graphPage=0;render()});
function render(){
 results();$('work').scrollTop=0;
 document.querySelectorAll('[data-tab]').forEach(b=>b.classList.toggle('on',b.dataset.tab===tab));
 if(tab==='modes'){modePanel();return} if(tab==='library'){libraryGraph();return} if(!active){welcome();return}
 const d=active;
 $('work').innerHTML='<section class="card"><div class="row split"><span class="tag">'+(d.key?'Zotero':'本机知识库')+' · '+d.parts.length+' 段</span>'+(d.key?'<button id="jump" class="tiny">在 Zotero 中定位</button>':'')+'</div><h2>'+esc(d.title)+'</h2><small>'+esc([d.authors,d.journal,d.year,d.doi,d.tags].filter(Boolean).join('  /  '))+'</small><p class="warn">'+esc(d.issues?.join(' · '))+'</p></section><div id="content"></div>';
 if(d.key)$('jump').onclick=()=>jump(d.key,0,false);
 if(tab==='network')showNetwork(d);else if(tab==='read'){reading(d);backlinks(d)}else if(tab==='table')table(d);else drawing(d);
}
function jump(key,page,pdf=true){run('正在定位…',async()=>{await nativeRequest('jump',{key,page,pdf});msg('已请求 Zotero 定位原文')})}
function reading(d){
 $('content').innerHTML='<section class="card"><div class="row split"><h3>研究要点</h3><button id="ai">本地 AI 选读证据</button></div><small>模型选择重点原句，程序补充组间比较与分析人数。点击段号核对，笔记不作证据。</small><p id="summary"></p><div id="quotes"></div></section>'+
 '<section class="card"><h3>分析人群与时点</h3><div id="population"></div><h3>结局比较</h3><div id="observations"></div></section>'+
 '<section class="card"><div class="row"><h3>原文与批注</h3><input class="grow" type="search" id="find" placeholder="查找文本或输入 [段号]"><select id="kind" style="width:96px"><option value="">全部</option><option value="note">笔记批注</option></select></div><div id="parts"></div></section>';
 $('summary').textContent=d.summary||readingOverview(d);
 $('population').innerHTML=d.population.map(r=>'<div class="extra"><button class="tiny" data-pos="'+r.index+'">'+locator(r)+'</button> '+esc(r.text)+'</div>').join('')||'<small>没有匹配的补充说明。</small>';
 $('observations').innerHTML=d.observations.map(r=>'<div class="finding"><b>'+esc(r.scope)+'</b><span>'+esc([r.name,r.time,r.dir,r.stat].join(' · '))+'</span><button class="tiny" data-pos="'+r.index+'">'+locator(r)+'</button></div>').join('')||'<small>未提取到可定位的比较，建议回查全文。</small>';
 $('quotes').innerHTML=d.cells.map((c,i)=>c.value?'<div class="excerpt"><b>'+fields[i][0]+'</b> <button data-pos="'+c.index+'">['+(c.index+1)+']</button>'+esc(c.value)+'</div>':'').join('')||'<p>没有明确匹配的研究字段。可在证据表中手工填写。</p>';
 $('ai').disabled=!d.parts.some(p=>p.kind!=='note');
 $('ai').onclick=()=>run('仅在本机模型上精读选段，请稍候…',async()=>{
   const answer=await nativeRequest('analyze',{text:promptFor(d)});
   d.summary=guidedReading(d,answer);
   $('summary').textContent=d.summary;
   msg('选读原句单独导出，不覆盖证据字段或原文。')
 });
 let max=50;
 function show(){
   const q=$('find').value.toLowerCase().trim(),kind=$('kind').value;
   const filtered=d.parts.map((p,i)=>({p,i})).filter(({p,i})=>(!kind||p.kind===kind)&&(!q||q==='['+(i+1)+']'||p.text.toLowerCase().includes(q)));
   $('parts').innerHTML=filtered.slice(0,max).map(({p,i})=>'<div class="line"><b>['+(i+1)+'] '+esc(p.label)+'</b> '+(p.key?'<button data-jump="'+i+'" class="tiny">打开 PDF</button>':'')+'<p>'+esc(p.text)+'</p></div>').join('')+(filtered.length>max?'<button id="more">继续显示</button>':'');
   if($('more'))$('more').onclick=()=>{max+=50;show()};
   document.querySelectorAll('[data-jump]').forEach(b=>b.onclick=()=>{const p=d.parts[b.dataset.jump];jump(p.key,p.page)});
 }
 $('find').oninput=$('kind').onchange=()=>{max=50;show()};show();
 document.querySelectorAll('[data-pos]').forEach(b=>b.onclick=()=>focusPart(+b.dataset.pos));
}
function focusPart(i){
 tab='read';render();$('find').value='['+(i+1)+']';$('find').oninput();$('parts').scrollIntoView({block:'center'});
}
function chooser(d){
 return '<select id="pick" class="grow" aria-label="工作区文献">'+Array.from(docs.values()).map((x,i)=>'<option '+(x===d?'selected':'')+' value="'+i+'">'+(i+1)+' · '+esc(x.title)+'</option>').join('')+'</select>';
}
function choose(){
 $('pick').onchange=e=>{active=Array.from(docs.values())[+e.target.value];render()};
}
function table(d){
 $('content').innerHTML='<section class="card"><div class="row"><h3>工作区</h3>'+chooser(d)+'<button id="remove" class="tiny">移出本表</button></div><p class="muted">每篇一行。更多时点、样本与原句见导出表。空白表示未提取。右侧数字为出处段号。</p><div class="grid" id="fields"></div><label><input type="checkbox" id="review"> 我已核对本篇证据字段与出处</label></section>';
 choose();
 $('remove').onclick=()=>{docs.delete(d.id);checked.delete(d.id);active=docs.values().next().value;render()};
 $('review').checked=d.reviewed;$('review').onchange=e=>d.reviewed=e.target.checked;
 d.cells.forEach((cell,i)=>{
   const div=document.createElement('div');div.className='field';
   div.innerHTML='<div class="row"><b class="grow">'+fields[i][0]+'</b><input style="width:65px" class="tiny" type="number" min="1" placeholder="段号" max="'+d.parts.length+'"><button class="tiny">原文</button></div><textarea maxlength="1800" placeholder="未提取，可手动填写"></textarea>';
   const input=div.querySelector('textarea'),pos=div.querySelector('input'),open=div.querySelector('button');
   function changed(){cell.edited=true;cell.end=undefined;d.summary='';d.reviewed=false;$('review').checked=false}
   input.value=cell.value;input.oninput=()=>{cell.value=input.value;changed()};
   pos.value=cell.index<0?'':cell.index+1;open.disabled=cell.index<0;
   pos.oninput=()=>{cell.index=pos.validity.valid&&pos.value?Number(pos.value)-1:-1;open.disabled=cell.index<0;changed()};
   open.onclick=()=>focusPart(cell.index);
   $('fields').append(div);
 });
}
function drawing(d){
 $('content').innerHTML='<section class="card"><div class="row">'+chooser(d)+'<select id="plot" aria-label="图形类型"></select><button id="svg">导出 SVG</button><button id="png">PNG</button><button id="pdf">PDF</button></div><div id="art"></div><div id="tools"></div><div id="editor"><input id="title" style="width:100%" maxlength="30" aria-label="图题"><p class="muted">自动线索逐句显示。手工关系可按相同节点连接。依次填写起点、作用、终点和原文段号。推测关系用「假设」，请核对方向和否定词。</p><div id="links"></div><div class="row"><button id="add">＋ 添加关系</button><span class="muted">最多 8 条 · 同句仅表示原句出现两个概念，不代表因果</span></div><div id="source" class="excerpt" hidden></div></div><small>跨文献机制图和矩阵包含工作区所有文献，点机制图连线跳转出处，导出前请核对范围。结局比较来自索引原句，不随手工改表而改变。</small></section>';
 choose();
 const redraw=()=>{
   $('editor').hidden=d.figure!=='map';
   $('art').innerHTML=researchFigure(d);
   studioControls(d);
   if(d.figure==='synthesis')bindProof($('art'),[...docs.values()]);
   $('svg').disabled=$('pdf').disabled=$('png').disabled=d.figure==='map'?!d.links.some(l=>l.a&&l.b&&l.rel):d.figure==='outcomes'&&!d.observations.length;
 };
 for(const [key,title] of Object.entries(plotNames))$('plot').add(new Option(title,key));
 $('plot').value=d.figure;$('plot').onchange=e=>{d.figure=e.target.value;redraw()};
 function edit(){
   $('links').replaceChildren();
   $('add').disabled=d.links.length>=8;
   d.links.forEach((l,i)=>{
     const row=document.createElement('div');row.className='edit';
     row.innerHTML='<input maxlength="28" placeholder="起点"><select aria-label="关系"></select><input maxlength="28" placeholder="终点"><input type="number" min="1" placeholder="段号" max="'+d.parts.length+'"><button aria-label="删除关系">×</button>';
     const [a,rel,b,n,del]=row.children;
     function source(){
       $('source').hidden=false;
       $('source').textContent=d.parts[l.index]?'['+(l.index+1)+'] '+d.parts[l.index].label+' · '+d.parts[l.index].text:'未绑定来源，输入原文段号可关联证据。';
     }
     for(const label of new Set([l.rel,'同句','关联','促进','抑制','激活','上调','下调','诱导','假设']))rel.add(new Option(label,label));
     a.value=l.a;b.value=l.b;n.value=l.index<0?'':l.index+1;
     for(const input of [a,rel,b,n]){
       input.onfocus=source;input.oninput=()=>{
         Object.assign(l,{text:'',end:undefined,a:a.value.trim(),rel:rel.value,b:b.value.trim(),index:n.validity.valid&&n.value?Number(n.value)-1:-1});
         source();redraw();
       };
     }
     del.onclick=()=>{d.links.splice(i,1);$('source').hidden=true;edit()};
     $('links').append(row);
   });redraw();
 }
 $('title').value=d.mapTitle;$('title').oninput=e=>{d.mapTitle=e.target.value;redraw()};
 $('add').onclick=()=>{d.links.push({a:'',b:'',rel:'关联',index:-1});edit()};
 $('svg').onclick=()=>save('svg',new Blob([researchFigure(d)],{type:'image/svg+xml'}));
 for(const fmt of ['png','pdf'])$(fmt).onclick=async()=>{
   const img=new Image(),url=URL.createObjectURL(new Blob([researchFigure(d)],{type:'image/svg+xml'}));
   try{
     img.src=url;await img.decode();
     const c=document.createElement('canvas');const scale=Math.min(2,12000/img.height);c.width=img.width*scale;c.height=img.height*scale;c.getContext('2d').drawImage(img,0,0,c.width,c.height);
     save(fmt,fmt==='pdf'?imagePDF(c):await new Promise(resolve=>c.toBlob(resolve,'image/png')));
   }catch{msg('无法生成图片，请导出 SVG')}finally{URL.revokeObjectURL(url)}
 };
 edit();
}
function save(format,blob){
 return run('请选择保存位置。导出含原文，可能包含敏感信息。',async()=>{
   const data=await new Promise((resolve,reject)=>{
     const r=new FileReader();r.onerror=reject;r.onload=()=>resolve(r.result.split(',')[1]);r.readAsDataURL(blob);
   });
   msg(await nativeRequest('save',{format,data})?'已保存到你选择的位置':'已取消导出');
 });
}
$('xlsx').onclick=()=>save('xlsx',workbook(evidence([...docs.values()])));
change('local');
