#!/usr/bin/env python3
# Preguntas y datos esperados de cada archivo de test/rag_eval/archivos/.
#   python3 tool/rag_eval/gold_archivos.py  → test/rag_eval/gold_archivos.json
# `datos`: textos que deben sobrevivir a la extracción (sin contar espacios).
# `preguntas`: [pregunta, dato que debe estar en los fragmentos recuperados].
# `ocr`: el dato solo existe dentro de una imagen.
import json, pathlib
G = {
 'informe_ventas.pdf': (['1.550.625 €', '+25 %', '-10 %', '17,0 %', '38,4 %', '2,2 M€', 'https://montelirio.example/plan-2026', '4.200 €', 'C. Olmedo', '0,31 kWh/kg', '350 l/m²', '(aceite / aceituna) × 100'],
   [['¿Cuánto se vendió de virgen extra en 2025?', '1.550.625'], ['¿Quién se encarga de la energía?', 'C. Olmedo'], ['¿Cuál es el alquiler de la nave?', '4.200'], ['¿Cuánta electricidad gasta ahora cada kilo?', '0,31'], ['¿Cuál es el mayor peligro para la cosecha?', 'sequía'], ['¿Cómo se calcula el rendimiento?', 'aceituna) ×']]),
 'humedal_dos_columnas.pdf': (['412 hectáreas', '6.300 grullas', 'laguna norte y se marchan a finales de febrero', 'se seca por completo en agosto', '1,8 hm³'],
   [['¿Cuándo se marchan las grullas?', 'febrero'], ['¿Qué planta tiñe de rojo el paisaje?', 'salicornia'], ['¿A qué hora se hace el censo de aves?', 'amanecer']]),
 'biblioteka_ru.pdf': (['двадцать один день', '5 рублей', 'закрыт по понедельникам'],
   [['На сколько дней выдаются книги?', 'двадцать один'], ['Когда закрыт читальный зал?', 'понедельникам'], ['¿Qué día cierra la sala de lectura de la biblioteca rusa?', 'понедельникам']]),
 'chayuan_zh.pdf': (['门票价格为六十元', '四月', '停车场位于东门旁边'],
   [['门票多少钱？', '六十元'], ['停车场在哪里？', '东门'], ['采茶的最佳季节是什么时候？', '四月']]),
 'acta_escaneada.pdf': (['ocr:7.480 euros', 'ocr:187 euros', 'ocr:Aurora Villalba', 'ocr:9 de octubre'],
   [['ocr:¿Cuánto cuesta arreglar el ascensor?', '7.480'], ['ocr:¿Quién preside la comunidad?', 'Villalba']]),
 'horario_trenes.png': (['ocr:10:40', 'ocr:R9', 'ocr:Villarreal'], [['ocr:¿A qué hora sale el tren C2?', '10:40']]),
 'museo_con_figura.pdf': (['1.127 piezas', '1998', 'ocr:3975', 'ocr:Agosto'], [['¿Cuántas piezas conserva el museo del vidrio?', '1.127'], ['ocr:¿Cuántos visitantes tuvo el museo en agosto?', '3975']]),
 'contrato.docx': (['Talleres Quirós', '6 horas', '12 %', 'Nevada con alerta roja', '1.390 €', 'Cada 5 años', '2.1 Excepciones'],
   [['¿Qué penalización hay si tardan en atender una avería?', '12 %'], ['¿Cada cuánto se cambian los cables?', '5 años'], ['¿En qué casos no hay penalización?', 'Huelga general'], ['¿Quién mantiene los montacargas?', 'Quirós']]),
 'toshokan_ja.docx': (['三週間', '北側の入口'], [['本の貸出期間はどのくらいですか', '三週間'], ['自転車置き場はどこですか', '北側']]),
 'lanzamiento.pptx': (['48.000 €', '3 de junio', 'Bluetooth', 'Óscar Lidón'], [['¿Qué día sale la app Brújula?', '3 de junio'], ['¿Quién hace las pruebas de la app?', 'Lidón'], ['¿Qué no hay que contar en la presentación?', 'Bluetooth']]),
 'inventario.xlsx': (['Taladro percutor', '1074', '448', 'P-3302', '04/12/2025', 'Ferretería Almansa'], [['¿Cuántas lijadoras orbitales quedan?', 'Lijadora orbital'], ['¿Cuándo se entrega el pedido de Bricomar?', '04/12/2025'], ['¿Qué valen en total los taladros percutores?', '1074']]),
 'inventario.ods': (['Taladro percutor', '1074', 'P-3302', '04/12/2025'], []),
 'huerta.odt': (['3 litros por planta', 'jabón potásico al 2 %'], [['¿Qué hago contra el pulgón?', 'jabón potásico'], ['¿Con qué frecuencia riego los tomates?', 'dos días']]),
 'huerta.rtf': (['3 litros por planta', 'jabón potásico al 2 %'], []),
 'huerta_libreoffice.pdf': (['3 litros por planta', 'jabón potásico al 2 %'], []),
 'cuento.epub': (['Baltasar', 'galletas inglesas', 'once marineros', 'Tizón'], [['¿Dónde escondía la llave el farero?', 'galletas'], ['¿Cómo se llamaba el perro?', 'Tizón']]),
 'receta.html': (['230 °C', '350 ml de agua', 'Hogaza de 1 kg', '55 min'], [['¿A qué temperatura se hornea el pan de centeno?', '230'], ['¿Cuánta agua lleva el pan?', '350 ml']]),
 'funduq_ar.html': (['الساعة الثانية ظهرا', 'الطابق السابع'], [['متى وقت تسجيل الدخول؟', 'الثانية'], ['أين يقدم الإفطار؟', 'السابع']]),
 'socios.csv': (['María Peñalver', 'Núñez, Íñigo', '20,00', 'Oviedo'], [['¿Cuánto paga de cuota Íñigo Núñez?', '20,00'], ['¿De qué ciudad es Zoé Araújo?', 'Oviedo']]),
 'aviso.eml': (['aula 214', '8 €', 'Cambio de aula: miércoles', 'Lucía'], [['¿En qué aula es la clase de cerámica?', '214'], ['¿Cuánto cuesta el barro?', '8 €']]),
 'analisis.ipynb': (['R² obtenido fue 0,87', 'RMSE = 3.14', 'modelo.fit(X, y)'], [['¿Qué RMSE dio el modelo?', '3.14']]),
 'charla.srt': (['doce horas en secar', '01:10'], [['¿Cuánto tarda en secar la cola de almidón?', 'doce horas']]),
 'aviso_piscina.pdf': (['público', 'último baño', '9,50 €', 'Müller', 'sûreté'], [['¿Hasta qué hora se puede uno bañar?', '20:30']]),
 'config.json': (['8443', '250'], [['¿Cuál es el puerto del servidor?', '8443']]),
 'notas.md': (['4471#', 'Aeropuerto → centro', '3,10 €', 'Alojamiento'], [['¿Cuál es la clave de la puerta del hostal?', '4471#'], ['¿Cuánto vale el tranvía 28?', '3,10 €']]),
}
def o(t): return (t.removeprefix('ocr:'), t.startswith('ocr:'))
out = {f: {'datos': [dict(zip(('texto', 'ocr'), o(d))) for d in ds],
           'preguntas': [{'pregunta': o(p)[0], 'ocr': o(p)[1], 'aguja': a} for p, a in ps]} for f, (ds, ps) in G.items()}
p = pathlib.Path(__file__).resolve().parents[2] / 'test/rag_eval/gold_archivos.json'
p.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
print(len(out), 'archivos', sum(len(v['datos']) for v in out.values()), 'datos', sum(len(v['preguntas']) for v in out.values()), 'preguntas')
