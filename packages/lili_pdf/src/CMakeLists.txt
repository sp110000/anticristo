# Lector de PDF: núcleo en Rust (../rust) enlazado dentro de una librería C.
# Compartido por Android, Linux, Windows y macOS (scripts/build_macos.sh).
#
# Sin Rust instalado se compila una librería vacía y la app usa su lector
# anterior; los paquetes que se publican exigen la buena (LILI_PDF_OBLIGATORIO=1).
cmake_minimum_required(VERSION 3.10)
project(lili_pdf_library VERSION 0.1.0 LANGUAGES C)

add_library(lili_pdf SHARED lili_pdf.c)
set_target_properties(lili_pdf PROPERTIES
  C_STANDARD 11 C_STANDARD_REQUIRED ON C_VISIBILITY_PRESET hidden OUTPUT_NAME lili_pdf)
if(ANDROID)
  target_link_options(lili_pdf PRIVATE "-Wl,-z,max-page-size=16384")
endif()

if(ANDROID)
  if(ANDROID_ABI STREQUAL "arm64-v8a")
    set(destino aarch64-linux-android)
  elseif(ANDROID_ABI STREQUAL "x86_64")
    set(destino x86_64-linux-android)
  endif()
elseif(APPLE)
  set(destino aarch64-apple-darwin)
elseif(WIN32)
  set(destino x86_64-pc-windows-msvc)
elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|arm64")
  set(destino aarch64-unknown-linux-gnu)
else()
  set(destino x86_64-unknown-linux-gnu)
endif()

find_program(CARGO cargo HINTS "$ENV{CARGO_HOME}/bin" "$ENV{HOME}/.cargo/bin" "$ENV{USERPROFILE}/.cargo/bin"
  NO_CMAKE_FIND_ROOT_PATH)
find_program(RUSTUP rustup HINTS "$ENV{CARGO_HOME}/bin" "$ENV{HOME}/.cargo/bin" "$ENV{USERPROFILE}/.cargo/bin"
  NO_CMAKE_FIND_ROOT_PATH)
get_filename_component(nucleo "${CMAKE_CURRENT_SOURCE_DIR}/../rust" ABSOLUTE)
set(listo OFF)
if(CARGO AND DEFINED destino)
  set(listo ON)
  if(RUSTUP)
    execute_process(COMMAND "${RUSTUP}" target add ${destino}
      WORKING_DIRECTORY "${nucleo}" RESULT_VARIABLE sin_destino)
    if(sin_destino)
      set(listo OFF)
    endif()
  endif()
endif()
if(NOT listo)
  if("$ENV{LILI_PDF_OBLIGATORIO}")
    message(FATAL_ERROR "lili_pdf: falta Rust para ${destino} (https://rustup.rs)")
  endif()
  message(WARNING "lili_pdf: sin Rust para ${destino}; los PDF se leerán con el lector anterior")
  return()
endif()

set(salida "${CMAKE_CURRENT_BINARY_DIR}/rust")
if(WIN32)
  set(estatica "${salida}/${destino}/release/lili_pdf_nucleo.lib")
else()
  set(estatica "${salida}/${destino}/release/liblili_pdf_nucleo.a")
endif()
file(GLOB_RECURSE fuentes CONFIGURE_DEPENDS "${nucleo}/src/*.rs")
# Fuera las variables con las que Xcode y Gradle confunden a los programas que
# Rust compila para este equipo.
add_custom_command(OUTPUT "${estatica}"
  COMMAND "${CMAKE_COMMAND}" -E env --unset=SDKROOT --unset=CC --unset=CFLAGS --unset=LDFLAGS
    "${CARGO}" build --release --locked --lib --target ${destino} --target-dir "${salida}"
  DEPENDS ${fuentes} "${nucleo}/Cargo.toml" "${nucleo}/Cargo.lock"
  WORKING_DIRECTORY "${nucleo}" USES_TERMINAL VERBATIM)
add_custom_target(lili_pdf_nucleo DEPENDS "${estatica}")
add_dependencies(lili_pdf lili_pdf_nucleo)
set_source_files_properties(lili_pdf.c PROPERTIES OBJECT_DEPENDS "${estatica}")
target_compile_definitions(lili_pdf PRIVATE LILI_PDF_RUST)
target_link_libraries(lili_pdf PRIVATE "${estatica}")
if(WIN32)
  target_link_libraries(lili_pdf PRIVATE kernel32 ntdll userenv ws2_32 dbghelp synchronization)
elseif(APPLE)
  target_link_options(lili_pdf PRIVATE "-Wl,-dead_strip")
else()
  find_package(Threads REQUIRED)
  target_link_libraries(lili_pdf PRIVATE Threads::Threads m ${CMAKE_DL_LIBS})
  # Fuera lo que no se usa y ningún nombre de Rust hacia fuera.
  target_link_options(lili_pdf PRIVATE "-Wl,--gc-sections" "-Wl,--exclude-libs,ALL" "-Wl,-s")
endif()
