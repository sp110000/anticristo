#!/usr/bin/env python3
# Genera los archivos REALES del banco de extracción (test/rag_eval/archivos/).
# Textos inventados para esta prueba. Usa productores distintos (reportlab,
# python-docx/-pptx, openpyxl, LibreOffice) para no medir contra un solo estilo.
#   python3 tool/rag_eval/generar_archivos.py
# Requiere: reportlab python-docx python-pptx openpyxl pillow y soffice.
import email.message, email.policy, io, json, pathlib, subprocess, tempfile, zipfile
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas
from reportlab.platypus import (BaseDocTemplate, Frame, PageBreak, PageTemplate,
                                Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle)
from PIL import Image, ImageDraw, ImageFont

D = pathlib.Path(__file__).resolve().parents[2] / 'test/rag_eval/archivos'
D.mkdir(exist_ok=True)
DEJAVU = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
pdfmetrics.registerFont(TTFont('DejaVu', DEJAVU))
pdfmetrics.registerFont(TTFont('Zen', '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc'))
S = getSampleStyleSheet()
N, H1, H2 = S['BodyText'], S['Heading1'], S['Heading2']


def pie(c, d):
    c.setFont('Helvetica', 8)
    c.drawString(50, 25, 'Aceites Montelirio, S. L. - Documento interno')
    c.drawRightString(545, 25, f'Página {d.page} de 3')


# 1. Informe con tablas, porcentajes, euros y pie repetido.
datos = [['Producto', '2024', '2025', 'Variación'],
         ['Virgen extra', '1.240.500 €', '1.550.625 €', '+25 %'],
         ['Aceituna de mesa', '310.000 €', '279.000 €', '-10 %'],
         ['Orujo', '98.700 €', '98.700 €', '0 %']]
gastos = [['Partida', 'Importe/mes', 'Responsable'],
          ['Alquiler de la nave', '4.200 €', 'I. Barrientos'],
          ['Energía', '2.950 €', 'C. Olmedo'],
          ['Transporte', '1.875 €', 'R. Santaella']]
est = TableStyle([('GRID', (0, 0), (-1, -1), .5, colors.grey), ('FONTSIZE', (0, 0), (-1, -1), 9)])
SimpleDocTemplate(str(D / 'informe_ventas.pdf'), pagesize=A4, title='Informe', invariant=1).build([
    Paragraph('Informe anual de ventas', H1),
    Paragraph('Resumen', H2),
    Paragraph('Las ventas totales crecieron un 17,0 % respecto a 2024 y el margen bruto subió hasta el 38,4 %. '
              'El objetivo para 2026 es superar los 2,2 M€ (véase https://montelirio.example/plan-2026).', N),
    Paragraph('Ventas por producto', H2), Table(datos, style=est), PageBreak(),
    Paragraph('Gastos fijos', H2), Table(gastos, style=est), Spacer(1, 12),
    Paragraph('El consumo eléctrico se redujo de 0,42 a 0,31 kWh/kg gracias al nuevo decantador.', N), PageBreak(),
    Paragraph('Riesgos', H2),
    Paragraph('La sequía es el principal riesgo: con menos de 350 l/m² la cosecha cae a la mitad. '
              'Fórmula usada: rendimiento = (aceite / aceituna) × 100.', N)],
    onFirstPage=pie, onLaterPages=pie)

# 2. Artículo a dos columnas (el orden de lectura importa).
izq = ('El humedal de Sotolargo ocupa 412 hectáreas entre dos ríos. ' * 1 +
       'Durante el invierno llegan unas 6.300 grullas, que descansan en la laguna norte y se marchan a finales de febrero. '
       'El censo se realiza siempre al amanecer, con cuatro equipos de observadores repartidos por la orilla. ')
der = ('La laguna sur, en cambio, se seca por completo en agosto. '
       'En su fondo salino crece la salicornia, una planta que tiñe de rojo el paisaje en otoño. '
       'El plan de 2025 prevé desviar 1,8 hm³ de agua al año para que no vuelva a secarse. ')
doc = BaseDocTemplate(str(D / 'humedal_dos_columnas.pdf'), pagesize=A4, title='Humedal', invariant=1)
w = (A4[0] - 110) / 2
doc.addPageTemplates(PageTemplate(id='c', frames=[Frame(50, 60, w, 640, id='a'), Frame(60 + w, 60, w, 640, id='b')]))
from reportlab.platypus import FrameBreak
doc.build([Paragraph('1. Aves invernantes', H2), Paragraph(izq, N), FrameBreak(),
           Paragraph('2. La laguna sur', H2), Paragraph(der, N)])

# 3. Otros alfabetos en PDF.
ru = ParagraphStyle('ru', parent=N, fontName='DejaVu', fontSize=11, leading=15)
SimpleDocTemplate(str(D / 'biblioteka_ru.pdf'), pagesize=A4, title='ru', invariant=1).build([
    Paragraph('Правила городской библиотеки', ru), Spacer(1, 8),
    Paragraph('Книги выдаются на двадцать один день. Продлить срок можно один раз по телефону.', ru),
    Paragraph('За просроченную книгу взимается плата 5 рублей в день.', ru),
    Paragraph('Читальный зал закрыт по понедельникам.', ru)])
zh = ParagraphStyle('zh', parent=N, fontName='Zen', fontSize=11, leading=16, wordWrap='CJK')
SimpleDocTemplate(str(D / 'chayuan_zh.pdf'), pagesize=A4, title='zh', invariant=1).build([
    Paragraph('云山茶园参观指南', zh), Spacer(1, 8),
    Paragraph('茶园每天上午九点开门，下午五点关门。门票价格为六十元，儿童免费。', zh),
    Paragraph('采茶的最佳季节是四月，游客可以亲手采摘并带走两百克鲜叶。', zh),
    Paragraph('停车场位于东门旁边，最多可停八十辆车。', zh)])

# 4. Escaneado: la página es una imagen, sin texto.
def pagina(lineas, tam=(1240, 1754), fz=34):
    im = Image.new('RGB', tam, 'white'); d = ImageDraw.Draw(im); f = ImageFont.truetype(DEJAVU, fz)
    for i, l in enumerate(lineas):
        d.text((110, 120 + i * int(fz * 1.7)), l, fill='black', font=f)
    return im
esc = pagina(['ACTA DE LA COMUNIDAD DE VECINOS', '', 'Reunión celebrada el 14 de marzo de 2025.',
              'Se aprueba arreglar el ascensor por 7.480 euros.', 'La derrama será de 187 euros por vivienda.',
              'Presidenta: Aurora Villalba.', 'Próxima reunión: 9 de octubre.'])
b = io.BytesIO(); esc.save(b, 'JPEG', quality=80); b.seek(0)
from reportlab.lib.utils import ImageReader
c = canvas.Canvas(str(D / 'acta_escaneada.pdf'), pagesize=A4, invariant=1)
c.drawImage(ImageReader(b), 0, 0, *A4); c.showPage(); c.save()

# 5. Imagen suelta (captura) con tabla.
im = Image.new('RGB', (1000, 460), 'white'); d = ImageDraw.Draw(im); f = ImageFont.truetype(DEJAVU, 28)
filas = [['Línea', 'Salida', 'Llegada', 'Andén'], ['R4', '08:15', '09:02', '3'], ['C2', '10:40', '11:25', '7'], ['R9', '17:05', '18:48', '1']]
d.text((40, 20), 'Horario de trenes - Estación de Villarreal', fill='black', font=f)
for i, r in enumerate(filas):
    for j, t in enumerate(r):
        x, y = 40 + j * 230, 90 + i * 80
        d.rectangle([x, y, x + 230, y + 80], outline='black', width=2); d.text((x + 20, y + 22), t, fill='black', font=f)
im.save(D / 'horario_trenes.png', optimize=True)

# 6. PDF con texto Y una figura con datos que solo están en la imagen.
fig = Image.new('RGB', (900, 420), 'white'); d = ImageDraw.Draw(fig); f = ImageFont.truetype(DEJAVU, 26)
d.text((30, 15), 'Figura 1. Visitantes por mes', fill='black', font=f)
for i, (m, v) in enumerate([('Enero', 820), ('Mayo', 2140), ('Agosto', 3975)]):
    d.rectangle([80 + i * 270, 370 - v // 14, 230 + i * 270, 370], fill=(60, 110, 180))
    d.text((90 + i * 270, 375), m, fill='black', font=f); d.text((95 + i * 270, 335 - v // 14), str(v), fill='black', font=f)
b = io.BytesIO(); fig.save(b, 'JPEG', quality=85); b.seek(0)
c = canvas.Canvas(str(D / 'museo_con_figura.pdf'), pagesize=A4, invariant=1)
c.setFont('Helvetica-Bold', 16); c.drawString(50, 780, 'Memoria del Museo del Vidrio')
c.setFont('Helvetica', 11); c.drawString(50, 750, 'El museo abrió sus puertas en 1998 y conserva 1.127 piezas de vidrio soplado.')
c.drawString(50, 732, 'La figura siguiente muestra la afluencia de público.')
c.drawImage(ImageReader(b), 50, 450, 450, 210); c.showPage(); c.save()

# 7. Word: títulos, lista, tabla y nota.
from docx import Document
w = Document(); w.core_properties.author = 'prueba'
w.add_heading('Contrato de mantenimiento', 0)
w.add_heading('1. Objeto', 1); w.add_paragraph('El proveedor Talleres Quirós revisará los tres montacargas del almacén de Getares.')
w.add_heading('2. Penalizaciones', 1); w.add_paragraph('Si la avería no se atiende en 6 horas, se descontará un 12 % de la cuota.')
w.add_heading('2.1 Excepciones', 2)
for t in ['Huelga general', 'Corte de suministro eléctrico', 'Nevada con alerta roja']: w.add_paragraph(t, style='List Bullet')
w.add_heading('3. Tarifas', 1)
t = w.add_table(rows=0, cols=3)
for r in [['Servicio', 'Precio', 'Plazo'], ['Revisión ordinaria', '215 €', 'Trimestral'], ['Cambio de cables', '1.390 €', 'Cada 5 años']]:
    cells = t.add_row().cells
    for k, v in enumerate(r): cells[k].text = v
w.save(D / 'contrato.docx')
j = Document(); j.add_heading('図書館の利用案内', 1); j.add_paragraph('本の貸出期間は三週間です。延長は一回だけできます。'); j.add_paragraph('自転車置き場は北側の入口にあります。'); j.save(D / 'toshokan_ja.docx')

# 8. PowerPoint con notas y tabla.
from pptx import Presentation
from pptx.util import Inches
p = Presentation(); s = p.slides.add_slide(p.slide_layouts[1]); s.shapes.title.text = 'Lanzamiento de la app Brújula'
s.placeholders[1].text = 'Fecha: 3 de junio\nPresupuesto de campaña: 48.000 €'; s.notes_slide.notes_text_frame.text = 'No mencionar que el fallo de Bluetooth sigue abierto.'
s = p.slides.add_slide(p.slide_layouts[5]); s.shapes.title.text = 'Equipo'
t = s.shapes.add_table(3, 2, Inches(1), Inches(2), Inches(6), Inches(2)).table
for i, r in enumerate([['Rol', 'Persona'], ['Diseño', 'Nadia Ferrán'], ['Pruebas', 'Óscar Lidón']]):
    for k, v in enumerate(r): t.cell(i, k).text = v
p.save(D / 'lanzamiento.pptx')

# 9. Excel con dos hojas, fórmulas y fechas (LibreOffice calcula los valores).
import openpyxl, datetime
x = openpyxl.Workbook(); h = x.active; h.title = 'Inventario'
for r in [['Referencia', 'Artículo', 'Unidades', 'Precio', 'Total'], ['TX-114', 'Taladro percutor', 12, 89.5, '=C2*D2'], ['LJ-20', 'Lijadora orbital', 7, 64, '=C3*D3'], ['BR-7', 'Broca widia 7 mm', 340, 1.2, '=C4*D4']]: h.append(r)
h2 = x.create_sheet('Pedidos'); h2.append(['Pedido', 'Cliente', 'Entrega']); h2.append(['P-3301', 'Ferretería Almansa', datetime.date(2025, 11, 27)]); h2.append(['P-3302', 'Bricomar', datetime.date(2025, 12, 4)])
h2['C2'].number_format = h2['C3'].number_format = 'dd/mm/yyyy'
with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp)
    def lo(src, fmt, dst):
        subprocess.run(['soffice', '--headless', '--convert-to', fmt, '--outdir', str(tmp / 'o'), str(src)], check=True, capture_output=True)
        (D / dst).write_bytes((tmp / 'o' / (src.stem + '.' + fmt.split(':')[0])).read_bytes())
    x.save(tmp / 'inventario.xlsx'); lo(tmp / 'inventario.xlsx', 'xlsx', 'inventario.xlsx'); lo(tmp / 'inventario.xlsx', 'ods', 'inventario.ods')
    a = Document(); a.add_heading('Guía de la huerta', 1); a.add_heading('Riego', 2)
    a.add_paragraph('Los tomates se riegan cada dos días con 3 litros por planta.')
    a.add_heading('Plagas', 2); a.add_paragraph('Contra el pulgón, pulverizar jabón potásico al 2 % al atardecer.')
    a.save(tmp / 'huerta.docx'); lo(tmp / 'huerta.docx', 'odt', 'huerta.odt'); lo(tmp / 'huerta.docx', 'rtf', 'huerta.rtf'); lo(tmp / 'huerta.docx', 'pdf', 'huerta_libreoffice.pdf')

# 10. EPUB.
with zipfile.ZipFile(D / 'cuento.epub', 'w', zipfile.ZIP_DEFLATED) as z:
    z.writestr('mimetype', 'application/epub+zip')
    z.writestr('META-INF/container.xml', '<?xml version="1.0"?><container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0"><rootfiles><rootfile full-path="OEBPS/c.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
    z.writestr('OEBPS/c.opf', '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata/><manifest><item id="b" href="cap%202.xhtml" media-type="application/xhtml+xml"/><item id="a" href="cap1.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/><itemref idref="b"/></spine></package>')
    q = '<html xmlns="http://www.w3.org/1999/xhtml"><head><title>x</title><style>p{color:red}</style></head><body><h1>%s</h1><p>%s</p></body></html>'
    z.writestr('OEBPS/cap1.xhtml', q % ('Capítulo 1. El farero', 'El farero Baltasar guardaba la llave dentro de una lata de galletas inglesas.'))
    z.writestr('OEBPS/cap 2.xhtml', q % ('Capítulo 2. La tormenta', 'La noche del naufragio se salvaron once marineros y un perro llamado Tizón.'))

# 11. Web, árabe, CSV en Windows-1252, correo, cuaderno, subtítulos, JSON y Markdown.
(D / 'receta.html').write_text('<!doctype html><html><head><title>Receta de pan</title><script>var x="NO_DEBE_SALIR";</script></head><body><nav>Inicio · Contacto</nav><h1>Pan de centeno</h1><p>Hornear a 230&nbsp;°C durante 40&nbsp;minutos.</p><h2>Ingredientes</h2><ul><li>500 g de harina</li><li>350 ml de agua</li></ul><table><tr><th>Tamaño</th><th>Tiempo</th></tr><tr><td>Hogaza de 1 kg</td><td>55 min</td></tr></table></body></html>', encoding='utf-8')
(D / 'funduq_ar.html').write_text('<html lang="ar" dir="rtl"><body><h1>فندق النخيل</h1><p>وقت تسجيل الدخول الساعة الثانية ظهرا.</p><p>الإفطار مجاني لجميع النزلاء ويقدم في الطابق السابع.</p></body></html>', encoding='utf-8')
(D / 'socios.csv').write_bytes('Socio;Población;Cuota;Alta\nMaría Peñalver;Cádiz;35,50;2021\n"Núñez, Íñigo";Logroño;20,00;2019\nZoé Araújo;Oviedo;35,50;2024\n'.encode('cp1252'))
m = email.message.EmailMessage(policy=email.policy.SMTP); m['From'] = 'Lucía <lucia@ejemplo.example>'; m['To'] = 'equipo@ejemplo.example'; m['Subject'] = 'Cambio de aula: miércoles'; m['Date'] = 'Tue, 04 Nov 2025 10:00:00 +0100'
m.set_content('La clase de cerámica pasa al aula 214.\nTraed delantal y 8 € para el barro.\n', cte='quoted-printable'); m.add_alternative('<p>La clase de cerámica pasa al <b>aula 214</b>.</p>', subtype='html'); m.set_boundary('frontera-fija')
(D / 'aviso.eml').write_bytes(bytes(m))
(D / 'analisis.ipynb').write_text(json.dumps({'cells': [{'cell_type': 'markdown', 'metadata': {}, 'source': ['# Regresión\n', 'El coeficiente R² obtenido fue 0,87.']}, {'cell_type': 'code', 'metadata': {}, 'source': ['modelo.fit(X, y)'], 'outputs': [{'output_type': 'stream', 'name': 'stdout', 'text': ['RMSE = 3.14\n']}], 'execution_count': 1}], 'metadata': {}, 'nbformat': 4, 'nbformat_minor': 5}, ensure_ascii=False), encoding='utf-8')
(D / 'charla.srt').write_text('1\n00:00:01,000 --> 00:00:04,000\nBienvenidos al taller de encuadernación.\n\n2\n00:01:10,500 --> 00:01:15,000\nLa cola de almidón tarda doce horas en secar.\n', encoding='utf-8')
(D / 'config.json').write_text(json.dumps({'servidor': {'puerto': 8443, 'tls': True}, 'limites': {'subida_mb': 250}}, indent=1), encoding='utf-8')
(D / 'notas.md').write_text('# Viaje a Lisboa\n\n## Alojamiento\nHostal Alvorada, habitación 12, clave de la puerta 4471#.\n\n## Transporte\n| Trayecto | Coste |\n|---|---|\n| Aeropuerto → centro | 1,80 € |\n| Tranvía 28 | 3,10 € |\n', encoding='utf-8')
# 12. Acentos en las fuentes estándar de PDF (octales \\371-\\377).
c = canvas.Canvas(str(D / 'aviso_piscina.pdf'), pagesize=A4, invariant=1); c.setFont('Helvetica', 12)
c.drawString(50, 780, 'La piscina abre al público del 1 de junio al 15 de septiembre.')
c.drawString(50, 760, 'El último baño es a las 20:30. Menús infantiles: 9,50 €. Señor Müller, Forlì, sûreté.'); c.showPage(); c.save()
print(*sorted(f'{f.name} {f.stat().st_size}' for f in D.iterdir()), sep='\n')
