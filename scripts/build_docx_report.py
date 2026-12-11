"""Build the project's Word report from Markdown using standard-library OOXML.

The renderer preserves native Word headings, tables, page fields and bullet lists.
PNG diagrams are embedded. It validates ZIP/XML, but does not claim Word rendering.
"""
from pathlib import Path
import argparse
import json
import re
import struct
import zipfile
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--source',default='docs/bao_cao_du_an.md')
parser.add_argument('--output',default='bao_cao.docx')
args=parser.parse_args()
source=(ROOT/args.source).resolve()
output=(ROOT/args.output).resolve()
if not source.is_relative_to(ROOT.resolve()) or not output.is_relative_to(ROOT.resolve()):
    raise SystemExit('Report paths must stay inside the project')
W='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
R='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
WP='http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing'
A='http://schemas.openxmlformats.org/drawingml/2006/main'
PIC='http://schemas.openxmlformats.org/drawingml/2006/picture'
PKG='http://schemas.openxmlformats.org/package/2006/relationships'
for prefix,uri in [('w',W),('r',R),('wp',WP),('a',A),('pic',PIC)]:
    ET.register_namespace(prefix,uri)
def node(tag, attrs=None, text=None):
    prefix, name = tag.split(":")
    uri = {"w": W, "r": R, "wp": WP, "a": A, "pic": PIC}[prefix]
    element = ET.Element("{" + uri + "}" + name)
    for key, value in (attrs or {}).items():
        if ":" in key:
            pre, local = key.split(":")
            key = "{" + {"w": W, "r": R}[pre] + "}" + local
        element.set(key, str(value))
    if text is not None:
        element.text = text
    return element


def add(parent, tag, attrs=None, text=None):
    element = node(tag, attrs, text)
    parent.append(element)
    return element


document = node("w:document")
body = add(document, "w:body")
markdown = []
images = []


def paragraph(text="", style="Normal", parent=body, bold=False):
    p = add(parent, "w:p")
    props = add(p, "w:pPr")
    add(props, "w:pStyle", {"w:val": style})
    for index, line in enumerate(str(text).split("\n")):
        run = add(p, "w:r")
        if bold:
            add(add(run, "w:rPr"), "w:b")
        if index:
            add(run, "w:br")
        t = add(run, "w:t", text=line)
        t.set("{http://www.w3.org/XML/1998/namespace}space", "preserve")
    if parent is body:
        markdown.append(text + "\n")
    return p


def heading(text, level=1):
    paragraph(text, "Heading" + str(level))
    markdown[-1] = "#" * level + " " + text + "\n"


def bullet(text):
    paragraph("• " + text)


def code(text):
    paragraph(text, "Code")
    markdown[-1] = "```text\n" + text + "\n```\n"


def pagebreak():
    add(add(add(body, "w:p"), "w:r"), "w:br", {"w:type": "page"})


def table(headers, rows, weights=None):
    weights = weights or [1] * len(headers)
    widths = [int(9638 * weight / sum(weights)) for weight in weights]
    tbl = add(body, "w:tbl")
    props = add(tbl, "w:tblPr")
    add(props, "w:tblW", {"w:w": "9638", "w:type": "dxa"})
    add(props, "w:tblLayout", {"w:type": "fixed"})
    borders = add(props, "w:tblBorders")
    for side in ("top", "left", "bottom", "right", "insideH", "insideV"):
        add(borders, "w:" + side, {"w:val": "single", "w:sz": "4", "w:color": "CBD5E1"})
    margins = add(props, "w:tblCellMar")
    for side in ("top", "left", "bottom", "right"):
        add(margins, "w:" + side, {"w:w": "85", "w:type": "dxa"})
    grid = add(tbl, "w:tblGrid")
    for width in widths:
        add(grid, "w:gridCol", {"w:w": width})
    for index, values in enumerate([headers] + list(rows)):
        tr = add(tbl, "w:tr")
        trprops = add(tr, "w:trPr")
        add(trprops, "w:cantSplit")
        if index == 0:
            add(trprops, "w:tblHeader")
        for column, value in enumerate(values):
            tc = add(tr, "w:tc")
            tcprops = add(tc, "w:tcPr")
            add(tcprops, "w:tcW", {"w:w": widths[column], "w:type": "dxa"})
            add(tcprops, "w:vAlign", {"w:val": "top"})
            if index == 0:
                add(tcprops, "w:shd", {"w:fill": "DFEAE9"})
            elif index % 2 == 0:
                add(tcprops, "w:shd", {"w:fill": "F5F7F9"})
            paragraph(str(value), "TableText", tc, bold=index == 0)
    paragraph("")
    markdown.append("| " + " | ".join(headers) + " |\n| " + " | ".join(["---"] * len(headers)) + " |\n" +
                    "\n".join("| " + " | ".join(str(v).replace("\n", "<br>").replace("|", "/") for v in row) + " |" for row in rows) + "\n")


def diagram(path, caption):
    images.append(path)
    identifier = len(images)
    width, height = struct.unpack(">II", path.read_bytes()[16:24])
    cx = min(6050000, int(6500000 * width / height))
    cy = int(cx * height / width)
    p = add(body, "w:p")
    add(add(p, "w:pPr"), "w:jc", {"w:val": "center"})
    drawing = add(add(p, "w:r"), "w:drawing")
    inline = add(drawing, "wp:inline", {"distT": "0", "distB": "0", "distL": "0", "distR": "0"})
    add(inline, "wp:extent", {"cx": cx, "cy": cy})
    add(inline, "wp:docPr", {"id": identifier, "name": caption, "descr": caption})
    graphic = add(inline, "a:graphic")
    data = add(graphic, "a:graphicData", {"uri": PIC})
    pic = add(data, "pic:pic")
    nv = add(pic, "pic:nvPicPr")
    add(nv, "pic:cNvPr", {"id": identifier, "name": path.name})
    add(nv, "pic:cNvPicPr")
    fill = add(pic, "pic:blipFill")
    add(fill, "a:blip", {"r:embed": "rIdImage" + str(identifier)})
    add(add(fill, "a:stretch"), "a:fillRect")
    sp = add(pic, "pic:spPr")
    transform = add(sp, "a:xfrm")
    add(transform, "a:off", {"x": "0", "y": "0"})
    add(transform, "a:ext", {"cx": cx, "cy": cy})
    add(add(sp, "a:prstGeom", {"prst": "rect"}), "a:avLst")
    paragraph(caption, "Caption")
    markdown.append("![" + caption + "](" + path.name + ")\n")



def clean(text):
    return re.sub(r'\[([^]]+)\]\(([^)]+)\)',r'\1 (\2)',text).replace('**','').replace('`','').replace('<br>','\n')

lines=source.read_text(encoding='utf-8-sig').splitlines()
index=0
while index<len(lines):
    line=lines[index].strip()
    if not line:
        index+=1
        continue
    if line.startswith('```'):
        if 'mermaid' in line:
            raise SystemExit('Render Mermaid to PNG before building Word report')
        block=[]
        index+=1
        while index<len(lines) and not lines[index].strip().startswith('```'):
            block.append(lines[index])
            index+=1
        code('\n'.join(block))
    elif line.startswith('|'):
        rows=[]
        while index<len(lines) and lines[index].strip().startswith('|'):
            cells=[clean(cell.strip()) for cell in lines[index].strip().strip('|').split('|')]
            if not all(re.fullmatch(r':?-+:?',c.replace(' ','')) for c in cells):
                rows.append(cells)
            index+=1
        if any(len(row)!=len(rows[0]) for row in rows):
            raise SystemExit('Inconsistent table columns')
        table(rows[0],rows[1:])
        continue
    elif re.fullmatch(r'!\[([^]]*)\]\(([^)]+)\)',line):
        match=re.fullmatch(r'!\[([^]]*)\]\(([^)]+)\)',line)
        diagram((source.parent/match.group(2)).resolve(),match.group(1))
    elif line.startswith('# '):
        if not body.findall('{'+W+'}p'):
            paragraph(clean(line[2:]),'Title')
        else:
            heading(clean(line[2:]),1)
    elif line.startswith('## '):
        heading(clean(line[3:]),2)
    elif line.startswith('- '):
        p=paragraph(clean(line[2:]))
        pr=p.find('{'+W+'}pPr')
        num=add(pr,'w:numPr')
        add(num,'w:ilvl',{'w:val':'0'})
        add(num,'w:numId',{'w:val':'1'})
    elif line=='---':
        pagebreak()
    else:
        paragraph(clean(line))
    index+=1

section = add(body, "w:sectPr")
add(section, "w:headerReference", {"w:type": "default", "r:id": "rIdHeader"})
add(section, "w:footerReference", {"w:type": "default", "r:id": "rIdFooter"})
add(section, "w:pgSz", {"w:w": "11906", "w:h": "16838"})
add(section, "w:pgMar", {"w:top": "1134", "w:right": "1134", "w:bottom": "1134", "w:left": "1134", "w:header": "540", "w:footer": "540", "w:gutter": "0"})

styles = node("w:styles")
defaults = add(styles, "w:docDefaults")
run_defaults = add(add(defaults, "w:rPrDefault"), "w:rPr")
add(run_defaults, "w:rFonts", {"w:ascii": "Arial", "w:hAnsi": "Arial", "w:eastAsia": "Arial", "w:cs": "Arial"})
add(run_defaults, "w:sz", {"w:val": "22"})
add(run_defaults, "w:lang", {"w:val": "vi-VN"})
pd = add(add(defaults, "w:pPrDefault"), "w:pPr")
add(pd, "w:spacing", {"w:after": "110", "w:line": "285", "w:lineRule": "auto"})
for style_id, size, color, is_bold in (("Normal",22,"202D3A",False),("Title",40,"154B45",True),
    ("Subtitle",28,"42556A",False),("Heading1",31,"154B45",True),("Heading2",25,"245B55",True),
    ("TableText",18,"202D3A",False),("Code",18,"25374C",False),("Caption",19,"536578",False)):
    style = add(styles, "w:style", {"w:type":"paragraph","w:styleId":style_id})
    add(style, "w:name", {"w:val":style_id})
    if style_id != "Normal":
        add(style, "w:basedOn", {"w:val":"Normal"})
    rp = add(style, "w:rPr")
    add(rp,"w:sz",{"w:val":size})
    add(rp,"w:color",{"w:val":color})
    if is_bold:
        add(rp,"w:b")
    pp=add(style,"w:pPr")
    if style_id.startswith("Heading"):
        add(pp,"w:keepNext")
        add(pp,"w:outlineLvl",{"w:val":int(style_id[-1])-1})
        add(pp,"w:spacing",{"w:before":"200","w:after":"110"})
    if style_id in {"Title","Subtitle"}:
        add(pp,"w:jc",{"w:val":"center"})
        add(pp,"w:spacing",{"w:before":"200","w:after":"200"})
    if style_id=="Code":
        add(rp,"w:rFonts",{"w:ascii":"Consolas","w:hAnsi":"Consolas"})
        add(pp,"w:shd",{"w:fill":"F1F5F8"})
    if style_id=="TableText":
        add(pp,"w:spacing",{"w:after":"40","w:line":"240","w:lineRule":"auto"})
header=node("w:hdr")
paragraph("BẾP NHÀ  |  BÁO CÁO SOA VÀ ĐỐI CHIẾU YÊU CẦU", "Caption", header)
footer=node("w:ftr")
p=paragraph("Rà soát 26/11/2026   •   Trang ", "Caption", footer)
field=add(p,"w:fldSimple",{"w:instr":"PAGE"})
add(add(field,"w:r"),"w:t",text="1")

def xml_bytes(element):
    # Preserve the child order expected by the WordprocessingML schemas.
    orders = {
        "style": "name aliases basedOn next link autoRedefine hidden uiPriority semiHidden unhideWhenUsed qFormat locked personal personalCompose personalReply rsid pPr rPr tblPr trPr tcPr".split(),
        "rPr": "rStyle rFonts b bCs i iCs caps smallCaps strike dstrike outline shadow emboss imprint noProof snapToGrid vanish webHidden color spacing w kern position sz szCs highlight u effect bdr shd fitText vertAlign rtl cs em lang eastAsianLayout specVanish oMath".split(),
        "pPr": "pStyle keepNext keepLines pageBreakBefore framePr widowControl numPr suppressLineNumbers pBdr shd tabs suppressAutoHyphens kinsoku wordWrap overflowPunct topLinePunct autoSpaceDE autoSpaceDN bidi adjustRightInd snapToGrid spacing ind contextualSpacing mirrorIndents suppressOverlap jc textDirection textAlignment textboxTightWrap outlineLvl divId cnfStyle rPr sectPr".split(),
        "tblPr": "tblStyle tblpPr tblOverlap bidiVisual tblStyleRowBandSize tblStyleColBandSize tblW jc tblCellSpacing tblInd tblBorders shd tblLayout tblCellMar tblLook tblCaption tblDescription".split(),
        "tcPr": "cnfStyle tcW gridSpan hMerge vMerge tcBorders shd noWrap tcMar textDirection tcFitText vAlign hideMark".split(),
    }
    for parent in element.iter():
        local = parent.tag.split("}")[-1]
        if local in orders:
            order = {name: index for index, name in enumerate(orders[local])}
            parent[:] = sorted(parent, key=lambda child: order.get(child.tag.split("}")[-1], 1000))
    return ET.tostring(element,encoding="utf-8",xml_declaration=True)

rels=ET.Element("Relationships",xmlns=PKG)
for identifier,kind,target in (("rIdStyles","styles","styles.xml"),("rIdHeader","header","header1.xml"),("rIdFooter","footer","footer1.xml")):
    ET.SubElement(rels,"Relationship",Id=identifier,Type=R+"/"+kind,Target=target)
for index,path in enumerate(images,1):
    ET.SubElement(rels,"Relationship",Id="rIdImage"+str(index),Type=R+"/image",Target="media/"+path.name)
ct=ET.Element("Types",xmlns="http://schemas.openxmlformats.org/package/2006/content-types")
for ext,mime in (("rels","application/vnd.openxmlformats-package.relationships+xml"),("xml","application/xml"),("png","image/png")):
    ET.SubElement(ct,"Default",Extension=ext,ContentType=mime)
for part,mime in (("/word/document.xml","application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"),
                  ("/word/styles.xml","application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"),
                  ("/word/header1.xml","application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"),
                  ("/word/footer1.xml","application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"),
                  ("/docProps/core.xml","application/vnd.openxmlformats-package.core-properties+xml")):
    ET.SubElement(ct,"Override",PartName=part,ContentType=mime)
package_rels=ET.Element("Relationships",xmlns=PKG)
ET.SubElement(package_rels,"Relationship",Id="rId1",Type=R+"/officeDocument",Target="word/document.xml")
ET.SubElement(package_rels,"Relationship",Id="rId2",Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties",Target="docProps/core.xml")
core='''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><dc:title>Báo cáo dự án Bếp Nhà và đối chiếu yêu cầu SOA</dc:title><dc:subject>Kiến trúc, hợp đồng API, kiểm thử và các phần còn thiếu</dc:subject><dc:creator>Rà soát mã nguồn dự án</dc:creator><dcterms:created xsi:type="dcterms:W3CDTF">2026-11-26T00:00:00Z</dcterms:created></cp:coreProperties>'''
output.parent.mkdir(parents=True,exist_ok=True)
numbering=node('w:numbering')
abstract=add(numbering,'w:abstractNum',{'w:abstractNumId':'0'})
level=add(abstract,'w:lvl',{'w:ilvl':'0'})
add(level,'w:start',{'w:val':'1'})
add(level,'w:numFmt',{'w:val':'bullet'})
add(level,'w:lvlText',{'w:val':'\u2022'})
add(level,'w:lvlJc',{'w:val':'left'})
add(add(level,'w:pPr'),'w:ind',{'w:left':'300','w:hanging':'180'})
add(add(numbering,'w:num',{'w:numId':'1'}),'w:abstractNumId',{'w:val':'0'})
ET.SubElement(rels,'Relationship',Id='rIdNumbering',Type=R+'/numbering',Target='numbering.xml')
ET.SubElement(ct,'Override',PartName='/word/numbering.xml',ContentType='application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml')

with zipfile.ZipFile(output,"w",zipfile.ZIP_DEFLATED) as package:
    package.writestr("word/numbering.xml",xml_bytes(numbering))
    for name,content in (("[Content_Types].xml",xml_bytes(ct)),("_rels/.rels",xml_bytes(package_rels)),
        ("word/document.xml",xml_bytes(document)),("word/styles.xml",xml_bytes(styles)),
        ("word/_rels/document.xml.rels",xml_bytes(rels)),("word/header1.xml",xml_bytes(header)),
        ("word/footer1.xml",xml_bytes(footer)),("docProps/core.xml",core.encode("utf-8"))):
        package.writestr(name,content)
    for path in images:
        package.write(path,"word/media/"+path.name)

with zipfile.ZipFile(output) as package:
    assert package.testzip() is None
    for name in package.namelist():
        if name.endswith(('.xml','.rels')):
            ET.fromstring(package.read(name))
    content=ET.fromstring(package.read('word/document.xml'))
    assert '\ufffd' not in ''.join(content.itertext())
print(json.dumps({'output':str(output),'bytes':output.stat().st_size,'tables':len(content.findall('.//{'+W+'}tbl')),'images':len(images),'validation':'ZIP CRC, XML parsing; Word visual pagination not performed'},ensure_ascii=False,indent=2))
