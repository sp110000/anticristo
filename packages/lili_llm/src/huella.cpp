// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// SHA-256 de un archivo (ABI 11): comprobar un modelo de varios gigas en Dart tarda
// minutos. Usa las instrucciones que traen los procesadores para esto; donde no las
// hay, C++ corriente.

#include <cstring>
#include <filesystem>
#include <fstream>
#include <memory>

#include "lili_llm.h"

#if defined(__x86_64__) || defined(_M_X64)
#define LILI_X86 1
#include <immintrin.h>
#ifdef _MSC_VER
#include <intrin.h>
#define PARA_SHA
#else
#include <cpuid.h>
#define PARA_SHA __attribute__((target("sha,sse4.1,ssse3")))
#endif
#elif defined(__aarch64__) && !defined(_MSC_VER)
#define LILI_ARM 1
#include <arm_neon.h>
#ifdef __clang__
#define PARA_SHA __attribute__((target("sha2")))
#else
#define PARA_SHA __attribute__((target("+crypto")))
#endif
#if defined(__linux__)
#include <sys/auxv.h>
#endif
#endif

namespace {

alignas(16) const uint32_t K[64] = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2};
const uint32_t INICIO[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
                            0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};

using vuelta = void (*)(uint32_t *h, const uint8_t *p, size_t bloques);

inline uint32_t gira(uint32_t x, int n) { return x >> n | x << (32 - n); }

void corriente(uint32_t *h, const uint8_t *p, size_t bloques) {
  for (; bloques--; p += 64) {
    uint32_t w[64];
    for (int i = 0; i < 16; ++i) {
      w[i] = (uint32_t)p[4 * i] << 24 | (uint32_t)p[4 * i + 1] << 16 |
             (uint32_t)p[4 * i + 2] << 8 | p[4 * i + 3];
    }
    for (int i = 16; i < 64; ++i) {
      const uint32_t a = w[i - 15], b = w[i - 2];
      w[i] = w[i - 16] + (gira(a, 7) ^ gira(a, 18) ^ a >> 3) + w[i - 7] +
             (gira(b, 17) ^ gira(b, 19) ^ b >> 10);
    }
    uint32_t v[8];
    std::memcpy(v, h, sizeof v);
    for (int i = 0; i < 64; ++i) {
      const uint32_t e = v[4], a = v[0];
      const uint32_t t1 = v[7] + (gira(e, 6) ^ gira(e, 11) ^ gira(e, 25)) +
                          ((e & v[5]) ^ (~e & v[6])) + K[i] + w[i];
      const uint32_t t2 = (gira(a, 2) ^ gira(a, 13) ^ gira(a, 22)) +
                          ((a & v[1]) ^ (a & v[2]) ^ (v[1] & v[2]));
      std::memmove(v + 1, v, 7 * sizeof *v);
      v[4] += t1;
      v[0] = t1 + t2;
    }
    for (int i = 0; i < 8; ++i) h[i] += v[i];
  }
}

#ifdef LILI_X86
PARA_SHA void con_x86(uint32_t *h, const uint8_t *p, size_t bloques) {
  const __m128i orden = _mm_set_epi64x(0x0c0d0e0f08090a0bLL, 0x0405060700010203LL);
  __m128i t = _mm_shuffle_epi32(_mm_loadu_si128((const __m128i *)h), 0xB1);
  __m128i s1 = _mm_shuffle_epi32(_mm_loadu_si128((const __m128i *)(h + 4)), 0x1B);
  __m128i s0 = _mm_alignr_epi8(t, s1, 8);  // ABEF
  s1 = _mm_blend_epi16(s1, t, 0xF0);       // CDGH
  for (; bloques--; p += 64) {
    const __m128i a0 = s0, a1 = s1;
    __m128i m[4];
    for (int i = 0; i < 4; ++i) {
      m[i] = _mm_shuffle_epi8(_mm_loadu_si128((const __m128i *)(p + 16 * i)), orden);
    }
    for (int i = 0; i < 16; ++i) {
      if (i >= 4) {
        __m128i x = _mm_add_epi32(_mm_sha256msg1_epu32(m[i & 3], m[(i + 1) & 3]),
                                  _mm_alignr_epi8(m[(i + 3) & 3], m[(i + 2) & 3], 4));
        m[i & 3] = _mm_sha256msg2_epu32(x, m[(i + 3) & 3]);
      }
      const __m128i k = _mm_add_epi32(m[i & 3], _mm_load_si128((const __m128i *)(K + 4 * i)));
      s1 = _mm_sha256rnds2_epu32(s1, s0, k);
      s0 = _mm_sha256rnds2_epu32(s0, s1, _mm_shuffle_epi32(k, 0x0E));
    }
    s0 = _mm_add_epi32(s0, a0);
    s1 = _mm_add_epi32(s1, a1);
  }
  t = _mm_shuffle_epi32(s0, 0x1B);
  s1 = _mm_shuffle_epi32(s1, 0xB1);
  _mm_storeu_si128((__m128i *)h, _mm_blend_epi16(t, s1, 0xF0));
  _mm_storeu_si128((__m128i *)(h + 4), _mm_alignr_epi8(s1, t, 8));
}

bool sabe_sha() {
#ifdef _MSC_VER
  int r[4];
  __cpuid(r, 0);
  if (r[0] < 7) return false;
  __cpuid(r, 1);
  if (!(r[2] & 1 << 19)) return false;  // SSE4.1
  __cpuidex(r, 7, 0);
  return r[1] & 1 << 29;
#else
  unsigned a, b, c, d;
  if (!__get_cpuid(1, &a, &b, &c, &d) || !(c & 1u << 19)) return false;
  return __get_cpuid_count(7, 0, &a, &b, &c, &d) && (b & 1u << 29);
#endif
}
#endif

#ifdef LILI_ARM
PARA_SHA void con_arm(uint32_t *h, const uint8_t *p, size_t bloques) {
  uint32x4_t s0 = vld1q_u32(h), s1 = vld1q_u32(h + 4);
  for (; bloques--; p += 64) {
    const uint32x4_t a0 = s0, a1 = s1;
    uint32x4_t m[4];
    for (int i = 0; i < 4; ++i) m[i] = vreinterpretq_u32_u8(vrev32q_u8(vld1q_u8(p + 16 * i)));
    for (int i = 0; i < 16; ++i) {
      if (i >= 4) {
        m[i & 3] = vsha256su1q_u32(vsha256su0q_u32(m[i & 3], m[(i + 1) & 3]),
                                   m[(i + 2) & 3], m[(i + 3) & 3]);
      }
      const uint32x4_t k = vaddq_u32(m[i & 3], vld1q_u32(K + 4 * i)), antes = s0;
      s0 = vsha256hq_u32(s0, s1, k);
      s1 = vsha256h2q_u32(s1, antes, k);
    }
    s0 = vaddq_u32(s0, a0);
    s1 = vaddq_u32(s1, a1);
  }
  vst1q_u32(h, s0);
  vst1q_u32(h + 4, s1);
}

bool sabe_sha() {
#if defined(__APPLE__)
  return true;
#elif defined(__linux__)
  return getauxval(AT_HWCAP) & 1ul << 6;  // HWCAP_SHA2
#else
  return false;
#endif
}
#endif

// Las dos últimas vueltas: relleno y longitud.
void cerrar(vuelta f, uint32_t *h, const uint8_t *resto, size_t n, uint64_t total) {
  uint8_t fin[128] = {};
  std::memcpy(fin, resto, n);
  fin[n] = 0x80;
  const size_t largo = n < 56 ? 64 : 128;
  for (int i = 0; i < 8; ++i) fin[largo - 1 - i] = (uint8_t)(total * 8 >> 8 * i);
  f(h, fin, largo / 64);
}

vuelta la_mejor() {
#if defined(LILI_X86) || defined(LILI_ARM)
#ifdef LILI_X86
  const vuelta rapida = con_x86;
#else
  const vuelta rapida = con_arm;
#endif
  if (sabe_sha()) {
    // Una suma mal hecha borraría un modelo bueno: antes de fiarse, se comparan.
    uint8_t prueba[256];
    for (int i = 0; i < 256; ++i) prueba[i] = (uint8_t)(i * 7 + 3);
    uint32_t a[8], b[8];
    std::memcpy(a, INICIO, sizeof a);
    std::memcpy(b, INICIO, sizeof b);
    corriente(a, prueba, 4);
    rapida(b, prueba, 4);
    if (std::memcmp(a, b, sizeof a) == 0) return rapida;
  }
#endif
  return corriente;
}

}  // namespace

int32_t vllm_sha256_file(const char *path, int32_t simple, char *out) {
  try {
    std::ifstream f(std::filesystem::u8path(path), std::ios::binary);
    if (!f) return -1;
    static const vuelta mejor = la_mejor();
    const vuelta vuelve = simple ? corriente : mejor;
    constexpr size_t TROZO = 1 << 20;
    const std::unique_ptr<uint8_t[]> b(new uint8_t[TROZO]);
    uint32_t h[8];
    std::memcpy(h, INICIO, sizeof h);
    uint64_t total = 0;
    while (true) {
      f.read((char *)b.get(), TROZO);
      const size_t n = (size_t)f.gcount();
      if (f.bad()) return -1;
      total += n;
      vuelve(h, b.get(), n / 64);
      if (n == TROZO) continue;
      cerrar(vuelve, h, b.get() + n / 64 * 64, n % 64, total);
      break;
    }
    for (int i = 0; i < 64; ++i) {
      out[i] = "0123456789abcdef"[h[i / 8] >> (28 - 4 * (i % 8)) & 15];
    }
    out[64] = 0;
    return 0;
  } catch (...) {
    return -1;
  }
}
