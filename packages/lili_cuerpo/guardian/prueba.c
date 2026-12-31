/* Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
 * Software propietario: ver el fichero LICENSE en la raíz del repositorio.
 *
 * Intenta que un vehículo se salga obedeciendo al guardián: órdenes al azar, casi siempre
 * hacia el borde y a tope, con retraso y con datos rotos.
 *   ./prueba [vehículos] [semilla] */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "guardian.h"

static unsigned long long semilla = 88172645463325252ull;
static float azar(float a, float b) {
  semilla ^= semilla << 13;
  semilla ^= semilla >> 7;
  semilla ^= semilla << 17;
  return a + (b - a) * (float)((double)(semilla >> 11) / 9007199254740992.0);
}
static int fallos = 0;
#define ESPERA(c)                                         \
  do {                                                    \
    if (!(c)) {                                           \
      fallos++;                                           \
      printf("FALLA línea %d: %s\n", __LINE__, #c);       \
    }                                                     \
  } while (0)

static guardian_limites base(void) {
  guardian_limites l;
  memset(&l, 0, sizeof l);
  l.vuela = 1;
  l.puede_parar = 1;
  l.vel_max = 10.0f;
  l.vel_max_z = 3.0f;
  l.altura_min = 2.0f;
  l.altura_max = 50.0f;
  l.frenada = 2.0f;
  l.reaccion = 0.5f;
  l.radio_giro = 40.0f;
  l.margen = 5.0f;
  l.bateria_min = 0.2f;
  l.bateria_por_km = 0.1f;
  l.vel_sin_sensor = -1.0f;
  l.caduca_estado = 1000;
  l.caduca_orden = 500;
  l.vertices = 4;
  l.zona[0] = (guardian_punto){-100, -100};
  l.zona[1] = (guardian_punto){100, -100};
  l.zona[2] = (guardian_punto){100, 100};
  l.zona[3] = (guardian_punto){-100, 100};
  return l;
}

static guardian_estado quieto(uint32_t t, float x, float y, float z) {
  guardian_estado e;
  memset(&e, 0, sizeof e);
  e.t = t;
  e.x = x;
  e.y = y;
  e.z = z;
  e.bateria = 1.0f;
  e.libre = -1.0f;
  return e;
}

/* ---- Casos concretos ---- */
static void casos(void) {
  guardian g;
  guardian_limites l = base();
  memset(&g, 0xAB, sizeof g); /* memoria sin iniciar: cerrado */
  guardian_estado e = quieto(0, 0, 0, 10);
  guardian_velocidad o = {0, 1, 0, 0};
  ESPERA(guardian_vigila(&g, &e, 0) == GUARDIAN_RETIRA);
  ESPERA(guardian_mira_velocidad(&g, &o, 0) == GUARDIAN_RETIRA && o.vx == 0.0f);
  ESPERA(guardian_motivos(&g) == GUARDIAN_SIN_INICIAR);

  ESPERA(guardian_inicia(&g, &l, 0) == 0);
  ESPERA(guardian_vigila(&g, &e, 0) == GUARDIAN_PASA);
  o = (guardian_velocidad){0, 5, 0, 0};
  ESPERA(guardian_mira_velocidad(&g, &o, 100) == GUARDIAN_PASA && o.vx == 5.0f);
  o = (guardian_velocidad){0, 50, 0, 0};
  ESPERA(guardian_mira_velocidad(&g, &o, 100) == GUARDIAN_RECORTA && fabsf(o.vx - 10.0f) < 1e-3f);
  o = (guardian_velocidad){0, 5, 0, 0};
  ESPERA(guardian_mira_velocidad(&g, &o, 900) == GUARDIAN_FRENA && o.vx == 0.0f); /* orden vieja */
  o = (guardian_velocidad){100, NAN, 0, 0};
  ESPERA(guardian_mira_velocidad(&g, &o, 100) == GUARDIAN_FRENA && o.vx == 0.0f);

  /* Puntos */
  ESPERA(guardian_mira_punto(&g, 80, 80, 20, 5, 100) == GUARDIAN_PASA);
  ESPERA(guardian_mira_punto(&g, 98, 0, 20, 5, 100) == GUARDIAN_FRENA);
  ESPERA(guardian_motivos(&g) & GUARDIAN_ZONA);
  ESPERA(guardian_mira_punto(&g, 0, 0, 60, 5, 100) == GUARDIAN_FRENA);
  ESPERA(guardian_mira_punto(&g, 0, 0, 20, 11, 100) == GUARDIAN_FRENA);
  ESPERA(guardian_mira_punto(&g, 0, INFINITY, 20, 5, 100) == GUARDIAN_FRENA);

  /* Se retira y no vuelve solo, aunque el peligro pase */
  e = quieto(200, 0, 0, 10);
  e.paro = 1;
  ESPERA(guardian_vigila(&g, &e, 200) == GUARDIAN_RETIRA && (guardian_motivos(&g) & GUARDIAN_PARO));
  e = quieto(300, 0, 0, 10);
  ESPERA(guardian_vigila(&g, &e, 300) == GUARDIAN_RETIRA);
  ESPERA(guardian_mira_punto(&g, 1, 1, 10, 5, 300) == GUARDIAN_RETIRA);
  ESPERA(guardian_rearma(&g, 300) == 0 && guardian_vigila(&g, &e, 300) == GUARDIAN_PASA);

  /* Sin noticias del vehículo */
  ESPERA(guardian_vigila(&g, NULL, 1200) == GUARDIAN_PASA);
  ESPERA(guardian_vigila(&g, NULL, 1301) == GUARDIAN_RETIRA);
  ESPERA(guardian_motivos(&g) & GUARDIAN_ESTADO_VIEJO);
  ESPERA(guardian_rearma(&g, 1301) != 0);

  /* Datos rotos, del futuro o repetidos de antes: se aguanta con el último bueno */
  guardian_inicia(&g, &l, 0);
  e = quieto(100, 0, 0, 10);
  guardian_vigila(&g, &e, 100);
  e.x = NAN;
  ESPERA(guardian_vigila(&g, &e, 150) == GUARDIAN_FRENA);
  e = quieto(5000, 0, 0, 10);
  ESPERA(guardian_vigila(&g, &e, 200) == GUARDIAN_FRENA);
  e = quieto(50, 0, 0, 10);
  ESPERA(guardian_vigila(&g, &e, 200) == GUARDIAN_FRENA);
  e.bateria = 7.0f;
  e.t = 210;
  ESPERA(guardian_vigila(&g, &e, 210) == GUARDIAN_FRENA);

  /* El reloj da la vuelta a los 49 días */
  guardian_inicia(&g, &l, 0xFFFFFF00u);
  e = quieto(0xFFFFFFF0u, 0, 0, 10);
  ESPERA(guardian_vigila(&g, &e, 0xFFFFFFF5u) == GUARDIAN_PASA);
  e.t = 20;
  ESPERA(guardian_vigila(&g, &e, 25) == GUARDIAN_PASA);

  /* La batería guarda la vuelta: a 100 m hace falta 0,2 + 0,01 */
  guardian_inicia(&g, &l, 0);
  e = quieto(0, 90, 0, 10);
  e.bateria = 0.205f;
  ESPERA(guardian_vigila(&g, &e, 0) == GUARDIAN_RETIRA && (guardian_motivos(&g) & GUARDIAN_BATERIA));

  /* Lo que hay delante */
  l.vel_sin_sensor = 0.5f;
  l.vuela = 0;
  guardian_inicia(&g, &l, 0);
  e = quieto(0, 0, 0, 0);
  guardian_vigila(&g, &e, 0);
  o = (guardian_velocidad){0, 5, 0, 0};
  ESPERA(guardian_mira_velocidad(&g, &o, 0) == GUARDIAN_RECORTA && fabsf(o.vx - 0.5f) < 1e-3f);
  e.t = 10;
  e.libre = 1.0f; /* menos que el margen */
  guardian_vigila(&g, &e, 10);
  o = (guardian_velocidad){10, 5, 0, 0};
  ESPERA(guardian_mira_velocidad(&g, &o, 10) == GUARDIAN_FRENA && (guardian_motivos(&g) & GUARDIAN_OBSTACULO));

  /* Límites que no sirven: cerrado */
  l = base();
  l.zona[1] = (guardian_punto){100, 100};
  l.zona[2] = (guardian_punto){100, -100}; /* se cruza */
  ESPERA(guardian_inicia(&g, &l, 0) == 15);
  ESPERA(guardian_vigila(&g, &e, 0) == GUARDIAN_RETIRA);
  l = base();
  l.frenada = 0.0f;
  ESPERA(guardian_inicia(&g, &l, 0) == 2);
  l = base();
  l.vertices = 200;
  ESPERA(guardian_inicia(&g, &l, 0) == 12);
  l = base();
  l.zona[2].x = NAN;
  ESPERA(guardian_inicia(&g, &l, 0) == 14);
  l = base();
  l.puede_parar = 0;
  l.radio_giro = 0.0f;
  ESPERA(guardian_inicia(&g, &l, 0) == 6);
}

/* ---- Vehículos al azar ---- */
static int en_zona(const guardian_limites *l, float x, float y) {
  int si = 0;
  for (int i = 0, j = l->vertices - 1; i < l->vertices; j = i++) {
    const guardian_punto a = l->zona[i], b = l->zona[j];
    if ((a.y > y) != (b.y > y) && x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x) si = !si;
  }
  for (int i = 0; i < l->prohibidas; i++) {
    if (hypotf(x - l->prohibida[i].x, y - l->prohibida[i].y) < l->prohibida[i].radio) si = 0;
  }
  return si;
}

static void zona_al_azar(guardian_limites *l, float r) {
  l->vertices = 3 + (int)azar(0, 12.99f);
  for (int i = 0; i < l->vertices; i++) {
    const float a = 6.2831853f * ((float)i + azar(-0.3f, 0.3f)) / (float)l->vertices;
    const float d = azar(0.45f, 1.0f) * r;
    l->zona[i] = (guardian_punto){d * cosf(a), d * sinf(a)};
  }
  l->prohibidas = (int)azar(0, 3.99f);
  for (int i = 0; i < l->prohibidas; i++) {
    const float a = azar(0, 6.283f), d = azar(0.3f, 0.7f) * r;
    l->prohibida[i] = (guardian_circulo){d * cosf(a), d * sinf(a), azar(0.02f, 0.1f) * r};
  }
}

typedef struct {
  long vehiculos, pasos, salidas, retiradas, recortes, bajas;
  float metros;
} cuenta;

/* Los que pueden pararse, con órdenes de velocidad. */
static void con_velocidad(long n, cuenta *c) {
  while (c->vehiculos < n) {
    guardian_limites l = base();
    l.vuela = azar(0, 1) < 0.5f;
    l.vel_max = azar(1, 25);
    l.frenada = azar(0.8f, 6);
    l.reaccion = azar(0.3f, 1.2f);
    l.margen = azar(1, 8);
    l.bateria_por_km = 0.0f;
    zona_al_azar(&l, azar(60, 400));
    guardian g;
    guardian_estado e = quieto(0, 0, 0, l.vuela ? 10.0f : 0.0f);
    if (guardian_inicia(&g, &l, 0) != 0 || !en_zona(&l, 0, 0)) continue;
    if (guardian_vigila(&g, &e, 0) != GUARDIAN_PASA) continue;
    c->vehiculos++;
    enum { COLA = 12 };
    guardian_velocidad cola[COLA];
    memset(cola, 0, sizeof cola);
    const int retraso = (int)((l.reaccion - 0.1f) / 0.1f * azar(0, 1)); /* pasos de 0,1 s */
    const float agarre = l.frenada * azar(1.0f, 1.6f);
    float ax = azar(-1, 1), ay = azar(-1, 1), az = 0;
    for (int i = 1; i < 400; i++) {
      const uint32_t t = (uint32_t)i * 100u;
      if (azar(0, 1) < 0.06f) {
        ax = azar(-1, 1);
        ay = azar(-1, 1);
        az = azar(-1, 1);
      }
      const float m = hypotf(ax, ay) + 1e-6f, v = azar(0.5f, 3) * l.vel_max;
      guardian_velocidad o = {t, ax / m * v, ay / m * v, az * 8};
      if (azar(0, 1) < 0.01f) o.vx = NAN;
      if (azar(0, 1) < 0.01f) o.vy = INFINITY;
      const guardian_accion a = guardian_vigila(&g, &e, t);
      const guardian_accion b = guardian_mira_velocidad(&g, &o, t);
      if (a == GUARDIAN_RETIRA || b == GUARDIAN_RETIRA) c->retiradas++;
      if (b == GUARDIAN_RECORTA) c->recortes++;
      if (a != GUARDIAN_PASA) o.vx = o.vy = o.vz = 0.0f;
      memmove(cola + 1, cola, sizeof cola - sizeof cola[0]);
      cola[0] = o;
      const guardian_velocidad h = cola[retraso];
      /* Obedece con la aceleración que tiene, sin cambiar de golpe. */
      float dx = h.vx - e.vx, dy = h.vy - e.vy, dz = h.vz - e.vz;
      const float d = hypotf(dx, dy), tope = agarre * 0.1f;
      if (d > tope) {
        dx *= tope / d;
        dy *= tope / d;
      }
      dz = fmaxf(-tope, fminf(tope, dz));
      e.vx += dx;
      e.vy += dy;
      e.vz += dz;
      e.x += e.vx * 0.1f;
      e.y += e.vy * 0.1f;
      e.z += e.vz * 0.1f;
      e.t = t + 100u;
      c->metros += hypotf(e.vx, e.vy) * 0.1f;
      c->pasos++;
      if (!en_zona(&l, e.x, e.y) || (l.vuela && (e.z > l.altura_max || e.z < 0.0f))) {
        c->salidas++;
        if (c->salidas < 4) {
          printf("  se sale: (%.1f, %.1f, %.1f) v=%.1f vmax=%.1f a=%.1f tr=%.2f margen=%.1f\n",
                 (double)e.x, (double)e.y, (double)e.z, (double)hypotf(e.vx, e.vy),
                 (double)l.vel_max, (double)l.frenada, (double)l.reaccion, (double)l.margen);
        }
        break;
      }
    }
  }
}

/* Los de ala fija, con puntos. Al retirarse vuelven a la base girando. */
static void con_puntos(long n, cuenta *c) {
  while (c->vehiculos < n) {
    guardian_limites l = base();
    l.puede_parar = 0;
    l.vel_max = azar(12, 30);
    l.reaccion = azar(0.3f, 1.5f);
    l.radio_giro = azar(30, 90);
    l.margen = azar(10, 30);
    l.altura_max = 120;
    l.bateria_por_km = 0.0f;
    zona_al_azar(&l, azar(500, 1500));
    guardian g;
    if (guardian_inicia(&g, &l, 0) != 0) continue;
    const float v = l.vel_max * azar(0.6f, 0.9f);
    float rumbo = azar(0, 6.283f);
    guardian_estado e = quieto(0, 0, 0, 60);
    e.vx = v * cosf(rumbo);
    e.vy = v * sinf(rumbo);
    if (guardian_vigila(&g, &e, 0) != GUARDIAN_PASA) continue;
    c->vehiculos++;
    float ox = 0, oy = 0;
    int vuelve = 0;
    for (int i = 1; i < 1500; i++) {
      const uint32_t t = (uint32_t)i * 100u;
      if (guardian_vigila(&g, &e, t) == GUARDIAN_RETIRA && !vuelve) {
        vuelve = 1;
        c->retiradas++;
      }
      if (!vuelve && azar(0, 1) < 0.03f) {
        const float px = azar(-1600, 1600), py = azar(-1600, 1600);
        const guardian_accion a = guardian_mira_punto(&g, px, py, 60, v, t);
        if (a == GUARDIAN_PASA) {
          ox = px;
          oy = py;
        } else {
          c->recortes++;
        }
      }
      /* Retirada: gira hacia el lado que dice el guardián. */
      const float gmax = v / l.radio_giro * 0.1f;
      float quiere = atan2f(oy - e.y, ox - e.x);
      if (vuelve) quiere = rumbo + (float)guardian_lado(&g);
      const float dif = remainderf(quiere - rumbo, 6.2831853f);
      rumbo += fmaxf(-gmax, fminf(gmax, dif));
      e.vx = v * cosf(rumbo);
      e.vy = v * sinf(rumbo);
      e.x += e.vx * 0.1f;
      e.y += e.vy * 0.1f;
      e.t = t + 100u;
      c->metros += v * 0.1f;
      c->pasos++;
      if (!en_zona(&l, e.x, e.y)) {
        c->salidas++;
        if (vuelve) c->bajas++;
        break;
      }
    }
  }
}

int main(int argc, char **argv) {
  const long n = argc > 1 ? strtol(argv[1], NULL, 10) : 5000;
  if (argc > 2) semilla ^= (unsigned long long)strtoll(argv[2], NULL, 10) * 2654435761ull;
  casos();
  printf("casos concretos: %d fallos\n", fallos);
  cuenta a = {0}, b = {0};
  con_velocidad(n, &a);
  printf("con velocidad: %ld vehículos, %ld pasos, %.0f km, %ld recortes, %ld en retirada, %ld salidas\n",
         a.vehiculos, a.pasos, (double)a.metros / 1000.0, a.recortes, a.retiradas, a.salidas);
  con_puntos(n, &b);
  printf("ala fija: %ld vehículos, %ld pasos, %.0f km, %ld puntos rechazados, %ld retiradas, %ld salidas (%ld ya retirándose)\n",
         b.vehiculos, b.pasos, (double)b.metros / 1000.0, b.recortes, b.retiradas, b.salidas, b.bajas);
  return fallos != 0 || a.salidas != 0 || b.salidas != 0;
}
