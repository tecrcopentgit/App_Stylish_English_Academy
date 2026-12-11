from io import BytesIO
from xml.sax.saxutils import escape

from django.http import HttpResponse
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

NAVY = colors.HexColor("#14245c")


def pdf_response(filename, title, lines=(), rows=None, wide=False):
    styles = getSampleStyleSheet()
    styles["Title"].textColor = NAVY
    story = [Paragraph("STYLISH ENGLISH ACADEMY", styles["Title"]), Paragraph(escape(title), styles["Heading2"])]
    for line in lines:
        story.append(Paragraph(escape(str(line)), styles["BodyText"]))
    if rows:
        table = Table([[Paragraph(escape(str(c)), styles["BodyText"]) for c in r] for r in rows])
        table.setStyle(TableStyle([("GRID", (0, 0), (-1, -1), 0.5, colors.lightgrey),
                                   ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#fdc60b"))]))
        story += [Spacer(1, 12), table]
    buffer = BytesIO()
    SimpleDocTemplate(buffer, pagesize=landscape(A4) if wide else A4, title=title).build(story)
    response = HttpResponse(buffer.getvalue(), content_type="application/pdf")
    response["Content-Disposition"] = f'attachment; filename="{filename}"'
    return response
