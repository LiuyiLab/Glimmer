const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const code=fs.readFileSync('study/core.js','utf8');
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
