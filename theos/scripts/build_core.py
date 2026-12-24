#!/usr/bin/env python3
import argparse
import hashlib
import json
import os
import re
import shlex
import tarfile
import tempfile
import urllib.request
import subprocess
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from xcode_graph import ROOT
from toolchain_flags import current_target, reserved_register_flags
from generate import OUT
from build_libvpx import LIBVPX_VERSION, build_libvpx


OPENH264_VERSION = "2.7.0"
OPENH264_SHA256 = "5178775c8b440073e70920e97d195efff721c0e56d0a78cc82c919e95d54924d"


def prepare_openh264(out):
    prefix = "openh264-" + OPENH264_VERSION
    cache = ROOT / "theos/generated/dependency-sources"
    cache.mkdir(exist_ok=True, parents=True)
    archive = cache / (prefix + ".tar.gz")
    directory = out / "openh264"
    directory.mkdir(exist_ok=True, parents=True)
    stamp = directory / "source.sha256"
    if not stamp.exists() or stamp.read_text() != OPENH264_SHA256:
        if not archive.exists():
            url = "https://codeload.github.com/cisco/openh264/tar.gz/refs/tags/v" + OPENH264_VERSION
            with tempfile.TemporaryDirectory(dir=cache) as tmp:
                download = Path(tmp) / archive.name
                urllib.request.urlretrieve(url, download)
                if hashlib.sha256(download.read_bytes()).hexdigest() != OPENH264_SHA256:
                    raise ValueError("Unexpected OpenH264 archive digest")
                download.replace(archive)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != OPENH264_SHA256:
            raise ValueError("Invalid OpenH264 archive: " + str(archive))
        with tarfile.open(archive, "r:gz") as package:
            for member in package:
                if not member.isfile() or not member.name.startswith(prefix + "/"):
                    continue
                relative = member.name[len(prefix) + 1:]
                if relative != "LICENSE" and not re.fullmatch(
                        r"codec/(api/wels|common/(src|inc)|decoder/(core|plus)/(src|inc))/[a-zA-Z0-9_.-]+[.](cpp|h)", relative):
                    continue
                destination = directory / relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(package.extractfile(member).read())
        stamp.write_text(OPENH264_SHA256)
    modules = ("common", "decoder/core", "decoder/plus")
    includes = [directory / "codec/api/wels"] + [directory / "codec" / item / "inc" for item in modules]
    units = sorted(path for item in modules for path in (directory / "codec" / item / "src").glob("*.cpp"))
    if len(units) != 37 or not (directory / "LICENSE").is_file():
        raise ValueError("Incomplete OpenH264 decoder sources in " + str(directory))
    return units, ["-I" + str(path) for path in includes]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--cc", required=True)
    p.add_argument("--c-compiler", required=True)
    p.add_argument("--sdk", required=True)
    p.add_argument("--toolchain", required=True)
    p.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    args = p.parse_args()

    core = ROOT / "thirdparty/TgVoipWebrtcIOS6"
    script = (core / "build_voip_core.sh").read_text()

    def assignment(name):
        match = re.search(r"^" + name + r'="(.*?)"', script, re.M | re.S)
        if not match:
            raise ValueError("Missing shell assignment: " + name)
        return match[1]

    target = current_target()
    arch = target.arch
    minimum = target.deployment
    stdlib = "-stdlib=libc++" if target.uses_libcxx else "-stdlib=libstdc++"

    openssl = OUT / "openssl"

    substitutions = {
        "OPENSSL": str(openssl),
        "ROOT": str(core),
        "SRC": str(core / "src"),
        "ARCH": arch,
        "MIN_VERSION": "-miphoneos-version-min=" + minimum,
    }

    def expand_shell(text):
        return re.sub(
            r"\$(\w+)",
            lambda m: substitutions[m[1]],
            text,
        )

    flags = shlex.split(
        expand_shell(
            assignment("CXXFLAGS") + " " + assignment("INCLUDES")
        )
    )

    if "-I" + str(openssl / "include") not in flags:
        raise ValueError("OpenSSL include path is missing from VoIP core flags")

    platform_flags = []
    if arch == "armv6":
        platform_flags = [
            "-DONEGRAM_ARMV6=1",
            "-include",
            str(ROOT / "theos/compat/ios3/OnegramIOS3Compatibility.h"),
            "-D__AVAILABILITY_INTERNAL__IPHONE_4_0=",
            "-D__AVAILABILITY_INTERNAL__IPHONE_4_3=",
            "-D__AVAILABILITY_INTERNAL__IPHONE_5_0=",
            "-I" + str(OUT / "dependency-sources/libdispatch-libdispatch-187.10"),
            "-I" + str(OUT / "dependency-sources/libclosure-libclosure-38"),
        ] + reserved_register_flags()
    if target.uses_libcxx:
        flags = [flag for flag in flags if not flag.startswith(("-std=", "-stdlib="))]
        flags += ["-std=gnu++14", stdlib, "-I" + str(ROOT / "theos/compat/libcxx")]
    flags += platform_flags

    libvpx = build_libvpx(
        arch,
        shlex.split(args.c_compiler),
        args.sdk,
        minimum,
        args.toolchain,
        args.jobs,
        OUT,
        platform_flags,
    )
    flags += ["-I" + str(libvpx.include)]

    decoder_sources = []
    decoder_flags = []
    if arch in ("armv7", "arm64"):
        decoder_sources, includes = prepare_openh264(OUT)
        decoder_flags = ["-arch", arch, stdlib, "-std=c++11", "-O2", "-DAPPLE_IOS",
                         "-DNDEBUG", "-fno-strict-aliasing", substitutions["MIN_VERSION"]] + includes
        flags += ["-DONEGRAM_OPENH264=1", "-I" + str(OUT / "openh264/codec/api")]

    sources = [
        core / "src" / source
        for source in (core / "voip_core_sources.txt").read_text().split()
    ]

    required = core / "src/tgcalls/v2/SignalingConnection.cpp"

    if required not in sources:
        sources.append(required)

    (OUT / "core-manifest.json").write_text(
        json.dumps(
            {
                "script": "thirdparty/TgVoipWebrtcIOS6/build_voip_core.sh",
                "sources": [
                    str(source.relative_to(ROOT))
                    for source in sources
                ],
                "additional_required_source": str(
                    required.relative_to(ROOT)
                ),
                "reason": "ExternalSignalingConnection requires tgcalls::SignalingConnection::SignalingConnection()",
                "software_decoder": [str(unit.relative_to(ROOT)) for unit in decoder_sources],
                "flags": flags,
            },
            indent=2,
        )
        + "\n"
    )

    output = OUT / "core"
    output.mkdir(parents=True, exist_ok=True)

    archive = OUT / "products/libTgVoipWebrtcIOS6Core.a"
    archive.parent.mkdir(parents=True, exist_ok=True)

    signature = hashlib.sha256()

    for path in sorted(
        p
        for p in core.rglob("*")
        if p.is_file() and p.suffix not in (".a", ".o")
    ):
        signature.update(str(path.relative_to(core)).encode())
        signature.update(path.read_bytes())

    signature.update(args.cc.encode())
    signature.update(args.sdk.encode())
    signature.update(args.toolchain.encode())
    signature.update(str(target).encode())
    signature.update(LIBVPX_VERSION.encode())
    signature.update((openssl / "openssl-state.json").read_bytes())
    if arch == "armv6":
        signature.update((ROOT / "theos/compat/ios3/OnegramIOS3Compatibility.h").read_bytes())
    if target.uses_libcxx:
        for header in sorted((ROOT / "theos/compat/libcxx/tr1").iterdir()):
            signature.update(header.read_bytes())
    signature.update(Path(__file__).read_bytes())

    stamp = output / "signature"
    digest = signature.hexdigest()

    if (
        archive.exists()
        and stamp.exists()
        and stamp.read_text() == digest
    ):
        return

    compiler = shlex.split(args.cc)

    object_map = {}

    for source in sources:
        object_map[source] = output / (
            str(source.relative_to(core / "src"))
            .replace("/", "_")
            + ".o"
        )

    for source in decoder_sources:
        object_map[source] = output / ("openh264_" + source.name + ".o")
    sources.extend(decoder_sources)

    def compile_source(source):
        obj = object_map[source]

        command = (
            compiler
            + [
                "-target",
                arch + "-apple-ios" + minimum,
                "-isysroot",
                args.sdk,
            ]
            + (decoder_flags if source in decoder_sources else flags)
            + [
                "-c",
                str(source),
                "-o",
                str(obj),
            ]
        )

        subprocess.run(command, check=True)

    jobs = max(1, min(args.jobs, len(sources)))

    with ThreadPoolExecutor(max_workers=jobs) as executor:
        futures = {
            executor.submit(compile_source, source): source
            for source in sources
        }

        for future in as_completed(futures):
            future.result()

    objects = [
        str(object_map[source])
        for source in sources
    ]

    subprocess.run(
        [
            str(Path(args.toolchain) / "bin/libtool"),
            "-static",
            "-o",
            str(archive),
        ]
        + objects,
        check=True,
    )

    stamp.write_text(digest)


if __name__ == "__main__":
    main()
