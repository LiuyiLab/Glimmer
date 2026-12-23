// No fetch, API credentials or text in the settings store. Every send is confirmed by native UI.
let config={policy:'local',links:[],idle:5,choice:'auto',name:'当前库'},directory=null,centerId='',pageNo=0,graphFilter='all';
let initial='__INITIAL_TAB__';
const related=(a,b)=>a&&b&&config.links?.some(pair=>pair.includes(a.id)&&pair.includes(b.id));
async function persistPair(a,b){
 const add=!related(a,b);
 const links=await nativeRequest('pair',{a:a.id,b:b.id,add});
 if(!Array.isArray(links))throw Error('未保存，请重试');
 config.links=links;
 msg(add?'双链已保存在本机，两个方向均可浏览。':'已解除手工双链，主题关联可能仍存在。');
}
function scopeTagLabel(){$('scopeTag').textContent=({cloud:'云端需确认',lan:'局域网需确认'})[config.policy]||'仅本机'}
function modePanel(){
 scopeTagLabel();
 const c=config;
 $('work').innerHTML=`<section class="card settings"><div class="row split"><span class="tag">当前知识库 · ${esc(c.name)}</span><small>新库默认仅本机</small></div>
 <h2>轻量运行</h2><p>管理资料、索引、图谱和科研绘图无需加载大模型。主聊天与 AI 选读只用本机模型。</p>
 <div class="row"><label class="grow">文字问答<select id="choice"><option value="off">无模型 · 仅整理和检索</option><option value="auto">自动 · 原有 27B / Muse</option><option value="q4">Qwen3.5-4B　2.74 GB　${c.q4?'已安装':'待安装'}</option><option value="q9">Qwen3.5-9B　5.68 GB　${c.q9?'已安装':'待安装'}</option></select></label>
 <label>空闲释放<select id="idle">${[1,5,15,30].map(n=>'<option value="'+n+'">'+n+' 分钟</option>').join('')}</select></label></div>
 <div class="row"><small class="grow" id="modelState">${esc(c.state)}</small><button id="release">立即释放模型</button></div>
 <div id="compact" hidden><p>小模型为纯文字 GGUF，图片与视频请切回自动。数字为权重大小，运行需额外内存。先查看使用指南中的模型许可。</p>
 <div class="row"><button id="offline">从文件夹安装</button><button id="download">联网下载所选小模型</button></div></div>
 </section><section class="card settings"><h2>本库隐私权限</h2>
 <select id="policy" aria-label="知识库外发权限"><option value="local">仅本机 · 禁止外发</option><option value="lan">允许指定局域网模型 · 每次确认</option><option value="cloud">允许指定 HTTPS 云端 API · 每次确认</option></select>
 <div id="endpoint" hidden><p>兼容 Chat Completions 的完整地址，须以 /v1/chat/completions 结尾。局域网限私有 IPv4 或 127.0.0.1。云端限 HTTPS 域名。</p>
 <input id="address" aria-label="接口地址" autocomplete="off" maxlength="400" placeholder="https://api.example.org/v1/chat/completions">
 <input id="remoteModel" aria-label="服务模型名" autocomplete="off" maxlength="120" placeholder="服务提供的模型名">
 <label id="shareMcp"><input type="checkbox" id="mcp">另允许 MCP 经选段和确认后共享文字</label></div>
 <small>权限与地址按库保存在本机。独立问答只发送确认的文字和模型名。不会附带历史、文件、图库或 Zotero 笔记。下载模型及连接本机 Zotero 需要另行点击。</small>
 <div class="row"><button class="primary" id="apply">保存本库设置</button><button id="localOnly">恢复仅本机</button></div></section>
 <section class="card settings" id="remoteBox" hidden><h2>单次问答 · 发送前核对</h2>
 <p class="warn">服务方可能记录或转发内容。HTTP 为明文，不能携带密钥。请去除患者信息与其他敏感内容。</p>
 <small id="serverLabel"></small><textarea id="message" maxlength="6000" rows="6" placeholder="输入本次问题，发送前可删改，不会自动附加资料"></textarea>
 <div class="row"><button id="attachExcerpt">追加当前精读中的一段</button><button id="mask">遮盖邮箱与常见号码</button></div>
 <small>仅作初步遮盖，姓名和其他信息仍需人工核对。</small>
 <input id="secret" type="password" aria-label="本次密钥" placeholder="本次 API 密钥（可选，仅 HTTPS，不保存）" autocomplete="new-password" maxlength="1024">
 <button id="sendOnce" class="primary">核对并发送一次…</button><p id="answer"></p></section>`;
 for(const k of ['choice','idle','address','remoteModel','policy'])$(k).value=c[k]??'';
 $('mcp').checked=!!c.mcp;
 function changed(){
   const policy=$('policy').value;
   $('shareMcp').hidden=policy!=='cloud';
   $('endpoint').hidden=policy==='local';
   $('compact').hidden=!['q4','q9'].includes($('choice').value);
   $('remoteBox').hidden=policy==='local'||policy!==c.policy||$('address').value!==c.address||$('remoteModel').value!==c.remoteModel;
   if($('remoteBox').hidden){$('secret').value='';$('message').value='';$('answer').textContent=''}
 }
 for(const k of ['choice','policy','address','remoteModel'])$(k).oninput=changed;
 changed();
 $('serverLabel').textContent=(c.policy==='lan'?'局域网':'HTTPS')+' · '+c.address+' · '+c.remoteModel;
 const savePref=()=>run('正在保存…',async()=>{
   config=await nativeRequest('preferences',{policy:$('policy').value,choice:$('choice').value,idle:+$('idle').value,address:$('address').value.trim(),remoteModel:$('remoteModel').value.trim(),mcp:$('mcp').checked});
   modePanel();msg('已保存。模型按需加载，独立问答每次需要确认。');
 });
 $('apply').onclick=savePref;
 $('localOnly').onclick=()=>{$('policy').value='local';changed();savePref()};
 $('release').onclick=()=>run('正在释放…',async()=>{
   const r=await nativeRequest('release');$('modelState').textContent=r.state;msg('已请求释放自有模型，不会删除权重。');
 });
 for(const how of ['offline','download'])$(how).onclick=()=>run('正在安装或核验小模型，请保持窗口打开…',async()=>{
   config=await nativeRequest('compact',{how,choice:$('choice').value});$('modelState').textContent='安装完成，点保存本库设置即可使用。';msg('校验通过，尚未加载模型。');
 });
 $('attachExcerpt').disabled=mode!=='local'||!active?.parts?.length;
 $('attachExcerpt').onclick=()=>{
   const choices=active.parts.filter(r=>r.kind!=='note');
   const div=document.createElement('div');div.className='excerpt';
   const field=document.createElement('select');field.setAttribute('aria-label','选择段落');
   choices.forEach((r,i)=>field.add(new Option('['+(i+1)+'] '+clip(r.text,60),i)));
   const ok=document.createElement('button');ok.textContent='仅追加这一段';
   ok.onclick=()=>{$('message').value=clip($('message').value+'\n'+choices[+field.value].text,6000);div.remove()};
   div.append(field,ok);$('message').after(div);
 };
 $('mask').onclick=()=>{$('message').value=$('message').value.replace(/[\w.+-]+@[\w.-]+\.[\w-]+/g,'[邮箱]').replace(/\d{7,}[Xx]?/g,'[号码]')};
 $('sendOnce').onclick=()=>run('等待本机确认…',async()=>{
   const text=$('message').value;
   if(!text.trim())throw Error('请输入需要发送的文字');
   const secret=$('secret').value;$('secret').value='';
   if(secret&&!c.address.startsWith('https://'))throw Error('HTTP 不能发送密钥');
   $('answer').textContent='';
   const result=await nativeRequest('remote',{text,secret,policy:c.policy,address:c.address,remoteModel:c.remoteModel});
   $('answer').textContent=result;msg('单次请求结束。离开此页面后不保留内容。');
 });
}

// Inverted lists, never an all-pairs comparison. Does not open originals or import records.
function directoryIndex(items){
 const postings=new Map(),rows=new Map(),byId=new Map();
 const stop=new Set(['文件','资料','研究','报告','工作','关于','进行','患者','方法','临床','分析','治疗','试验','结果','设计','大学','教学','课程','版本','附件','the','for','and','with','from','after','this','that','using','study','patients','effects','pdf','docx','pptx','xlsx','doc','ppt','xls','txt']);
 for(const d of items){
   const terms=new Map();
   byId.set(d.id,d);
   const title=cleanText(d.title).replace(/\.[a-z0-9]{1,6}$/i,'');
   const intro=cleanText(d.sample||'');
   for(const [re,label] of vocabulary){
     const source=re.test(title)?'题名':re.test(intro)?'开头':'';
     if(source)terms.set(label,source);
   }
   for(const word of title.toLowerCase().match(/[a-z][a-z0-9-]{2,}|[一-龥]{2,}/g)||[]){
     const pieces=word.length>4&&/^[一-龥]/.test(word)?Array.from({length:word.length-1},(_,i)=>word.slice(i,i+2)):[word];
     for(const piece of pieces.slice(0,40))if(!stop.has(piece)&&!terms.has(piece))terms.set(piece,'题名词');
   }
   if(d.category&&d.category!=='未分类')terms.set('分类 · '+d.category,'分类');
   rows.set(d.id,terms);
   for(const term of terms.keys()){
     if(!postings.has(term))postings.set(term,[]);
     postings.get(term).push(d.id);
   }
 }
 function adjacent(id,pairs,filter){
   const matches=new Map();
   const include=(other,label,score)=>{
     if(other===id||!byId.has(other))return;
     if(!matches.has(other))matches.set(other,{doc:byId.get(other),score:0,why:[]});
     const r=matches.get(other);r.score+=score;r.why.push(label);
   };
   if(filter!=='topic')for(const pair of pairs)if(pair.includes(id))for(const b of pair)include(b,'手工双链',10000);
   if(filter!=='manual')for(const [term,where] of rows.get(id)||[]){
     const ids=postings.get(term);
     if(where==='题名词'&&ids.length>Math.max(18,items.length*.12))continue;
     for(const other of ids){
       const kind=rows.get(other).get(term);
       const score=(where==='分类'?.05:where==='题名词'?1:5)/Math.sqrt(ids.length);
       include(other,term+(where==='分类'?'':'（'+where+' / '+kind+'）'),score);
     }
   }
   return [...matches.values()].sort((a,b)=>b.score-a.score);
 }
 return {postings,rows,byId,adjacent};
}
function libraryGraph(){
 const root=$('work');
 if(mode!=='local'||!list.length){
   root.innerHTML='<section class="card">请先选择「当前知识库」，图谱仅读取已有目录。</section>';return;
 }
 if(!directory)directory=directoryIndex(list);
 const d=directory.byId.get(centerId)||list[0];centerId=d.id;
 const neighbors=directory.adjacent(d.id,config.links,graphFilter);
 const count=Math.max(1,Math.ceil(neighbors.length/6));
 if(pageNo>=count)pageNo=0;
 const slice=neighbors.slice(pageNo*6,pageNo*6+6);
 const options=[d,...list.slice(0,120).filter(x=>x!==d)].map(v=>'<option value="'+list.indexOf(v)+'" '+(v.id===centerId?'selected':'')+'>'+esc(v.title)+'</option>').join('');
 const bigTopics=[...directory.postings].filter(([k,v])=>v.length>1&&!k.startsWith('分类')&&vocabulary.some(pair=>pair[1]===k)).sort((a,b)=>b[1].length-a[1].length).slice(0,10);
 const view=[d,...slice.map(v=>v.doc)];
 const links=slice.map((row,i)=>({i:0,j:i+1,why:row.why.slice(0,1).map(label=>({type:label==='手工双链'?'related':'topic',label:clip(label.split('（')[0],10)}))}));
 root.innerHTML=`<section class="card"><div class="row split"><h2>全库知识图谱</h2><span class="tag">${esc(config.name)} · ${list.length.toLocaleString()} 份</span></div>
 <small>紫色为手工双链，虚线为题名、开头约 240 字或分类的匹配线索。点击节点换中心，点连线看依据。全库参与检索，分屏绘制。</small>
 <div id="topics" class="backs">${bigTopics.map(([k,v],i)=>'<button class="tiny" data-topic="'+i+'">'+esc(k)+' · '+v.length+'</button>').join('')}</div>
 <div class="row"><input type="search" class="grow" placeholder="查找中心文档" id="centerSearch"><select class="grow" aria-label="中心文档" id="centerPick">${options}</select>
 <select id="graphKind" style="width:auto"><option value="all">全部关联</option><option value="manual">手工双链</option><option value="topic">自动匹配</option></select></div>
 <div id="webgraph">${graphSVG(view,links,0).replace('文献关系网　 /　','本页　 /　').replace('虚线为共同主题　 ·　 橙色为参考文献 DOI　 ·　 紫色为已建关联　 ·　 双向浏览不代表互引','本页编号仅用于浏览　·　点击外圈切换文档')}</div>
 <div class="row split"><b>${esc(d.title)}</b><button id="openGraph">打开中心文档</button></div>
 <div class="row"><span class="grow">${neighbors.length} 个邻居　·　${pageNo+1} / ${count}</span><button id="before">上一页</button><button id="after">下一页</button></div>
 <div id="whyList">${slice.map((r,i)=>'<div class="extra" id="why'+i+'"><button class="tiny" data-near="'+i+'">'+refNo(i+1)+' · '+esc(r.doc.title)+'</button> <button class="tiny" data-open="'+i+'">精读</button> <button class="tiny" data-link="'+i+'">'+(related(d,r.doc)?'解除双链':'建立双链')+'</button><p>'+esc(r.why.join('、'))+'</p></div>').join('')}</div>
 <h3>手工关联其他文档</h3><div class="row"><input id="otherSearch" class="grow" type="search" placeholder="查找要关联的文档"><select aria-label="双链目标" class="grow" id="other"></select><button id="connect">建立双链</button></div>
 <small>手工链接仅保存在本机本库。移出库或不可用的资料不会出现在图中。</small></section>`;
 function changeCenter(v){if(!v)return;centerId=v.id;pageNo=0;libraryGraph();root.scrollTop=0}
 function fill(q,el,items){
   el.replaceChildren();
   for(const item of items)if(item.title.toLowerCase().includes(q.toLowerCase())){
     el.add(new Option(item.title,item.id));if(el.length===120)break;
   }
 }
 $('centerPick').onchange=()=>changeCenter(list[+$('centerPick').value]);
 $('centerSearch').oninput=e=>{
   const q=e.target.value.toLowerCase();const el=$('centerPick');
   el.replaceChildren(new Option('请选择匹配文档',''));
   for(let i=0;i<list.length&&el.length<121;i++)if(list[i].title.toLowerCase().includes(q))el.add(new Option(list[i].title,i));
   el.onchange=()=>{if(el.value!=='')changeCenter(list[+el.value])};
 };
 root.querySelectorAll('[data-topic]').forEach(b=>b.onclick=()=>{
   const ids=bigTopics[+b.dataset.topic][1],el=$('centerPick');
   el.replaceChildren(new Option('选择主题中的文档 · '+ids.length+' 份',''),...ids.map(id=>new Option(directory.byId.get(id).title,id)));
   el.onchange=()=>changeCenter(directory.byId.get(el.value));el.focus();
 });
 $('graphKind').value=graphFilter;$('graphKind').onchange=e=>{graphFilter=e.target.value;pageNo=0;libraryGraph()};
 $('before').disabled=!pageNo;$('after').disabled=pageNo+1>=count;
 for(const [key,step] of [['before',-1],['after',1]])$(key).onclick=()=>{pageNo+=step;libraryGraph();root.scrollTop=0};
 const openDoc=row=>run('正在打开已保存的段落…',async()=>{active=await read(row);centerId=row.id;tab='read';render();msg('从全库图谱打开，未重新导入。')});
 $('openGraph').onclick=()=>openDoc(d);
 const toggle=row=>run('正在保存…',async()=>{if(row&&row!==d){await persistPair(d,row);libraryGraph()}});
 const refreshOther=()=>{
   fill($('otherSearch').value,$('other'),list.filter(v=>v!==d));$('other').onchange();
 };
 $('other').onchange=()=>{const v=directory.byId.get($('other').value);$('connect').disabled=!v;$('connect').textContent=v&&related(d,v)?'解除双链':'建立双链'};
 $('otherSearch').oninput=refreshOther;refreshOther();
 $('connect').onclick=()=>toggle(directory.byId.get($('other').value));
 root.querySelectorAll('[data-near]').forEach(b=>b.onclick=()=>changeCenter(slice[+b.dataset.near].doc));
 root.querySelectorAll('[data-open]').forEach(b=>b.onclick=()=>openDoc(slice[+b.dataset.open].doc));
 root.querySelectorAll('[data-link]').forEach(b=>b.onclick=()=>toggle(slice[+b.dataset.link].doc));
 root.querySelectorAll('[data-node],[data-edge]').forEach(el=>{
   el.onclick=()=>{
     if(el.hasAttribute('data-node'))return +el.dataset.node?changeCenter(view[+el.dataset.node]):openDoc(d);
     const row=$('why'+el.dataset.edge);
     row.scrollIntoView({block:'center'});row.querySelector('button').focus();
   };
   el.onkeydown=e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();el.onclick()}};
 });
}
