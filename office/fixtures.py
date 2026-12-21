"""Private-data-free Office fixtures generated during tests only."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import sys

root = Path(sys.argv[1])
root.mkdir(parents=True, exist_ok=True)
office = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
package = "http://schemas.openxmlformats.org/package/2006/relationships"
sheet = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
pres = "http://schemas.openxmlformats.org/presentationml/2006/main"
draw = "http://schemas.openxmlformats.org/drawingml/2006/main"

def rels(*entries):
    return f'<Relationships xmlns="{package}">' + ''.join(
        f'<Relationship Id="rId{i+1}" Type="{office}/{kind}" Target="{target}"/>'
        for i, (kind, target) in enumerate(entries)) + '</Relationships>'

def base(z, main, types):
    z.writestr('_rels/.rels', rels(('officeDocument', main)))
    z.writestr('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>' +
               ''.join(f'<Override PartName="/{path}" ContentType="application/vnd.openxmlformats-officedocument.{kind}+xml"/>' for path,kind in types.items()) + '</Types>')

with ZipFile(root/'schedule.xlsx','w',ZIP_DEFLATED) as z:
    base(z,'xl/workbook.xml',{'xl/workbook.xml':'spreadsheetml.sheet.main','xl/worksheets/sheet1.xml':'spreadsheetml.worksheet'})
    z.writestr('xl/workbook.xml',f'<workbook xmlns="{sheet}" xmlns:r="{office}"><sheets><sheet name="星云课表" sheetId="1" r:id="rId1"/></sheets></workbook>')
    z.writestr('xl/_rels/workbook.xml.rels',rels(('worksheet','worksheets/sheet1.xml')))
    z.writestr('xl/worksheets/sheet1.xml',f'<worksheet xmlns="{sheet}"><sheetData><row r="3"><c r="B3" t="inlineStr"><is><t>STAR87</t></is></c><c r="D3"><v>42</v></c></row></sheetData></worksheet>')
with ZipFile(root/'talk.pptx','w',ZIP_DEFLATED) as z:
    base(z,'ppt/presentation.xml',{'ppt/presentation.xml':'presentationml.presentation.main',**{f'ppt/slides/slide{i}.xml':'presentationml.slide' for i in [1,2]}})
    z.writestr('ppt/presentation.xml',f'<p:presentation xmlns:p="{pres}" xmlns:r="{office}"><p:sldIdLst><p:sldId id="256" r:id="rId2"/><p:sldId id="257" r:id="rId1"/></p:sldIdLst></p:presentation>')
    z.writestr('ppt/_rels/presentation.xml.rels',rels(('slide','slides/slide1.xml'),('slide','slides/slide2.xml')))
    for i,text in enumerate(['TAIL42','ORBIT78'],1):
        z.writestr(f'ppt/slides/slide{i}.xml',f'<p:sld xmlns:p="{pres}" xmlns:a="{draw}"><p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>{text}</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>')
