#!/usr/bin/env python3
"""Compara modelos de búsqueda por significado y reordenadores con las mismas
preguntas que la app, sin tocar la app. Entrada: el volcado del evaluador
(VOLCADO=ruta.json flutter test test/rag_eval/rag_eval_test.dart).

  python3 tool/rag_eval/comparar_modelos.py volcado.json llama-server \
      emb:e5:/ruta/e5.gguf emb:gemma:/ruta/embeddinggemma.gguf rr:bge:/ruta/reranker.gguf

Los vectores se guardan junto al volcado para no repetirlos.
"""
import json, os, socket, subprocess, sys, time, urllib.error, urllib.request

FORMATOS = {  # (pregunta, fragmento) según la ficha de cada modelo
    'e5': ('query: {t}', 'passage: {c}\n{t}'),
    'gemma': ('task: search result | query: {t}', 'title: {c} | text: {t}'),
    'qwen': ('Instruct: Given a web search query, retrieve relevant passages that '
             'answer the query\nQuery:{t}', '{c}\n{t}'),
    'bge': ('{t}', '{c}\n{t}'),
}


def servidor(exe, modelo, *extra):
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        puerto = s.getsockname()[1]
    p = subprocess.Popen([exe, '-m', modelo, '--port', str(puerto), '--host', '127.0.0.1',
                          '-c', '8192', '-ub', '2048', '-b', '2048', '-np', '4', *extra],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(120):
        try:
            urllib.request.urlopen(f'http://127.0.0.1:{puerto}/health', timeout=2)
            return p, puerto
        except Exception:
            time.sleep(.5)
    p.kill()
    raise SystemExit('el servidor no arranca')


def pedir(puerto, ruta, cuerpo):
    r = urllib.request.Request(f'http://127.0.0.1:{puerto}{ruta}', json.dumps(cuerpo).encode(),
                               {'Content-Type': 'application/json'})
    return json.load(urllib.request.urlopen(r, timeout=600))


def fusion(*listas, k=60):
    p = {}
    for l in listas:
        for i, x in enumerate(l):
            p[x] = p.get(x, 0) + 1 / (k + i + 1)
    return sorted(p, key=lambda x: -p[x])


def main():
    ruta, exe, *modelos = sys.argv[1:]
    d = json.load(open(ruta))
    fr, pr = d['fragmentos'], [q for q in d['preguntas'] if q['valen']]
    porid = {f['id']: f for f in fr}

    def nota(nombre, f, ms=None):
        l = [next((i for i, x in enumerate(f(j, q)) if x in q['valen']), 99) for j, q in enumerate(pr)]
        r = [sum(i < k for i in l) / len(l) for k in (1, 3, 5)]
        mrr = sum(1 / (i + 1) for i in l if i < 10) / len(l)
        print(f'| {nombre} | {r[0]:.3f} | {r[1]:.3f} | {r[2]:.3f} | {mrr:.3f} | '
              f'{"" if ms is None else f"{ms:.0f} ms"} |', flush=True)

    print(f'{len(fr)} fragmentos, {len(pr)} preguntas\n'
          '| Modelo | r@1 | r@3 | r@5 | MRR | por pregunta |\n|---|---|---|---|---|---|')
    nota('palabras', lambda j, q: q['palabras'])
    mejores = {}
    for m in modelos:
        tipo, nombre, fichero = m.split(':', 2)
        if tipo != 'emb':
            continue
        cache = f'{ruta}.{os.path.basename(fichero)}.json'
        if os.path.exists(cache):
            vf, vq, ms = json.load(open(cache))
        else:
            p, pu = servidor(exe, fichero, '--embeddings')
            fq, ff = FORMATOS[nombre.split('-')[0]]
            def emb(ts, n=16):
                r = []
                for i in range(0, len(ts), n):
                    # Lo que no cabe en el modelo (512 tokens en e5) se recorta.
                    for tope in (1600, 1000, 600, 400):
                        try:
                            v = pedir(pu, '/v1/embeddings', {'input': [t[:tope] for t in ts[i:i + n]]})['data']
                            break
                        except urllib.error.HTTPError:
                            pass
                    r += [x['embedding'] for x in sorted(v, key=lambda x: x['index'])]
                return r
            t = time.time()
            vf = emb([ff.format(c=f['contexto'], t=f['texto'])[:1600] for f in fr])
            tf = (time.time() - t) / len(fr) * 1000
            t = time.time()
            vq = emb([fq.format(t=q['pregunta']) for q in pr], 1)
            ms = (time.time() - t) / len(pr) * 1000
            p.kill()
            print(f'<!-- {nombre}: {tf:.0f} ms por fragmento -->')
            json.dump([vf, vq, ms], open(cache, 'w'))
        import numpy as np
        a, b = np.array(vf), np.array(vq)
        a /= np.linalg.norm(a, axis=1, keepdims=True)
        b /= np.linalg.norm(b, axis=1, keepdims=True)
        sim = b @ a.T
        orden = {}

        def denso(j, q):
            if j not in orden:
                orden[j] = [fr[i]['id'] for i in (-sim[j]).argsort()[:20]]
            return orden[j]
        nota(nombre, denso, ms)
        nota(f'{nombre} + palabras', lambda j, q: fusion(q['palabras'], denso(j, q)), ms)
        mejores[nombre] = [fusion(q['palabras'], denso(j, q))[:20] for j, q in enumerate(pr)]
    for m in modelos:
        tipo, nombre, fichero = m.split(':', 2)
        if tipo != 'rr':
            continue
        p, pu = servidor(exe, fichero, '--rerank', '--pooling', 'rank')
        for base, cand in [('palabras', [q['palabras'] for q in pr]), *mejores.items()]:
            for n in (10,):
                t, sal = time.time(), []
                for j, q in enumerate(pr):
                    c = cand[j][:n]
                    if not c:
                        sal.append([])
                        continue
                    r = pedir(pu, '/v1/rerank', {'query': q['pregunta'], 'documents': [
                        (porid[x]['contexto'] + '\n' + porid[x]['texto'])[:1600] for x in c]})['results']
                    orden = [c[x['index']] for x in sorted(r, key=lambda x: -x['relevance_score'])]
                    sal.append(orden + cand[j][n:])
                nota(f'{base} + palabras → {nombre} ({n})', lambda j, q: sal[j], (time.time() - t) / len(pr) * 1000)
        p.kill()


main()
