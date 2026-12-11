"""Export an explicitly selected Markdown report to PDF without stale defaults.

No backend is started. The existing report is never overwritten unless the
caller supplies --overwrite. Mermaid must be rendered to a PNG/SVG externally;
this exporter refuses raw Mermaid instead of printing source code as a diagram.
"""

import argparse
import os
from pathlib import Path
import re
import uuid
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import Image, LongTable, Paragraph, SimpleDocTemplate, Spacer, TableStyle


ROOT = Path(__file__).resolve().parents[1]


def resolve_workspace(value):
    path = Path(value)
    path = (path if path.is_absolute() else ROOT / path).resolve()
    if not path.is_relative_to(ROOT.resolve()):
        raise ValueError("Output must stay inside the project workspace.")
    return path


def register_font():
    requested = os.getenv("REPORT_FONT")
    candidates = [Path(requested)] if requested else [
        Path("C:/Windows/Fonts/arial.ttf"),
        Path("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"),
    ]
    font = next((path for path in candidates if path.is_file()), None)
    if font is None:
        raise ValueError("Set REPORT_FONT to a Vietnamese Unicode TTF font.")
    pdfmetrics.registerFont(TTFont("VN", str(font)))
    bold_path = font.with_name("arialbd.ttf") if font.name.lower() == "arial.ttf" else font
    pdfmetrics.registerFont(TTFont("VNBold", str(bold_path if bold_path.exists() else font)))
    pdfmetrics.registerFontFamily("VN", normal="VN", bold="VNBold", italic="VN", boldItalic="VNBold")


def inline(text):
    value = escape(text)
    value = re.sub(r"!\[([^]]*)\]\(([^)]+)\)", r"\1", value)
    value = re.sub(r"\[([^]]+)\]\(([^)]+)\)", r"\1 (\2)", value)
    value = re.sub(r"\*\*([^*]+)\*\*", r"<b>\1</b>", value)
    value = value.replace("`", "")
    return value


def export(source, output, overwrite=False):
    source = Path(source).resolve()
    output = resolve_workspace(output)
    if not source.is_file():
        raise ValueError(f"Source does not exist: {source}")
    if output.exists() and not overwrite:
        raise FileExistsError(f"Output already exists: {output}. Use another path or --overwrite.")
    lines = source.read_text(encoding="utf-8-sig").splitlines()
    if any(line.strip().startswith("```mermaid") for line in lines):
        raise ValueError("Render Mermaid as an image first; reference it with ![caption](image.png). Raw Mermaid is not a rendered figure.")
    register_font()
    regular = ParagraphStyle("BodyVN", fontName="VN", fontSize=9.5, leading=14, spaceAfter=6)
    styles = {
        "body": regular,
        "h1": ParagraphStyle("Heading1VN", parent=regular, fontName="VNBold", fontSize=16, leading=21, textColor=colors.HexColor("#154b45"), spaceBefore=14, keepWithNext=True),
        "h2": ParagraphStyle("Heading2VN", parent=regular, fontName="VNBold", fontSize=12, leading=17, textColor=colors.HexColor("#245b55"), spaceBefore=10, keepWithNext=True),
        "cell": ParagraphStyle("CellVN", parent=regular, fontSize=8, leading=11, spaceAfter=1, wordWrap="CJK"),
        "code": ParagraphStyle("CodeVN", parent=regular, fontSize=8, leading=11, backColor=colors.HexColor("#f1f5f8"), leftIndent=7, rightIndent=7),
        "caption": ParagraphStyle("CaptionVN", parent=regular, fontSize=8.5, alignment=TA_CENTER, textColor=colors.HexColor("#536578")),
    }
    story = []
    in_code = False
    pending_table = []

    def flush_table():
        if not pending_table:
            return
        rows = [line.strip().strip("|").split("|") for line in pending_table]
        rows = [[cell.strip() for cell in row] for row in rows]
        rows = [row for row in rows if not all(re.fullmatch(r":?-+:?", cell.replace(" ", "")) for cell in row)]
        columns = len(rows[0])
        if any(len(row) != columns for row in rows):
            raise ValueError("Markdown table has inconsistent column counts.")
        data = [[Paragraph(inline(cell).replace("&lt;br&gt;", "<br/>"), styles["cell"]) for cell in row] for row in rows]
        table = LongTable(data, colWidths=[(A4[0]-96)/columns]*columns, repeatRows=1, hAlign="LEFT")
        table.setStyle(TableStyle([
            ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#dfeae9")),
            ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#cbd5e1")),
            ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ("LEFTPADDING", (0, 0), (-1, -1), 5),
            ("RIGHTPADDING", (0, 0), (-1, -1), 5),
            ("TOPPADDING", (0, 0), (-1, -1), 5),
            ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
        ]))
        story.extend([table, Spacer(1, 8)])
        pending_table.clear()

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("```"):
            flush_table()
            in_code = not in_code
            continue
        if in_code:
            story.append(Paragraph(escape(line).replace(" ", "&#160;"), styles["code"]))
            continue
        if stripped.startswith("|") and stripped.endswith("|"):
            pending_table.append(stripped)
            continue
        flush_table()
        if not stripped:
            continue
        image = re.fullmatch(r"!\[([^]]*)\]\(([^)]+)\)", stripped)
        if image:
            path = (source.parent / image[2]).resolve()
            if not path.is_file():
                raise ValueError(f"Report image missing: {path}")
            figure = Image(str(path))
            scale = min((A4[0]-96)/figure.imageWidth, 510/figure.imageHeight, 1)
            figure.drawWidth, figure.drawHeight = figure.imageWidth*scale, figure.imageHeight*scale
            story.extend([figure, Paragraph(inline(image[1]), styles["caption"]), Spacer(1, 8)])
        elif stripped.startswith("#"):
            level = len(stripped) - len(stripped.lstrip("#"))
            story.append(Paragraph(inline(stripped.lstrip("# ")), styles["h1" if level == 1 else "h2"]))
        else:
            story.append(Paragraph(inline(stripped), styles["body"]))
    flush_table()
    if not story:
        raise ValueError("The selected report source is empty.")
    output.parent.mkdir(parents=True, exist_ok=True)
    staging = output.with_name(output.stem + ".building-" + uuid.uuid4().hex + ".pdf")

    def page_number(canvas, document):
        canvas.setFont("VN", 8)
        canvas.setFillColor(colors.HexColor("#536578"))
        canvas.drawString(48, 29, "Bếp Nhà — Báo cáo từ nguồn Markdown đã chỉ định")
        canvas.drawRightString(A4[0]-48, 29, str(document.page))

    SimpleDocTemplate(str(staging), pagesize=A4, rightMargin=48, leftMargin=48,
                      topMargin=45, bottomMargin=48,
                      title="Báo cáo dự án SOA — Bếp Nhà",
                      author="Nhóm dự án — thông tin tác giả cần xác nhận").build(
                          story, onFirstPage=page_number, onLaterPages=page_number)
    # Check again after the potentially long render; preserve an output that
    # another editor may have created while this process was running.
    if output.exists() and not overwrite:
        raise FileExistsError(f"Output appeared during rendering: {output}; staging kept at {staging}.")
    staging.replace(output)
    return output


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, help="Markdown source, with image references for diagrams.")
    parser.add_argument("--output", default=".runtime/reports/Bao_Cao_Do_An_SOA.pdf")
    parser.add_argument("--overwrite", action="store_true")
    args = parser.parse_args(argv)
    try:
        print(export(ROOT / args.source, args.output, args.overwrite))
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
