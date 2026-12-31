#!/usr/bin/env python3
import json
import os
from pathlib import Path
import re
import select
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import threading
import time

import onegram_animation
from toolchain_flags import EDITIONS, target_for

ROOT = Path(__file__).resolve().parents[2]
THEOS = ROOT / 'theos'
HISTORY = THEOS / 'generated' / 'build-history.json'
HISTORY_LIMIT = 40
SOURCE_SUFFIXES = ('.m', '.mm', '.c', '.cc', '.cpp', '.cxx', '.s', '.S')
ANSI = re.compile(r'\x1b\[[0-9;?]*[A-Za-z]')
STEP = re.compile(r'Compiling|Linking|Merging|Signing|Packaging|Stripping|Copying|Bundling|Creating')
FAILURE = re.compile(r'error:|fatal error:|Unavailable:')
ABORTED = re.compile(r'^make(?:\[\d+\])?: \*\*\*')
COMPILED = re.compile(r'Compiling (.+) \((armv6|armv7|arm64)\)')
LINKED = re.compile(r'Linking application Telegram \((armv6|armv7|arm64)\)')
FINISHED = re.compile(r'^(?:Staged|IPA ready:) .*/theos/build/(?:[\d.]+/)?(?:(armv6|armv7|arm64)/)?(?:Payload/Telegram\.app|Onegram\.ipa)$')
MATERIAL = re.compile(r'^Material 3: (.+)$')
REUSE = re.compile(r'^(reused|rebuilt) .*/(armv6|armv7|arm64)-build')
NINJA = re.compile(r'^\[(\d+)/(\d+)\] (.+)$')
V8_STARTED = re.compile(r'^V8 (armv7|arm64): (.+)$')
V8_FINISHED = re.compile(r'^V8 (armv7|arm64) ready$')
V8_SOURCES = ROOT / 'Matterhorn' / 'third_party' / 'v8' / 'sources.json'
V8_HOST = THEOS / 'generated' / 'v8-host'
BAR = 24
SMALL = 16
LARGE = 60


def median(values, fallback=None):
    values = [value for value in values if value is not None]
    return statistics.median(values) if values else fallback


def duration(seconds):
    seconds = int(round(seconds))
    if seconds < 60:
        return str(seconds) + 's'
    if seconds < 3600:
        return '%dm %02ds' % divmod(seconds, 60)
    return '%dh %02dm' % divmod(seconds // 60, 60)


class Request:
    def __init__(self, arguments):
        values = dict(argument.split('=', 1) for argument in arguments if '=' in argument and not argument.startswith('-'))
        if 'universal3' in arguments:
            targets = EDITIONS['classic']
        elif 'universal' in arguments:
            targets = EDITIONS['onegram']
        else:
            arch = values.get('ONEGRAM_ARCH', 'armv7')
            targets = {arch: target_for(arch, values.get('ONEGRAM_SDK', ''))}
        self.architectures = list(targets)
        plugins = values.get('ONEGRAM_PLUGINS', '') != '0' and (ROOT / 'OnegramPlugins' / 'OGPlugins.h').is_file()
        launch = values.get('ONEGRAM_LAUNCH_PROFILE', '') == '1'
        material = values.get('ONEGRAM_MATERIAL', '0') == '1'
        self.objects = {}
        self.outputs = {}
        for architecture, target in targets.items():
            self.outputs[architecture] = THEOS / 'build' / target.directory
            name = architecture + '-build'
            if architecture != 'armv6' and not plugins:
                name += '-noplugins'
            if launch:
                name += '-launch'
            if architecture != 'armv6' and material:
                name += '-material'
            self.objects[architecture] = THEOS / '.theos' / 'obj' / Path(target.directory).parent / name
        self.object_names = {arch: str(path.relative_to(THEOS / '.theos' / 'obj')) for arch, path in self.objects.items()}
        self.key = ' '.join(self.object_names.values())


def read_history():
    try:
        saved = json.loads(HISTORY.read_text())
    except (OSError, ValueError):
        return []
    return saved if isinstance(saved, list) else []


def changed_files(since):
    excluded = {str(ROOT / '.git'), str(THEOS / '.theos'), str(THEOS / 'generated'), str(THEOS / 'build')}
    result = []
    for base, directories, files in os.walk(ROOT):
        directories[:] = [name for name in directories if os.path.join(base, name) not in excluded and name != '__pycache__']
        for name in files:
            path = os.path.join(base, name)
            try:
                modified = os.stat(path).st_mtime
            except OSError:
                continue
            if modified > since:
                result.append((path, modified))
    return result


def object_moment(path):
    try:
        return os.stat(path).st_mtime
    except FileNotFoundError:
        return 0.0


def object_moments(directory, cache):
    if directory not in cache:
        moments = {}
        for entry in os.listdir(directory) if os.path.isdir(directory) else ():
            if entry.endswith(('.o', '.Td')):
                name = entry.rsplit('.', 2)[0]
                moment = object_moment(os.path.join(directory, entry)) if entry.endswith('.o') else 0.0
                moments[name] = max((moment, entry), moments.get(name, (0.0, '')))
        cache[directory] = moments
    return cache[directory]


def stale_sources(objects, architecture, changed, since, started):
    changes = {}
    headers = {}
    for path, modified in changed:
        if modified <= since:
            continue
        relative = os.path.relpath(path, THEOS)
        if path.endswith(SOURCE_SUFFIXES):
            changes[os.path.normpath(os.path.join(objects, architecture, relative))] = modified
        else:
            headers[path] = modified
            headers[relative] = modified
    if headers and objects.is_dir():
        with tempfile.NamedTemporaryFile('w', suffix='.patterns') as patterns:
            patterns.write('\n'.join(headers) + '\n')
            patterns.flush()
            found = subprocess.run(['grep', '-roZF', '--include=*.Td', '-f', patterns.name, str(objects)],
                                   capture_output=True, text=True, timeout=30).stdout
        for line in found.splitlines():
            dependency_file, _, header = line.partition('\0')
            recorded = dependency_file.rsplit('.', 2)[0]
            changes[recorded] = max(headers[header], changes.get(recorded, 0.0))
    listings = {}
    count = 0
    comparable = 0
    for recorded, modified in changes.items():
        directory, name = os.path.split(recorded)
        built, entry = object_moments(directory, listings).get(name, (None, None))
        if built is not None and (built < modified or built >= started):
            count += 1
            comparable += os.path.exists(os.path.join(directory, entry + '.declarations'))
    return count, comparable


class ReuseLog:
    def __init__(self):
        self.path = os.environ.get('ONEGRAM_REUSE_LOG')
        self.enabled = bool(self.path) and os.environ.get('ONEGRAM_REUSE_OBJECTS', '1') != '0'
        self.offset = 0
        self.reused = {}
        self.rebuilt = {}

    def update(self):
        if not self.enabled:
            return
        try:
            with open(self.path, 'rb') as file:
                file.seek(self.offset)
                contents = file.read()
        except FileNotFoundError:
            return
        complete = contents[:contents.rfind(b'\n') + 1]
        self.offset += len(complete)
        for line in complete.decode('utf-8', 'replace').splitlines():
            match = REUSE.match(line)
            if match:
                counts = self.reused if match[1] == 'reused' else self.rebuilt
                counts[match[2]] = counts.get(match[2], 0) + 1

    def total(self):
        return sum(self.reused.values())


class Estimator:
    def __init__(self, request, started, reuse):
        self.request = request
        self.started = started
        self.reuse = reuse
        self.history = read_history()
        self.records = [record for record in self.history if record.get('key') == request.key][-6:]
        if not self.records:
            plain = request.key.replace('-material', '')
            self.records = [record for record in self.history if record.get('key') == plain][-6:]
        self.offset = 0.0
        self.expected = {}
        self.comparable = {}
        self.compiled = {architecture: 0 for architecture in request.architectures}
        self.first_compile = {}
        self.last_compile = {}
        self.linked = {}
        self.finished = {}
        self.steps = 0
        self.aborted = False
        self.lock = threading.Lock()
        threading.Thread(target=self.predict, daemon=True).start()

    def reference(self, architecture):
        name = self.request.object_names[architecture]
        for record in reversed(self.history):
            if name in record.get('objects', []):
                return record['started']
        binary = self.request.outputs[architecture] / 'Payload/Telegram.app/Telegram'
        try:
            return binary.stat().st_mtime
        except OSError:
            return None

    def predict(self):
        try:
            references = {architecture: self.reference(architecture) for architecture in self.request.architectures}
            known = [value for value in references.values() if value is not None]
            changed = changed_files(min(known)) if known else []
            for architecture, since in references.items():
                if since is None:
                    continue
                count, comparable = stale_sources(self.request.objects[architecture], architecture, changed, since, self.started)
                with self.lock:
                    self.expected[architecture] = count
                    self.comparable[architecture] = comparable if self.reuse.enabled else 0
        except (OSError, ValueError, subprocess.SubprocessError):
            return

    def observe(self, line, now):
        if ABORTED.search(line):
            self.aborted = True
        if STEP.search(line):
            self.steps += 1
        match = COMPILED.search(line)
        if match:
            architecture = match[2]
            if architecture in self.compiled:
                self.compiled[architecture] += 1
                self.first_compile.setdefault(architecture, now)
                self.last_compile[architecture] = now
            return
        match = LINKED.search(line)
        if match and match[1] in self.compiled:
            self.linked[match[1]] = now
            return
        match = FINISHED.search(line)
        if match:
            architecture = match[1] or 'armv7'
            if architecture in self.compiled:
                self.finished[architecture] = now

    def samples(self, architecture):
        return [record['architectures'][architecture] for record in self.records if architecture in record.get('architectures', {})]

    def pending(self, architecture):
        with self.lock:
            expected = self.expected.get(architecture)
        compiled = self.compiled[architecture]
        if expected is None:
            return None
        if compiled > expected + max(8, expected // 5):
            totals = [sample['compiled'] for sample in self.samples(architecture)]
            expected = max(totals + [compiled])
        return max(expected, compiled)

    def built(self, architecture):
        return max(0, self.compiled[architecture] - self.reuse.reused.get(architecture, 0))

    def pace(self, architecture):
        built = self.built(architecture)
        if built < LARGE or self.last_compile[architecture] <= self.first_compile[architecture]:
            return None
        return (self.last_compile[architecture] - self.first_compile[architecture]) / (built - 1)

    def remaining_compilations(self, architecture, expected):
        remaining = max(0, expected - self.compiled[architecture])
        reused = self.reuse.reused.get(architecture, 0)
        compared = reused + self.reuse.rebuilt.get(architecture, 0)
        with self.lock:
            comparable = self.comparable.get(architecture, 0)
        comparable = min(remaining, max(0, comparable - compared))
        return remaining - comparable * (reused + 1) / (compared + 2)

    def finish(self, architecture, now):
        if architecture in self.finished:
            return self.finished[architecture]
        samples = self.samples(architecture)
        if not samples:
            return None
        if architecture in self.linked:
            after = median([sample['finish'] - sample['link'] for sample in samples if sample.get('link') is not None])
            return None if after is None else max(now, self.linked[architecture] + after)
        expected = self.pending(architecture)
        compiled = self.compiled[architecture]
        if expected is None:
            expected = max(compiled, int(median([sample['compiled'] for sample in samples], 0)))
        after = median([sample['finish'] - sample['last'] for sample in samples if sample.get('last') is not None])
        pace = self.pace(architecture)
        if pace is None:
            pace = median([sample['pace'] for sample in samples if sample.get('pace') is not None])
        if compiled and compiled >= expected and after is not None:
            return max(now, self.last_compile[architecture] + after)
        if expected > SMALL and compiled and pace is not None and after is not None:
            return max(now, self.last_compile[architecture]) + self.remaining_compilations(architecture, expected) * pace + after
        idle = median([sample['finish'] for sample in samples if not sample['compiled']])
        small = median([sample['finish'] for sample in samples if 0 < sample['compiled'] <= SMALL])
        base = (small if small is not None else idle) if expected else (idle if idle is not None else small)
        if expected > SMALL:
            before = median([sample['first'] for sample in samples if sample.get('first') is not None])
            if before is None or pace is None or after is None:
                return None
            return max(now, before + self.remaining_compilations(architecture, expected) * pace + after)
        return None if base is None else max(now, base)

    def remaining(self, now):
        finishes = [self.finish(architecture, now) for architecture in self.request.architectures]
        if any(value is None for value in finishes):
            return None
        tail = median([record['total'] - max(sample['finish'] for sample in record['architectures'].values()) for record in self.records])
        if tail is None:
            return None
        return max(0.0, max(finishes) + tail - now)

    def total_steps(self):
        counts = [self.pending(architecture) for architecture in self.request.architectures]
        other = median([record['steps'] - sum(sample['compiled'] for sample in record['architectures'].values()) for record in self.records])
        if other is None or any(count is None for count in counts):
            return None
        return max(self.steps, int(other) + sum(counts))

    def save(self, total):
        if self.aborted or any(architecture not in self.finished for architecture in self.request.architectures):
            return
        architectures = {}
        for architecture in self.request.architectures:
            compiled = self.compiled[architecture]
            first = self.first_compile.get(architecture)
            last = self.last_compile.get(architecture)
            architectures[architecture] = {
                'compiled': compiled,
                'first': first,
                'last': last,
                'pace': self.pace(architecture),
                'link': self.linked.get(architecture),
                'finish': self.finished[architecture],
            }
        record = {'key': self.request.key, 'objects': list(self.request.object_names.values()),
                  'started': self.started, 'total': total, 'steps': self.steps, 'architectures': architectures,
                  'material': self.offset}
        history = (read_history() + [record])[-HISTORY_LIMIT:]
        HISTORY.parent.mkdir(parents=True, exist_ok=True)
        temporary = HISTORY.with_name(HISTORY.name + '.' + str(os.getpid()) + '.tmp')
        temporary.write_text(json.dumps(history, sort_keys=True) + '\n')
        temporary.replace(HISTORY)


COMPILERS = re.compile(r'^(?:clang|gcc|cc|c\+\+|g\+\+)(?:\+\+)?(?:-[\d.]+)?$|-(?:clang|gcc|g\+\+)(?:\+\+)?$')
QUIET = 5
DIAGNOSTIC = re.compile(r': (?:warning|note|remark): ')


class Activity:
    """The newest process of the build, for the moments when the build prints nothing."""

    def __init__(self):
        self.proc = Path('/proc')
        self.home = os.path.expanduser('~')
        self.ticks = os.sysconf('SC_CLK_TCK') if hasattr(os, 'sysconf') else 100
        self.checked = 0.0
        self.text = None

    def shorten(self, argument):
        if argument.startswith(str(ROOT) + '/'):
            return argument[len(str(ROOT)) + 1:]
        if self.home and argument.startswith(self.home + '/'):
            return '~' + argument[len(self.home):]
        return argument

    def describe(self, argv):
        name = os.path.basename(argv[0])
        if name.startswith('python') and len(argv) > 1:
            rest = [argument for argument in argv[1:] if not argument.startswith('-') or argument.startswith('--')]
            if rest:
                return os.path.basename(rest[0]) + ' ' + ' '.join(self.shorten(argument) for argument in rest[1:])
        if COMPILERS.search(name):
            sources = [argument for argument in argv[1:] if argument.endswith(SOURCE_SUFFIXES + ('.cpp', '.c'))]
            if sources:
                return name + ' ' + self.shorten(sources[-1])
        return ' '.join([name] + [self.shorten(argument) for argument in argv[1:]])

    def current(self, now):
        if now - self.checked < 1:
            return self.text
        self.checked = now
        self.text = None
        if not self.proc.is_dir():
            return None
        children = {}
        started = {}
        for entry in self.proc.iterdir():
            if not entry.name.isdigit():
                continue
            try:
                fields = (entry / 'stat').read_text().rsplit(')', 1)[1].split()
            except (OSError, IndexError):
                continue
            children.setdefault(int(fields[1]), []).append(int(entry.name))
            started[int(entry.name)] = int(fields[19])
        own = os.getpid()
        leaves = []
        pending = [pid for pid in children.get(os.getppid(), []) if pid != own]
        while pending:
            pid = pending.pop()
            below = children.get(pid, [])
            if below:
                pending.extend(below)
            else:
                leaves.append(pid)
        best = None
        for pid in sorted(leaves, key=lambda pid: started.get(pid, 0), reverse=True):
            try:
                argv = [part.decode('utf-8', 'replace') for part in (self.proc / str(pid) / 'cmdline').read_bytes().split(b'\0') if part]
            except OSError:
                continue
            if not argv or os.path.basename(argv[0]) in ('tee', 'sleep', 'cat'):
                continue
            best = (pid, argv)
            break
        if best is None:
            return None
        pid, argv = best
        try:
            uptime = float(Path('/proc/uptime').read_text().split()[0])
            running = duration(max(0.0, uptime - started[pid] / self.ticks)) + '  '
        except (OSError, ValueError, KeyError):
            running = ''
        self.text = running + self.describe(argv)
        return self.text


class Material:
    """Stages of build_material.py and the progress of the ninja run inside the current one."""

    def __init__(self):
        self.stage = None
        self.stage_started = None
        self.reset(None)

    def reset(self, now):
        self.done = 0
        self.total = 0
        self.target = ''
        self.run_started = now
        self.run_first = 0

    def observe(self, line, now):
        """Returns the line to keep in the log when a stage ends."""
        match = MATERIAL.match(line)
        if match:
            ended = None
            if self.stage is not None:
                ended = 'Material 3: ' + self.stage + ' (' + duration(now - self.stage_started) + ')'
            text = match[1]
            if text.startswith('bundle ready'):
                self.stage = None
                return ended
            self.stage = text
            self.stage_started = now
            self.reset(None)
            return ended
        if self.stage is None:
            return None
        match = NINJA.match(line)
        if match:
            done, total = int(match[1]), int(match[2])
            if self.run_started is None or done < self.done:
                self.reset(now)
                self.run_first = done
            self.done = done
            self.total = total
            self.target = os.path.basename(match[3].split()[-1]) if match[3].split() else ''
        return None

    def remaining(self, now):
        built = self.done - self.run_first
        if self.run_started is None or built < 20 or now - self.run_started < 30 or self.total <= self.done:
            return None
        return (self.total - self.done) * (now - self.run_started) / built

    def label(self, now, separator, target=True):
        text = 'Material 3 ' + separator + ' ' + self.stage + ' (' + duration(now - self.stage_started) + ')'
        remaining = self.remaining(now)
        if remaining is not None:
            text += ' ' + separator + ' ~' + duration(remaining) + ' left'
        if target and self.target:
            text += ' ' + separator + ' ' + self.target
        return text


class Moments(dict):
    def __init__(self, directory):
        super().__init__()
        self.directory = directory

    def __missing__(self, name):
        try:
            moment = os.stat(os.path.join(self.directory, name)).st_mtime_ns
        except OSError:
            moment = float('inf')
        self[name] = moment
        return moment


class V8Slice:
    def __init__(self, architecture, output, began):
        self.began = began
        self.done = 0
        self.total = None
        groups = json.loads(V8_SOURCES.read_text())
        replacements = groups.pop('replacements').get(architecture, {})
        sources = {group: [name for listed in names for name in replacements.get(listed, [listed])] for group, names in groups.items()}
        tools = {name for group in ('bytecodes', 'torque', 'snapshot') for name in sources[group]}
        library = {name + '.o' for name in sources['library']} | {'snapshot.o'}
        self.tools = [str(V8_HOST / architecture / 'objects' / (name + '.o')) for name in tools]
        self.library = [os.path.join(output, 'objects', name) for name in library]
        self.stale = {}

    def is_stale(self, path, built, moments):
        try:
            with open(path + '.d') as dependencies:
                names = dependencies.read().replace('\\\n', ' ').split(': ', 1)[1].split()
        except (OSError, IndexError):
            return True
        return not os.path.exists(path + '.json') or max(map(moments.__getitem__, names), default=0) > built

    def count(self, paths, moments):
        done = pending = 0
        for path in paths:
            try:
                built = os.stat(path).st_mtime_ns
            except OSError:
                built = 0
            if built >= self.began * 1000000000:
                done += 1
                continue
            if self.stale.get(path) != built and self.is_stale(path, built, moments):
                self.stale[path] = built
            pending += self.stale.get(path) == built
        return done, pending

    def update(self):
        moments = Moments(str(V8_HOST / 'source'))
        tools, tools_pending = self.count(self.tools, moments)
        library, library_pending = self.count(self.library, moments)
        if library:
            tools_pending = 0
        self.done = tools + library
        self.total = self.done + tools_pending + library_pending

    def remaining(self, now):
        if self.total is None or self.total > self.done and (self.done < 20 or now - self.began < 30):
            return None
        return (self.total - self.done) * (now - self.began) / max(1, self.done)


class V8:
    def __init__(self):
        self.slices = {}
        self.thread = None

    def observe(self, line, now):
        match = V8_STARTED.match(line)
        if match:
            try:
                self.slices[match[1]] = V8Slice(match[1], match[2], now)
            except (OSError, ValueError, KeyError):
                return None
            if self.thread is None or not self.thread.is_alive():
                self.thread = threading.Thread(target=self.watch, daemon=True)
                self.thread.start()
            return None
        match = V8_FINISHED.match(line)
        current = self.slices.pop(match[1], None) if match else None
        if current is None:
            return None
        current.update()
        if not current.done:
            return None
        return 'V8 %s: %d files (%s)' % (match[1], current.done, duration(now - current.began))

    def watch(self):
        while self.slices:
            began = time.monotonic()
            for current in list(self.slices.values()):
                current.update()
            time.sleep(max(2.0, 10 * (time.monotonic() - began)))

    def progress(self):
        current = list(self.slices.values())
        if any(item.total is None for item in current):
            return sum(item.done for item in current), None
        return sum(item.done for item in current), sum(item.total for item in current)

    def remaining(self, now):
        values = [item.remaining(now) for item in list(self.slices.values())]
        return None if any(value is None for value in values) else max(values, default=0.0)

    def label(self, now, separator):
        parts = ['V8']
        for architecture, item in sorted(self.slices.items()):
            parts.append(architecture + ' ' + str(item.done) + ('' if item.total is None else '/' + str(item.total)))
        remaining = self.remaining(now)
        if remaining is not None:
            parts.append('~' + duration(remaining) + ' left')
        return (' ' + separator + ' ').join(parts)


class Display:
    def __init__(self):
        self.interactive = sys.stdout.isatty() and os.environ.get('TERM', '') != 'dumb'
        self.color = self.interactive and 'NO_COLOR' not in os.environ
        self.unicode = 'utf' in (sys.stdout.encoding or '').lower()
        self.spinner = '⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' if self.unicode else '|/-\\'
        self.frames = {}
        self.drawn = 0
        self.tick = 0
        if self.interactive:
            sys.stdout.write('\x1b[?25l')

    def close(self):
        if self.interactive:
            sys.stdout.write('\x1b[?25h')
            sys.stdout.flush()

    def paint(self, code, text):
        return '\x1b[' + code + 'm' + text + '\x1b[0m' if self.color else text

    def erasure(self):
        drawn = self.drawn
        self.drawn = 0
        return '\r\x1b[2K' + '\x1b[1A\x1b[2K' * (drawn - 1) if drawn else ''

    def permanent(self, text):
        sys.stdout.write(self.erasure() + text + '\n')

    def animation(self, elapsed, size):
        if size.columns <= onegram_animation.WIDTH or size.lines < onegram_animation.HEIGHT + 6:
            return []
        index = int(elapsed / onegram_animation.FRAME_SECONDS) % onegram_animation.FRAMES
        if index not in self.frames:
            self.frames[index] = onegram_animation.frame(index, self.color)
        return self.frames[index]

    def head(self, steps, total, reused, elapsed, remaining, width, final):
        if remaining is not None:
            fraction = 1.0 if final else elapsed / (elapsed + remaining) if elapsed + remaining > 0 else 0.0
        elif total:
            fraction = min(1.0, steps / total)
        else:
            fraction = 1.0 if final else 0.0
        skipped = '  ' + str(reused) + ' reused' if reused else ''
        size = min(BAR, max(0, width - 44 - len(skipped)))
        filled = min(size, int(fraction * size))
        full, empty = ('█', '░') if self.unicode else ('#', '-')
        mark = ' ' if final else self.spinner[self.tick // 2 % len(self.spinner)]
        counts = str(steps) + ('/' + str(total) if total else '')
        text = self.paint('38;5;38', mark) + ' ' + self.paint('38;5;38', full * filled) + self.paint('38;5;245', empty * (size - filled))
        text += ' ' + counts + self.paint('38;5;245', skipped) + '  ' + self.paint('38;5;245', '%.1fs' % elapsed if elapsed < 60 else duration(elapsed))
        if remaining is not None and not final:
            text += '  ' + self.paint('1', ('~' + duration(remaining) if remaining >= 1 else '<1s') + ' left')
        return text

    def status(self, steps, total, reused, elapsed, remaining, label):
        size = shutil.get_terminal_size((80, 24))
        width = max(20, size.columns - 1)
        marker = '›' if self.unicode else '>'
        lines = self.animation(elapsed, size) + [self.head(steps, total, reused, elapsed, remaining, width, False),
                                                 '  ' + self.paint('38;5;245', marker) + ' ' + label[:max(0, width - 4)]]
        if self.drawn == len(lines):
            rise = '\x1b[%dA' % (len(lines) - 1) if len(lines) > 1 else ''
            sys.stdout.write('\r' + rise + '\x1b[K\n'.join(lines) + '\x1b[K')
        else:
            sys.stdout.write(self.erasure() + '\n'.join(lines))
            self.drawn = len(lines)
        self.tick += 1
        sys.stdout.flush()

    def finish(self, steps, reused, elapsed):
        width = max(20, shutil.get_terminal_size((80, 24)).columns - 1)
        sys.stdout.write(self.erasure() + self.head(steps, None, reused, elapsed, None, width, True) + '\n')
        sys.stdout.flush()


def main():
    started = time.time()
    sys.stdout.reconfigure(errors='replace')
    display = Display()
    try:
        run(display, started)
    finally:
        display.close()


def run(display, started):
    reuse = ReuseLog()
    try:
        estimator = Estimator(Request(sys.argv[1:]), started, reuse)
    except Exception:
        estimator = None
    material = Material()
    v8 = V8()
    waiting = None
    activity = Activity()
    steps = 0
    label = ''
    latest = ''
    heard = started
    stepped = 0.0
    seen = set()
    buffer = b''
    source = sys.stdin.fileno()
    open_input = True
    drawn = 0.0
    while open_input:
        ready = select.select([source], [], [], onegram_animation.FRAME_SECONDS)[0] if display.interactive else [source]
        now = time.time()
        if ready:
            chunk = os.read(source, 65536)
            if not chunk:
                open_input = False
            buffer += chunk
            *lines, buffer = buffer.split(b'\n')
            if not open_input and buffer:
                lines.append(buffer)
            for raw in lines:
                line = ANSI.sub('', raw.decode('utf-8', 'replace')).rstrip('\r')
                if line.strip():
                    heard = now
                    if not line[:1].isspace() and not DIAGNOSTIC.search(line):
                        latest = line.replace('==> ', '').strip()
                foreign = MATERIAL.match(line) or NINJA.match(line) or line.startswith(('Material 3 runs', '-- '))
                if estimator is not None and not foreign:
                    try:
                        estimator.observe(line, (waiting or now) - started - estimator.offset)
                    except Exception:
                        estimator = None
                for ended in (material.observe(line, now), v8.observe(line, now)):
                    if ended is not None:
                        display.permanent(display.paint('38;5;245', ('✓ ' if display.unicode else '* ') + ended))
                busy = material.stage is not None or bool(v8.slices)
                if busy and waiting is None:
                    waiting = now
                elif not busy and waiting is not None:
                    if estimator is not None:
                        estimator.offset += now - waiting
                    waiting = None
                if MATERIAL.match(line) and not display.interactive:
                    print(line, flush=True)
                elif material.stage is not None and not display.interactive and NINJA.match(line) and material.done % 500 == 0:
                    print('[%d/%d] %s' % (material.done, material.total, material.target), flush=True)
                if STEP.search(line) and not foreign:
                    steps += 1
                    label = line
                    stepped = now
                    if not display.interactive and steps % 100 == 0:
                        print('[%d] %s' % (steps, line), flush=True)
                if FAILURE.search(line) and line not in seen and len(seen) < 8:
                    seen.add(line)
                    display.permanent(('\n' if not display.interactive else '') + line)
        if display.interactive and open_input and now - drawn >= onegram_animation.FRAME_SECONDS:
            drawn = now
            reuse.update()
            remaining = total = None
            if estimator is not None:
                try:
                    remaining = estimator.remaining((waiting or now) - started - estimator.offset)
                    total = estimator.total_steps()
                except Exception:
                    estimator = None
            text = label if now - stepped < QUIET else latest or label
            text = text.replace('==> ', '').strip()
            if now - heard >= QUIET:
                try:
                    running = activity.current(now)
                except Exception:
                    running = None
                if running:
                    text = ('⧗ ' if display.unicode else '~ ') + running
            if material.stage is not None:
                separator = '·' if display.unicode else '-'
                quiet = now - heard >= QUIET
                head = material.label(now, separator, not quiet)
                if quiet:
                    head += ' ' + separator + ' ' + text
                display.status(material.done, material.total or None, 0, now - started, None, head)
            elif v8.slices:
                separator = '·' if display.unicode else '-'
                done, expected = v8.progress()
                engine = v8.remaining(now)
                remaining = None if engine is None or remaining is None else engine + remaining
                display.status(done, expected, 0, now - started, remaining, v8.label(now, separator) + ' ' + separator + ' ' + text)
            else:
                display.status(steps, total, reuse.total(), now - started, remaining, text)
    total = time.time() - started
    reuse.update()
    if display.interactive:
        display.finish(steps, reuse.total(), total)
    else:
        print(flush=True)
    if estimator is not None:
        try:
            estimator.save(total - estimator.offset)
        except Exception:
            return


def interrupted(number, frame):
    raise KeyboardInterrupt


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, interrupted)
    try:
        main()
    except KeyboardInterrupt:
        sys.stdout.write('\n')
