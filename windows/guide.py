"""Build the offline manual from the reviewed public guide."""
from pathlib import Path
from html import escape
import base64, re
source = Path('docs/guide.md').read_text(encoding='utf-8')
html = ['''<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Muse Glimmer · Windows 使用指南</title>
<style>
html{scroll-padding-top:24px}nav{display:flex;flex-wrap:wrap;gap:8px 18px}nav a{text-decoration:none}body{overflow-wrap:anywhere;font:16px/1.9 "Microsoft YaHei UI",sans-serif;background:#f4f7fc;color:#24324c;margin:auto;max-width:900px;padding:36px 6% 84px}
header{letter-spacing:2px;color:#4458c8;font-size:13px;font-weight:bold}h1,h2{line-height:1.45;color:#192540}
h2{margin-top:48px;padding-top:25px;border-top:1px solid #dbe2f0;font-size:22px}
img{width:100%;display:block;border-radius:13px;box-shadow:0 8px 22px #1d346313;margin:18px 0}
a{color:#394fcc}b{color:#1d388b}
</style><header>WINDOWS  /  2.0.0　 ·　 离线图文指南</header>''']
section=0
for line in source.splitlines():
    if not line:continue
    match=re.fullmatch(r'!\[(.*?)\]\(([\w-]+\.png)\)',line)
    if match:
        data=base64.b64encode((Path('docs')/match[2]).read_bytes()).decode()
        html.append(f'<img src="data:image/png;base64,{data}" alt="{escape(match[1])}">')
        continue
    tag='h1' if line.startswith('# ') else 'h2' if line.startswith('## ') else 'p'
    text=re.sub(r'\*\*([^*]+)\*\*',r'<b>\1</b>',escape(line.lstrip('# ')))
    text=re.sub(r'\[([^\]]+)\]\((https://[^)]+)\)',r'<a href="\2">\1</a>',text)
    if tag=='h2':section+=1
    anchor=f' id="step{section}"' if tag=='h2' else ''
    html.append(f'<{tag}{anchor}>{text}</{tag}>')
    if tag=='h1':
        links=['安装应用','模型与环境','首次对话','个人知识库','导入与移除','智能混合检索','常见问题']
        html.append('<nav>'+''.join(f'<a href="#step{i}">{name}</a>' for i,name in enumerate(links,1))+'</nav>')
assert section==len(links)
html.append('<footer><a href="https://github.com/LiuyiLab/Muse-Glimmer">项目首页 ↗</a></footer>')
assert sum(v.startswith('<img') for v in html)==7
Path('out/package').mkdir(parents=True,exist_ok=True)
Path('out/package/Guide.html').write_text('\n'.join(html)+'\n</html>',encoding='utf-8')
