# The Flutter tooling requires that developers have a version of Visual Studio
# installed that includes CMake 3.14 or later. You should not increase this
# version, as doing so will cause the plugin to fail to compile for some
# customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# Project-level configuration.
set(PROJECT_NAME "vierordt_llm")
project(${PROJECT_NAME} LANGUAGES CXX)

# Invoke the build for native code shared with the other target platforms.
# This can be changed to accommodate different builds.
add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../src" "${CMAKE_CURRENT_BINARY_DIR}/shared")

# List of absolute paths to libraries that should be bundled with the plugin.
# This list could contain prebuilt libraries, or libraries created by an
# external build triggered from this build file.
# Con variantes de CPU (ver ../src/CMakeLists.txt) llama.cpp va en librerías
# aparte: hay que copiarlas todas junto a vierordt_llm.
set(_libs $<TARGET_FILE:vierordt_llm> $<TARGET_FILE:llama>
    $<TARGET_FILE:mtmd>
    $<TARGET_FILE:ggml> $<TARGET_FILE:ggml-base>)
foreach(v ${VLLM_X86_VARIANTS})
  list(APPEND _libs $<TARGET_FILE:ggml-cpu-${v}>)
endforeach()
if (VLLM_VULKAN)
  list(APPEND _libs $<TARGET_FILE:ggml-vulkan>)
endif()
if (VLLM_IMAGENES)
  list(APPEND _libs $<TARGET_FILE:vierordt_imagen>)
endif()
set(vierordt_llm_bundled_libraries ${_libs} PARENT_SCOPE)
