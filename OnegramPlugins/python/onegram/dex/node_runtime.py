import sys
import tracemalloc


def _bounded(callback, seconds, memory):
    from onegram.dex.node_packages import DexNodeError
    from onegram.execution import PluginTimeoutError, budget
    running = tracemalloc.is_tracing()
    if not running:
        tracemalloc.start()
    baseline, _ = tracemalloc.get_traced_memory()
    previous = sys.gettrace()
    counter = [0]

    def check(frame, event, argument):
        counter[0] += 1
        if counter[0] >= 128:
            counter[0] = 0
            current, peak = tracemalloc.get_traced_memory()
            if max(current, peak) - baseline > memory:
                raise DexNodeError('DEX node exceeded traced heap budget')
        return check

    try:
        sys.settrace(check)
        with budget(seconds):
            result = callback()
            current, peak = tracemalloc.get_traced_memory()
            if max(current, peak) - baseline > memory:
                raise DexNodeError('DEX node exceeded traced heap budget')
            return result
    except PluginTimeoutError as error:
        raise DexNodeError('DEX node exceeded execution time budget') from error
    finally:
        sys.settrace(previous)
        if not running:
            tracemalloc.stop()


def load_nodes(path, entry, max_nodes, max_knobs, seconds, memory):
    from onegram.dex.node_packages import DexNodeError, node_type

    def collect():
        from onegram.dex import node_abi
        from onegram.emulation.java_dex import DexClassLoader
        instance = DexClassLoader(path, None, None, None).loadClass(entry['main']).newInstance()
        if not isinstance(instance, node_abi.CpbNodePackage):
            raise DexNodeError('DEX entry does not implement CpbNodePackage')
        declared = instance.nodes()
        if declared is None:
            raise DexNodeError('DEX package returned no node definitions')
        if len(declared) > max_nodes:
            raise DexNodeError('DEX package exceeds node count budget')
        result = []
        seen = set()
        for item in declared:
            if item is None:
                continue
            identifier = str(item.id())
            if not identifier or len(identifier) > 128 or identifier in seen:
                raise DexNodeError('Invalid or duplicate DEX node identifier')
            seen.add(identifier)
            name = str(item.name())
            hint = str(item.hint() or '')
            category = int(item.category())
            if not 0 < len(name) <= 128 or len(hint) > 1024 or not 0 <= category <= 32:
                raise DexNodeError('Invalid DEX node metadata')
            knobs = item.knobs() or ()
            if len(knobs) > max_knobs:
                raise DexNodeError('DEX node exceeds knob count budget')
            normalized = []
            for knob in knobs:
                low, high, start, kind = int(knob.min), int(knob.max), int(knob.start), int(knob.kind)
                label = str(knob.name)
                if not 0 < len(label) <= 96 or not -10000 <= low <= start <= high <= 10000 or not 0 <= kind <= 10:
                    raise DexNodeError('Invalid DEX knob metadata')
                normalized.append({'name': label, 'kind': kind, 'min': low, 'max': high, 'start': start})
            result.append(({'id': identifier, 'type': node_type(identifier), 'name': name,
                            'hint': hint, 'category': category, 'knobs': normalized,
                            'version': entry['version']}, item))
        if not result:
            raise DexNodeError('DEX package contains no usable nodes')
        return result

    return _bounded(collect, seconds, memory)


def invoke_filter(node, bitmap, knobs, seconds, memory):
    from onegram.dex.node_packages import DexNodeError
    if not isinstance(knobs, (tuple, list)) or len(knobs) > 32 or any(type(item) is not int or not -10000 <= item <= 10000 for item in knobs):
        raise DexNodeError('Invalid external node knobs')
    return _bounded(lambda: node.filter(bitmap, list(knobs)), seconds, memory)
