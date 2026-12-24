// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/puente_py.dart
//
// Acompañante de una aplicación en ejecución. Corre DENTRO del aislamiento, con
// el Python del sistema, y es lo único que habla con la app a través de un
// socket Unix que escucha la app fuera: el código aislado nunca escribe en una
// carpeta que la app lea después.
//   C  control: puertos abiertos y archivos cambiados
//   T  túnel a un puerto de la aplicación (que no tiene red)
//   F  imagen de la pantalla virtual, si la aplicación abre ventanas
//   E  ratón y teclado para esa pantalla

const puentePy = r'''
import ctypes, json, os, pty, signal, socket, struct, subprocess, sys, termios, threading, time, zlib

RUTA = '/puente/s'

def conecta(tipo):
    s = socket.socket(socket.AF_UNIX)
    s.connect(RUTA)
    s.sendall(tipo.encode() + b'\n')
    return s

def pantalla():
    # Proceso aparte: Xlib termina el proceso si pierde el servidor.
    os.makedirs('/tmp/fb', exist_ok=True)
    subprocess.Popen(['/usr/bin/Xvfb', ':9', '-screen', '0', '1024x720x24', '-fbdir', '/tmp/fb',
                      '-nolisten', 'tcp', '-ac'], stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(100):
        if os.path.exists('/tmp/.X11-unix/X9'):
            break
        time.sleep(.05)
    X = ctypes.CDLL('libX11.so.6')
    T = ctypes.CDLL('libXtst.so.6')
    P, U, I = ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int
    X.XOpenDisplay.restype = P
    X.XOpenDisplay.argtypes = [ctypes.c_char_p]
    X.XDefaultRootWindow.restype = U
    X.XDefaultRootWindow.argtypes = [P]
    X.XQueryTree.argtypes = [P, U, P, P, P, P]
    X.XFree.argtypes = [P]
    X.XSync.argtypes = X.XFlush.argtypes = [P, I]
    X.XGetWindowAttributes.argtypes = [P, U, P]
    X.XSetInputFocus.argtypes = [P, U, I, U]
    X.XKeysymToKeycode.argtypes = [P, U]
    X.XKeysymToKeycode.restype = ctypes.c_ubyte
    X.XChangeKeyboardMapping.argtypes = [P, I, I, P, I]
    T.XTestFakeMotionEvent.argtypes = [P, I, I, I, U]
    T.XTestFakeButtonEvent.argtypes = [P, ctypes.c_uint, I, U]
    T.XTestFakeKeyEvent.argtypes = [P, ctypes.c_uint, I, U]
    ERR = ctypes.CFUNCTYPE(I, P, P)
    nada = ERR(lambda d, e: 0)
    X.XSetErrorHandler.argtypes = [ERR]
    X.XSetErrorHandler(nada)
    d = X.XOpenDisplay(b':9')
    if not d:
        os._exit(0)
    raiz = X.XDefaultRootWindow(d)
    cerrojo = threading.Lock()

    def ventanas():
        r, p, n = U(), U(), ctypes.c_uint()
        h = ctypes.POINTER(U)()
        if not X.XQueryTree(d, raiz, ctypes.byref(r), ctypes.byref(p), ctypes.byref(h), ctypes.byref(n)):
            return []
        out = []
        for i in range(n.value):
            a = (ctypes.c_byte * 256)()
            if X.XGetWindowAttributes(d, h[i], a):
                x, y, w, al = struct.unpack_from('iiii', a, 0)
                if struct.unpack_from('i', a, 92)[0] == 2 and w > 8 and al > 8:
                    out.append(h[i])
        if h:
            X.XFree(h)
        return out

    def eventos():
        libre = 255
        for l in conecta('E').makefile('r', encoding='utf-8'):
            e = json.loads(l)
            with cerrojo:
                if 'm' in e:
                    T.XTestFakeMotionEvent(d, -1, int(e['m'][0]), int(e['m'][1]), 0)
                if 'b' in e:
                    if e['b'][1]:
                        v = ventanas()
                        if v:
                            X.XSetInputFocus(d, v[-1], 2, 0)
                    T.XTestFakeButtonEvent(d, int(e['b'][0]), int(e['b'][1]), 0)
                if 'k' in e:
                    c = X.XKeysymToKeycode(d, int(e['k'][0]))
                    if c:
                        T.XTestFakeKeyEvent(d, c, int(e['k'][1]), 0)
                if 't' in e:
                    for ch in e['t']:
                        o = ord(ch)
                        ks = o if o < 256 else 0x1000000 + o
                        X.XChangeKeyboardMapping(d, libre, 2, (U * 2)(ks, ks), 1)
                        X.XSync(d, 0)
                        time.sleep(.02)
                        T.XTestFakeKeyEvent(d, libre, 1, 0)
                        T.XTestFakeKeyEvent(d, libre, 0, 0)
                        X.XSync(d, 0)
                        time.sleep(.02)
                X.XSync(d, 0)

    threading.Thread(target=eventos, daemon=True).start()
    fb = open('/tmp/fb/Xvfb_screen0', 'rb')
    cab = struct.unpack('>25I', fb.read(100))
    inicio, w, h, linea = cab[0] + cab[19] * 12, cab[4], cab[5], cab[12]
    s, antes = None, None
    while True:
        with cerrojo:
            hay = bool(ventanas())
        if hay or s:
            fb.seek(inicio)
            t = bytearray(fb.read(linea * h))
            t[3::4] = b'\xff' * (len(t) // 4)
            c = zlib.crc32(t)
            if c != antes:
                antes = c
                s = s or conecta('F')
                z = zlib.compress(bytes(t), 1)
                s.sendall(struct.pack('>III', w, h, len(z)) + z)
        time.sleep(.12)

def tubo(a, b):
    try:
        while True:
            x = a.recv(65536)
            if not x:
                break
            b.sendall(x)
    except OSError:
        pass
    try:
        b.shutdown(socket.SHUT_WR)
    except OSError:
        pass

def tunel(n, puerto):
    fuera = conecta('T %d' % n)
    try:
        dentro = socket.create_connection(('127.0.0.1', puerto), 5)
    except OSError:
        try:
            dentro = socket.create_connection(('::1', puerto), 5)
        except OSError:
            fuera.close()
            return
    dentro.settimeout(None)
    threading.Thread(target=tubo, args=(dentro, fuera), daemon=True).start()
    tubo(fuera, dentro)

def ordenes(c):
    for l in c.makefile('r', encoding='utf-8'):
        e = json.loads(l)
        if 'abre' in e:
            threading.Thread(target=tunel, args=(e['id'], e['abre']), daemon=True).start()
        elif 'archivo' in e:
            r = os.path.join('/work', e['archivo'])
            try:
                if e['texto'] is None:
                    os.remove(r)
                else:
                    os.makedirs(os.path.dirname(r), exist_ok=True)
                    with open(r, 'w', encoding='utf-8', newline='') as f:
                        f.write(e['texto'])
            except OSError:
                pass

def puertos():
    out = set()
    for f in ('/proc/net/tcp', '/proc/net/tcp6'):
        try:
            for l in open(f).read().split('\n')[1:]:
                x = l.split()
                if len(x) > 3 and x[3] == '0A':
                    out.add(int(x[1].rsplit(':', 1)[1], 16))
        except OSError:
            pass
    return sorted(out)

def vigila(c):
    antes = []
    while True:
        p = puertos()
        if p != antes:
            antes = p
            c.sendall((json.dumps({'puertos': p}) + '\n').encode())
        time.sleep(.25)

def main():
    if sys.argv[1] == '1':
        if os.fork() == 0:
            try:
                pantalla()
            finally:
                os._exit(0)
        for _ in range(60):
            if os.path.exists('/tmp/.X11-unix/X9'):
                break
            time.sleep(.05)
        os.environ['DISPLAY'] = ':9'
    c = conecta('C')
    threading.Thread(target=ordenes, args=(c,), daemon=True).start()
    threading.Thread(target=vigila, args=(c,), daemon=True).start()
    # Un terminal de verdad: con una tubería, casi ningún programa enseña sus
    # preguntas hasta que termina.
    amo, esclavo = pty.openpty()
    a = termios.tcgetattr(esclavo)
    a[1] &= ~termios.OPOST
    a[3] &= ~termios.ECHO
    termios.tcsetattr(esclavo, termios.TCSANOW, a)
    p = subprocess.Popen(sys.argv[2:], stdin=esclavo, stdout=esclavo, stderr=esclavo, start_new_session=True)
    os.close(esclavo)

    def entrada():
        while True:
            x = os.read(0, 4096)
            if not x:
                return
            os.write(amo, x)

    threading.Thread(target=entrada, daemon=True).start()

    def salida():
        while True:
            try:
                x = os.read(amo, 65536)
            except OSError:
                return
            if not x:
                return
            os.write(1, x)

    h = threading.Thread(target=salida, daemon=True)
    h.start()
    n = p.wait()
    h.join(1)
    os._exit(n if n >= 0 else 128 - n)

main()
''';
