# V8 15.9.128.74

`tools/v8/build_v8.py` downloads V8, Abseil, FP16, fast_float, Highway, simdutf and Dragonbox, checks their contents, copies the files from `source` over them and builds a static library for armv7. V8 and the files of the engine that include its headers are compiled with clang 23 and libc++ 23. The host tools need x86_64 Linux with `clang++` and `ld.lld`.

- `source`: changed and added files with their V8 paths. `originals.sha256` holds the checksums of the files they replace.
- `runtime`: functions that iOS 5 lacks, the memory region for generated code and the start of the heap.
- `sources.json`: files of each build step.
- `builtins.profile`: execution profile of the built-in functions. V8 rejects it if the built-in functions change.
- `library.profile`: execution profile of the C++ code for armv7, recorded with clang 23. It applies to the files listed under `profiled` in `sources.json`. Record it again after V8 or the compiler changes.

The math functions come from the LLVM libc in `third_party/llvm`. Temporal, ICU and WebAssembly are off. Both profiles were recorded on an iPhone 4S with Speedometer 3.1 and eight ordinary pages.

## Changed files

| File | Change |
|---|---|
| `src/base/cpu/cpu-arm.cc` | Processor features of armv7 iOS devices |
| `src/base/page-allocator.cc`, `src/base/platform/platform-posix.cc` | Generated code lives in one reserved region. On 32-bit iOS all heap pages follow one random start chosen per process: pages scattered at random leave no room for the 8 MB regions of `malloc`. Darwin gives pages back before it forbids access to them: afterwards iOS 5 refuses and keeps them occupied |
| `src/heap/code-range.cc` | Script engines of workers reserve as much of the code region as they ask for: with 64 MB each the third one found no place on arm64 |
| `src/base/platform/platform-darwin.cc`, `src/codegen/arm/constants-arm.h`, `src/codegen/arm/cpu-arm.cc`, `src/heap/base/asm/arm/push_registers_asm.cc`, `src/libsampler/sampler.cc` | 32-bit ARM on iOS |
| `src/codegen/arm/macro-assembler-arm.cc`, `src/codegen/arm/constants-arm.h`, `src/regexp/arm/regexp-macro-assembler-arm.cc` | Keeps r9 across C++ calls |
| `src/compiler/backend/arm/instruction-selector-arm.cc`, `src/compiler/backend/arm/code-generator-arm.cc` | Shifted index inside the address of a load, small integers as immediate operands, return with one `pop` |
| `src/maglev/maglev-ir.cc` | Unambiguous calls where `intptr_t` is `long` on a 32-bit target |
| `src/base/ieee754.cc` | `sinh`, `cosh` and `tanh` of V8 12.4, LLVM 23 has no double versions |
| `src/utils/sha-256.h` | Built-in SHA-256 instead of BoringSSL |
| `src/snapshot/embedded/platform-embedded-file-writer-mac.*` | Local labels, so that the linker can drop unused code |
| `src/objects/objects.cc` | Window proxy properties |
| `src/regexp/regexp-parser.cc`, `src/regexp/regexp-compiler-tonode.cc`, `src/regexp/unicode-tables.h` | Unicode in regular expressions without ICU |
| `src/builtins/builtins-internal-gen.cc`, `src/builtins/builtins-proxy-gen.cc` | Reads array elements through a proxy or `Reflect.get` in generated code |
| `src/builtins/builtins-string.cc` | `String.prototype.normalize` without ICU |
| `src/codegen/compilation-cache.cc` | Keeps the compiled regular expressions when nothing was added since the last collection |
| `src/zone/accounting-allocator.h`, `src/zone/accounting-allocator.cc` | Reuses compiler memory, up to 2 MB |
| `third_party/abseil-cpp/absl/debugging/internal/examine_stack.cc` | Reads the arm64 program counter without the accessor that older SDKs lack |
| `third_party/googletest/src/googletest/include/gtest/gtest_prod.h` | Only `FRIEND_TEST`, the tests are not downloaded |
