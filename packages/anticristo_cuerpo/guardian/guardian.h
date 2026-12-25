/* Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
 * Software propietario: ver el fichero LICENSE en la raíz del repositorio.
 *
 * Guardián: decide si una orden de movimiento puede llegar al vehículo.
 *
 * No es IA. Sin memoria dinámica, sin bucles sin tope, sin doble precisión: sirve igual
 * en un PC que en un microcontrolador. Quien manda (un modelo, un programa o una persona a
 * distancia) no puede desactivarlo ni cambiar sus límites en marcha.
 *
 * Coordenadas en metros desde la base: x este, y norte, z arriba. Tiempos en milisegundos
 * de un reloj que puede dar la vuelta.
 */
#ifndef ANTICRISTO_GUARDIAN_H
#define ANTICRISTO_GUARDIAN_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define GUARDIAN_VERSION 1
#define GUARDIAN_VERTICES 24
#define GUARDIAN_PROHIBIDAS 8
#define GUARDIAN_EN_CAMINO 32 /* órdenes distintas que pueden estar aún sin cumplirse */

typedef enum {
  GUARDIAN_PASA = 0,    /* la orden sigue tal cual */
  GUARDIAN_RECORTA = 1, /* sigue, más lenta */
  GUARDIAN_FRENA = 2,   /* no pasa: quieto, o sigue en espera si no puede pararse */
  GUARDIAN_RETIRA = 3   /* no pasa nada más: maniobra segura hasta que una persona rearme */
} guardian_accion;

/* Motivos. Pueden darse varios a la vez. */
enum {
  GUARDIAN_ZONA = 1 << 0,
  GUARDIAN_ALTURA = 1 << 1,
  GUARDIAN_VELOCIDAD = 1 << 2,
  GUARDIAN_BATERIA = 1 << 3,
  GUARDIAN_ESTADO_VIEJO = 1 << 4,
  GUARDIAN_ORDEN_VIEJA = 1 << 5,
  GUARDIAN_DATO_INVALIDO = 1 << 6,
  GUARDIAN_PARO = 1 << 7,
  GUARDIAN_OBSTACULO = 1 << 8,
  GUARDIAN_SIN_INICIAR = 1 << 9,
  GUARDIAN_TIEMPO = 1 << 10
};

typedef struct {
  float x, y;
} guardian_punto;

typedef struct {
  float x, y, radio;
} guardian_circulo;

typedef struct {
  int32_t vuela;            /* 1: además vigila la altura */
  int32_t puede_parar;      /* 0: ala fija; para esperar necesita girar */
  float vel_max;            /* m/s, horizontal */
  float vel_max_z;          /* m/s, vertical */
  float altura_min;         /* m sobre la base; solo si vuela */
  float altura_max;
  float frenada;            /* m/s², la que se consigue siempre, no la mejor */
  float reaccion;           /* s, desde que se ordena hasta que se nota */
  float radio_giro;         /* m; solo si no puede parar */
  float margen;             /* m hasta el borde que nunca se pisan */
  float bateria_min;        /* 0..1: con menos, se retira */
  float bateria_por_km;     /* 0..1 gastada por km, para guardar la vuelta */
  float vel_sin_sensor;     /* m/s máximos si no se sabe qué hay delante; <0: no se exige */
  uint32_t caduca_estado;   /* ms */
  uint32_t caduca_orden;    /* ms */
  uint32_t duracion_max;    /* ms desde que se arma; 0: sin tope */
  int32_t vertices;
  guardian_punto zona[GUARDIAN_VERTICES];
  int32_t prohibidas;
  guardian_circulo prohibida[GUARDIAN_PROHIBIDAS];
} guardian_limites;

typedef struct {
  uint32_t t;
  float x, y, z;
  float vx, vy, vz;
  float bateria;       /* 0..1 */
  float libre;         /* m libres en el sentido de la marcha; <0: no se sabe */
  int32_t paro;        /* 1: alguien ha pulsado el paro */
} guardian_estado;

typedef struct {
  uint32_t t;
  float vx, vy, vz;
} guardian_velocidad;

/* Tamaño fijo y sin punteros: puede ir en memoria estática. No tocar los campos. */
typedef struct {
  uint32_t sello;
  guardian_limites lim;
  guardian_estado est;
  int32_t hay_estado;
  int32_t retirado;
  uint32_t t_armado;
  uint32_t motivos;
  int32_t lado;
  int32_t en_camino;
  guardian_velocidad orden[GUARDIAN_EN_CAMINO];
} guardian;

/* 0 si los límites sirven. Si no, dice cuál falla (1..) y el guardián no deja pasar nada. */
int32_t guardian_inicia(guardian *g, const guardian_limites *lim, uint32_t ahora);

/* Se llama en cada vuelta, haya orden o no. PASA o RETIRA. */
guardian_accion guardian_vigila(guardian *g, const guardian_estado *e, uint32_t ahora);

/* ¿Puede seguir esta velocidad? La que se puede usar queda en [orden]. */
guardian_accion guardian_mira_velocidad(guardian *g, guardian_velocidad *orden, uint32_t ahora);

/* ¿Se puede ir en línea recta hasta ese punto y esperar allí? */
guardian_accion guardian_mira_punto(guardian *g, float x, float y, float z, float velocidad,
                                    uint32_t ahora);

/* Lo pide una persona. Solo vale si ya no queda ningún motivo. 0 si rearma. */
int32_t guardian_rearma(guardian *g, uint32_t ahora);

uint32_t guardian_motivos(const guardian *g);

/* Ala fija: hacia dónde hay sitio para girar y esperar. 1 izquierda, -1 derecha, 0 da igual. */
int32_t guardian_lado(const guardian *g);

int32_t guardian_tamano(void);
int32_t guardian_tamano_limites(void); /* para comprobar que quien llama usa la misma forma */

/* 1 si de aquí a la base se va en línea recta sin pisar nada prohibido. Vale también retirado:
 * sirve para elegir entre volver y quedarse. */
int32_t guardian_vuelta_libre(const guardian *g);

#ifdef __cplusplus
}
#endif
#endif
