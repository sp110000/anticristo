/* Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
 * Software propietario: ver el fichero LICENSE en la raíz del repositorio. */
#include "guardian.h"

#include <math.h>
#include <stddef.h>

#define SELLO 0x47554152u /* "GUAR": distingue una memoria sin iniciar o pisada */
#define QUIETO 0.05f      /* m/s por debajo de los que se considera parado */

static float menor(float a, float b) { return a < b ? a : b; }
static float mayor(float a, float b) { return a > b ? a : b; }
static float acota(float v, float a, float b) { return v < a ? a : (v > b ? b : v); }
static float largo(float x, float y) { return sqrtf(x * x + y * y); }
static int vale(float v) { return isfinite(v) != 0; }

/* Distancia de un punto a un segmento. */
static float a_segmento(float px, float py, guardian_punto a, guardian_punto b) {
  const float dx = b.x - a.x, dy = b.y - a.y, l2 = dx * dx + dy * dy;
  const float k = l2 > 0.0f ? acota(((px - a.x) * dx + (py - a.y) * dy) / l2, 0.0f, 1.0f) : 0.0f;
  return largo(px - (a.x + k * dx), py - (a.y + k * dy));
}

static float giro(guardian_punto a, guardian_punto b, guardian_punto c) {
  return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
}

static int se_cruzan(guardian_punto a, guardian_punto b, guardian_punto c, guardian_punto d) {
  const float p = giro(a, b, c), q = giro(a, b, d), r = giro(c, d, a), s = giro(c, d, b);
  return ((p > 0.0f) != (q > 0.0f)) && ((r > 0.0f) != (s > 0.0f));
}

static float entre_segmentos(guardian_punto a, guardian_punto b, guardian_punto c,
                             guardian_punto d) {
  if (se_cruzan(a, b, c, d)) return 0.0f;
  return menor(menor(a_segmento(a.x, a.y, c, d), a_segmento(b.x, b.y, c, d)),
               menor(a_segmento(c.x, c.y, a, b), a_segmento(d.x, d.y, a, b)));
}

static int dentro(const guardian_limites *l, float x, float y) {
  int si = 0;
  for (int32_t i = 0, j = l->vertices - 1; i < l->vertices; j = i++) {
    const guardian_punto a = l->zona[i], b = l->zona[j];
    if ((a.y > y) != (b.y > y) && x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x) si = !si;
  }
  return si;
}

/* Lo que falta hasta lo prohibido a lo largo de un tramo; negativo si lo pisa. */
static float holgura(const guardian_limites *l, float ax, float ay, float bx, float by) {
  const guardian_punto a = {ax, ay}, b = {bx, by};
  float h = INFINITY;
  if (!dentro(l, ax, ay) || !dentro(l, bx, by)) return -1.0f;
  for (int32_t i = 0, j = l->vertices - 1; i < l->vertices; j = i++) {
    const float d = entre_segmentos(a, b, l->zona[j], l->zona[i]);
    if (d <= 0.0f) return -1.0f;
    h = menor(h, d);
  }
  for (int32_t i = 0; i < l->prohibidas; i++) {
    h = menor(h, a_segmento(l->prohibida[i].x, l->prohibida[i].y, a, b) - l->prohibida[i].radio);
  }
  return h;
}

/* Metros que recorre hasta pararse, y la velocidad con la que se para en esos metros.
 * [viejo]: segundos que tiene ya el estado; se suman a la reacción. */
static float distancia(const guardian_limites *l, float v, float viejo) {
  return v * (l->reaccion + viejo) + v * v / (2.0f * l->frenada);
}

static float velocidad_para(const guardian_limites *l, float d, float viejo) {
  const float r = l->reaccion + viejo;
  if (d <= 0.0f) return 0.0f;
  return l->frenada * (sqrtf(r * r + 2.0f * d / l->frenada) - r);
}

/* Un ala fija no se para: tiene que quedarle sitio para girar a un lado o al otro, empiece a
 * girar ahora o cuando acabe la reacción. */
static float holgura_giro(guardian *g, float v, float viejo) {
  const guardian_limites *l = &g->lim;
  const guardian_estado *e = &g->est;
  const float ux = e->vx / v, uy = e->vy / v, r = l->radio_giro, k = l->reaccion + viejo;
  const float px = e->x + e->vx * k, py = e->y + e->vy * k;
  const float izq = holgura(l, e->x - uy * r, e->y + ux * r, px - uy * r, py + ux * r) - r;
  const float der = holgura(l, e->x + uy * r, e->y - ux * r, px + uy * r, py - ux * r) - r;
  if (g->retirado == 0) g->lado = izq >= der ? 1 : -1; /* retirándose ya no se cambia de idea */
  return menor(holgura(l, e->x, e->y, px, py), mayor(izq, der));
}

static float gasto(const guardian_limites *l, float metros) {
  return metros * 0.001f * l->bateria_por_km;
}

static guardian_accion retira(guardian *g, uint32_t motivo) {
  g->retirado = 1;
  g->motivos |= motivo;
  return GUARDIAN_RETIRA;
}

static float edad(const guardian *g, uint32_t ahora) {
  return (float)(ahora - g->est.t) * 0.001f;
}

static int listo(const guardian *g) { return g != NULL && g->sello == SELLO; }

int32_t guardian_tamano(void) { return (int32_t)sizeof(guardian); }
int32_t guardian_tamano_limites(void) { return (int32_t)sizeof(guardian_limites); }

int32_t guardian_vuelta_libre(const guardian *g) {
  if (!listo(g) || g->hay_estado == 0) return 0;
  return holgura(&g->lim, g->est.x, g->est.y, 0.0f, 0.0f) > 0.0f;
}

uint32_t guardian_motivos(const guardian *g) {
  return listo(g) ? g->motivos : (uint32_t)GUARDIAN_SIN_INICIAR;
}

int32_t guardian_lado(const guardian *g) { return listo(g) ? g->lado : 0; }

static int32_t revisa(const guardian_limites *l) {
  if (!(vale(l->vel_max) && l->vel_max > 0.0f && l->vel_max <= 100.0f)) return 1;
  if (!(vale(l->frenada) && l->frenada >= 0.1f && l->frenada <= 30.0f)) return 2;
  if (!(vale(l->reaccion) && l->reaccion >= 0.0f && l->reaccion <= 10.0f)) return 3;
  if (!(vale(l->margen) && l->margen >= 0.0f && l->margen <= 1000.0f)) return 4;
  if (l->vuela != 0 &&
      !(vale(l->altura_min) && vale(l->altura_max) && l->altura_min >= 0.0f &&
        l->altura_max > l->altura_min && l->altura_max <= 5000.0f && vale(l->vel_max_z) &&
        l->vel_max_z > 0.0f)) {
    return 5;
  }
  if (l->puede_parar == 0 && !(vale(l->radio_giro) && l->radio_giro > 0.0f)) return 6;
  if (!(vale(l->bateria_min) && l->bateria_min >= 0.0f && l->bateria_min < 1.0f)) return 7;
  if (!(vale(l->bateria_por_km) && l->bateria_por_km >= 0.0f && l->bateria_por_km <= 1.0f)) return 8;
  if (!vale(l->vel_sin_sensor)) return 9;
  if (l->caduca_estado == 0u || l->caduca_estado > 60000u) return 10;
  if (l->caduca_orden == 0u || l->caduca_orden > 60000u) return 11;
  if (l->vertices < 3 || l->vertices > GUARDIAN_VERTICES) return 12;
  if (l->prohibidas < 0 || l->prohibidas > GUARDIAN_PROHIBIDAS) return 13;
  float area = 0.0f;
  for (int32_t i = 0, j = l->vertices - 1; i < l->vertices; j = i++) {
    const guardian_punto a = l->zona[j], b = l->zona[i];
    if (!vale(b.x) || !vale(b.y) || largo(b.x, b.y) > 50000.0f) return 14;
    area += a.x * b.y - b.x * a.y;
    /* Una zona que se cruza a sí misma no dice qué queda dentro. */
    for (int32_t k = i + 1; k < l->vertices; k++) {
      if (k == j || (k + 1) % l->vertices == j) continue;
      if (se_cruzan(a, b, l->zona[k], l->zona[(k + 1) % l->vertices])) return 15;
    }
  }
  if (!(fabsf(area) >= 2.0f)) return 16;
  for (int32_t i = 0; i < l->prohibidas; i++) {
    const guardian_circulo c = l->prohibida[i];
    if (!vale(c.x) || !vale(c.y) || !vale(c.radio) || c.radio <= 0.0f) return 17;
  }
  return 0;
}

int32_t guardian_inicia(guardian *g, const guardian_limites *lim, uint32_t ahora) {
  if (g == NULL) return -1;
  g->sello = 0u;
  g->motivos = GUARDIAN_SIN_INICIAR;
  g->hay_estado = 0;
  g->retirado = 1;
  if (lim == NULL) return -1;
  const int32_t mal = revisa(lim);
  if (mal != 0) return mal;
  g->lim = *lim;
  g->t_armado = ahora;
  g->motivos = 0u;
  g->retirado = 0;
  g->lado = 0;
  g->en_camino = 0;
  g->sello = SELLO;
  return 0;
}

static int estado_vale(const guardian *g, const guardian_estado *e, uint32_t ahora) {
  if (e == NULL) return 0;
  if (!vale(e->x) || !vale(e->y) || !vale(e->z) || !vale(e->vx) || !vale(e->vy) || !vale(e->vz) ||
      !vale(e->bateria) || !vale(e->libre)) {
    return 0;
  }
  if (e->bateria < 0.0f || e->bateria > 1.01f) return 0;
  if ((int32_t)(ahora - e->t) < 0) return 0;                       /* del futuro */
  return g->hay_estado == 0 || (int32_t)(e->t - g->est.t) >= 0;    /* repetido de antes */
}

/* Lo que obliga a retirarse con el último estado bueno. */
static uint32_t peligros(guardian *g, uint32_t ahora) {
  const guardian_limites *l = &g->lim;
  const guardian_estado *e = &g->est;
  uint32_t m = 0u;
  if (g->hay_estado == 0 || ahora - e->t > l->caduca_estado) return GUARDIAN_ESTADO_VIEJO;
  const float viejo = edad(g, ahora);
  if (e->paro != 0) m |= GUARDIAN_PARO;
  if (l->duracion_max != 0u && ahora - g->t_armado > l->duracion_max) m |= GUARDIAN_TIEMPO;
  const float v = largo(e->vx, e->vy);
  if (v > 1.3f * l->vel_max) m |= GUARDIAN_VELOCIDAD;
  if (l->puede_parar != 0 || v < 1.0f) {
    const float k = v > QUIETO ? distancia(l, v, viejo) / v : 0.0f;
    if (holgura(l, e->x, e->y, e->x + e->vx * k, e->y + e->vy * k) <
        (v > QUIETO ? 0.5f * l->margen : 0.0f)) {
      m |= GUARDIAN_ZONA;
    }
  } else if (holgura_giro(g, v, viejo) < l->margen) {
    m |= GUARDIAN_ZONA;
  }
  if (l->vuela != 0) {
    const float sube = mayor(e->vz, 0.0f);
    if (e->z + distancia(l, sube, viejo) > l->altura_max) m |= GUARDIAN_ALTURA;
  }
  if (e->bateria < l->bateria_min + gasto(l, largo(e->x, e->y))) m |= GUARDIAN_BATERIA;
  return m;
}

guardian_accion guardian_vigila(guardian *g, const guardian_estado *e, uint32_t ahora) {
  if (!listo(g)) return GUARDIAN_RETIRA;
  int malo = 0;
  if (e != NULL) {
    malo = !estado_vale(g, e, ahora);
    if (!malo) {
      g->est = *e;
      g->hay_estado = 1;
    }
  }
  if (g->retirado == 0) g->motivos = malo ? GUARDIAN_DATO_INVALIDO : 0u;
  const uint32_t m = peligros(g, ahora);
  if (m != 0u || g->retirado != 0) return retira(g, m);
  if (malo) return GUARDIAN_FRENA;
  const float v = largo(g->est.vx, g->est.vy);
  if (g->lim.puede_parar != 0 && g->est.libre >= 0.0f && v > QUIETO &&
      distancia(&g->lim, v, edad(g, ahora)) > g->est.libre) {
    g->motivos |= GUARDIAN_OBSTACULO;
    return GUARDIAN_FRENA;
  }
  return GUARDIAN_PASA;
}

static guardian_accion frena(guardian *g, guardian_velocidad *o, uint32_t motivo) {
  g->motivos |= motivo;
  if (o != NULL) o->vx = o->vy = o->vz = 0.0f;
  return GUARDIAN_FRENA;
}

/* Con esta holgura se puede ir; quien ya está dentro del margen solo puede salir. */
static int basta(const guardian_limites *l, float h, float aqui, float alli) {
  if (h >= l->margen) return 1;
  return h > 0.0f && aqui < l->margen && h >= aqui - 1e-3f && alli > aqui;
}

static int tramo_vale(const guardian_limites *l, float ax, float ay, float bx, float by) {
  return basta(l, holgura(l, ax, ay, bx, by), holgura(l, ax, ay, ax, ay),
               holgura(l, bx, by, bx, by));
}

/* Olvida las órdenes que el vehículo ya ha tenido tiempo de cumplir. */
static void olvida(guardian *g, uint32_t ahora) {
  const float vida = (g->lim.reaccion + edad(g, ahora)) * 1000.0f;
  int32_t n = 0;
  for (int32_t i = 0; i < g->en_camino; i++) {
    if ((float)(ahora - g->orden[i].t) <= vida) g->orden[n++] = g->orden[i];
  }
  g->en_camino = n;
}

/* Contorno convexo de unos puntos, que se ordenan. [salida] necesita n + 1 sitios. */
static int32_t contorno(guardian_punto *p, int32_t n, guardian_punto *salida) {
  int32_t m = 0;
  for (int32_t i = 1; i < n; i++) {
    const guardian_punto q = p[i];
    int32_t j = i;
    while (j > 0 && (p[j - 1].x > q.x || (p[j - 1].x >= q.x && p[j - 1].y > q.y))) {
      p[j] = p[j - 1];
      j--;
    }
    p[j] = q;
  }
  for (int32_t i = 0; i < n; i++) {
    while (m >= 2 && giro(salida[m - 2], salida[m - 1], p[i]) <= 0.0f) m--;
    salida[m++] = p[i];
  }
  const int32_t abajo = m + 1;
  for (int32_t i = n - 2; i >= 0; i--) {
    while (m >= abajo && giro(salida[m - 2], salida[m - 1], p[i]) <= 0.0f) m--;
    salida[m++] = p[i];
  }
  return m > 1 ? m - 1 : 1;
}

/* ¿Cabe todo lo que puede pasar si se da esta orden y a la siguiente se frena?
 *
 * La velocidad persigue a la orden, así que no sale del contorno de {0, la de ahora, las que
 * van en camino, la nueva}; y de cada una se para en |v|·(reacción + |v|/2a) como mucho. */
static int cabe(const guardian *g, float vx, float vy, float viejo) {
  const guardian_limites *l = &g->lim;
  const guardian_estado *e = &g->est;
  guardian_punto p[GUARDIAN_EN_CAMINO + 3], c[GUARDIAN_EN_CAMINO + 4];
  int32_t n = 0;
  float tope = 0.0f;
  p[n++] = (guardian_punto){0.0f, 0.0f};
  p[n++] = (guardian_punto){e->vx, e->vy};
  p[n++] = (guardian_punto){vx, vy};
  for (int32_t i = 0; i < g->en_camino; i++) {
    p[n++] = (guardian_punto){g->orden[i].vx, g->orden[i].vy};
  }
  for (int32_t i = 0; i < n; i++) tope = mayor(tope, largo(p[i].x, p[i].y));
  const float k = tope > QUIETO ? distancia(l, tope, viejo) / tope : 0.0f;
  for (int32_t i = 0; i < n; i++) {
    p[i].x = e->x + p[i].x * k;
    p[i].y = e->y + p[i].y * k;
  }
  n = contorno(p, n, c);
  float h = INFINITY;
  for (int32_t i = 0; i < n; i++) {
    const guardian_punto q = c[(i + 1) % n];
    h = menor(h, holgura(l, c[i].x, c[i].y, q.x, q.y));
  }
  /* Un círculo prohibido entero dentro del contorno no toca ningún lado. */
  for (int32_t i = 0; n >= 3 && i < l->prohibidas; i++) {
    const guardian_punto q = {l->prohibida[i].x, l->prohibida[i].y};
    int fuera = 0;
    for (int32_t j = 0; j < n; j++) fuera |= giro(c[j], c[(j + 1) % n], q) < 0.0f;
    if (!fuera) return 0;
  }
  const float bx = e->x + vx * k, by = e->y + vy * k;
  return basta(l, h, holgura(l, e->x, e->y, e->x, e->y), holgura(l, bx, by, bx, by));
}

guardian_accion guardian_mira_velocidad(guardian *g, guardian_velocidad *o, uint32_t ahora) {
  if (o == NULL) return GUARDIAN_RETIRA;
  if (!listo(g)) {
    o->vx = o->vy = o->vz = 0.0f;
    return GUARDIAN_RETIRA;
  }
  const guardian_limites *l = &g->lim;
  const uint32_t m = peligros(g, ahora);
  if (m != 0u || g->retirado != 0) {
    o->vx = o->vy = o->vz = 0.0f;
    return retira(g, m);
  }
  if (!vale(o->vx) || !vale(o->vy) || !vale(o->vz) || l->puede_parar == 0) {
    return frena(g, o, GUARDIAN_DATO_INVALIDO);
  }
  if (ahora - o->t > l->caduca_orden) return frena(g, o, GUARDIAN_ORDEN_VIEJA);

  uint32_t motivo = 0u;
  const float pedida = largo(o->vx, o->vy);
  float v = pedida;
  if (v > l->vel_max) {
    v = l->vel_max;
    motivo |= GUARDIAN_VELOCIDAD;
  }
  const guardian_estado *e = &g->est;
  const float viejo = edad(g, ahora);
  if (l->vel_sin_sensor >= 0.0f) {
    const float tope = e->libre < 0.0f ? l->vel_sin_sensor
                                       : velocidad_para(l, e->libre - l->margen, viejo);
    if (v > tope) {
      v = tope;
      motivo |= GUARDIAN_OBSTACULO;
    }
  }
  olvida(g, ahora);
  if (v > QUIETO && g->en_camino == GUARDIAN_EN_CAMINO) {
    /* Demasiados cambios sin cumplir: se repite la última, que ya está contada. */
    const guardian_velocidad u = g->orden[g->en_camino - 1];
    motivo |= GUARDIAN_VELOCIDAD;
    o->vx = u.vx;
    o->vy = u.vy;
    v = largo(u.vx, u.vy);
  } else if (v > QUIETO) {
    const float ux = o->vx / pedida, uy = o->vy / pedida;
    if (!cabe(g, ux * v, uy * v, viejo)) {
      float bien = 0.0f, mal = v;
      motivo |= GUARDIAN_ZONA;
      for (int i = 0; i < 10; i++) {
        const float medio = 0.5f * (bien + mal);
        if (cabe(g, ux * medio, uy * medio, viejo)) {
          bien = medio;
        } else {
          mal = medio;
        }
      }
      v = bien;
    }
    o->vx = ux * v;
    o->vy = uy * v;
  } else {
    o->vx = o->vy = 0.0f;
  }
  if (v > QUIETO) {
    guardian_velocidad *u = g->en_camino > 0 ? &g->orden[g->en_camino - 1] : NULL;
    if (u == NULL || fabsf(u->vx - o->vx) + fabsf(u->vy - o->vy) > 1e-3f) {
      u = &g->orden[g->en_camino++];
      u->vx = o->vx;
      u->vy = o->vy;
      u->vz = 0.0f;
    }
    u->t = ahora;
  }
  const float vz = o->vz;
  if (l->vuela != 0) {
    const float arriba = menor(l->vel_max_z, velocidad_para(l, l->altura_max - e->z, viejo));
    const float abajo = menor(l->vel_max_z, velocidad_para(l, e->z - l->altura_min, viejo));
    o->vz = acota(vz, -abajo, arriba);
    if (fabsf(o->vz) < fabsf(vz)) motivo |= GUARDIAN_ALTURA;
  } else {
    o->vz = 0.0f;
  }
  g->motivos |= motivo;
  if (motivo == 0u) return GUARDIAN_PASA;
  const int nada = largo(o->vx, o->vy) <= QUIETO && fabsf(o->vz) <= QUIETO;
  return nada && (pedida > QUIETO || fabsf(vz) > QUIETO) ? frena(g, o, 0u) : GUARDIAN_RECORTA;
}

guardian_accion guardian_mira_punto(guardian *g, float x, float y, float z, float velocidad,
                                    uint32_t ahora) {
  if (!listo(g)) return GUARDIAN_RETIRA;
  const guardian_limites *l = &g->lim;
  const uint32_t m = peligros(g, ahora);
  if (m != 0u || g->retirado != 0) return retira(g, m);
  if (!vale(x) || !vale(y) || !vale(z) || !vale(velocidad)) {
    return frena(g, NULL, GUARDIAN_DATO_INVALIDO);
  }
  const guardian_estado *e = &g->est;
  uint32_t motivo = 0u;
  if (velocidad <= 0.0f || velocidad > l->vel_max) motivo |= GUARDIAN_VELOCIDAD;
  if (!tramo_vale(l, e->x, e->y, x, y)) motivo |= GUARDIAN_ZONA;
  if (l->puede_parar == 0 && holgura(l, x, y, x, y) < l->radio_giro + l->margen) {
    motivo |= GUARDIAN_ZONA; /* esperará dando vueltas alrededor */
  }
  if (l->vuela != 0 && (z < l->altura_min || z > l->altura_max)) motivo |= GUARDIAN_ALTURA;
  const float camino = largo(x - e->x, y - e->y) + largo(x, y);
  if (e->bateria < l->bateria_min + gasto(l, camino)) motivo |= GUARDIAN_BATERIA;
  return motivo == 0u ? GUARDIAN_PASA : frena(g, NULL, motivo);
}

int32_t guardian_rearma(guardian *g, uint32_t ahora) {
  if (!listo(g)) return -1;
  const uint32_t antes = g->t_armado;
  g->t_armado = ahora;
  if (peligros(g, ahora) != 0u) {
    g->t_armado = antes;
    return 1;
  }
  g->retirado = 0;
  g->motivos = 0u;
  return 0;
}
