# LLVM runtimes for Onegram

The C++ runtime of the Material 3 interface style: libc++, libc++abi and the
compiler-rt builtins from LLVM 23.1.7. They are built from these sources for
the armv7 slice against iPhoneOS 6.1 SDK and linked statically into
`OnegramMaterial.o`, so Qt runs on the same system libraries as the rest of
Onegram on iOS 6 instead of headers and libraries of a newer SDK.

## Upstream

`llvm-project-23.1.7.src.tar.xz` from
https://github.com/llvm/llvm-project/releases/tag/llvmorg-23.1.7,
SHA-256 `dad1251bcc0b96000c6dc68097b571b7de9794cb77c30c0adbd35d297de6923c`.

## What the import keeps

- `runtimes/`, `cmake/`, `llvm/cmake/` — the runtimes build.
- `libcxx/`, `libcxxabi/` — without `test/`, `docs/` and `benchmarks/`.
- `libc/` — only the parts libc++ includes: `hdr/`, `shared/`, `src/__support/`,
  `include/llvm-libc-macros/`, `include/llvm-libc-types/` and
  `include/__llvm-libc-common.h`.
- `compiler-rt/` — `cmake/`, `include/` and `lib/builtins/`.

Everything kept is byte-for-byte upstream in the import commit. Changes for
iOS 6 come in later commits; `git log -- thirdparty/llvm` lists them.

## Configuration

libc++ uses its own ABI namespace (`std::__og`), so its symbols never meet
the system libc++ that the rest of Onegram links against. libc++abi uses the
system SjLj unwinder of iOS 6. `std::filesystem` is disabled: iOS 6 has none
of the `*at()` calls it needs.
