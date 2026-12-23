// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// anticristo_js.c — ejecuta JavaScript de un proyecto en una VM QuickJS sin
// acceso al anfitrión: no se enlaza quickjs-libc, así que no hay ficheros, red,
// procesos ni módulos. Con límites de memoria, pila y tiempo.
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "quickjs.h"
#include "quickjs-c-atomics.h"

#if defined(_WIN32)
#include <windows.h>
#define AJS_API __declspec(dllexport)
static int64_t ahora_ms(void) { return (int64_t)GetTickCount64(); }
#else
#include <time.h>
#define AJS_API __attribute__((visibility("default")))
static int64_t ahora_ms(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}
#endif

#define AJS_ABI 1

typedef struct {
  int64_t limite;
  volatile int32_t *cancelar;
  int agotado;
} Control;

static int interrumpir(JSContext *ctx, void *opaco) {
  Control *c = opaco;
  (void)ctx;
  if (*c->cancelar || ahora_ms() > c->limite) c->agotado = 1;
  return c->agotado;
}

static void copiar(JSContext *ctx, JSValueConst v, char *out, int32_t cap) {
  const char *s = JS_ToCString(ctx, v);
  if (!s) {
    JS_FreeValue(ctx, JS_GetException(ctx));
    snprintf(out, cap, "Error sin descripción");
    return;
  }
  size_t n = strlen(s);
  if (n >= (size_t)cap) {
    n = (size_t)cap - 1;
    // No cortar un carácter UTF-8 por la mitad.
    while (n > 0 && ((unsigned char)s[n] & 0xC0) == 0x80) n--;
  }
  memcpy(out, s, n);
  out[n] = 0;
  JS_FreeCString(ctx, s);
}

AJS_API int32_t ajs_abi(void) { return AJS_ABI; }
AJS_API const char *ajs_version(void) { return JS_GetVersion(); }

// Evalúa `codigo`, vacía la cola de promesas y escribe en `out` el valor de
// `globalThis.__informe`. 0 = correcto, 1 = excepción (su texto en `out`),
// 2 = tiempo agotado o cancelado, 3 = no se pudo crear la VM.
// `cancelar` se consulta desde la VM: ponerlo a 1 desde otro hilo la detiene.
AJS_API int32_t ajs_run(const char *codigo, int64_t memoria, int32_t ms,
                        volatile int32_t *cancelar, char *out, int32_t cap) {
  if (!codigo || !out || cap < 2 || !cancelar) return 3;
  out[0] = 0;
  JSRuntime *rt = JS_NewRuntime();
  if (!rt) return 3;
  JS_SetMemoryLimit(rt, (size_t)memoria);
  JS_SetMaxStackSize(rt, 256 * 1024);
  Control control = {ahora_ms() + ms, cancelar, 0};
  JS_SetInterruptHandler(rt, interrumpir, &control);
  JSContext *ctx = JS_NewContext(rt);
  if (!ctx) {
    JS_FreeRuntime(rt);
    return 3;
  }
  int32_t estado = 0;
  JSValue v = JS_Eval(ctx, codigo, strlen(codigo), "pruebas", JS_EVAL_TYPE_GLOBAL);
  if (JS_IsException(v)) {
    JSValue e = JS_GetException(ctx);
    copiar(ctx, e, out, cap);
    JS_FreeValue(ctx, e);
    estado = 1;
  }
  JS_FreeValue(ctx, v);
  while (estado == 0 && !control.agotado) {
    JSContext *cual = NULL;
    int r = JS_ExecutePendingJob(rt, &cual);
    if (r == 0) break;
    if (r < 0 && cual) {
      JSValue e = JS_GetException(cual);
      copiar(cual, e, out, cap);
      JS_FreeValue(cual, e);
      estado = 1;
    }
    interrumpir(ctx, &control);
  }
  if (control.agotado) {
    estado = 2;
  } else if (estado == 0) {
    JSValue g = JS_GetGlobalObject(ctx);
    JSValue inf = JS_GetPropertyStr(ctx, g, "__informe");
    copiar(ctx, inf, out, cap);
    JS_FreeValue(ctx, inf);
    JS_FreeValue(ctx, g);
  }
  JS_FreeContext(ctx);
  JS_FreeRuntime(rt);
  return estado;
}
