"""Exportación de reportes: CSV, Excel y PDF con periodo, fecha de generación, filtros y fuente (sección 8.4)."""
import csv
import io

from django.http import HttpResponse
from django.utils import timezone

from .servicios import calcular, operaciones_filtradas

FUENTE = "Base de datos EcoCircular (operaciones, comisiones y publicaciones)"
COLUMNAS = ["Folio", "Fecha", "Tipo", "Categoría", "Material", "Generador", "Comprador", "Estado", "Cobro",
            "Acordada", "Entregada", "Aceptada", "Aprovechada", "Unidad", "Precio unitario", "Valor", "Com. generador", "Com. comprador", "Municipio", "Entidad"]


def _filas(f):
    filas = []
    for op in operaciones_filtradas(f).prefetch_related("comisiones")[:5000]:
        coms = {c.parte: c.monto for c in op.comisiones.all()}
        filas.append([
            op.folio, timezone.localtime(op.creada).strftime("%Y-%m-%d"), op.get_tipo_display(),
            op.publicacion.material.categoria.nombre, op.publicacion.material.nombre,
            op.nombre_generador(), op.nombre_comprador(), op.get_estado_display(), op.get_modalidad_cobro_display(),
            op.cantidad_acordada, op.cantidad_entregada or "", op.cantidad_aceptada or "", op.cantidad_aprovechada or "",
            op.unidad, op.precio_unitario, op.valor_comercial, coms.get("generador", ""), coms.get("comprador", ""),
            op.publicacion.municipio, op.publicacion.estado_geo,
        ])
    return filas


def _resumen(datos):
    c, com = datos["cantidades"], datos["comisiones"]
    return [
        ("Kg publicados", c["publicada"]), ("Kg solicitados", c["solicitada"]), ("Kg acordados", c["acordada"]),
        ("Kg entregados", c["entregada"]), ("Kg aceptados", c["aceptada"]), ("Kg aprovechados", c["aprovechada"]),
        ("Operaciones", datos["n_operaciones"]), ("Completadas", datos["n_completadas"]), ("Canceladas", datos["n_canceladas"]),
        ("Valor intermediado (MXN)", datos["valor_intermediado"]),
        ("Comisiones cobradas (MXN)", com["ingreso_cobrado"]), ("Comisiones pendientes (MXN)", com["pendiente"]),
    ]


def _encabezado(f):
    return [("Reporte EcoCircular", ""), ("Periodo", f.periodo()), ("Generado", timezone.localtime().strftime("%Y-%m-%d %H:%M")),
            ("Filtros", f.descripcion()), ("Fuente de datos", FUENTE)]


def exportar_csv(f):
    datos = calcular(f)
    resp = HttpResponse(content_type="text/csv; charset=utf-8")
    resp["Content-Disposition"] = 'attachment; filename="reporte_ecocircular.csv"'
    resp.write("﻿")
    w = csv.writer(resp)
    for fila in _encabezado(f):
        w.writerow(fila)
    w.writerow([])
    for fila in _resumen(datos):
        w.writerow(fila)
    w.writerow([])
    w.writerow(COLUMNAS)
    w.writerows(_filas(f))
    return resp


def exportar_excel(f):
    from openpyxl import Workbook
    from openpyxl.styles import Font, PatternFill

    datos = calcular(f)
    wb = Workbook()
    ws = wb.active
    ws.title = "Resumen"
    for fila in _encabezado(f):
        ws.append(list(fila))
    ws["A1"].font = Font(bold=True, size=14)
    ws.append([])
    for k, v in _resumen(datos):
        ws.append([k, float(v) if hasattr(v, "quantize") else v])
    ws.column_dimensions["A"].width = 32
    ws.column_dimensions["B"].width = 60

    det = wb.create_sheet("Operaciones")
    det.append(COLUMNAS)
    for celda in det[1]:
        celda.font = Font(bold=True, color="FFFFFF")
        celda.fill = PatternFill("solid", fgColor="15803D")
    for fila in _filas(f):
        det.append([float(x) if hasattr(x, "quantize") else x for x in fila])
    for i, _ in enumerate(COLUMNAS, start=1):
        det.column_dimensions[det.cell(row=1, column=i).column_letter].width = 16

    cat = wb.create_sheet("Por categoría")
    cat.append(["Categoría", "Kg acordados", "Kg aceptados", "Operaciones"])
    for c in datos["por_categoria"]:
        cat.append([c["categoria"], float(c["acordada"]), float(c["aceptada"]), c["n"]])

    buf = io.BytesIO()
    wb.save(buf)
    resp = HttpResponse(buf.getvalue(), content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
    resp["Content-Disposition"] = 'attachment; filename="reporte_ecocircular.xlsx"'
    return resp


def exportar_pdf(f):
    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import getSampleStyleSheet
    from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

    datos = calcular(f)
    buf = io.BytesIO()
    doc = SimpleDocTemplate(buf, pagesize=A4, leftMargin=36, rightMargin=36, topMargin=36, bottomMargin=36, title="Reporte EcoCircular")
    st = getSampleStyleSheet()
    el = [Paragraph("Reporte EcoCircular", st["Title"])]
    for k, v in _encabezado(f)[1:]:
        el.append(Paragraph(f"<b>{k}:</b> {v}", st["Normal"]))
    el.append(Spacer(1, 14))
    el.append(Paragraph("Resumen", st["Heading2"]))
    t = Table([[k, f"{v:,.2f}" if hasattr(v, "quantize") else str(v)] for k, v in _resumen(datos)], colWidths=[280, 150])
    t.setStyle(TableStyle([("GRID", (0, 0), (-1, -1), 0.25, colors.grey), ("BACKGROUND", (0, 0), (0, -1), colors.HexColor("#ecfdf5")), ("ALIGN", (1, 0), (1, -1), "RIGHT")]))
    el.append(t)
    el.append(Spacer(1, 14))
    el.append(Paragraph("Por categoría (kg)", st["Heading2"]))
    filas = [["Categoría", "Acordados", "Aceptados", "Ops."]] + [[c["categoria"], f"{c['acordada']:,.2f}", f"{c['aceptada']:,.2f}", c["n"]] for c in datos["por_categoria"]]
    t2 = Table(filas, colWidths=[200, 90, 90, 50])
    t2.setStyle(TableStyle([("GRID", (0, 0), (-1, -1), 0.25, colors.grey), ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#15803d")), ("TEXTCOLOR", (0, 0), (-1, 0), colors.white)]))
    el.append(t2)
    el.append(Spacer(1, 10))
    el.append(Paragraph("Publicado no equivale a recuperado: los kg «aceptados» son los validados por el receptor.", st["Italic"]))
    doc.build(el)
    resp = HttpResponse(buf.getvalue(), content_type="application/pdf")
    resp["Content-Disposition"] = 'attachment; filename="reporte_ecocircular.pdf"'
    return resp
