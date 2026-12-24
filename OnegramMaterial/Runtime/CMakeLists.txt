cmake_minimum_required(VERSION 3.21)

project(OnegramMaterialBuiltins LANGUAGES C)

set(ONEGRAM_LLVM_SOURCE_DIR "" CACHE PATH "thirdparty/llvm of Onegram")
set(builtins "${ONEGRAM_LLVM_SOURCE_DIR}/compiler-rt/lib/builtins")
if(NOT EXISTS "${builtins}/int_lib.h")
  message(FATAL_ERROR "ONEGRAM_LLVM_SOURCE_DIR must point to thirdparty/llvm")
endif()

add_library(onegram_builtins STATIC
  "${builtins}/extendhfsf2.c"
  "${builtins}/os_version_check.c"
  "${builtins}/truncsfhf2.c")
set_target_properties(onegram_builtins PROPERTIES OUTPUT_NAME clang_rt.onegram)
target_compile_options(onegram_builtins PRIVATE -O2 -fno-builtin -fvisibility=hidden -std=c11)

install(TARGETS onegram_builtins ARCHIVE DESTINATION lib)
