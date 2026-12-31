R"js((function (enqueue, isError) {
"use strict";
const global = globalThis;
const define = Object.defineProperty;
const { apply, construct } = Reflect;
const method = (target, name, value, length = value.length) => {
    if (Object.hasOwn(target, name))
        return;
    define(value, "length", { value: length, configurable: true });
    define(target, name, { value, writable: true, configurable: true });
};
const methods = (target, source) => {
    for (const name of Object.getOwnPropertyNames(source))
        method(target, name, source[name]);
};
const requireFunction = (value, label) => {
    if (typeof value !== "function")
        throw new TypeError(`${label} is not a function`);
    return value;
};
const requireObject = (value, label) => {
    if (value === null || (typeof value !== "object" && typeof value !== "function"))
        throw new TypeError(`${label} is not an object`);
    return value;
};

method(global, "queueMicrotask", {
    queueMicrotask(callback) {
        requireFunction(callback, "The microtask callback");
        enqueue(() => {
            try {
                callback();
            } catch (error) {
                (global.reportError ?? global.console?.error)?.(error);
            }
        });
    }
}.queueMicrotask);
define(global, "queueMicrotask", { enumerable: true });

const dispose = Symbol("Symbol.dispose");
const asyncDispose = Symbol("Symbol.asyncDispose");
if (!Symbol.dispose)
    define(Symbol, "dispose", { value: dispose });
if (!Symbol.asyncDispose)
    define(Symbol, "asyncDispose", { value: asyncDispose });

methods(Error, { isError(value) { return isError(value); } });

const collectGroups = (items, callback, add) => {
    if (items === null || items === undefined)
        throw new TypeError("The items are not iterable");
    requireFunction(callback, "The grouping callback");
    let index = 0;
    for (const item of items)
        add(callback(item, index++), item);
};
methods(Object, {
    groupBy(items, callback) {
        const groups = Object.create(null);
        collectGroups(items, callback, (key, item) => {
            if (typeof key !== "symbol")
                key = `${key}`;
            if (key in groups)
                groups[key].push(item);
            else
                groups[key] = [item];
        });
        return groups;
    }
});
const mapGet = Map.prototype.get, mapSet = Map.prototype.set, mapHas = Map.prototype.has;
const weakGet = WeakMap.prototype.get, weakSet = WeakMap.prototype.set, weakHas = WeakMap.prototype.has;
methods(Map, {
    groupBy(items, callback) {
        const groups = new Map();
        collectGroups(items, callback, (key, item) => {
            const group = apply(mapGet, groups, [key]);
            if (group)
                group.push(item);
            else
                apply(mapSet, groups, [key, [item]]);
        });
        return groups;
    }
});
const insertion = (has, get, set) => ({
    getOrInsert(key, value) {
        if (!apply(has, this, [key]))
            apply(set, this, [key, value]);
        return apply(get, this, [key]);
    },
    getOrInsertComputed(key, callback) {
        const present = apply(has, this, [key]);
        requireFunction(callback, "The callback");
        if (present)
            return apply(get, this, [key]);
        const value = callback(key);
        apply(set, this, [key, value]);
        return value;
    }
});
methods(Map.prototype, insertion(mapHas, mapGet, mapSet));
methods(WeakMap.prototype, insertion(weakHas, weakGet, weakSet));

const setSize = Object.getOwnPropertyDescriptor(Set.prototype, "size").get;
const setHas = Set.prototype.has, setAdd = Set.prototype.add, setDelete = Set.prototype.delete;
const setRecord = value => {
    requireObject(value, "The set argument");
    const size = Number(value.size);
    if (size !== size)
        throw new TypeError("The size of the set argument is not a number");
    const limit = Math.trunc(size);
    if (limit < 0)
        throw new RangeError("The size of the set argument is negative");
    const has = requireFunction(value.has, "The has method of the set argument");
    const keys = requireFunction(value.keys, "The keys method of the set argument");
    return {
        size: limit,
        has: item => !!apply(has, value, [item]),
        *keys() {
            const iterator = requireObject(apply(keys, value, []), "The keys iterator");
            const next = iterator.next;
            let finished = false;
            try {
                for (;;) {
                    const step = requireObject(apply(next, iterator, []), "The iterator result");
                    if (step.done) {
                        finished = true;
                        return;
                    }
                    yield step.value;
                }
            } finally {
                if (!finished)
                    iterator.return?.();
            }
        }
    };
};
const sizeOf = set => apply(setSize, set, []);
const contains = (set, item) => apply(setHas, set, [item]);
methods(Set.prototype, {
    union(other) {
        sizeOf(this);
        const record = setRecord(other);
        const result = new Set(this);
        for (const item of record.keys())
            apply(setAdd, result, [item]);
        return result;
    },
    intersection(other) {
        const size = sizeOf(this);
        const record = setRecord(other);
        const result = new Set();
        if (size <= record.size) {
            for (const item of this)
                if (record.has(item))
                    apply(setAdd, result, [item]);
        } else {
            for (const item of record.keys())
                if (contains(this, item))
                    apply(setAdd, result, [item]);
        }
        return result;
    },
    difference(other) {
        const size = sizeOf(this);
        const record = setRecord(other);
        const result = new Set(this);
        if (size <= record.size) {
            for (const item of this)
                if (record.has(item))
                    apply(setDelete, result, [item]);
        } else {
            for (const item of record.keys())
                apply(setDelete, result, [item]);
        }
        return result;
    },
    symmetricDifference(other) {
        sizeOf(this);
        const record = setRecord(other);
        const result = new Set(this);
        for (const item of record.keys()) {
            if (contains(this, item))
                apply(setDelete, result, [item]);
            else
                apply(setAdd, result, [item]);
        }
        return result;
    },
    isSubsetOf(other) {
        const size = sizeOf(this);
        const record = setRecord(other);
        if (size > record.size)
            return false;
        for (const item of this)
            if (!record.has(item))
                return false;
        return true;
    },
    isSupersetOf(other) {
        const size = sizeOf(this);
        const record = setRecord(other);
        if (size < record.size)
            return false;
        for (const item of record.keys())
            if (!contains(this, item))
                return false;
        return true;
    },
    isDisjointFrom(other) {
        const size = sizeOf(this);
        const record = setRecord(other);
        if (size <= record.size) {
            for (const item of this)
                if (record.has(item))
                    return false;
        } else {
            for (const item of record.keys())
                if (contains(this, item))
                    return false;
        }
        return true;
    }
});
)js"
R"js(
const steps = function* (iterator) {
    const next = iterator.next;
    let finished = false;
    try {
        for (;;) {
            const step = requireObject(apply(next, iterator, []), "The iterator result");
            if (step.done) {
                finished = true;
                return;
            }
            yield step.value;
        }
    } catch (error) {
        finished = true;
        throw error;
    } finally {
        if (!finished)
            iterator.return?.();
    }
};
const flattened = value => {
    requireObject(value, "The flatMap result");
    const open = value[Symbol.iterator];
    return open === undefined || open === null ? steps(value) : requireObject(apply(open, value, []), "The iterator");
};
const iteratorPrototype = Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));
const receive = (iterator, callback) => {
    requireObject(iterator, "The receiver");
    requireFunction(callback, "The callback");
    return steps(iterator);
};
methods(iteratorPrototype, {
    flatMap(callback) {
        const source = receive(this, callback);
        return (function* () {
            let index = 0;
            for (const item of source)
                yield* flattened(callback(item, index++));
        })();
    },
    reduce(callback, ...initial) {
        let index = 0;
        let started = initial.length > 0;
        let result = initial[0];
        for (const item of receive(this, callback)) {
            if (started)
                result = callback(result, item, index);
            else
                result = item;
            started = true;
            ++index;
        }
        if (!started)
            throw new TypeError("Reduce of an empty iterator with no initial value");
        return result;
    },
    toArray() { return [...steps(requireObject(this, "The receiver"))]; },
    forEach(callback) {
        let index = 0;
        for (const item of receive(this, callback))
            callback(item, index++);
    },
    some(callback) {
        let index = 0;
        for (const item of receive(this, callback))
            if (callback(item, index++))
                return true;
        return false;
    },
    every(callback) {
        let index = 0;
        for (const item of receive(this, callback))
            if (!callback(item, index++))
                return false;
        return true;
    },
    find(callback) {
        let index = 0;
        for (const item of receive(this, callback))
            if (callback(item, index++))
                return item;
        return undefined;
    }
});
if (!Object.hasOwn(iteratorPrototype, Symbol.dispose)) {
    define(iteratorPrototype, Symbol.dispose, { writable: true, configurable: true,
        value: { [Symbol.dispose]() { this.return?.(); } }[Symbol.dispose] });
}

methods(Promise, {
    withResolvers() {
        const result = {};
        const promise = construct(this, [(resolve, reject) => {
            result.resolve = resolve;
            result.reject = reject;
        }]);
        return { promise, resolve: result.resolve, reject: result.reject };
    },
    try(callback, ...values) {
        return construct(requireObject(this, "The receiver"), [resolve => resolve(callback(...values))]);
    }
});
define(Promise.try, "length", { value: 1, configurable: true });

const escapeCharacter = character => {
    const code = character.codePointAt(0);
    const control = { 9: "\\t", 10: "\\n", 11: "\\v", 12: "\\f", 13: "\\r" }[code];
    if (control)
        return control;
    if (/[\^$\\.*+?()[\]{}|\/]/.test(character))
        return "\\" + character;
    if (/[,\-=<>#&!%:;@~'`"\s]/.test(character) || (code >= 0xD800 && code <= 0xDFFF))
        return code < 256 ? "\\x" + code.toString(16).padStart(2, "0") : "\\u" + code.toString(16).padStart(4, "0");
    return character;
};
methods(RegExp, {
    escape(text) {
        if (typeof text !== "string")
            throw new TypeError("RegExp.escape requires a string");
        let result = "";
        for (const character of text)
            result += result === "" && /[0-9A-Za-z]/.test(character)
                ? "\\x" + character.charCodeAt(0).toString(16).padStart(2, "0") : escapeCharacter(character);
        return result;
    }
});
}))js"
