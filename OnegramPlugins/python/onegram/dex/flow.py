from collections import deque


class UnsupportedFlow(Exception):
    pass


_EXIT = -1


class StructuredFlow:
    def __init__(self, compiler, blocks):
        if len(blocks) > 256 or compiler.code.tries:
            raise UnsupportedFlow()
        self.compiler = compiler
        self.blocks = dict(blocks)
        self.successors = {}
        self.branches = {}
        for index, (start, instructions) in enumerate(blocks):
            last = instructions[-1]
            following = blocks[index + 1][0] if index + 1 < len(blocks) else _EXIT
            name = last.name
            if name.startswith('if-'):
                target = last.pc + (last.b if name.endswith('z') else last.c)
                self.successors[start] = (target, following)
                self.branches[start] = compiler.branch_expression(last)
            elif name.startswith('goto'):
                self.successors[start] = (last.pc + last.a,)
            elif name in ('packed-switch', 'sparse-switch'):
                raise UnsupportedFlow()
            elif name.startswith('return') or name == 'throw':
                self.successors[start] = ()
            else:
                self.successors[start] = (following,)
        reachable = set()
        pending = [0]
        while pending:
            node = pending.pop()
            if node in reachable:
                continue
            if node not in self.blocks:
                raise UnsupportedFlow()
            reachable.add(node)
            pending.extend(self.successors[node])
        self.nodes = reachable
        predecessors = {node: set() for node in reachable}
        for source in reachable:
            for target in self.successors[source]:
                predecessors[target].add(source)
        dominators = {node: set(reachable) for node in reachable}
        dominators[0] = {0}
        changed = True
        while changed:
            changed = False
            for node in sorted(reachable - {0}):
                incoming = predecessors[node]
                value = {node} | set.intersection(*(dominators[parent] for parent in incoming))
                if value != dominators[node]:
                    dominators[node] = value
                    changed = True
        backedges = set()
        loops = {}
        for tail in reachable:
            for header in self.successors[tail]:
                if header not in dominators[tail]:
                    continue
                backedges.add((tail, header))
                members = loops.setdefault(header, {header})
                members.add(tail)
                pending = [tail] if tail != header else []
                while pending:
                    node = pending.pop()
                    for parent in predecessors[node]:
                        if parent not in members:
                            members.add(parent)
                            pending.append(parent)
        self.loops = {}
        for header, members in loops.items():
            if any(predecessors[node] - members for node in members - {header}):
                raise UnsupportedFlow()
            exits = {target for node in members for target in self.successors[node] if target not in members}
            if len(exits) > 1:
                exits = {target for target in exits if self.successors[target]}
            if len(exits) > 1:
                raise UnsupportedFlow()
            self.loops[header] = (members, next(iter(exits)) if exits else _EXIT)
        regions = list(loops.values())
        for index, left in enumerate(regions):
            for right in regions[index + 1:]:
                if left & right and not (left <= right or right <= left):
                    raise UnsupportedFlow()
        forward = {node: tuple(target for target in self.successors[node] if (node, target) not in backedges) for node in reachable}
        indegree = {node: 0 for node in reachable}
        for targets in forward.values():
            for target in targets:
                indegree[target] += 1
        pending = deque(node for node in sorted(reachable) if not indegree[node])
        ordered = []
        while pending:
            node = pending.popleft()
            ordered.append(node)
            for target in forward[node]:
                indegree[target] -= 1
                if not indegree[target]:
                    pending.append(target)
        if len(ordered) != len(reachable):
            raise UnsupportedFlow()
        self.postdominators = {_EXIT: {_EXIT}}
        for node in reversed(ordered):
            targets = forward[node] or (_EXIT,)
            self.postdominators[node] = {node} | set.intersection(*(self.postdominators[target] for target in targets))
        self.emitted = set()

    def emit(self, emitter):
        self.emitter = emitter
        self.region(0, _EXIT, 1, ())
        if self.emitted != self.nodes:
            raise UnsupportedFlow()

    def region(self, node, stop, indent, loops, entering=False):
        while node != _EXIT:
            if loops and not entering:
                header, members, exit_node = loops[-1]
                if node == header:
                    self.emitter.emit(indent, 'continue')
                    return
                if node not in members:
                    if node == exit_node:
                        self.emitter.emit(indent, 'break')
                        return
                    if self.successors[node]:
                        raise UnsupportedFlow()
            entering = False
            if node == stop and not (loops and node not in loops[-1][1] and not self.successors[node]):
                return
            if node in self.loops and (not loops or loops[-1][0] != node):
                members, exit_node = self.loops[node]
                self.emitter.emit(indent, 'while True:')
                self.emitter.emit(indent + 1, '_BUDGET()')
                self.region(node, _EXIT, indent + 1, loops + ((node, members, exit_node),), True)
                node = exit_node
                continue
            if node in self.emitted:
                raise UnsupportedFlow()
            self.emitted.add(node)
            instructions = self.blocks[node]
            last = instructions[-1]
            targets = self.successors[node]
            terminal = node in self.branches or last.name.startswith('goto')
            body = instructions[:-1] if terminal else instructions
            for index, instruction in enumerate(body):
                self.compiler.emit_instruction(self.emitter, indent, instruction, instructions, index)
            if not targets:
                return
            if len(targets) == 1 or targets[0] == targets[1]:
                node = targets[0]
                continue
            left, right = targets
            common = self.postdominators[left] & self.postdominators[right]
            join = max(common, key=lambda target: len(self.postdominators[target]))
            self.emitter.emit(indent, 'if %s:' % self.branches[node])
            begin = len(self.emitter.lines)
            self.region(left, join, indent + 1, loops)
            if len(self.emitter.lines) == begin:
                self.emitter.emit(indent + 1, 'pass')
            self.emitter.emit(indent, 'else:')
            begin = len(self.emitter.lines)
            self.region(right, join, indent + 1, loops)
            if len(self.emitter.lines) == begin:
                self.emitter.emit(indent + 1, 'pass')
            node = join
