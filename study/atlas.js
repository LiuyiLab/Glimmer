// Original Glimmer vector artwork. All anatomy is schematic. Local paths only.
// Each symbol occupies a 200 × 180 artboard. No text or user data in geometry.
const atlas={};
function glyph(id,zh,en,pattern,draw){atlas[id]={zh,en,pattern,draw}}
function illustration(id,x,y,width,color){
 const p=(d,fill='none',stroke='none',w=1,extra='')=>'<path d="'+d+'" fill="'+fill+'" stroke="'+stroke+'" stroke-width="'+w+'" '+extra+'/>';
 const c=(x,y,r,f,s='none',w=1)=>'<circle cx="'+x+'" cy="'+y+'" r="'+r+'" fill="'+f+'" stroke="'+s+'" stroke-width="'+w+'"/>';
 const each=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join('');
 const draw=atlas[id]?.draw;
 return draw?'<g transform="translate('+x+' '+y+') scale('+(width/200)+')" stroke-linejoin="round" stroke-linecap="round">'+draw(p,c,each,color)+'</g>':'';
}
glyph('brain','大脑','Brain',/大脑|皮层|\b(?:cortical|cortex|cerebral)\b|\bbrain(?![- ]derived)\b/i,(p,c,e,t)=>
 p('M104 93Q97 123 116 140L123 169H141L131 126 142 97Z','#e9af8c','#925963',2)+
 p('M130 97C188 78 204 132 163 143Q122 158 116 116Z','#cf7d7b','#995568',2)+
 e(6,i=>p('M'+(127+i*1.2)+' '+(114+4*i)+'q26 1 47 -12','none','#f6bba3',2))+
 p('M20 111C5 98 11 73 22 67Q21 49 41 43Q46 24 66 27Q82 9 103 21Q120 12 135 26Q153 22 162 40C181 42 178 58 183 63C204 79 189 108 168 110L123 112Q110 137 83 129Q67 132 65 110Q42 127 20 111Z','#f6b39a','#9a5262',2.4)+
 p('M22 110Q44 111 62 95Q80 82 101 94C127 108 131 87 161 92L187 87Q184 110 164 108L123 111Q102 140 70 123L64 108Q42 125 22 110','#de8884')+
 p('M23 70Q45 72 40 90T58 100M42 45Q64 50 64 66T83 74M69 28Q63 43 87 46T96 85M107 22Q97 42 114 59T108 79M139 28Q111 41 133 66Q142 76 157 62M161 42Q154 53 166 71T171 93M63 107Q83 78 112 90T151 81M78 114Q95 113 111 101M23 91Q27 102 37 97M49 75Q55 63 53 58','none','#ac5869',3.4)+
 p('M24 61Q31 48 46 52M50 39Q54 32 68 35M81 28Q90 20 99 27M140 34Q150 34 153 41M117 112Q105 125 88 123','none','#ffe3c8',5));
glyph('cord','脊髓横断面','Spinal cord',/脊髓|spinal cord/i,(p,c,e,t)=>
 e(2,i=>'<g transform="'+(i?'translate(200 0) scale(-1 1)':'')+'">'+p('M76 52C40 48 50 20 10 26M62 63Q38 31 13 33M54 110Q29 122 12 153M64 116Q38 126 20 157','none','#ba8647',5)+p('M76 52C40 48 50 20 10 26M54 110Q29 122 12 153','none','#f8d590',2.6)+'</g>')+
 p('M100 26C68 11 24 44 27 93C27 139 65 163 94 149L100 113L107 149C145 164 177 129 173 84C169 42 134 13 100 26Z','#ffe8c6','#b78562',3)+
 p('M100 29V78M56 54Q26 99 57 127M146 51Q177 98 141 132','none','#e0b98c',3)+
 e(2,i=>'<g transform="'+(i?'translate(200 0) scale(-1 1)':'')+'">'+p('M101 85Q82 83 63 47Q56 43 59 59L74 91C84 105 48 108 59 127Q67 141 83 119L95 99L101 98Z','#cf7c78','#984d57',1.5)+p('M64 59L82 86M67 123Q85 99 92 96','none','#edaba0',3)+'</g>')+c(100,92,5,'white','#9a5061',2));
glyph('neuron','神经元','Neuron',/神经元|\bneurons?\b|neuronal/i,(p,c,e,t)=>
 p('M72 88Q104 99 124 111T170 122M167 122Q171 104 192 102M161 122Q180 127 185 147M173 129L195 132','none','#265674',4)+
 e(4,i=>p('M'+(90+i*18)+' '+(97+i*7)+'l11 5','none','#77babf',10))+
 e(7,i=>'<g transform="translate(61 87) rotate('+(51+i*43)+')">'+p('M0 0Q16 -9 30 0T65 -8M22 -3L38 -19 42 -29M38 -19L54 -18M44 2L54 17 64 23M54 17L59 11M59 -3L65 -19','none','#25758a',2.5)+p('M2 -9L34 2 4 7Z',t)+'</g>')+
 c(61,87,23,t)+c(59,86,12,'#c9eaf0','#245677',2)+c(57,83,5,'#45709d')+c(192,102,4,'#35809c')+c(185,147,4,'#35809c')+c(194,132,4,'#35809c'));
glyph('synapse','突触','Synapse',/突触|synap/i,(p,c,e,t)=>
 p('M79 9C85 43 38 44 37 79C36 110 164 112 163 79C160 44 119 43 121 9','#a6dfdc',t,3)+
 e(5,i=>c(56+i*22,76-(i%2)*19,10,'#f0f9fa',t,1.6)+e(3,j=>c(51+i*22+5*j,76-(i%2)*19-4*(j%2),2.6,'#d78154')))+
 e(12,i=>c(51+i*9,104+12*Math.sin(i*11),3,'#e0995c'))+
 p('M13 128Q100 108 187 128L168 158Q100 141 32 158Z','#f8cdac','#be7361',2)+
 e(5,i=>p('M'+(52+i*24)+' 115v18h8v-18','none','#76558f',5)));
glyph('muscle','骨骼肌','Skeletal muscle',/肌肉|肌力|\bmuscl|strength training/i,(p,c,e,t)=>
 p('M10 127L32 155Q65 130 98 123L154 72 194 49 179 21Q157 45 103 49L49 110Z','#fbe5ce','#bc927b',2)+
 p('M33 130C37 81 87 39 174 43C159 108 117 139 33 130Z','#d76d68','#a14052',2)+
 e(9,i=>p('M'+(35+i*2)+' '+(129-i*3)+'Q'+(118-i*8)+' '+(127-i*6)+' '+(171-i*2)+' '+(45+i*2),'none',i%2?'#ab4857':'#f7ac88',3))+
 p('M62 84Q88 58 136 50M107 121Q136 110 154 84','none','#ffcfac',3));
glyph('ankle','踝关节','Ankle joint',/踝|ankle|dorsiflexion/i,(p,c,e,t)=>
 p('M58 12L51 79C47 96 21 123 38 142Q60 153 93 147L169 151C196 149 192 130 172 127Q119 117 91 81L98 13','#f8dfcc','#ca9482',2)+
 p('M66 14L64 79Q56 100 64 101H89L82 79 90 14M64 106L88 104 105 116 96 127 65 122Z M62 119L87 133 81 141H46Q37 129 62 119Z M100 121L115 122 119 136 102 139 89 133Z','#fff6db','#a58062',2)+
 e(3,i=>p('M121 '+(125+6*i)+'l41 8 15 -1','none','#b68d69',3))+
 p('M115 38Q154 56 146 99M137 87L145 101L157 90','none',t,4)+c(78,102,20,'none',t,2));
glyph('walk','步行','Walking',/步行|行走|步态|\bwalk|\bgait|\bambulat/i,(p,c,e,t)=>
 c(110,26,14,'#d68b6a')+p('M103 53L78 68 54 62M94 94L125 120 132 158 148 158','none','#83babc',14)+
 p('M92 94L79 125 48 151 58 161','none','#184765',15)+
 p('M103 54L91 94','none',t,31)+p('M105 53L128 76 156 67','none','#22637d',11)+
 c(91,94,6,'#eff9f9')+c(79,125,5,'#eff9f9')+p('M21 169H175','none','#aacbcd',2));
glyph('coil','经颅磁刺激','TMS coil',/经颅磁刺激|\brTMS\b|transcranial magnetic/i,(p,c,e,t)=>
 p('M65 163L59 142Q21 89 76 66C114 50 145 69 144 101L158 121L143 125 141 143Q132 150 115 144L117 166','#f8dfcd','#ba866f',2)+
 p('M66 123C22 89 101 37 134 89Q142 110 114 108L99 122Z','#dc8a83','#af5760',2)+
 e(3,i=>p('M'+(59+11*i)+' '+(59-i*3)+'q22 46 51 0','none','#de9047',2.4))+
 '<g transform="rotate(-12 90 36)">'+p('M113 32H181','none','#234965',14)+e(2,i=>e(3,j=>'<ellipse cx="'+(62+59*i)+'" cy="37" rx="'+(29-j*6)+'" ry="'+(17-j*4)+'" fill="none" stroke="'+t+'" stroke-width="3.5"/>'))+'</g>');
glyph('membrane','细胞膜','Cell membrane',/细胞膜|cell membrane/i,(p,c,e,t)=>
 e(16,i=>e(2,j=>'<g transform="translate('+(11+i*12)+' '+(67+j*43+6*Math.sin(i*.5))+') scale(1 '+(j?-1:1)+')">'+p('M-2 0v18M2 0v18','none','#8db9c4',1.8)+c(0,0,5,'#4b97a2')+'</g>'))+
 p('M84 132V60L65 35M110 132V60L128 35','none','#795e96',16)+c(97,29,12,'#de8b5c'));
glyph('factor','分子','Molecule',/\b(?:BDNF|NGF|VEGF|IL-6|TNF-α|protein|cytokine)\b|蛋白|因子/i,(p,c,e,t)=>
 p('M53 70L91 91 122 51 158 89 112 128 91 91 54 123M53 70L122 51M91 91H157','none','#7494aa',7)+
 [[53,70,20],[91,91,22],[122,51,18],[158,89,16],[112,128,15],[54,123,14]].map(([x,y,r],i)=>c(x,y,r,i%2?t:'#9071a9')+c(x-r*.3,y-r*.3,r*.28,'#ffffff80')).join(''));
glyph('cell','细胞','Cell',/细胞|\bcells?\b/i,(p,c,e,t)=>c(100,90,72,'#ccecea',t,3)+c(100,90,65,'none',t)+c(87,80,32,'#af9bcc','#614c8d',3)+c(95,72,12,'#68508b')+e(3,i=>'<g transform="rotate('+(i*73+12)+' 100 90)">'+p('M123 55q23 8 4 25q-22 -8 -4 -25Z','#edac84','#b35c55',2)+'</g>'));
glyph('dna','核酸','DNA',/\bDNA\b|脱氧核糖核酸/i,(p,c,e,t)=>e(18,i=>p('M'+(100-40*Math.sin(i*.39))+' '+(14+i*9)+'h'+(80*Math.sin(i*.39)),'none','#bb97af',4))+e(2,i=>p('M100 14q'+(i?80:-80)+' 38 0 76t0 76','none',i?t:'#775997',9)));
glyph('scale','评估量表','Assessment',/评估|量表|assessment|rating scale|\bNRS\b/i,(p,c,e,t)=>p('M49 27H151V162H49Z','#f4faf9',t,4)+p('M80 16H120V38H80Z',t)+e(3,i=>p('M67 '+(63+i*34)+'l5 6 12 -13M94 '+(63+i*34)+'h39','none',t,4)));
