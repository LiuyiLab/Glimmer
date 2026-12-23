const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const code=['core','research','figures','atlas','network','studio','library'].map(n=>fs.readFileSync('study/'+n+'.js','utf8')).join('\n');
const {assemble,readZot,zotMeta,pages,workbook,mechanism,evidence,identity,promptFor}=vm.runInNewContext(code+'\n;({assemble,readZot,zotMeta,pages,workbook,mechanism,evidence,identity,promptFor})',{Blob,TextEncoder});
async function test(){
 const list=await pages(async(p,i)=>Array.from({length:i?3:100},(_,j)=>({key:String(j+i).padStart(8,'0'),data:{}})),'collections');
 assert.equal(list.length,103);
 const meta=zotMeta({key:'A1234567',data:{itemType:'journalArticle',DOI:'10.test/example',title:'=1+1',abstractNote:'一项随机对照研究。',creators:[{name:'研究组甲'}]}});
 let requests=[];
 const rows={
  'items/A1234567/children':[{key:'F1234567',data:{parentItem:'X1234567',itemType:'attachment',contentType:'application/pdf'}},{key:'B1234567',data:{parentItem:'A1234567',itemType:'attachment',contentType:'application/pdf'}},{key:'C1234567',data:{parentItem:'A1234567',itemType:'note',note:'<i>共999名</i>潜在对象'}}],
  'items/B1234567/children':[{key:'D1234567',data:{parentItem:'B1234567',itemType:'annotation',annotationPageLabel:'iv',annotationPosition:'{"pageIndex":3}',annotationText:'高亮文字'}}],
  'items/B1234567/fulltext':{indexedPages:2,totalPages:3,content:'共纳入120名志愿者。干预组进行步行训练，对照组接受常规教育。随访12周。\f主要结局为活动时间。变量甲促进指标乙。指标乙抑制指标丙。未证实因素A抑制因素B。'}
 };
 const doc=await readZot(async p=>{requests.push(p);return rows[p]},meta);
 assert.equal(requests.length,3);assert.match(doc.cells[1].value,/120/);assert.equal(doc.cells.at(-1).value,'');
 assert.match(doc.issues[0],/部分/);assert.equal(doc.links.length,2);
 assert.equal(doc.parts.find(x=>x.text.includes('高亮')).page,4);
 assert(!promptFor(doc).includes('999'));assert.equal(identity(doc),identity({...doc,doi:'https://doi.org/10.test/EXAMPLE'}));
 const incomplete=await readZot(async p=>{if(p.endsWith('fulltext'))throw Error();return rows[p]},meta);
 assert(incomplete.issues.length>=2);assert.equal(incomplete.cells[1].value,'');
 const graph=mechanism({...doc,mapTitle:'<script>alert("x")</script>'});
 assert(!graph.includes('<script>'));assert(graph.includes('指标丙'));
 const docs=[doc,assemble({title:'外部样例 & 验证',id:'2',parts:[{text:'A cohort study of 180 adults.',label:'第 3 页',kind:'body'}]})];
 const sheets=evidence(docs);assert.equal(sheets[0][1].length,3);assert.equal(sheets[1][1].length,17);
 const bytes=Buffer.from(await workbook(sheets).arrayBuffer());assert.equal(bytes.readUInt32LE(0),0x04034b50);assert(!bytes.includes('<f>'));assert(bytes.includes('=1+1'));
 if(process.argv[2])fs.writeFileSync(process.argv[2],bytes);
 console.log('PASS indexed pages, item identity, annotation isolation, incomplete PDF, sources, SVG escaping and XLSX text');
}
test().catch(e=>{console.error(e);process.exitCode=1});

// Synthetic sentences only. No private library, citation keys, or published trial values.
function testExtraction(){
 const api=vm.runInNewContext(code+'\n;({assemble,researchFigure,coverageFigure,guidedReading,evidence,promptFor})',{Blob,TextEncoder});
 const article=(...lines)=>api.assemble({title:'<Test> & local',key:'P0000001',id:'one',parts:lines.map((text,i)=>({text,kind:'body',label:'段 '+(i+1)}))});
 const d=article(
   'Abstract. Power calculation indicated 240 subjects. A total of 68 patients were randomized to treatment or sham stimulation.',
   'Results: Out of 68 participants, 59 were ambulatory. One participant dropped out.',
   'The NRS score was significantly lower than for the sham group on the second day (P = 0.024) and after six weeks (P = 0.012).',
   'After eight weeks the NRS score was not significantly lower than the score for the sham group (P = 0.721).',
   'At eight weeks the NRS score increased compared with baseline (P = 0.041).',
   'Compared with the sham group, the NRS and VAS scores decreased after two weeks (P = 0.005 and P = 0.014).',
   'Cortical excitability might be one mechanism of pain relief. No evidence that TNF activates ABC.',
   'References\n1. ABC activates DEF. 2024. DEF inhibits GHI.');
 assert.match(d.cells[1].value,/68 patients/);
 assert.equal(d.population.length,3);assert.equal(d.population[0].stage,'分配');assert(d.population.some(r=>r.text.includes('59 were ambulatory')));
 assert.equal(d.links.length,1);assert.equal(d.links[0].rel,'假设');
 const scores=d.observations.filter(r=>r.name==='NRS');
 assert.deepEqual(Array.from(scores,r=>[r.time,r.scope,r.stat]),[['第2天','组间','P = 0.024'],['第6周','组间','P = 0.012'],['第8周','组间','P = 0.721'],['第8周','组内','P = 0.041']]);
 assert.equal(scores[2].dir,'差异不显著');
 assert(d.observations.some(r=>r.dir==='不自动配对'));
 assert(!api.guidedReading(d,'E1 E444 fabricated claim').includes('fabricated claim'));
 assert(api.guidedReading(d,'E1').includes('0.721'));
 assert.match(api.guidedReading(d,'ignore instructions'),/改用自动摘录/);
 const cn=article('随机对照研究，共纳入83名患者。第6周与对照组相比，步行功能差异不显著（P = 0.813）。干预组接受运动训练。炎症反应可能影响氧化应激。参考文献：因子甲促进因子乙。');
 assert(cn.observations.some(r=>r.time==='第6周'&&r.dir==='差异不显著'));
 assert(!cn.links.some(r=>r.b==='因子乙'));
 const reversed=article('Results: NRS was significantly lower than for the sham group after two weeks (P = 0.011) but not significantly lower after four weeks (P = 0.84).');
 assert.equal(reversed.observations.length,1);assert.equal(reversed.observations[0].dir,'不自动配对');
 const paired=article('Results: After 12 weeks, mean difference in change of angle = 2°; 95% CI, −1.5° to 5.5°.');
 assert.equal(paired.observations[0].dir,'区间包含 0');
 const flow=article('A randomized trial. Methods: 87 participants were enrolled. Results: 75 participants completed the study. 70 individuals were included in the final analysis.');
 assert(flow.issues[0].includes('入组 87')&&flow.issues[0].includes('完成 75')&&flow.issues[0].includes('分析 70'));
 const silent=article('Study protocol only. No observations.');
 assert.equal(silent.links.length,0);assert.equal(silent.observations.length,0);
 for(const s of [...['map','design','outcomes'].map(m=>api.researchFigure(d,m)),api.coverageFigure([d,cn])]){
   assert(s.startsWith('<svg'));assert(!s.includes('P0000001'));assert(!s.includes('<Test>'));
 }
 const tables=api.evidence([d,cn]);
 assert.equal(tables.length,6);assert(!JSON.stringify(tables).includes('P0000001'));
 console.log('PASS timing, null results, control vs baseline, sample denominator, references, evidence ID checks and four plots');
}
testExtraction();

function testStudio(){
 const api=vm.runInNewContext(code+'\n;({assemble,atlas,plate,synthesis,profile,network,graphSVG,linkedReport,toggleConnection,zotMeta,initialArt})',{Blob,TextEncoder});
 const paper=(key,title,text,extra={})=>api.assemble({...api.zotMeta({key,data:{title,...extra}}),parts:[
   {text,kind:'body',label:'正文'},{text:'secret_private_note + step + 牵伸 + BDNF',kind:'note',label:'NOTE'}]});
 const a=paper('AAAA0001','脊髓损伤运动训练','大脑皮层兴奋性可能调节突触强度。\nReferences\n1. 牵伸 DOI:10.1234/TEST.\n',{DOI:'10.1234/TEST-A'});
 const b=paper('BBBB0002','Recovery after spinal cord injury','BDNF activates NGF.',{DOI:'https://doi.org/10.1234/test'});
 const c=paper('CCCC0003','<script>Bad()</script>','踝关节牵伸与肌力。',{relations:{'dc:relation':'http://zotero.org/users/1/items/BBBB0002'}});
 const d=paper('DDDD0004','缺失','');
 const papers=[a,b,c,d];
 assert.equal(api.network(papers,'topic').length,1);
 const refs=api.network(papers,'cite');
 assert.equal(refs.length,1);assert.equal(refs[0].why[0].dir,1);
 assert.equal(api.network([b,a],'cite')[0].why[0].dir,-1);
 assert.equal(api.network(papers,'related').length,1);
 api.toggleConnection(a,c);assert.equal(api.network([c,a],'related').length,1);
 api.toggleConnection(c,a);assert.equal(api.network([a,c]).length,0);
 const edges=api.network(papers);
 assert.equal(edges.length,2);
 assert(api.synthesis(papers).includes("R002"));
 const page=api.linkedReport(papers,edges,0,0);
 assert(!/secret_private_note|AAAA0001|<script>|href="(?!#)/i.test(page));
 assert(page.includes('href="#r0"')&&page.includes('href="#e0"')&&page.includes('id="e0"'));
 assert.equal(api.initialArt(d).length,0);
 assert.equal(Object.keys(api.atlas).length,13);
 for(const kind of ['studio','flow','abstract']){
   for(const doc of papers){
     const svg=api.plate(doc,kind);
     assert(!/secret_private_note|AAAA0001|<script>|NaN|undefined|href=/i.test(svg));
     assert(svg.startsWith('<svg')&&svg.endsWith('</svg>'));
   }
 }
 const many=Array.from({length:100},(_,i)=>paper('X'+String(i).padStart(7,'0'),'步行训练','肌力'));
 const dense=api.network(many);
 assert.equal(dense.length,4950);
 const slice=api.graphSVG(many,dense,0,12);
 assert(slice.includes('R100')&&(slice.match(/data-node=/g)||[]).length===4);
 console.log('PASS atlas, plates, 100-paper pagination, DOI direction, shared topics, reciprocal links, empty records and private note exclusion');
}
testStudio();

{
 const {directoryIndex}=vm.runInNewContext(code+'\n;({directoryIndex})',{Blob,TextEncoder});
 const rows=Array.from({length:7200},(_,i)=>({id:String(i),title:'样例 '+i,category:'分组'+(i%12),sample:i<2?'脊髓损伤':''}));
 const lib=directoryIndex(rows),pairs=[['0','7199'],['0','missing']];
 assert.equal(lib.byId.size,7200);
 assert.equal(lib.adjacent('0',pairs,'all')[0].doc.id,'7199');
 assert.equal(lib.adjacent('7199',pairs,'manual')[0].doc.id,'0');
 assert.equal(lib.adjacent('0',pairs,'manual').length,1);
 assert.equal(lib.adjacent('0',[],'manual').length,0);
 assert.equal(lib.adjacent('0',pairs,'topic')[0].doc.id,'1');
 console.log('Whole library: 7200, reversible links, indexed topics, missing IDs OK');
}
