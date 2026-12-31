#!/usr/bin/env python3
import argparse
import functools
import gzip
import http.server
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/tests"))

import sandbox
import sites
from archive import Archive, Replay, loose_key
from browser import Browser, Crash

FOLDER = "MATTERHORN_PROFILE"
WRITING_PAUSE = 2.5
SITE_SCROLLS = 5
SITE_PAUSE = 2.2
SITES_SHARE = 0.5
FINISHED = b"""<script>const waiting = setInterval(() => {
    if (window.benchmarkClient?._hasResults) {
        clearInterval(waiting);
        fetch("/finished", { method: "POST" });
    }
}, 500)</script></body>"""


class BenchmarkHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".mjs": "text/javascript"}

    def reply(self, body):
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path.split("?")[0] == "/":
            return self.reply((Path(self.directory) / "index.html").read_bytes().replace(b"</body>", FINISHED, 1))
        return super().do_GET()

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        self.reply(b"")
        self.server.finished.set()

    def log_message(self, *arguments):
        pass


class RecordedPage(Archive):
    def __init__(self, path):
        with gzip.open(path) as source:
            data = json.load(source)
        self.address = data["address"]
        self.time = data.get("time", round(path.stat().st_mtime * 1000))
        self.responses = data["responses"]
        self.loose = {loose_key(address): response for address, response in reversed(self.responses.items())}


def benchmark_suites(directory):
    blocks = re.split(r'^\s+name: "', (directory / "resources/tests.mjs").read_text(), flags=re.MULTILINE)[1:]
    return [block.split('"')[0] for block in blocks if not re.search(r"^\s+disabled: true", block, re.MULTILINE)]


def record_benchmark(program, directory, folder, rounds, limit):
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(BenchmarkHandler, directory=str(directory)))
    server.finished = threading.Event()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    for suite in benchmark_suites(directory):
        server.finished.clear()
        query = urllib.parse.urlencode({"suites": suite, "iterationCount": rounds, "startAutomatically": "true"})
        os.environ[FOLDER] = str(prepare(folder / "suites" / suite))
        browser = Browser(program, 1024, 748)
        browser.load("http://127.0.0.1:%d/?%s" % (server.server_port, query))
        done = server.finished.wait(limit)
        time.sleep(WRITING_PAUSE)
        browser.stop()
        print("%s: %s" % (suite, "записан" if done else "не успел"), flush=True)


def record_sites(program, folder, filters):
    replay = Replay()
    for path in sorted(sites.RECORDS.glob("*.json.gz")):
        name = path.name.removesuffix(".json.gz")
        if not any(part in name for part in filters):
            continue
        archive = RecordedPage(path)
        replay.open(archive)
        os.environ[FOLDER] = str(prepare(folder / "sites" / name))
        browser = Browser(program, sites.WIDTH, sites.HEIGHT, sites.RATIO)
        try:
            browser.load(archive.address)
            for _ in range(SITE_SCROLLS):
                end = time.monotonic() + SITE_PAUSE
                for _ in browser.events(lambda: end):
                    pass
                browser.send("scroll 0 500")
            print("%s: записан" % name, flush=True)
        except Crash as crash:
            print("%s: %s" % (name, crash), flush=True)
        finally:
            browser.stop()


def prepare(folder):
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    return folder


def count(tool, path):
    shown = subprocess.run([tool, "show", "--detailed-summary", str(path)], capture_output=True, text=True, check=True).stdout
    return max(1, int(re.search(r"Total count: (\d+)", shown)[1]))


def merge(toolchain, folder, output):
    os.environ["LD_LIBRARY_PATH"] = str(toolchain / "lib")
    tool = str(toolchain / "bin/llvm-profdata")
    groups = [list((folder / name).glob("*/*.profraw")) for name in ("suites", "sites")]
    totals = {path: count(tool, path) for group in groups for path in group}
    if not groups[0]:
        raise SystemExit("нет записанных наборов")
    largest = max(totals.values())
    shares = [1, SITES_SHARE * len(groups[0]) / max(1, len(groups[1]))]
    weighted = ["--weighted-input=%d,%s" % (max(1, round(share * largest / totals[path])), path) for group, share in zip(groups, shares) for path in group]
    subprocess.run([tool, "merge", "--sparse", *weighted, "-o", str(output)], check=True, stderr=subprocess.DEVNULL)
    print("%s: %d байт, записей %d" % (output, output.stat().st_size, len(totals)))


def main():
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    benchmark = commands.add_parser("benchmark")
    benchmark.add_argument("directory", type=Path)
    benchmark.add_argument("--rounds", type=int, default=4)
    benchmark.add_argument("--limit", type=int, default=180)
    pages = commands.add_parser("sites")
    pages.add_argument("filters", nargs="+")
    merging = commands.add_parser("merge")
    merging.add_argument("--toolchain", type=Path, default=Path.home() / "theos/toolchain/linux/iphone")
    merging.add_argument("--output", type=Path, default=ROOT / "tools/profile/engine.profile")
    parser.add_argument("--programs", type=Path, default=ROOT / "build/host/profile")
    parser.add_argument("--folder", type=Path, default=ROOT / "build/profile")
    options = parser.parse_args()
    folder = options.folder.resolve()
    if options.command == "benchmark":
        record_benchmark(options.programs.resolve() / "matterhorn", options.directory.resolve(), folder, options.rounds, options.limit)
    elif options.command == "sites":
        sites.enter()
        record_sites(options.programs.resolve() / "matterhorn-tests", folder, options.filters)
    else:
        merge(options.toolchain, folder, options.output)


main()
