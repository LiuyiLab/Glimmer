from pathlib import Path
import sys
base=Path(__file__).parent
def render():
    html=(base/'study.html').read_text(encoding='utf8')
    for stem in ['core','research','figures','atlas','network','studio','workspace','library','app']:
        text=(base/(stem+'.js')).read_text(encoding='utf8')
        assert '</script' not in text.lower()
        html=html.replace('/*'+stem.upper()+'*/',text)
    return html
if __name__=='__main__':
    Path(sys.argv[1]).write_text(render(),encoding='utf8')
