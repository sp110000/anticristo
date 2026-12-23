# QuickJS-ng 0.18.0 (MIT, src/quickjs/LICENSE) sin quickjs-libc: la VM no tiene
# ninguna función del sistema. Compartido por Android, Linux y Windows.
cmake_minimum_required(VERSION 3.10)
project(anticristo_js_library VERSION 0.1.0 LANGUAGES C)

add_library(anticristo_js SHARED
  anticristo_js.c
  quickjs/dtoa.c quickjs/libregexp.c quickjs/libunicode.c quickjs/quickjs.c)
target_include_directories(anticristo_js PRIVATE quickjs)
target_compile_definitions(anticristo_js PRIVATE QUICKJS_NG_BUILD _GNU_SOURCE)
set_target_properties(anticristo_js PROPERTIES
  C_STANDARD 11 C_STANDARD_REQUIRED ON C_EXTENSIONS ON
  C_VISIBILITY_PRESET hidden OUTPUT_NAME anticristo_js)
if(MSVC)
  target_compile_options(anticristo_js PRIVATE /experimental:c11atomics /utf-8 /w)
else()
  # -Wno-error: Flutter compila los plugins con -Werror y esto es código ajeno.
  target_compile_options(anticristo_js PRIVATE -funsigned-char -w)
  target_link_libraries(anticristo_js PRIVATE m)
  if(NOT ANDROID)
    find_package(Threads REQUIRED)
    target_link_libraries(anticristo_js PRIVATE Threads::Threads)
  else()
    target_link_options(anticristo_js PRIVATE "-Wl,-z,max-page-size=16384")
  endif()
endif()
