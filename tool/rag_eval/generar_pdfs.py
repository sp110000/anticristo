#!/usr/bin/env python3
# Genera los PDFs del gold set (test/rag_eval/pdfs/) a partir del texto fuente
# (test/rag_eval/corpus/*.txt): una página por cada salto \f. Salida
# determinista (invariant=1). Requiere reportlab.
#   python3 tool/rag_eval/generar_pdfs.py
import pathlib, textwrap
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas

raiz = pathlib.Path(__file__).resolve().parents[2] / 'test' / 'rag_eval'
(raiz / 'pdfs').mkdir(exist_ok=True)
for txt in sorted((raiz / 'corpus').glob('*.txt')):
    destino = raiz / 'pdfs' / (txt.stem + '.pdf')
    c = canvas.Canvas(str(destino), pagesize=A4, invariant=1)
    c.setTitle(txt.stem)
    for pagina in txt.read_text(encoding='utf-8').split('\f'):
        y = A4[1] - 60
        c.setFont('Helvetica', 10)
        for parrafo in pagina.strip().split('\n'):
            for linea in (textwrap.wrap(parrafo, 95) or ['']):
                c.drawString(50, y, linea)
                y -= 14
        c.showPage()
    c.save()
    print(destino.relative_to(raiz.parents[1]))
