#pragma once

#include "base/compiler.h"
#include "base/memory.h"
#include "base/ref.h"
#include "base/string_view.h"
#include "base/utility.h"
#include "base/vector.h"

#include <string.h>

namespace mh::wasm {

inline constexpr u32 kPageSize = 65536u;
inline constexpr u32 kMaxMemoryPages = 4096u;
inline constexpr u32 kMaxTableEntries = 1048576u;
inline constexpr u32 kMaxCallDepth = 512u;
inline constexpr u64 kNullRef = ~0ull;

enum class ValType : u8 {
    Void = 0x40,
    FuncRef = 0x70,
    ExternRef = 0x6F,
    V128 = 0x7B,
    F64 = 0x7C,
    F32 = 0x7D,
    I64 = 0x7E,
    I32 = 0x7F,
};

enum class ExternalKind : u8 {
    Function = 0,
    Table = 1,
    Memory = 2,
    Global = 3,
};

enum class ErrorKind : u8 {
    None = 0,
    Compile,
    Link,
    Runtime,
};

struct Error {
    ErrorKind kind { ErrorKind::None };
    char message[256] {};

    bool hasError() const { return kind != ErrorKind::None; }
    void set(ErrorKind k, const char* text);
};

struct Value {
    union {
        u32 i32_;
        u64 i64_;
        float f32_;
        double f64_;
        u64 ref_;
        u8 v128_[16];
    };

    static Value makeI32(u32 v) { Value r {}; r.i32_ = v; return r; }
    static Value makeI64(u64 v) { Value r {}; r.i64_ = v; return r; }
    static Value makeF32(float v) { Value r {}; r.f32_ = v; return r; }
    static Value makeF64(double v) { Value r {}; r.f64_ = v; return r; }
    static Value makeRef(u64 v) { Value r {}; r.ref_ = v; return r; }
    static Value makeV128(const u8* bytes) { Value r; memcpy(r.v128_, bytes, sizeof(r.v128_)); return r; }
    static Value zero(ValType t)
    {
        if (t == ValType::FuncRef || t == ValType::ExternRef)
            return makeRef(kNullRef);
        Value r;
        memset(r.v128_, 0, sizeof(r.v128_));
        return r;
    }
};

struct FuncType {
    Vector<ValType, Pool::Script> params;
    Vector<ValType, Pool::Script> results;

    bool equals(const FuncType& other) const;
};

struct Limits {
    u32 initial { 0 };
    u32 maximum { 0 };
    bool hasMax { false };
    bool isShared { false };
};

struct GlobalType {
    ValType type { ValType::I32 };
    bool isMutable { false };
};

struct TableType {
    ValType elemType { ValType::FuncRef };
    Limits limits;
};

struct InitExpr {
    enum class Kind : u8 {
        I32Const,
        I64Const,
        F32Const,
        F64Const,
        V128Const,
        GlobalGet,
        RefNull,
        RefFunc,
        Bytecode,
    };
    Kind kind { Kind::I32Const };
    Value value {};
    u32 index { 0 };
    u32 codeOffset { 0 };
    u32 codeLength { 0 };
};

struct ImportDesc {
    Vector<char, Pool::Script> moduleName;
    Vector<char, Pool::Script> fieldName;
    ExternalKind kind { ExternalKind::Function };
    u32 typeIndex { 0 };
    TableType tableType {};
    Limits memoryLimits {};
    GlobalType globalType {};
};

struct ExportDesc {
    Vector<char, Pool::Script> name;
    ExternalKind kind { ExternalKind::Function };
    u32 index { 0 };
};

struct CustomSection {
    Vector<char, Pool::Script> name;
    u32 payloadOffset { 0 };
    u32 payloadLength { 0 };
};

struct CodeBody {
    Vector<ValType, Pool::Script> locals;
    u32 codeOffset { 0 };
    u32 codeLength { 0 };
};

struct Instruction {
    u16 op;
    u16 c;
    u32 a;
    u32 b;
};

struct CompiledFunction {
    Vector<Instruction, Pool::Script> code;
    u32 maximumHeight { 0 };
};

struct GlobalDecl {
    GlobalType type;
    InitExpr init;
};

struct ElemSegment {
    bool passive { false };
    bool dropped { false };
    u32 tableIndex { 0 };
    InitExpr offset;
    ValType elemType { ValType::FuncRef };
    Vector<InitExpr, Pool::Script> elements;
};

struct DataSegment {
    bool passive { false };
    bool dropped { false };
    u32 memoryIndex { 0 };
    InitExpr offset;
    u32 dataOffset { 0 };
    u32 dataLength { 0 };
};

class Module {
public:
    AtomicRefCount refCount { 1 };

    static Ref<Module> compile(const u8* bytes, usize length, Error& error);
    static bool validate(const u8* bytes, usize length);
    static void destroy(Module* module);

    const Vector<u8, Pool::Script>& bytes() const { return m_bytes; }
    const Vector<FuncType, Pool::Script>& types() const { return m_types; }
    const Vector<ImportDesc, Pool::Script>& imports() const { return m_imports; }
    const Vector<u32, Pool::Script>& funcTypes() const { return m_funcTypes; }
    const Vector<TableType, Pool::Script>& tables() const { return m_tables; }
    const Vector<Limits, Pool::Script>& memories() const { return m_memories; }
    const Vector<GlobalDecl, Pool::Script>& globals() const { return m_globals; }
    const Vector<ExportDesc, Pool::Script>& exports() const { return m_exports; }
    const Vector<ElemSegment, Pool::Script>& elements() const { return m_elements; }
    const Vector<CodeBody, Pool::Script>& codes() const { return m_codes; }
    const Vector<DataSegment, Pool::Script>& datas() const { return m_datas; }
    const Vector<CustomSection, Pool::Script>& customSections() const { return m_customSections; }

    u32 importedFuncCount() const { return m_importedFuncs; }
    u32 importedTableCount() const { return m_importedTables; }
    u32 importedMemoryCount() const { return m_importedMemories; }
    u32 importedGlobalCount() const { return m_importedGlobals; }
    bool hasStart() const { return m_hasStart; }
    u32 startFunc() const { return m_startFunc; }

    const FuncType* funcSignature(u32 funcIndex) const;
    bool blockArity(i64 blockType, u16& params, u16& results) const;
    ValType blockValueType(i64 blockType, bool parameter, u32 index) const;

    Module() = default;
    ~Module() = default;

private:

    bool parse(const u8* data, usize size, Error& error);
    bool validateCodeBodies(Error& error) const;

    Vector<u8, Pool::Script> m_bytes;
    Vector<FuncType, Pool::Script> m_types;
    Vector<ImportDesc, Pool::Script> m_imports;
    Vector<u32, Pool::Script> m_funcTypes;
    Vector<TableType, Pool::Script> m_tables;
    Vector<Limits, Pool::Script> m_memories;
    Vector<GlobalDecl, Pool::Script> m_globals;
    Vector<ExportDesc, Pool::Script> m_exports;
    Vector<ElemSegment, Pool::Script> m_elements;
    Vector<CodeBody, Pool::Script> m_codes;
    Vector<DataSegment, Pool::Script> m_datas;
    Vector<CustomSection, Pool::Script> m_customSections;

    u32 m_importedFuncs { 0 };
    u32 m_importedTables { 0 };
    u32 m_importedMemories { 0 };
    u32 m_importedGlobals { 0 };
    u32 m_startFunc { 0 };
    bool m_hasStart { false };
    bool m_hasDataCount { false };
    u32 m_declaredDataCount { 0 };
};

struct MemoryGrowthObserver {
    void (*didGrow)(MemoryGrowthObserver&) { nullptr };
    MemoryGrowthObserver* next { nullptr };
};

class Memory {
public:
    AtomicRefCount refCount { 1 };

    static Ref<Memory> create(const Limits& limits, Error& error);
    static void destroy(Memory* memory);

    u8* data() const { return m_region.base; }
    usize byteLength() const { return static_cast<usize>(m_pages) * kPageSize; }
    u32 pages() const { return m_pages; }
    const Limits& limits() const { return m_limits; }
    i32 grow(u32 deltaPages);
    void addGrowthObserver(MemoryGrowthObserver&);
    void removeGrowthObserver(MemoryGrowthObserver&);
    void retainUnobservedViews() { m_hasUnobservedViews = true; }

    Memory() = default;
    ~Memory();

private:
    struct Region {
        u8* base { nullptr };
        usize bytes { 0 };
    };

    bool mapPages(u32 pages, Region& region) const;

    Region m_region;
    Vector<Region, Pool::Script> m_retiredRegions;
    bool m_hasUnobservedViews { false };
    u32 m_pages { 0 };
    u32 m_maxPages { 0 };
    MemoryGrowthObserver* m_growthObservers { nullptr };
    Limits m_limits {};
};

class Instance;

struct FuncRefEntry {
    Instance* instance { nullptr };
    u32 funcIndex { 0 };
    bool isNull { true };
    bool hasCallable { false };
};

class Table {
public:
    AtomicRefCount refCount { 1 };

    static Ref<Table> create(const TableType& type, Error& error);
    static void destroy(Table* table);

    const TableType& type() const { return m_type; }
    u32 size() const { return static_cast<u32>(m_entries.size()); }
    i32 grow(u32 delta, u64 fillValue);

    u64 getRaw(u32 index) const { return index < m_entries.size() ? m_entries[index] : kNullRef; }
    bool setRaw(u32 index, u64 value);

    const FuncRefEntry* getFunc(u32 index) const { return index < m_funcs.size() ? &m_funcs[index] : nullptr; }
    bool setFunc(u32 index, const FuncRefEntry& entry, u64 rawHandle);
    void setHasCallable(u32 index) { m_funcs[index].hasCallable = true; }

    void* holder() const { return m_holder; }
    void setHolder(void* holder) { m_holder = holder; }
    bool addReferencedInstance(Instance& instance);
    const Vector<Instance*, Pool::Script>& referencedInstances() const { return m_referencedInstances; }
    bool pruneReferencedInstances();

    Table() = default;
    ~Table() = default;

private:
    TableType m_type {};
    Vector<u64, Pool::Script> m_entries;
    Vector<FuncRefEntry, Pool::Script> m_funcs;
    Vector<Instance*, Pool::Script> m_referencedInstances;
    usize m_pruneThreshold { 16 };
    void* m_holder { nullptr };
};

class Global {
public:
    AtomicRefCount refCount { 1 };

    static Ref<Global> create(const GlobalType& type, Value initial);
    static void destroy(Global* global);

    const GlobalType& type() const { return m_type; }
    Value get() const { return m_value; }
    bool set(Value v)
    {
        if (!m_type.isMutable)
            return false;
        m_value = v;
        return true;
    }

    bool setWord(u32 v)
    {
        if (!m_type.isMutable)
            return false;
        m_value.i32_ = v;
        return true;
    }

    Global(const GlobalType& t, Value v)
        : m_type(t)
        , m_value(v)
    {
    }
    ~Global() = default;

private:
    GlobalType m_type {};
    Value m_value {};
};

struct HostInterface {
    void* context { nullptr };
    bool (*call)(void* context, void* activation, u32 importIndex, const FuncType& sig, const Value* args, Value* results, Error& error) { nullptr };
    void (*retainInTable)(void* activation, Table& table, Instance& instance) { nullptr };
    bool (*shouldContinue)(void* activation) { nullptr };
};

struct ImportedObjects {
    Vector<Ref<Memory>, Pool::Script> memories;
    Vector<Ref<Table>, Pool::Script> tables;
    Vector<Ref<Global>, Pool::Script> globals;
};

class Instance {
public:
    AtomicRefCount refCount { 1 };

    static Ref<Instance> create(Ref<Module> module, const HostInterface& host, const ImportedObjects& imports, Error& error);
    bool initialize(void* activation, Error& error);
    static void destroy(Instance* instance);

    Module& module() const { return *m_module; }
    Memory* memory(u32 index = 0) const { return index < m_memories.size() ? m_memories[index].get() : nullptr; }
    Table* table(u32 index = 0) const { return index < m_tables.size() ? m_tables[index].get() : nullptr; }
    Global* global(u32 index) const { return index < m_globals.size() ? m_globals[index].get() : nullptr; }

    void* hostContext() const { return m_host.context; }
    bool isExecuting() const { return m_activeEntries > 0; }
    bool isReferenced() const { return m_isReferenced; }
    void setReferenced(bool referenced) { m_isReferenced = referenced; }

    bool invoke(void* activation, u32 funcIndex, const Value* args, u32 argCount, Value* results, u32 resultCount, Error& error);

    explicit Instance(Ref<Module> module)
        : m_module(move(module))
    {
    }
    ~Instance();

private:

    bool allocateState(const ImportedObjects& imports, Error& error);
    bool fillState(Error& error);
    void storeFunc(Table& table, u32 index, u64 functionReference);
    void copyTableEntry(Table& destination, u32 destinationIndex, const Table& source, u32 sourceIndex);
    bool evalInitExpr(const InitExpr& expr, Value& out, Error& error);
    bool enterFunction(u32 funcIndex, const Value* args, u32 argCount, Value* results, u32 resultCount, u32 depth, Error& error);
    bool executeFunction(u32 localFuncIndex, Value* frame, u32 depth, Error& error);
    bool callFunctionIndex(u32 funcIndex, Value* frame, u32 depth, Error& error);
    const CompiledFunction* compiledFunction(u32 localFuncIndex, Error& error);

    Ref<Module> m_module;
    HostInterface m_host;
    void* m_activation { nullptr };
    u32 m_activeEntries { 0 };
    bool m_isReferenced { false };
    Vector<Ref<Memory>, Pool::Script> m_memories;
    Vector<Ref<Table>, Pool::Script> m_tables;
    Vector<Ref<Global>, Pool::Script> m_globals;
    Vector<bool, Pool::Script> m_droppedData;
    Vector<bool, Pool::Script> m_droppedElem;
    Vector<CompiledFunction, Pool::Script> m_compiledFunctions;
    Value* m_valueStack { nullptr };
    Value* m_valueStackTop { nullptr };
};

}
