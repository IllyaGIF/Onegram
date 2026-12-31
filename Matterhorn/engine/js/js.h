#pragma once

#include "base/compiler.h"
#include "base/string_view.h"
#include "base/utility.h"
#include "base/vector.h"

namespace mh::js {

struct Context;
struct Runtime;

using ClassId = u32;

struct Value {
    uptr slot { 1 };
    bool isHandle() const { return slot > 4; }
};

Value localize(uptr slot);

struct Key {
    uptr slot { 0 };
    explicit operator bool() const { return slot != 0; }
};

inline constexpr Value kException { 0 };
inline constexpr Value kUndefined { 1 };
inline constexpr Value kNull { 2 };
inline constexpr Value kTrue { 3 };
inline constexpr Value kFalse { 4 };
inline constexpr Key kNoKey {};

class Global {
public:
    Global() = default;
    Global(Value value) { set(value); }
    Global(const Global& other) { set(other.get()); }
    Global(Global&& other)
        : m_slot(other.m_slot)
    {
        other.m_slot = kUndefined.slot;
    }
    ~Global() { reset(); }

    Global& operator=(const Global& other)
    {
        set(other.get());
        return *this;
    }
    Global& operator=(Global&& other)
    {
        if (this != &other) {
            reset();
            m_slot = other.m_slot;
            other.m_slot = kUndefined.slot;
        }
        return *this;
    }
    Global& operator=(Value value)
    {
        set(value);
        return *this;
    }

    Value get() const { return m_slot > 4 ? localize(m_slot) : Value { m_slot }; }
    operator Value() const { return get(); }
    void reset()
    {
        if (m_slot > 4)
            release();
        m_slot = kUndefined.slot;
    }

private:
    void set(Value value);
    void release();

    uptr m_slot { kUndefined.slot };
};

class Weak {
public:
    Weak() = default;
    Weak(const Weak&) = delete;
    Weak& operator=(const Weak&) = delete;
    ~Weak();
    void set(Value object);
    Value get() const { return m_slot ? localize(m_slot) : kUndefined; }

private:
    uptr m_slot { 0 };
};

class Scope {
public:
    explicit Scope(Context* context);
    explicit Scope(Runtime* runtime);
    ~Scope();
    Scope(const Scope&) = delete;
    Scope& operator=(const Scope&) = delete;

private:
    void open(Runtime* runtime, Context* context);

    alignas(8) u8 m_handles[4 * sizeof(void*)];
    Runtime* m_runtime { nullptr };
    [[maybe_unused]] Context* m_previous { nullptr };
    [[maybe_unused]] Context* m_entered { nullptr };
};

using NativeFunction = Value (*)(Context*, Value self, int count, Value* arguments);
using NativeMagicFunction = Value (*)(Context*, Value self, int count, Value* arguments, int magic);
using NativeDataFunction = Value (*)(Context*, Value self, int count, Value* arguments, int magic, Value* data);
using NativeGetter = Value (*)(Context*, Value self);
using NativeMagicGetter = Value (*)(Context*, Value self, int magic);
using NativeMagicSetter = Value (*)(Context*, Value self, Value value, int magic);

enum PropertyFlags : int {
    kConfigurable = 1,
    kWritable = 2,
    kEnumerable = 4,
    kOpenProperty = 7,
    kAccessor = 8,
};

struct Property {
    int flags { 0 };
    Value value;
    Value getter;
    Value setter;
};

struct PropertyName {
    bool enumerable;
    Key key;
};

struct Exotic {
    int (*find)(Context*, Value object, Key key, Property* property) { nullptr };
    Value (*at)(Context*, void* opaque, u32 index) { nullptr };
    bool (*knows)(const void* opaque, u32 index) { nullptr };
    int (*names)(Context*, Value object, Vector<PropertyName>& names) { nullptr };
    int (*reserves)(Context*, Value object, Key key) { nullptr };
    int (*assign)(Context*, Value object, Key key, Value value) { nullptr };
    const char* refusal { nullptr };
    bool indexed { false };
    bool named { true };
    bool permanent { false };
    bool yieldsToProperties { false };
    bool immutablePrototype { false };
};

struct ClassDefinition {
    const char* name { nullptr };
    void (*finalize)(Runtime*, void* opaque) { nullptr };
    const Exotic* exotic { nullptr };
    u32 slots { 0 };
    ClassId family { 0 };
};

inline constexpr u32 kMaximumClassSlots = 4;

struct ModuleLoader {
    char* (*normalize)(Context*, const char* base, const char* name, Value attributes) { nullptr };
    Value (*load)(Context*, const char* name) { nullptr };
    Value (*import)(Context*, const char* base, const char* name, Value attributes) { nullptr };
    void (*meta)(Context*, const char* name, Value meta) { nullptr };
};

struct RuntimeOptions {
    void* opaque { nullptr };
    usize stackSize { 0 };
    usize heapLimit { 0 };
    const char* backingDirectory { nullptr };
    bool worker { false };
};

struct ErrorSite {
    Vector<char> message;
    Vector<char> file;
    u32 line { 0 };
    u32 column { 0 };
};

struct StackFrame {
    char function[96];
    char location[160];
    u64 identity;
};

Runtime* newRuntime(const RuntimeOptions& options);
void freeRuntime(Runtime*);
void* runtimeOpaque(Runtime*);
Runtime* runtimeOf(Context*);
bool isRunningScript(Runtime*);
enum class CollectionStage : u8 {
    YoungBegins,
    YoungEnds,
    FullBegins,
};

using CollectionHook = void (*)(Runtime*, CollectionStage, void* opaque);
void setCollectionHook(Runtime*, CollectionHook hook, void* opaque);
void setInterruptHandler(Runtime*, int (*callback)(Runtime*, void*), void* opaque);
void setExhaustionHandler(Runtime*, void (*callback)(void*), void* opaque);
void requestInterrupt(Runtime*);
void beginInterrupts(Runtime*);
void endInterrupts(Runtime*);
void setRejectionTracker(Runtime*, void (*callback)(Context*, Value promise, Value reason, bool handled));
void setModuleLoader(Runtime*, const ModuleLoader& loader);
void runGarbageCollector(Runtime*);
bool collectClosedPage(Runtime*);
void lowMemory(Runtime*);
void requestCollection(Runtime*, bool complete);
u32 collectionCount(Runtime*);
usize heapSize(Runtime*);
void adjustNodeMemory(Runtime*, i64 change);
void runMicrotasks(Runtime*);
bool hasPendingJobs(Runtime*);
void pumpPlatform(Runtime*);
int captureStack(Runtime*, StackFrame* frames, int limit);

Context* newContext(Runtime*, void* opaque);
bool keepsWindows();
Context* newWindowContext(Runtime*, void* opaque, Value window, StringView origin);
Value newWindow(Runtime*);
void releaseWindow(Context*);
bool isWindow(Value);
bool canAccessWindow(Context*, Value window);
void setWindowGuard(Runtime*, Value guard);
void fixPrototype(Value object);
void discardMicrotasks(Context*);
void freeContext(Context*);
void* contextOpaque(Context*);
Context* callingContext(Context*, Context* skip);
Context* entryContext(Context*);
Context* creationContext(Context*, Value object);
Value globalObject(Context*);
void setIndexedGlobalLookup(Context*, Value lookup);

ClassId newClass(Runtime*, const ClassDefinition& definition);
void setClassPrototype(Context*, ClassId, Value prototype);
Value newObjectClass(Context*, ClassId);
Value newObjectOfClass(Context*, Value prototype, ClassId, void* opaque = nullptr);
void setOpaque(Value object, void* opaque);
void* opaque(Value object, ClassId);
void* opaqueOrThrow(Context*, Value object, ClassId);
void setSlot(Value object, u32 index, Value value);
Value slot(Value object, u32 index);

class Anchor;

class ObjectKind {
public:
    ObjectKind() = default;
    ObjectKind(ObjectKind&& other)
        : m_record(other.m_record)
    {
        other.m_record = nullptr;
    }
    ObjectKind(const ObjectKind&) = delete;
    ObjectKind& operator=(const ObjectKind&) = delete;
    ~ObjectKind() { reset(); }
    bool isEmpty() const { return !m_record; }
    bool set(Context*, Value prototype, ClassId);
    void reset();
    Value create(Context*, void* opaque, Anchor&) const;

private:
    void* m_record { nullptr };
};

class Anchor {
public:
    Anchor() = default;
    Anchor(const Anchor&) = delete;
    Anchor& operator=(const Anchor&) = delete;
    ~Anchor() { reset(); }
    void set(Value object);
    void operator=(Value object) { set(object); }
    operator Value() const { return get(); }
    void hold();
    void allowCollection(void* owner, void (*collected)(Runtime*, void* owner));
    void allowExpiry();
    bool hasExpired() const { return !m_slot; }
    bool isUntouched(uptr& untouchedShape) const;
    void reset();
    Value get() const { return m_slot ? localize(m_slot) : kUndefined; }

    uptr m_slot { 0 };
    void* m_owner { nullptr };
    void (*m_collected)(Runtime*, void*) { nullptr };
};

inline Value newBool(Context*, bool value) { return value ? kTrue : kFalse; }
Value newInt32(Context*, i32);
Value newUint32(Context*, u32);
Value newInt64(Context*, i64);
Value newFloat64(Context*, double);
Value newBigInt64(Context*, i64);
Value newBigUint64(Context*, u64);
Value newString(Context*, const char* text);
Value newStringLen(Context*, const char* data, usize length);
Value newStringUtf16(Context*, const u16* data, usize length);
Value newSymbol(Context*, const char* description);
Value newPrivateSymbol(Context*, const char* description);
Value newObject(Context*);
Value newObjectProto(Context*, Value prototype);
Value newArray(Context*);
Value newArrayFrom(Context*, int count, const Value* values);
Value newError(Context*);
Value newArrayBufferCopy(Context*, const u8* bytes, usize length);
Value newArrayBuffer(Context*, u8* bytes, usize length, void (*release)(void* opaque, void* bytes), void* opaque, bool shared = false);
Value newUint8ArrayCopy(Context*, const u8* bytes, usize length);
Value newSettledPromise(Context*, bool rejected, Value value);
Value newWindowProxy(Context*, Value target, Value handler);
Value newFunction(Context*, NativeFunction, const char* name, int length);
Value newConstructor(Context*, NativeFunction, const char* name, int length);
Value newFunctionMagic(Context*, NativeMagicFunction, const char* name, int length, int magic);
Value newGetter(Context*, NativeGetter, const char* name);
Value newGetterMagic(Context*, NativeMagicGetter, const char* name, int magic);
Value newSetterMagic(Context*, NativeMagicSetter, const char* name, int magic);
Value newFunctionData(Context*, NativeDataFunction, const char* name, int length, int magic, int count, const Value* data);
void setConstructorPrototype(Context*, Value constructor, Value prototype);

inline bool isException(Value value) { return value.slot == 0; }
bool isUndefined(Value);
bool isNull(Value);
bool isString(Value);
bool isNumber(Value);
bool isSymbol(Value);
bool isObject(Value);
bool isFunction(Context*, Value);
bool isConstructor(Context*, Value);
bool isArray(Value);
bool isError(Value);
bool isProxy(Value);
bool isModule(Value);
bool isArrayBuffer(Value);
bool isStrictEqual(Context*, Value, Value);
bool isSame(Value, Value);

int toBool(Context*, Value);
int toInt32(Context*, i32* output, Value);
int toUint32(Context*, u32* output, Value);
int toFloat64(Context*, double* output, Value);
int toIndex(Context*, u64* output, Value);
int toBigInt64(Context*, i64* output, Value);
int toBigUint64(Context*, u64* output, Value);
Value toString(Context*, Value);
const char* toCString(Context*, Value);
const char* toCStringLen(Context*, usize* length, Value);
const char* toCStringLen2(Context*, usize* length, Value, bool surrogates);
const u16* toCStringUtf16(Context*, usize* length, Value);
void freeCString(Context*, const char*);
void freeCStringUtf16(Context*, const u16*);
bool appendText(Context*, Value, Vector<char>& output);
int plainNumberCount(Value array);
bool plainNumbers(Value array, int count, double* output);

Key newKey(Context*, const char* text);
Key newKeyLen(Context*, const char* data, usize length);
Key newKeyUint32(Context*, u32 index);
Key valueToKey(Context*, Value);
Value keyToValue(Context*, Key);
bool isArrayIndex(Context*, u32* index, Key);
bool sameKey(Key, Key);

Value property(Context*, Value object, Key key);
Value property(Context*, Value object, const char* name);
Value element(Context*, Value object, u32 index);
int setProperty(Context*, Value object, Key key, Value value);
int setProperty(Context*, Value object, const char* name, Value value);
int setElement(Context*, Value object, u32 index, Value value);
int hasProperty(Context*, Value object, Key key);
int defineValue(Context*, Value object, Key key, Value value, int flags);
int defineValue(Context*, Value object, const char* name, Value value, int flags);
int defineElement(Context*, Value object, u32 index, Value value, int flags);
int defineAccessor(Context*, Value object, Key key, Value getter, Value setter, int flags);
int defineLazyValue(Context*, Value object, Key key, Value factory, int flags);
Value copyObject(Context*, Value object);
int ownProperty(Context*, Property* property, Value object, Key key);
Value prototypeOf(Context*, Value object);
int length(Context*, Value object, i64* output);
int preventExtensions(Context*, Value object);
int freezeObject(Context*, Value object);

Value call(Context*, Value function, Value self, int count, const Value* arguments);
Value construct(Context*, Value function, int count, const Value* arguments);

Value throwValue(Context*, Value value);
Value throwTypeError(Context*, const char* format, ...) __attribute__((format(printf, 2, 3)));
Value throwRangeError(Context*, const char* format, ...) __attribute__((format(printf, 2, 3)));
Value throwReferenceError(Context*, const char* format, ...) __attribute__((format(printf, 2, 3)));
Value throwSyntaxError(Context*, const char* format, ...) __attribute__((format(printf, 2, 3)));
Value throwInternalError(Context*, const char* format, ...) __attribute__((format(printf, 2, 3)));
Value throwPlainError(Context*, const char* format, ...) __attribute__((format(printf, 2, 3)));
Value throwDOMException(Context*, const char* name, const char* format, ...) __attribute__((format(printf, 3, 4)));
Value throwOutOfMemory(Context*);
Value takeException(Context*);
void locateError(Context*, Value error, ErrorSite& site);
bool hasException(Context*);

u8* arrayBufferBytes(Context*, usize* length, Value buffer);
u8* bufferSource(Context*, usize* length, Value value, bool writable);
Value typedArrayBuffer(Context*, Value array, usize* offset, usize* length, usize* elementSize);
enum class TypedArrayKind : int { None = -1, Uint8Clamped, Int8, Uint8, Int16, Uint16, Int32, Uint32, BigInt64, BigUint64, Float16, Float32, Float64 };
TypedArrayKind typedArrayKind(Value array);
void detachArrayBuffer(Context*, Value buffer);
void detachArrayBuffer(Runtime*, Value buffer);
bool canTransferArrayBuffer(Value buffer);
void preventArrayBufferTransfer(Context*, Value buffer);

enum class CompileKind : u8 { Classic, Module };
struct CodeCache {
    const u8* bytes { nullptr };
    usize size { 0 };
    bool rejected { false };
};
Value compile(Context*, const char* source, usize length, const char* name, CompileKind kind, bool native = false, CodeCache* cache = nullptr);
bool elementNumber(Context*, Value target, u32 index, double* output);
u8* createCodeCache(Context*, usize* size, Value code);
Value evaluateCompiled(Context*, Value code);
Value evaluate(Context*, const char* source, usize length, const char* name, bool native = false);
Value valueModule(Context*, const char* name, Value value);
int linkModule(Context*, Value module);
Value moduleNamespace(Context*, Value module);
Value moduleRequests(Context*, Value module);
extern const bool kCompilesDetached;
u8* compileDetached(const char* source, usize length, const char* name, CompileKind kind, usize* size);
Value parseJson(Context*, const char* text, usize length, const char* name);

u8* serialize(Context*, usize* size, Value value);
bool canDeserialize(Context*, const u8* bytes, usize size);
Value deserialize(Context*, const u8* bytes, usize size);

void enqueueMicrotask(Context*, Value function);

void* allocate(usize size);
void* reallocate(void* pointer, usize size);
void release(void* pointer);

}
