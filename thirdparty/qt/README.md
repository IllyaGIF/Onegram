# Qt for Onegram

Sources of Qt and QmlMaterial used by the Material 3 interface style
(`OnegramMaterial`). They are kept in the repository so that every change
needed for iOS 6 is an ordinary commit on top of the upstream code, reviewed
and versioned like the rest of Onegram.

## Upstream

| Directory       | Upstream                                                          | Version  | SHA-256 of the archive                                             |
|-----------------|-------------------------------------------------------------------|----------|--------------------------------------------------------------------|
| `qtbase`        | `qtbase-everywhere-src-6.12.1.tar.xz` from download.qt.io         | 6.12.1   | `cd837bb9fd631e20439a04eaa0c2f252f19ad92fdf5adf10229d0fbc2fab2d53` |
| `qtshadertools` | `qtshadertools-everywhere-src-6.12.1.tar.xz` from download.qt.io  | 6.12.1   | `f8c5b9c91eca0927198918c537d1b4d515f96dc9a3b178a88a1ff1d2f85c7877` |
| `qtdeclarative` | `qtdeclarative-everywhere-src-6.12.1.tar.xz` from download.qt.io  | 6.12.1   | `91853e52d7ba958bfd85ea46b5efcf4a3b28b02e7bcd0e7c97a7b797ed6d1ecc` |
| `QmlMaterial`   | https://github.com/hypengw/QmlMaterial                            | `c6658e0` | commit `c6658e0`; Git LFS fonts checked against their LFS object IDs |

Archives: `https://download.qt.io/official_releases/qt/6.12/6.12.1/submodules/`.

## What the import leaves out

- `tests/` and `examples/` of every Qt module, and `example/` and `tests/` of
  QmlMaterial. The build configures Qt with tests and examples disabled.
- Repository metadata that does not belong to the sources:
  `qtdeclarative/.gitmodules`, and `.gitattributes`/`.gitignore` of QmlMaterial
  (its `.gitattributes` routes fonts through Git LFS, which Onegram does not use).

Everything else is byte-for-byte upstream in the import commit. Changes for
iOS 6 come in later commits; `git log -- thirdparty/qt` lists them.

## Updating

Replace a module directory with the new upstream release using the same
exclusions, commit it on its own, then re-apply the Onegram commits on top
(`git log -- thirdparty/qt/<module>` lists them).
