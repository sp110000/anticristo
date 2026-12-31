# Librería nativa de Vierordt: interfaz estable (vierordt_llm.h) + llama.cpp
# (copia oficial sin cambios en `src/llama.cpp`) enlazado en ESTÁTICO, para
# distribuir un único binario por plataforma.
cmake_minimum_required(VERSION 3.14)
project(vierordt_llm_library VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

if (NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/llama.cpp/CMakeLists.txt")
  message(FATAL_ERROR
    "Falta packages/vierordt_llm/src/llama.cpp. Está en el repositorio: revisa tu copia.")
endif()

# Android arm64: variantes de CPU (armv8.0 … armv9.2 con dotprod, i8mm, SVE…)
# como librerías cargadas en ejecución; vierordt_llm.cpp elige la mejor que
# admite el procesador. Exige librerías compartidas. Resto: todo en estático.
if (ANDROID AND CMAKE_ANDROID_ARCH_ABI STREQUAL "arm64-v8a")
  set(VLLM_CPU_VARIANTS ON)
  set(BUILD_SHARED_LIBS ON CACHE BOOL "" FORCE)
  set(GGML_BACKEND_DL ON CACHE BOOL "" FORCE)
  set(GGML_CPU_ALL_VARIANTS ON CACHE BOOL "" FORCE)
elseif (WIN32 OR (CMAKE_SYSTEM_NAME STREQUAL "Linux" AND NOT ANDROID AND NOT VLLM_SINGLE_CPU))
  # Windows y Linux x64: variantes x86 (x64 genérica, SSE4.2, AVX, AVX2,
  # AVX-512, AVX-VNNI) como librerías aparte. Compilado en estático con AVX2
  # la app se cerraba con 0xc000001d (instrucción ilegal) en un PC cuya CPU no
  # la tiene. vierordt_llm.cpp carga la mejor del directorio de la librería.
  set(VLLM_CPU_VARIANTS OFF)
  set(VLLM_CPU_VARIANTS_DIR ON)
  set(BUILD_SHARED_LIBS ON CACHE BOOL "" FORCE)
  set(GGML_BACKEND_DL ON CACHE BOOL "" FORCE)
  set(GGML_CPU_ALL_VARIANTS ON CACHE BOOL "" FORCE)
else()
  set(VLLM_CPU_VARIANTS OFF)
  set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
endif()

# GPU por Vulkan (opcional, -DVLLM_VULKAN=ON o VLLM_VULKAN=1 en el entorno;
# necesita glslc y las cabeceras de Vulkan). Va como módulo aparte (ggml-vulkan) que solo se carga si el sistema
# tiene Vulkan: sin él la app sigue funcionando en CPU. Que se USE lo decide el
# usuario (Ajustes → «Usar GPU», desactivado por defecto).
# También con la variable de entorno VLLM_VULKAN=1 (así la activan los
# workflows sin tocar `flutter build`).
if ("$ENV{VLLM_VULKAN}" STREQUAL "1")
  set(_vllm_vk_default ON)
else()
  set(_vllm_vk_default OFF)
endif()
option(VLLM_VULKAN "Compilar el backend Vulkan de ggml" ${_vllm_vk_default})
if (VLLM_VULKAN AND NOT GGML_BACKEND_DL)
  # Android x86_64 (emuladores): sin módulos dinámicos no hay Vulkan opcional.
  message(STATUS "vierordt_llm: Vulkan solo con módulos dinámicos; se omite aquí")
  set(VLLM_VULKAN OFF)
endif()
if (VLLM_VULKAN)
  set(GGML_VULKAN ON CACHE BOOL "" FORCE)
  if (ANDROID)
    # El NDK trae vulkan_core.h y libvulkan.so, pero no las cabeceras C++
    # (vulkan.hpp), que deben ser de la MISMA versión. Se usan las de
    # Khronos, fijadas a la del SDK de los workflows de escritorio.
    include(FetchContent)
    FetchContent_Declare(vllm_vulkan_headers
      GIT_REPOSITORY https://github.com/KhronosGroup/Vulkan-Headers.git
      GIT_TAG v1.3.296
      GIT_SHALLOW TRUE)
    FetchContent_GetProperties(vllm_vulkan_headers)
    if (NOT vllm_vulkan_headers_POPULATED)
      FetchContent_Populate(vllm_vulkan_headers)
    endif()
    set(Vulkan_INCLUDE_DIR "${vllm_vulkan_headers_SOURCE_DIR}/include" CACHE PATH "" FORCE)
    if (CMAKE_HOST_SYSTEM_NAME STREQUAL "Windows")
      set(_vllm_host windows-x86_64)
    elseif (CMAKE_HOST_SYSTEM_NAME STREQUAL "Darwin")
      set(_vllm_host darwin-x86_64)
    else()
      set(_vllm_host linux-x86_64)
    endif()
    set(Vulkan_GLSLC_EXECUTABLE "${ANDROID_NDK}/shader-tools/${_vllm_host}/glslc" CACHE FILEPATH "" FORCE)
    # ggml-vulkan usa funciones de Vulkan 1.1 (vkGetPhysicalDeviceFeatures2),
    # que la libvulkan de API 24 no exporta. Solo ESTE módulo se enlaza con la
    # de API 29 (Android 10, Vulkan 1.1 obligatorio): en móviles más antiguos
    # no carga y la app sigue en CPU.
    set(Vulkan_LIBRARY "${CMAKE_SYSROOT}/usr/lib/${CMAKE_LIBRARY_ARCHITECTURE}/29/libvulkan.so" CACHE FILEPATH "" FORCE)
  endif()
  if (ANDROID OR WIN32)
  include(FetchContent)
  # ggml-vulkan pide SPIRV-Headers como paquete CMake: el NDK no lo trae y el
  # SDK de Vulkan de Windows 1.3.296 tampoco. (En Linux: paquete spirv-headers.)
  FetchContent_Declare(vllm_spirv_headers
    GIT_REPOSITORY https://github.com/KhronosGroup/SPIRV-Headers.git
    GIT_TAG vulkan-sdk-1.3.296.0
    GIT_SHALLOW TRUE)
  FetchContent_GetProperties(vllm_spirv_headers)
  if (NOT vllm_spirv_headers_POPULATED)
    FetchContent_Populate(vllm_spirv_headers)
  endif()
  set(_vllm_spirv_cfg "${CMAKE_CURRENT_BINARY_DIR}/vllm-spirv")
  file(WRITE "${_vllm_spirv_cfg}/SPIRV-HeadersConfig.cmake"
    "if (NOT TARGET SPIRV-Headers::SPIRV-Headers)\n"
    "  add_library(SPIRV-Headers::SPIRV-Headers INTERFACE IMPORTED)\n"
    "  set_target_properties(SPIRV-Headers::SPIRV-Headers PROPERTIES\n"
    "    INTERFACE_INCLUDE_DIRECTORIES \"${vllm_spirv_headers_SOURCE_DIR}/include\")\n"
    "endif()\n")
  set(SPIRV-Headers_DIR "${_vllm_spirv_cfg}" CACHE PATH "" FORCE)
  endif()
endif()
# Todas las variantes x86 que llama.cpp puede definir (para el RUNPATH).
set(VLLM_X86_VARIANTS_ALL x64 sse42 sandybridge ivybridge piledriver haswell
    skylakex cannonlake cascadelake icelake cooperlake zen4 alderlake
    sapphirerapids)
# llama.cpp sin herramientas, tests ni servidor.
set(LLAMA_BUILD_COMMON OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(LLAMA_CURL OFF CACHE BOOL "" FORCE)
# mtmd: lectura de imágenes (vllm_vision_*). Sin vídeo: lanzaría ffmpeg.
set(LLAMA_BUILD_MTMD ON CACHE BOOL "" FORCE)
set(MTMD_VIDEO OFF CACHE BOOL "" FORCE)
# Binario portable: sin optimizar para la CPU de la máquina de compilación.
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
# Aceleración por GPU: Metal se activa solo en Apple. En Linux/Windows,
# activa Vulkan al compilar con -DGGML_VULKAN=ON (requiere el SDK de Vulkan).
# Windows: el subproyecto vulkan-shaders-gen anida tanto sus carpetas dentro
# del build de Flutter que MSBuild supera los 260 caracteres (FTK1011). Con
# VLLM_EP_BASE (p. ej. C:/vk, lo fija el workflow) va a una ruta corta.
if (WIN32 AND DEFINED ENV{VLLM_EP_BASE})
  file(TO_CMAKE_PATH "$ENV{VLLM_EP_BASE}" _vllm_ep_base)
  set_property(DIRECTORY PROPERTY EP_BASE "${_vllm_ep_base}")
endif()

# Crear imágenes (opcional, -DVLLM_IMAGENES=ON o VLLM_IMAGENES=1 en el entorno):
# stable-diffusion.cpp en su propia librería, sobre el ggml de llama.cpp. Pide
# nombres de tensor más largos, y todo lo que comparte ggml tiene que compilarse
# con el mismo tamaño: por eso la definición va aquí y no en su carpeta.
if ("$ENV{VLLM_IMAGENES}" STREQUAL "1" AND NOT ANDROID)
  set(_vllm_img_default ON)
else()
  set(_vllm_img_default OFF)
endif()
option(VLLM_IMAGENES "Compilar el motor que crea imágenes" ${_vllm_img_default})
if (VLLM_IMAGENES)
  add_compile_definitions(GGML_MAX_NAME=160)
endif()
add_subdirectory(llama.cpp llama_build EXCLUDE_FROM_ALL)

if (VLLM_CPU_VARIANTS_DIR AND NOT WIN32)
  # Linux: Flutter copia cada librería a `bundle/lib/` con el nombre real del
  # fichero (libllama.so.1.1.0), sin los enlaces de versión (libllama.so.1)
  # que piden las demás, y conserva un RUNPATH absoluto de la máquina de
  # compilación. Sin versión en el nombre y con RUNPATH=$ORIGIN, todas se
  # encuentran entre sí en cualquier equipo.
  set(_vllm_libs llama mtmd ggml ggml-base)
  if (GGML_VULKAN)
    list(APPEND _vllm_libs ggml-vulkan)
  endif()
  foreach(v ${VLLM_X86_VARIANTS_ALL})
    list(APPEND _vllm_libs ggml-cpu-${v})
  endforeach()
  foreach(t ${_vllm_libs})
    if (TARGET ${t})
      set_property(TARGET ${t} PROPERTY VERSION)    # sin valor = sin versión
      set_property(TARGET ${t} PROPERTY SOVERSION)
      set_target_properties(${t} PROPERTIES
        BUILD_WITH_INSTALL_RPATH ON INSTALL_RPATH "$ORIGIN")
    endif()
  endforeach()
endif()

# Lo escribe scripts/actualizar_llama.sh.
file(STRINGS "llama.cpp/VERSION_ANTICRISTO" VLLM_LLAMA_TAG LIMIT_COUNT 1)

# Plantillas y formatos de herramientas de cada familia (conversacion.cpp).
include(llama.cpp/common/parsers/sources.cmake)
file(GLOB _charla CONFIGURE_DEPENDS llama.cpp/common/jinja/*.cpp)
foreach(f chat chat-peg-parser chat-auto-parser-generator chat-auto-parser-helpers
        chat-diff-analyzer chat-tts-norm peg-parser json-schema json-schema-to-grammar trie unicode)
  list(APPEND _charla llama.cpp/common/${f}.cpp)
endforeach()
add_library(vierordt_llm SHARED "vierordt_llm.cpp" "candidatos.cpp" "reparto.cpp"
  "conversacion.cpp" "apoyo_common.cpp"
  llama.cpp/common/fit.cpp llama.cpp/common/log.cpp llama.cpp/common/json.cpp
  ${_charla} ${LLAMA_CHAT_PARSERS_SOURCES})
target_include_directories(vierordt_llm PRIVATE llama.cpp/common llama.cpp/vendor)
if(MSVC)
  # chat.cpp lleva marcas Unicode de algunos modelos y muchas plantillas de C++.
  target_compile_options(vierordt_llm PRIVATE /utf-8 /bigobj)
endif()
target_link_libraries(vierordt_llm PRIVATE llama mtmd)
if (UNIX AND NOT APPLE)
  # `reparto.cpp` pone a mano lo que piden esos tres archivos de common: si una
  # versión nueva de llama.cpp pide algo más, que falle aquí y no al usarlo.
  target_link_options(vierordt_llm PRIVATE -Wl,--no-undefined)
endif()
if (VLLM_CPU_VARIANTS)
  target_compile_definitions(vierordt_llm PRIVATE VLLM_CPU_VARIANTS=1)
  target_link_libraries(vierordt_llm PRIVATE ggml dl)
  # Las variantes se cargan con dlopen: nadie las enlaza, así que hay que
  # pedir que se compilen (llama.cpp está con EXCLUDE_FROM_ALL).
  # Solo ARMv8: las ARMv9 (SVE/SME) no se cargan (ver vierordt_llm.cpp).
  foreach(v android_armv8.0_1 android_armv8.2_1 android_armv8.2_2 android_armv8.6_1)
    add_dependencies(vierordt_llm ggml-cpu-${v})
  endforeach()
endif()
if (VLLM_CPU_VARIANTS_DIR)
  target_compile_definitions(vierordt_llm PRIVATE VLLM_CPU_VARIANTS_DIR=1)
  target_link_libraries(vierordt_llm PRIVATE ggml)
  if (MSVC)
    set(VLLM_X86_VARIANTS x64 sse42 sandybridge haswell skylakex cannonlake
        cascadelake icelake alderlake)
  else()
    # GCC/Clang compilan además ivybridge (AVX+F16C), piledriver, cooperlake,
    # zen4 y sapphirerapids.
    set(VLLM_X86_VARIANTS x64 sse42 sandybridge ivybridge piledriver haswell
        skylakex cannonlake cascadelake icelake cooperlake zen4 alderlake
        sapphirerapids)
  endif()
  string(REPLACE ";" "," _vlist "${VLLM_X86_VARIANTS}")
  target_compile_definitions(vierordt_llm PRIVATE VLLM_X86_VARIANTS="${_vlist}")
  foreach(v ${VLLM_X86_VARIANTS})
    add_dependencies(vierordt_llm ggml-cpu-${v})
  endforeach()
  if (NOT WIN32)
    target_link_libraries(vierordt_llm PRIVATE dl)
  endif()
endif()
if (VLLM_VULKAN)
  add_dependencies(vierordt_llm ggml-vulkan)
  target_compile_definitions(vierordt_llm PRIVATE VLLM_HAS_VULKAN=1)
endif()
if (VLLM_IMAGENES)
  # Solo se compila si se pide, así que se trae y no se copia: su vocabulario de
  # otros modelos ocupa 140 MB de código. Commit fijo; el ggml suyo no se usa.
  include(FetchContent)
  FetchContent_Declare(vllm_sd
    GIT_REPOSITORY https://github.com/leejet/stable-diffusion.cpp.git
    GIT_TAG 400a53052b71177602590abfb33f8a39829d7d0a
    GIT_SUBMODULES "")
  FetchContent_GetProperties(vllm_sd)
  if (NOT vllm_sd_POPULATED)
    FetchContent_Populate(vllm_sd)
  endif()
  foreach(o SD_BUILD_EXAMPLES SD_OPENSSL SD_WEBP SD_WEBM SD_OPUS)
    set(${o} OFF CACHE BOOL "" FORCE)
  endforeach()
  set(SD_USE_UPSTREAM_GGML ON CACHE BOOL "" FORCE)
  set(SD_GGML_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/llama.cpp/ggml" CACHE PATH "" FORCE)
  add_subdirectory("${vllm_sd_SOURCE_DIR}" sd_build EXCLUDE_FROM_ALL)
  add_library(vierordt_imagen SHARED imagen.cpp)
  target_link_libraries(vierordt_imagen PRIVATE stable-diffusion)
  set_target_properties(vierordt_imagen PROPERTIES OUTPUT_NAME "lili_imagen" CXX_VISIBILITY_PRESET hidden)
  if (UNIX AND NOT APPLE)
    # Fuera solo se ve vimg_*: ni stable-diffusion ni sus dependencias.
    target_link_options(vierordt_imagen PRIVATE -Wl,--no-undefined -Wl,--exclude-libs,ALL)
    set_target_properties(vierordt_imagen PROPERTIES
      BUILD_WITH_INSTALL_RPATH ON INSTALL_RPATH "$ORIGIN")
  endif()
  add_dependencies(vierordt_llm vierordt_imagen)
endif()
# Para los CMakeLists de linux/ y windows/ (que listan qué copiar al bundle).
get_directory_property(_vllm_parent PARENT_DIRECTORY)
if (_vllm_parent)
  set(VLLM_X86_VARIANTS ${VLLM_X86_VARIANTS} PARENT_SCOPE)
  set(VLLM_VULKAN ${VLLM_VULKAN} PARENT_SCOPE)
  set(VLLM_IMAGENES ${VLLM_IMAGENES} PARENT_SCOPE)
endif()
target_compile_definitions(vierordt_llm PRIVATE VLLM_LLAMA_TAG="${VLLM_LLAMA_TAG}")
if (VLLM_CPU_VARIANTS_DIR AND NOT WIN32)
  set_target_properties(vierordt_llm PROPERTIES
    BUILD_WITH_INSTALL_RPATH ON INSTALL_RPATH "$ORIGIN")
endif()
set_target_properties(vierordt_llm PROPERTIES
  PUBLIC_HEADER vierordt_llm.h
  OUTPUT_NAME "lili_llm"
  CXX_VISIBILITY_PRESET hidden)

if (ANDROID)
  # Páginas de 16 KB (Android 15).
  target_link_options(vierordt_llm PRIVATE "-Wl,-z,max-page-size=16384")
endif()
