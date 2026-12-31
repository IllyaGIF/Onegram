#include "wasm/wasm_vm.h"

#include <math.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>

namespace mh::wasm {

void Error::set(ErrorKind k, const char* text)
{
    kind = k;
    snprintf(message, sizeof(message), "%s", text ? text : "WebAssembly error");
}

bool FuncType::equals(const FuncType& other) const
{
    if (params.size() != other.params.size() || results.size() != other.results.size())
        return false;
    for (usize i = 0; i < params.size(); ++i) {
        if (params[i] != other.params[i])
            return false;
    }
    for (usize i = 0; i < results.size(); ++i) {
        if (results[i] != other.results[i])
            return false;
    }
    return true;
}

namespace {

inline bool isValidValType(u8 byte, ValType& out)
{
    switch (byte) {
    case 0x7F: out = ValType::I32; return true;
    case 0x7E: out = ValType::I64; return true;
    case 0x7D: out = ValType::F32; return true;
    case 0x7C: out = ValType::F64; return true;
    case 0x7B: out = ValType::V128; return true;
    case 0x70: out = ValType::FuncRef; return true;
    case 0x6F: out = ValType::ExternRef; return true;
    default: return false;
    }
}

class BinaryReader {
public:
    BinaryReader(const u8* data, usize size)
        : m_data(data)
        , m_size(size)
    {
    }

    usize position() const { return m_pos; }
    usize size() const { return m_size; }
    bool atEnd() const { return m_pos >= m_size; }
    usize remaining() const { return m_pos <= m_size ? m_size - m_pos : 0; }
    const u8* data() const { return m_data; }

    bool setPosition(usize pos)
    {
        if (pos > m_size)
            return false;
        m_pos = pos;
        return true;
    }

    bool readByte(u8& out)
    {
        if (m_pos >= m_size)
            return false;
        out = m_data[m_pos++];
        return true;
    }

    bool peekByte(u8& out) const
    {
        if (m_pos >= m_size)
            return false;
        out = m_data[m_pos];
        return true;
    }

    bool readBytes(void* dst, usize len)
    {
        if (len > remaining())
            return false;
        if (len > 0)
            memcpy(dst, m_data + m_pos, len);
        m_pos += len;
        return true;
    }

    bool skip(usize len)
    {
        if (len > remaining())
            return false;
        m_pos += len;
        return true;
    }

    bool readVarU32(u32& out)
    {
        u32 result = 0;
        u32 shift = 0;
        for (int i = 0; i < 5; ++i) {
            u8 b = 0;
            if (!readByte(b))
                return false;
            if (i == 4 && (b & 0xF0u) != 0)
                return false;
            result |= static_cast<u32>(b & 0x7Fu) << shift;
            if ((b & 0x80u) == 0) {
                out = result;
                return true;
            }
            shift += 7;
        }
        return false;
    }

    bool readVarS32(i32& out)
    {
        u32 result = 0;
        u32 shift = 0;
        u8 b = 0;
        for (int i = 0; i < 5; ++i) {
            if (!readByte(b))
                return false;
            if (i == 4) {
                bool signBit = (b & 0x08u) != 0;
                u8 upper = b & 0x70u;
                if ((!signBit && upper != 0) || (signBit && upper != 0x70u))
                    return false;
            }
            result |= static_cast<u32>(b & 0x7Fu) << shift;
            shift += 7;
            if ((b & 0x80u) == 0) {
                if (shift < 32 && (b & 0x40u) != 0)
                    result |= (~0u << shift);
                out = static_cast<i32>(result);
                return true;
            }
        }
        return false;
    }

    bool readVarS64(i64& out)
    {
        u64 result = 0;
        u32 shift = 0;
        u8 b = 0;
        for (int i = 0; i < 10; ++i) {
            if (!readByte(b))
                return false;
            if (i == 9) {
                bool signBit = (b & 0x01u) != 0;
                u8 upper = b & 0x7Eu;
                if ((!signBit && upper != 0) || (signBit && upper != 0x7Eu))
                    return false;
            }
            result |= static_cast<u64>(b & 0x7Fu) << shift;
            shift += 7;
            if ((b & 0x80u) == 0) {
                if (shift < 64 && (b & 0x40u) != 0)
                    result |= (~0ull << shift);
                out = static_cast<i64>(result);
                return true;
            }
        }
        return false;
    }

    bool readF32(float& out)
    {
        return readBytes(&out, sizeof(float));
    }

    bool readF64(double& out)
    {
        return readBytes(&out, sizeof(double));
    }

    bool readName(Vector<char, Pool::Script>& out)
    {
        u32 len = 0;
        if (!readVarU32(len) || len > remaining())
            return false;
        out.clear();
        if (len > 0) {
            out.resize(len);
            memcpy(out.data(), m_data + m_pos, len);
            m_pos += len;
        }
        return true;
    }

    bool readLimits(Limits& limits, u32 maxAllowed)
    {
        u8 flags = 0;
        if (!readByte(flags) || flags > 0x03u)
            return false;
        limits.hasMax = (flags & 0x01u) != 0;
        limits.isShared = (flags & 0x02u) != 0;
        if (limits.isShared && !limits.hasMax)
            return false;
        if (!readVarU32(limits.initial))
            return false;
        if (limits.initial > maxAllowed)
            return false;
        if (limits.hasMax) {
            if (!readVarU32(limits.maximum))
                return false;
            if (limits.maximum < limits.initial)
                return false;
        }
        return true;
    }

private:
    const u8* m_data { nullptr };
    usize m_size { 0 };
    usize m_pos { 0 };
};

bool simdNumericOpcode(u32 sub)
{
    switch (sub) {
    case 0x9A: case 0xA2: case 0xA5: case 0xA6: case 0xAF: case 0xB0: case 0xB2: case 0xB3: case 0xB4:
    case 0xBB: case 0xC2: case 0xC5: case 0xC6: case 0xCF: case 0xD0: case 0xD2: case 0xD3: case 0xD4:
    case 0xE2: case 0xEE:
        return false;
    default:
        return (sub >= 0x0E && sub <= 0x14) || (sub >= 0x23 && sub <= 0x53) || (sub >= 0x5E && sub <= 0xFF);
    }
}

bool skipSimdOperands(BinaryReader& r, u32 sub)
{
    auto memarg = [&](u32 maxAlign) {
        u32 align = 0, offset = 0;
        return r.readVarU32(align) && align <= maxAlign && r.readVarU32(offset);
    };
    auto laneIndex = [&](u32 count) {
        u8 index = 0;
        return r.readByte(index) && index < count;
    };
    switch (sub) {
    case 0x00: case 0x0B:
        return memarg(4);
    case 0x01: case 0x02: case 0x03: case 0x04: case 0x05: case 0x06:
        return memarg(3);
    case 0x07:
        return memarg(0);
    case 0x08:
        return memarg(1);
    case 0x09: case 0x5C:
        return memarg(2);
    case 0x0A: case 0x5D:
        return memarg(3);
    case 0x0C:
        return r.skip(16);
    case 0x0D:
        for (u32 i = 0; i < 16; ++i) {
            if (!laneIndex(32))
                return false;
        }
        return true;
    case 0x15: case 0x16: case 0x17:
        return laneIndex(16);
    case 0x18: case 0x19: case 0x1A:
        return laneIndex(8);
    case 0x1B: case 0x1C: case 0x1F: case 0x20:
        return laneIndex(4);
    case 0x1D: case 0x1E: case 0x21: case 0x22:
        return laneIndex(2);
    case 0x54: case 0x58:
        return memarg(0) && laneIndex(16);
    case 0x55: case 0x59:
        return memarg(1) && laneIndex(8);
    case 0x56: case 0x5A:
        return memarg(2) && laneIndex(4);
    case 0x57: case 0x5B:
        return memarg(3) && laneIndex(2);
    default:
        return simdNumericOpcode(sub);
    }
}

bool skipInstructionOperands(BinaryReader& r, u8 opcode)
{
    switch (opcode) {
    case 0x00:
    case 0x01:
    case 0x05:
    case 0x0B:
    case 0x0F:
    case 0x1A:
    case 0x1B:
    case 0xD1:
        return true;

    case 0x02:
    case 0x03:
    case 0x04: {
        i64 bt = 0;
        return r.readVarS64(bt);
    }

    case 0x0C:
    case 0x0D:
    case 0x10:
    case 0x20:
    case 0x21:
    case 0x22:
    case 0x23:
    case 0x24:
    case 0x25:
    case 0x26:
    case 0xD2: {
        u32 idx = 0;
        return r.readVarU32(idx);
    }

    case 0x0E: {
        u32 count = 0;
        if (!r.readVarU32(count) || count > r.remaining())
            return false;
        for (u32 i = 0; i <= count; ++i) {
            u32 target = 0;
            if (!r.readVarU32(target))
                return false;
        }
        return true;
    }

    case 0x11: {
        u32 typeIdx = 0, tableIdx = 0;
        return r.readVarU32(typeIdx) && r.readVarU32(tableIdx);
    }

    case 0x1C: {
        u32 count = 0;
        if (!r.readVarU32(count) || count > r.remaining())
            return false;
        return r.skip(count);
    }

    case 0xD0: {
        u8 ht = 0;
        return r.readByte(ht);
    }

    case 0x28: case 0x29: case 0x2A: case 0x2B:
    case 0x2C: case 0x2D: case 0x2E: case 0x2F:
    case 0x30: case 0x31: case 0x32: case 0x33:
    case 0x34: case 0x35: case 0x36: case 0x37:
    case 0x38: case 0x39: case 0x3A: case 0x3B:
    case 0x3C: case 0x3D: case 0x3E: {
        u32 align = 0, offset = 0;
        return r.readVarU32(align) && r.readVarU32(offset);
    }

    case 0x3F:
    case 0x40: {
        u8 memIdx = 0;
        return r.readByte(memIdx);
    }

    case 0x41: {
        i32 v = 0;
        return r.readVarS32(v);
    }
    case 0x42: {
        i64 v = 0;
        return r.readVarS64(v);
    }
    case 0x43: {
        float v = 0;
        return r.readF32(v);
    }
    case 0x44: {
        double v = 0;
        return r.readF64(v);
    }

    case 0xFC: {
        u32 sub = 0;
        if (!r.readVarU32(sub))
            return false;
        if (sub <= 7)
            return true;
        switch (sub) {
        case 8: {
            u32 d = 0;
            u8 m = 0;
            return r.readVarU32(d) && r.readByte(m);
        }
        case 9:
        case 11:
        case 13:
        case 15:
        case 16:
        case 17: {
            u32 idx = 0;
            return r.readVarU32(idx);
        }
        case 10: {
            u8 dst = 0, src = 0;
            return r.readByte(dst) && r.readByte(src);
        }
        case 12:
        case 14: {
            u32 a = 0, b = 0;
            return r.readVarU32(a) && r.readVarU32(b);
        }
        default:
            return false;
        }
    }

    case 0xFD: {
        u32 sub = 0;
        return r.readVarU32(sub) && skipSimdOperands(r, sub);
    }

    default:
        if (opcode >= 0x45 && opcode <= 0xC4)
            return true;
        return false;
    }
}

bool readConstantExpr(BinaryReader& r, InitExpr& expr)
{
    usize startPos = r.position();
    u8 firstOp = 0;
    if (!r.peekByte(firstOp))
        return false;

    u32 opCount = 0;
    InitExpr simple {};
    for (;;) {
        u8 op = 0;
        if (!r.readByte(op))
            return false;
        if (op == 0x0B)
            break;
        ++opCount;
        if (opCount == 1) {
            if (op == 0x41) {
                i32 v = 0;
                if (!r.readVarS32(v)) return false;
                simple.kind = InitExpr::Kind::I32Const;
                simple.value = Value::makeI32(static_cast<u32>(v));
                continue;
            }
            if (op == 0x42) {
                i64 v = 0;
                if (!r.readVarS64(v)) return false;
                simple.kind = InitExpr::Kind::I64Const;
                simple.value = Value::makeI64(static_cast<u64>(v));
                continue;
            }
            if (op == 0x43) {
                float v = 0;
                if (!r.readF32(v)) return false;
                simple.kind = InitExpr::Kind::F32Const;
                simple.value = Value::makeF32(v);
                continue;
            }
            if (op == 0x44) {
                double v = 0;
                if (!r.readF64(v)) return false;
                simple.kind = InitExpr::Kind::F64Const;
                simple.value = Value::makeF64(v);
                continue;
            }
            if (op == 0xFD) {
                usize subPos = r.position();
                u32 sub = 0;
                if (!r.readVarU32(sub)) return false;
                if (sub == 0x0C) {
                    u8 bytes[16];
                    if (!r.readBytes(bytes, sizeof(bytes))) return false;
                    simple.kind = InitExpr::Kind::V128Const;
                    simple.value = Value::makeV128(bytes);
                    continue;
                }
                r.setPosition(subPos);
            }
            if (op == 0x23) {
                u32 idx = 0;
                if (!r.readVarU32(idx)) return false;
                simple.kind = InitExpr::Kind::GlobalGet;
                simple.index = idx;
                continue;
            }
            if (op == 0xD0) {
                u8 ht = 0;
                if (!r.readByte(ht)) return false;
                simple.kind = InitExpr::Kind::RefNull;
                simple.value = Value::makeRef(kNullRef);
                continue;
            }
            if (op == 0xD2) {
                u32 idx = 0;
                if (!r.readVarU32(idx)) return false;
                simple.kind = InitExpr::Kind::RefFunc;
                simple.index = idx;
                continue;
            }
        }
        if (!skipInstructionOperands(r, op))
            return false;
    }

    if (opCount == 0)
        return false;
    if (opCount == 1) {
        expr = simple;
    } else {
        expr.kind = InitExpr::Kind::Bytecode;
        expr.codeOffset = static_cast<u32>(startPos);
        expr.codeLength = static_cast<u32>(r.position() - startPos);
    }
    return true;
}

inline double wasmNearest(double x)
{
    if (isnan(x) || isinf(x) || x == 0.0)
        return x;
    double f = floor(x);
    double diff = x - f;
    double rounded = diff < 0.5 ? f : diff > 0.5 ? f + 1.0 : fmod(f, 2.0) == 0.0 ? f : f + 1.0;
    return rounded == 0.0 ? copysign(0.0, x) : rounded;
}

inline float wasmNearestF(float x)
{
    if (isnan(x) || isinf(x) || x == 0.0f)
        return x;
    float f = floorf(x);
    float diff = x - f;
    float rounded = diff < 0.5f ? f : diff > 0.5f ? f + 1.0f : fmodf(f, 2.0f) == 0.0f ? f : f + 1.0f;
    return rounded == 0.0f ? copysignf(0.0f, x) : rounded;
}

inline float wasmMinF(float a, float b)
{
    if (isnan(a) || isnan(b))
        return NAN;
    if (a == 0.0f && b == 0.0f)
        return signbit(a) ? a : b;
    return a < b ? a : b;
}

inline float wasmMaxF(float a, float b)
{
    if (isnan(a) || isnan(b))
        return NAN;
    if (a == 0.0f && b == 0.0f)
        return signbit(a) ? b : a;
    return a > b ? a : b;
}

inline double wasmMinD(double a, double b)
{
    if (isnan(a) || isnan(b))
        return NAN;
    if (a == 0.0 && b == 0.0)
        return signbit(a) ? a : b;
    return a < b ? a : b;
}

inline double wasmMaxD(double a, double b)
{
    if (isnan(a) || isnan(b))
        return NAN;
    if (a == 0.0 && b == 0.0)
        return signbit(a) ? b : a;
    return a > b ? a : b;
}

class OperandStack {
public:
    explicit OperandStack(Value* top)
        : m_top(top)
    {
    }

    MH_ALWAYS_INLINE Value& last() const { return m_top[-1]; }
    MH_ALWAYS_INLINE void push(const Value& value) { *m_top++ = value; }
    MH_ALWAYS_INLINE void pop() { --m_top; }

private:
    Value* m_top;
};

template<typename T>
inline T lane(const Value& v, u32 index)
{
    T x;
    memcpy(&x, v.v128_ + index * sizeof(T), sizeof(T));
    return x;
}

template<typename T>
inline void setLane(Value& v, u32 index, T x)
{
    memcpy(v.v128_ + index * sizeof(T), &x, sizeof(T));
}

template<usize Size>
struct LaneBits;
template<>
struct LaneBits<1> {
    using Type = u8;
};
template<>
struct LaneBits<2> {
    using Type = u16;
};
template<>
struct LaneBits<4> {
    using Type = u32;
};
template<>
struct LaneBits<8> {
    using Type = u64;
};

template<typename T, typename F>
inline void unaryLanes(OperandStack& stack, F f)
{
    Value& a = stack.last();
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < 16 / sizeof(T); ++i)
        setLane<T>(result, i, static_cast<T>(f(lane<T>(a, i))));
    a = result;
}

template<typename T, typename F>
inline void binaryLanes(OperandStack& stack, F f)
{
    Value b = stack.last();
    stack.pop();
    Value& a = stack.last();
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < 16 / sizeof(T); ++i)
        setLane<T>(result, i, static_cast<T>(f(lane<T>(a, i), lane<T>(b, i))));
    a = result;
}

template<typename T, typename F>
inline void compareLanes(OperandStack& stack, F f)
{
    using Mask = typename LaneBits<sizeof(T)>::Type;
    Value b = stack.last();
    stack.pop();
    Value& a = stack.last();
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < 16 / sizeof(T); ++i)
        setLane<Mask>(result, i, f(lane<T>(a, i), lane<T>(b, i)) ? static_cast<Mask>(~static_cast<Mask>(0)) : static_cast<Mask>(0));
    a = result;
}

template<typename T, typename F>
inline void shiftLanes(OperandStack& stack, F f)
{
    u32 count = stack.last().i32_ & static_cast<u32>(sizeof(T) * 8 - 1);
    stack.pop();
    unaryLanes<T>(stack, [&](T x) { return f(x, count); });
}

template<typename T>
inline void allTrue(OperandStack& stack)
{
    u32 result = 1;
    for (u32 i = 0; i < 16 / sizeof(T); ++i) {
        if (lane<T>(stack.last(), i) == 0)
            result = 0;
    }
    stack.last() = Value::makeI32(result);
}

template<typename T>
inline void bitmask(OperandStack& stack)
{
    using Bits = typename LaneBits<sizeof(T)>::Type;
    u32 result = 0;
    for (u32 i = 0; i < 16 / sizeof(T); ++i) {
        if (lane<Bits>(stack.last(), i) >> (sizeof(T) * 8 - 1))
            result |= 1u << i;
    }
    stack.last() = Value::makeI32(result);
}

template<typename Wide, typename Narrow>
inline void narrowLanes(OperandStack& stack, i64 low, i64 high)
{
    constexpr u32 count = 16 / sizeof(Wide);
    Value b = stack.last();
    stack.pop();
    Value& a = stack.last();
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < count; ++i) {
        i64 x = lane<Wide>(a, i);
        i64 y = lane<Wide>(b, i);
        setLane<Narrow>(result, i, static_cast<Narrow>(x < low ? low : x > high ? high : x));
        setLane<Narrow>(result, count + i, static_cast<Narrow>(y < low ? low : y > high ? high : y));
    }
    a = result;
}

template<typename Source, typename Target>
inline void extendLanes(OperandStack& stack, bool high)
{
    constexpr u32 count = 16 / sizeof(Target);
    Value& a = stack.last();
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < count; ++i)
        setLane<Target>(result, i, static_cast<Target>(lane<Source>(a, (high ? count : 0) + i)));
    a = result;
}

template<typename Source, typename Target>
inline void extendMultiply(OperandStack& stack, bool high)
{
    constexpr u32 count = 16 / sizeof(Target);
    Value b = stack.last();
    stack.pop();
    Value& a = stack.last();
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < count; ++i) {
        u32 index = (high ? count : 0) + i;
        setLane<Target>(result, i, static_cast<Target>(static_cast<Target>(lane<Source>(a, index)) * static_cast<Target>(lane<Source>(b, index))));
    }
    a = result;
}

template<typename Source, typename Target>
inline void extendAddPairwise(OperandStack& stack)
{
    Value& a = stack.last();
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < 16 / sizeof(Target); ++i)
        setLane<Target>(result, i, static_cast<Target>(static_cast<Target>(lane<Source>(a, 2 * i)) + static_cast<Target>(lane<Source>(a, 2 * i + 1))));
    a = result;
}

template<typename Source, typename Target>
inline Value loadExtended(const u8* bytes)
{
    Value result = Value::zero(ValType::V128);
    for (u32 i = 0; i < 16 / sizeof(Target); ++i) {
        Source x;
        memcpy(&x, bytes + i * sizeof(Source), sizeof(Source));
        setLane<Target>(result, i, static_cast<Target>(x));
    }
    return result;
}

template<typename T>
inline Value splat(T x)
{
    Value result;
    for (u32 i = 0; i < 16 / sizeof(T); ++i)
        setLane<T>(result, i, x);
    return result;
}

inline i64 saturate(i64 x, i64 low, i64 high)
{
    return x < low ? low : x > high ? high : x;
}

inline i32 truncSatSigned(double x)
{
    if (isnan(x))
        return 0;
    if (x < -2147483648.0)
        return static_cast<i32>(0x80000000u);
    if (x >= 2147483648.0)
        return 0x7FFFFFFF;
    return static_cast<i32>(x);
}

inline u32 truncSatUnsigned(double x)
{
    if (isnan(x) || x <= -1.0)
        return 0;
    if (x >= 4294967296.0)
        return 0xFFFFFFFFu;
    return static_cast<u32>(x);
}

bool executeSimd(BinaryReader& r, u32 sub, OperandStack& stack, Memory* memory, Error& error)
{
    u32 offset = 0;
    auto readMemarg = [&]() {
        u32 align = 0;
        r.readVarU32(align);
        r.readVarU32(offset);
    };
    auto access = [&](u32 address, u32 bytes, u8*& pointer) -> bool {
        if (MH_UNLIKELY(!memory)) {
            error.set(ErrorKind::Runtime, "Memory index out of bounds");
            return false;
        }
        u64 effective = static_cast<u64>(address) + offset;
        if (MH_UNLIKELY(effective + bytes > memory->byteLength())) {
            error.set(ErrorKind::Runtime, "Out of bounds memory access");
            return false;
        }
        pointer = memory->data() + effective;
        return true;
    };
    auto load = [&](u32 bytes, u8*& pointer) -> bool {
        readMemarg();
        return access(stack.last().i32_, bytes, pointer);
    };
    auto readLane = [&]() {
        u8 index = 0;
        r.readByte(index);
        return static_cast<u32>(index);
    };
    auto pop = [&]() {
        Value v = stack.last();
        stack.pop();
        return v;
    };

    u8* p = nullptr;
    switch (sub) {
    case 0x00: if (!load(16, p)) return false; stack.last() = Value::makeV128(p); break;
    case 0x01: if (!load(8, p)) return false; stack.last() = loadExtended<i8, i16>(p); break;
    case 0x02: if (!load(8, p)) return false; stack.last() = loadExtended<u8, u16>(p); break;
    case 0x03: if (!load(8, p)) return false; stack.last() = loadExtended<i16, i32>(p); break;
    case 0x04: if (!load(8, p)) return false; stack.last() = loadExtended<u16, u32>(p); break;
    case 0x05: if (!load(8, p)) return false; stack.last() = loadExtended<i32, i64>(p); break;
    case 0x06: if (!load(8, p)) return false; stack.last() = loadExtended<u32, u64>(p); break;
    case 0x07: if (!load(1, p)) return false; stack.last() = splat<u8>(*p); break;
    case 0x08: { if (!load(2, p)) return false; u16 x; memcpy(&x, p, 2); stack.last() = splat<u16>(x); break; }
    case 0x09: { if (!load(4, p)) return false; u32 x; memcpy(&x, p, 4); stack.last() = splat<u32>(x); break; }
    case 0x0A: { if (!load(8, p)) return false; u64 x; memcpy(&x, p, 8); stack.last() = splat<u64>(x); break; }
    case 0x0B: {
        readMemarg();
        Value v = pop();
        if (!access(pop().i32_, 16, p))
            return false;
        memcpy(p, v.v128_, 16);
        break;
    }
    case 0x0C: {
        u8 bytes[16];
        r.readBytes(bytes, sizeof(bytes));
        stack.push(Value::makeV128(bytes));
        break;
    }
    case 0x0D: {
        u8 lanes[16];
        r.readBytes(lanes, sizeof(lanes));
        Value b = pop();
        Value& a = stack.last();
        Value result;
        for (u32 i = 0; i < 16; ++i)
            result.v128_[i] = lanes[i] < 16 ? a.v128_[lanes[i]] : b.v128_[lanes[i] - 16];
        a = result;
        break;
    }
    case 0x0E: {
        Value s = pop();
        Value& a = stack.last();
        Value result;
        for (u32 i = 0; i < 16; ++i)
            result.v128_[i] = s.v128_[i] < 16 ? a.v128_[s.v128_[i]] : 0;
        a = result;
        break;
    }
    case 0x0F: stack.last() = splat<u8>(static_cast<u8>(stack.last().i32_)); break;
    case 0x10: stack.last() = splat<u16>(static_cast<u16>(stack.last().i32_)); break;
    case 0x11: stack.last() = splat<u32>(stack.last().i32_); break;
    case 0x12: stack.last() = splat<u64>(stack.last().i64_); break;
    case 0x13: stack.last() = splat<float>(stack.last().f32_); break;
    case 0x14: stack.last() = splat<double>(stack.last().f64_); break;

    case 0x15: { u32 i = readLane(); stack.last() = Value::makeI32(static_cast<u32>(static_cast<i32>(lane<i8>(stack.last(), i)))); break; }
    case 0x16: { u32 i = readLane(); stack.last() = Value::makeI32(lane<u8>(stack.last(), i)); break; }
    case 0x17: { u32 i = readLane(); Value x = pop(); setLane<u8>(stack.last(), i, static_cast<u8>(x.i32_)); break; }
    case 0x18: { u32 i = readLane(); stack.last() = Value::makeI32(static_cast<u32>(static_cast<i32>(lane<i16>(stack.last(), i)))); break; }
    case 0x19: { u32 i = readLane(); stack.last() = Value::makeI32(lane<u16>(stack.last(), i)); break; }
    case 0x1A: { u32 i = readLane(); Value x = pop(); setLane<u16>(stack.last(), i, static_cast<u16>(x.i32_)); break; }
    case 0x1B: { u32 i = readLane(); stack.last() = Value::makeI32(lane<u32>(stack.last(), i)); break; }
    case 0x1C: { u32 i = readLane(); Value x = pop(); setLane<u32>(stack.last(), i, x.i32_); break; }
    case 0x1D: { u32 i = readLane(); stack.last() = Value::makeI64(lane<u64>(stack.last(), i)); break; }
    case 0x1E: { u32 i = readLane(); Value x = pop(); setLane<u64>(stack.last(), i, x.i64_); break; }
    case 0x1F: { u32 i = readLane(); stack.last() = Value::makeF32(lane<float>(stack.last(), i)); break; }
    case 0x20: { u32 i = readLane(); Value x = pop(); setLane<float>(stack.last(), i, x.f32_); break; }
    case 0x21: { u32 i = readLane(); stack.last() = Value::makeF64(lane<double>(stack.last(), i)); break; }
    case 0x22: { u32 i = readLane(); Value x = pop(); setLane<double>(stack.last(), i, x.f64_); break; }

    case 0x23: compareLanes<u8>(stack, [](u8 a, u8 b) { return a == b; }); break;
    case 0x24: compareLanes<u8>(stack, [](u8 a, u8 b) { return a != b; }); break;
    case 0x25: compareLanes<i8>(stack, [](i8 a, i8 b) { return a < b; }); break;
    case 0x26: compareLanes<u8>(stack, [](u8 a, u8 b) { return a < b; }); break;
    case 0x27: compareLanes<i8>(stack, [](i8 a, i8 b) { return a > b; }); break;
    case 0x28: compareLanes<u8>(stack, [](u8 a, u8 b) { return a > b; }); break;
    case 0x29: compareLanes<i8>(stack, [](i8 a, i8 b) { return a <= b; }); break;
    case 0x2A: compareLanes<u8>(stack, [](u8 a, u8 b) { return a <= b; }); break;
    case 0x2B: compareLanes<i8>(stack, [](i8 a, i8 b) { return a >= b; }); break;
    case 0x2C: compareLanes<u8>(stack, [](u8 a, u8 b) { return a >= b; }); break;
    case 0x2D: compareLanes<u16>(stack, [](u16 a, u16 b) { return a == b; }); break;
    case 0x2E: compareLanes<u16>(stack, [](u16 a, u16 b) { return a != b; }); break;
    case 0x2F: compareLanes<i16>(stack, [](i16 a, i16 b) { return a < b; }); break;
    case 0x30: compareLanes<u16>(stack, [](u16 a, u16 b) { return a < b; }); break;
    case 0x31: compareLanes<i16>(stack, [](i16 a, i16 b) { return a > b; }); break;
    case 0x32: compareLanes<u16>(stack, [](u16 a, u16 b) { return a > b; }); break;
    case 0x33: compareLanes<i16>(stack, [](i16 a, i16 b) { return a <= b; }); break;
    case 0x34: compareLanes<u16>(stack, [](u16 a, u16 b) { return a <= b; }); break;
    case 0x35: compareLanes<i16>(stack, [](i16 a, i16 b) { return a >= b; }); break;
    case 0x36: compareLanes<u16>(stack, [](u16 a, u16 b) { return a >= b; }); break;
    case 0x37: compareLanes<u32>(stack, [](u32 a, u32 b) { return a == b; }); break;
    case 0x38: compareLanes<u32>(stack, [](u32 a, u32 b) { return a != b; }); break;
    case 0x39: compareLanes<i32>(stack, [](i32 a, i32 b) { return a < b; }); break;
    case 0x3A: compareLanes<u32>(stack, [](u32 a, u32 b) { return a < b; }); break;
    case 0x3B: compareLanes<i32>(stack, [](i32 a, i32 b) { return a > b; }); break;
    case 0x3C: compareLanes<u32>(stack, [](u32 a, u32 b) { return a > b; }); break;
    case 0x3D: compareLanes<i32>(stack, [](i32 a, i32 b) { return a <= b; }); break;
    case 0x3E: compareLanes<u32>(stack, [](u32 a, u32 b) { return a <= b; }); break;
    case 0x3F: compareLanes<i32>(stack, [](i32 a, i32 b) { return a >= b; }); break;
    case 0x40: compareLanes<u32>(stack, [](u32 a, u32 b) { return a >= b; }); break;
    case 0x41: compareLanes<float>(stack, [](float a, float b) { return a == b; }); break;
    case 0x42: compareLanes<float>(stack, [](float a, float b) { return a != b; }); break;
    case 0x43: compareLanes<float>(stack, [](float a, float b) { return a < b; }); break;
    case 0x44: compareLanes<float>(stack, [](float a, float b) { return a > b; }); break;
    case 0x45: compareLanes<float>(stack, [](float a, float b) { return a <= b; }); break;
    case 0x46: compareLanes<float>(stack, [](float a, float b) { return a >= b; }); break;
    case 0x47: compareLanes<double>(stack, [](double a, double b) { return a == b; }); break;
    case 0x48: compareLanes<double>(stack, [](double a, double b) { return a != b; }); break;
    case 0x49: compareLanes<double>(stack, [](double a, double b) { return a < b; }); break;
    case 0x4A: compareLanes<double>(stack, [](double a, double b) { return a > b; }); break;
    case 0x4B: compareLanes<double>(stack, [](double a, double b) { return a <= b; }); break;
    case 0x4C: compareLanes<double>(stack, [](double a, double b) { return a >= b; }); break;

    case 0x4D: unaryLanes<u64>(stack, [](u64 a) { return ~a; }); break;
    case 0x4E: binaryLanes<u64>(stack, [](u64 a, u64 b) { return a & b; }); break;
    case 0x4F: binaryLanes<u64>(stack, [](u64 a, u64 b) { return a & ~b; }); break;
    case 0x50: binaryLanes<u64>(stack, [](u64 a, u64 b) { return a | b; }); break;
    case 0x51: binaryLanes<u64>(stack, [](u64 a, u64 b) { return a ^ b; }); break;
    case 0x52: {
        Value c = pop();
        Value b = pop();
        Value& a = stack.last();
        for (u32 i = 0; i < 2; ++i)
            setLane<u64>(a, i, (lane<u64>(a, i) & lane<u64>(c, i)) | (lane<u64>(b, i) & ~lane<u64>(c, i)));
        break;
    }
    case 0x53: stack.last() = Value::makeI32((lane<u64>(stack.last(), 0) | lane<u64>(stack.last(), 1)) != 0 ? 1u : 0u); break;

    case 0x54: case 0x55: case 0x56: case 0x57:
    case 0x58: case 0x59: case 0x5A: case 0x5B: {
        readMemarg();
        u32 index = readLane();
        u32 bytes = 1u << ((sub - 0x54) & 3);
        Value v = pop();
        if (!access(stack.last().i32_, bytes, p))
            return false;
        if (sub < 0x58) {
            memcpy(v.v128_ + index * bytes, p, bytes);
            stack.last() = v;
        } else {
            memcpy(p, v.v128_ + index * bytes, bytes);
            stack.pop();
        }
        break;
    }
    case 0x5C: case 0x5D: {
        u32 bytes = sub == 0x5C ? 4 : 8;
        if (!load(bytes, p))
            return false;
        Value v = Value::zero(ValType::V128);
        memcpy(v.v128_, p, bytes);
        stack.last() = v;
        break;
    }
    case 0x5E: {
        Value& a = stack.last();
        Value result = Value::zero(ValType::V128);
        setLane<float>(result, 0, static_cast<float>(lane<double>(a, 0)));
        setLane<float>(result, 1, static_cast<float>(lane<double>(a, 1)));
        a = result;
        break;
    }
    case 0x5F: {
        Value& a = stack.last();
        Value result;
        setLane<double>(result, 0, static_cast<double>(lane<float>(a, 0)));
        setLane<double>(result, 1, static_cast<double>(lane<float>(a, 1)));
        a = result;
        break;
    }

    case 0x60: unaryLanes<i8>(stack, [](i8 a) { return a < 0 ? static_cast<u8>(-static_cast<i32>(a)) : static_cast<u8>(a); }); break;
    case 0x61: unaryLanes<u8>(stack, [](u8 a) { return static_cast<u8>(0u - a); }); break;
    case 0x62: unaryLanes<u8>(stack, [](u8 a) { return static_cast<u8>(__builtin_popcount(a)); }); break;
    case 0x63: allTrue<u8>(stack); break;
    case 0x64: bitmask<u8>(stack); break;
    case 0x65: narrowLanes<i16, i8>(stack, -128, 127); break;
    case 0x66: narrowLanes<i16, u8>(stack, 0, 255); break;
    case 0x67: unaryLanes<float>(stack, [](float a) { return ceilf(a); }); break;
    case 0x68: unaryLanes<float>(stack, [](float a) { return floorf(a); }); break;
    case 0x69: unaryLanes<float>(stack, [](float a) { return truncf(a); }); break;
    case 0x6A: unaryLanes<float>(stack, [](float a) { return wasmNearestF(a); }); break;
    case 0x6B: shiftLanes<u8>(stack, [](u8 a, u32 n) { return static_cast<u8>(a << n); }); break;
    case 0x6C: shiftLanes<i8>(stack, [](i8 a, u32 n) { return static_cast<i8>(a >> n); }); break;
    case 0x6D: shiftLanes<u8>(stack, [](u8 a, u32 n) { return static_cast<u8>(a >> n); }); break;
    case 0x6E: binaryLanes<u8>(stack, [](u8 a, u8 b) { return static_cast<u8>(a + b); }); break;
    case 0x6F: binaryLanes<i8>(stack, [](i8 a, i8 b) { return saturate(a + b, -128, 127); }); break;
    case 0x70: binaryLanes<u8>(stack, [](u8 a, u8 b) { return saturate(a + b, 0, 255); }); break;
    case 0x71: binaryLanes<u8>(stack, [](u8 a, u8 b) { return static_cast<u8>(a - b); }); break;
    case 0x72: binaryLanes<i8>(stack, [](i8 a, i8 b) { return saturate(a - b, -128, 127); }); break;
    case 0x73: binaryLanes<u8>(stack, [](u8 a, u8 b) { return saturate(a - b, 0, 255); }); break;
    case 0x74: unaryLanes<double>(stack, [](double a) { return ceil(a); }); break;
    case 0x75: unaryLanes<double>(stack, [](double a) { return floor(a); }); break;
    case 0x76: binaryLanes<i8>(stack, [](i8 a, i8 b) { return a < b ? a : b; }); break;
    case 0x77: binaryLanes<u8>(stack, [](u8 a, u8 b) { return a < b ? a : b; }); break;
    case 0x78: binaryLanes<i8>(stack, [](i8 a, i8 b) { return a > b ? a : b; }); break;
    case 0x79: binaryLanes<u8>(stack, [](u8 a, u8 b) { return a > b ? a : b; }); break;
    case 0x7A: unaryLanes<double>(stack, [](double a) { return trunc(a); }); break;
    case 0x7B: binaryLanes<u8>(stack, [](u8 a, u8 b) { return (a + b + 1u) >> 1; }); break;
    case 0x7C: extendAddPairwise<i8, i16>(stack); break;
    case 0x7D: extendAddPairwise<u8, u16>(stack); break;
    case 0x7E: extendAddPairwise<i16, i32>(stack); break;
    case 0x7F: extendAddPairwise<u16, u32>(stack); break;

    case 0x80: unaryLanes<i16>(stack, [](i16 a) { return a < 0 ? static_cast<u16>(-static_cast<i32>(a)) : static_cast<u16>(a); }); break;
    case 0x81: unaryLanes<u16>(stack, [](u16 a) { return static_cast<u16>(0u - a); }); break;
    case 0x82: binaryLanes<i16>(stack, [](i16 a, i16 b) { return saturate((static_cast<i32>(a) * b + 0x4000) >> 15, -32768, 32767); }); break;
    case 0x83: allTrue<u16>(stack); break;
    case 0x84: bitmask<u16>(stack); break;
    case 0x85: narrowLanes<i32, i16>(stack, -32768, 32767); break;
    case 0x86: narrowLanes<i32, u16>(stack, 0, 65535); break;
    case 0x87: extendLanes<i8, i16>(stack, false); break;
    case 0x88: extendLanes<i8, i16>(stack, true); break;
    case 0x89: extendLanes<u8, u16>(stack, false); break;
    case 0x8A: extendLanes<u8, u16>(stack, true); break;
    case 0x8B: shiftLanes<u16>(stack, [](u16 a, u32 n) { return static_cast<u16>(a << n); }); break;
    case 0x8C: shiftLanes<i16>(stack, [](i16 a, u32 n) { return static_cast<i16>(a >> n); }); break;
    case 0x8D: shiftLanes<u16>(stack, [](u16 a, u32 n) { return static_cast<u16>(a >> n); }); break;
    case 0x8E: binaryLanes<u16>(stack, [](u16 a, u16 b) { return static_cast<u16>(a + b); }); break;
    case 0x8F: binaryLanes<i16>(stack, [](i16 a, i16 b) { return saturate(a + b, -32768, 32767); }); break;
    case 0x90: binaryLanes<u16>(stack, [](u16 a, u16 b) { return saturate(a + b, 0, 65535); }); break;
    case 0x91: binaryLanes<u16>(stack, [](u16 a, u16 b) { return static_cast<u16>(a - b); }); break;
    case 0x92: binaryLanes<i16>(stack, [](i16 a, i16 b) { return saturate(a - b, -32768, 32767); }); break;
    case 0x93: binaryLanes<u16>(stack, [](u16 a, u16 b) { return saturate(a - b, 0, 65535); }); break;
    case 0x94: unaryLanes<double>(stack, [](double a) { return wasmNearest(a); }); break;
    case 0x95: binaryLanes<u16>(stack, [](u16 a, u16 b) { return static_cast<u16>(static_cast<u32>(a) * b); }); break;
    case 0x96: binaryLanes<i16>(stack, [](i16 a, i16 b) { return a < b ? a : b; }); break;
    case 0x97: binaryLanes<u16>(stack, [](u16 a, u16 b) { return a < b ? a : b; }); break;
    case 0x98: binaryLanes<i16>(stack, [](i16 a, i16 b) { return a > b ? a : b; }); break;
    case 0x99: binaryLanes<u16>(stack, [](u16 a, u16 b) { return a > b ? a : b; }); break;
    case 0x9B: binaryLanes<u16>(stack, [](u16 a, u16 b) { return (a + b + 1u) >> 1; }); break;
    case 0x9C: extendMultiply<i8, i16>(stack, false); break;
    case 0x9D: extendMultiply<i8, i16>(stack, true); break;
    case 0x9E: extendMultiply<u8, u16>(stack, false); break;
    case 0x9F: extendMultiply<u8, u16>(stack, true); break;

    case 0xA0: unaryLanes<i32>(stack, [](i32 a) { return a < 0 ? 0u - static_cast<u32>(a) : static_cast<u32>(a); }); break;
    case 0xA1: unaryLanes<u32>(stack, [](u32 a) { return 0u - a; }); break;
    case 0xA3: allTrue<u32>(stack); break;
    case 0xA4: bitmask<u32>(stack); break;
    case 0xA7: extendLanes<i16, i32>(stack, false); break;
    case 0xA8: extendLanes<i16, i32>(stack, true); break;
    case 0xA9: extendLanes<u16, u32>(stack, false); break;
    case 0xAA: extendLanes<u16, u32>(stack, true); break;
    case 0xAB: shiftLanes<u32>(stack, [](u32 a, u32 n) { return a << n; }); break;
    case 0xAC: shiftLanes<i32>(stack, [](i32 a, u32 n) { return a >> n; }); break;
    case 0xAD: shiftLanes<u32>(stack, [](u32 a, u32 n) { return a >> n; }); break;
    case 0xAE: binaryLanes<u32>(stack, [](u32 a, u32 b) { return a + b; }); break;
    case 0xB1: binaryLanes<u32>(stack, [](u32 a, u32 b) { return a - b; }); break;
    case 0xB5: binaryLanes<u32>(stack, [](u32 a, u32 b) { return a * b; }); break;
    case 0xB6: binaryLanes<i32>(stack, [](i32 a, i32 b) { return a < b ? a : b; }); break;
    case 0xB7: binaryLanes<u32>(stack, [](u32 a, u32 b) { return a < b ? a : b; }); break;
    case 0xB8: binaryLanes<i32>(stack, [](i32 a, i32 b) { return a > b ? a : b; }); break;
    case 0xB9: binaryLanes<u32>(stack, [](u32 a, u32 b) { return a > b ? a : b; }); break;
    case 0xBA: {
        Value b = pop();
        Value& a = stack.last();
        Value result;
        for (u32 i = 0; i < 4; ++i) {
            u32 low = static_cast<u32>(static_cast<i32>(lane<i16>(a, 2 * i)) * lane<i16>(b, 2 * i));
            u32 high = static_cast<u32>(static_cast<i32>(lane<i16>(a, 2 * i + 1)) * lane<i16>(b, 2 * i + 1));
            setLane<u32>(result, i, low + high);
        }
        a = result;
        break;
    }
    case 0xBC: extendMultiply<i16, i32>(stack, false); break;
    case 0xBD: extendMultiply<i16, i32>(stack, true); break;
    case 0xBE: extendMultiply<u16, u32>(stack, false); break;
    case 0xBF: extendMultiply<u16, u32>(stack, true); break;

    case 0xC0: unaryLanes<i64>(stack, [](i64 a) { return a < 0 ? 0ull - static_cast<u64>(a) : static_cast<u64>(a); }); break;
    case 0xC1: unaryLanes<u64>(stack, [](u64 a) { return 0ull - a; }); break;
    case 0xC3: allTrue<u64>(stack); break;
    case 0xC4: bitmask<u64>(stack); break;
    case 0xC7: extendLanes<i32, i64>(stack, false); break;
    case 0xC8: extendLanes<i32, i64>(stack, true); break;
    case 0xC9: extendLanes<u32, u64>(stack, false); break;
    case 0xCA: extendLanes<u32, u64>(stack, true); break;
    case 0xCB: shiftLanes<u64>(stack, [](u64 a, u32 n) { return a << n; }); break;
    case 0xCC: shiftLanes<i64>(stack, [](i64 a, u32 n) { return a >> n; }); break;
    case 0xCD: shiftLanes<u64>(stack, [](u64 a, u32 n) { return a >> n; }); break;
    case 0xCE: binaryLanes<u64>(stack, [](u64 a, u64 b) { return a + b; }); break;
    case 0xD1: binaryLanes<u64>(stack, [](u64 a, u64 b) { return a - b; }); break;
    case 0xD5: binaryLanes<u64>(stack, [](u64 a, u64 b) { return a * b; }); break;
    case 0xD6: compareLanes<u64>(stack, [](u64 a, u64 b) { return a == b; }); break;
    case 0xD7: compareLanes<u64>(stack, [](u64 a, u64 b) { return a != b; }); break;
    case 0xD8: compareLanes<i64>(stack, [](i64 a, i64 b) { return a < b; }); break;
    case 0xD9: compareLanes<i64>(stack, [](i64 a, i64 b) { return a > b; }); break;
    case 0xDA: compareLanes<i64>(stack, [](i64 a, i64 b) { return a <= b; }); break;
    case 0xDB: compareLanes<i64>(stack, [](i64 a, i64 b) { return a >= b; }); break;
    case 0xDC: extendMultiply<i32, i64>(stack, false); break;
    case 0xDD: extendMultiply<i32, i64>(stack, true); break;
    case 0xDE: extendMultiply<u32, u64>(stack, false); break;
    case 0xDF: extendMultiply<u32, u64>(stack, true); break;

    case 0xE0: unaryLanes<u32>(stack, [](u32 a) { return a & 0x7FFFFFFFu; }); break;
    case 0xE1: unaryLanes<u32>(stack, [](u32 a) { return a ^ 0x80000000u; }); break;
    case 0xE3: unaryLanes<float>(stack, [](float a) { return sqrtf(a); }); break;
    case 0xE4: binaryLanes<float>(stack, [](float a, float b) { return a + b; }); break;
    case 0xE5: binaryLanes<float>(stack, [](float a, float b) { return a - b; }); break;
    case 0xE6: binaryLanes<float>(stack, [](float a, float b) { return a * b; }); break;
    case 0xE7: binaryLanes<float>(stack, [](float a, float b) { return a / b; }); break;
    case 0xE8: binaryLanes<float>(stack, [](float a, float b) { return wasmMinF(a, b); }); break;
    case 0xE9: binaryLanes<float>(stack, [](float a, float b) { return wasmMaxF(a, b); }); break;
    case 0xEA: binaryLanes<float>(stack, [](float a, float b) { return b < a ? b : a; }); break;
    case 0xEB: binaryLanes<float>(stack, [](float a, float b) { return a < b ? b : a; }); break;
    case 0xEC: unaryLanes<u64>(stack, [](u64 a) { return a & 0x7FFFFFFFFFFFFFFFull; }); break;
    case 0xED: unaryLanes<u64>(stack, [](u64 a) { return a ^ 0x8000000000000000ull; }); break;
    case 0xEF: unaryLanes<double>(stack, [](double a) { return sqrt(a); }); break;
    case 0xF0: binaryLanes<double>(stack, [](double a, double b) { return a + b; }); break;
    case 0xF1: binaryLanes<double>(stack, [](double a, double b) { return a - b; }); break;
    case 0xF2: binaryLanes<double>(stack, [](double a, double b) { return a * b; }); break;
    case 0xF3: binaryLanes<double>(stack, [](double a, double b) { return a / b; }); break;
    case 0xF4: binaryLanes<double>(stack, [](double a, double b) { return wasmMinD(a, b); }); break;
    case 0xF5: binaryLanes<double>(stack, [](double a, double b) { return wasmMaxD(a, b); }); break;
    case 0xF6: binaryLanes<double>(stack, [](double a, double b) { return b < a ? b : a; }); break;
    case 0xF7: binaryLanes<double>(stack, [](double a, double b) { return a < b ? b : a; }); break;

    case 0xF8: {
        Value& a = stack.last();
        for (u32 i = 0; i < 4; ++i)
            setLane<i32>(a, i, truncSatSigned(lane<float>(a, i)));
        break;
    }
    case 0xF9: {
        Value& a = stack.last();
        for (u32 i = 0; i < 4; ++i)
            setLane<u32>(a, i, truncSatUnsigned(lane<float>(a, i)));
        break;
    }
    case 0xFA: {
        Value& a = stack.last();
        for (u32 i = 0; i < 4; ++i)
            setLane<float>(a, i, static_cast<float>(lane<i32>(a, i)));
        break;
    }
    case 0xFB: {
        Value& a = stack.last();
        for (u32 i = 0; i < 4; ++i)
            setLane<float>(a, i, static_cast<float>(lane<u32>(a, i)));
        break;
    }
    case 0xFC: case 0xFD: {
        Value& a = stack.last();
        Value result = Value::zero(ValType::V128);
        for (u32 i = 0; i < 2; ++i) {
            if (sub == 0xFC)
                setLane<i32>(result, i, truncSatSigned(lane<double>(a, i)));
            else
                setLane<u32>(result, i, truncSatUnsigned(lane<double>(a, i)));
        }
        a = result;
        break;
    }
    case 0xFE: case 0xFF: {
        Value& a = stack.last();
        Value result;
        for (u32 i = 0; i < 2; ++i)
            setLane<double>(result, i, sub == 0xFE ? static_cast<double>(lane<i32>(a, i)) : static_cast<double>(lane<u32>(a, i)));
        a = result;
        break;
    }

    default:
        error.set(ErrorKind::Runtime, "Unsupported 0xFD WebAssembly instruction");
        return false;
    }
    return true;
}

}

Ref<Module> Module::compile(const u8* bytes, usize length, Error& error)
{
    Module* mod = constructAt<Module>(memory::allocate(Pool::Script, sizeof(Module)));
    Ref<Module> ref = Ref<Module>::adopt(mod);
    if (!mod->parse(bytes, length, error) || !mod->validateCodeBodies(error))
        return {};
    return ref;
}

bool Module::validate(const u8* bytes, usize length)
{
    Error err;
    Ref<Module> m = compile(bytes, length, err);
    return static_cast<bool>(m) && !err.hasError();
}

void Module::destroy(Module* module)
{
    destroyAt(module);
    memory::deallocate(Pool::Script, module, sizeof(Module));
}

const FuncType* Module::funcSignature(u32 funcIndex) const
{
    if (funcIndex < m_importedFuncs) {
        u32 seen = 0;
        for (const ImportDesc& imp : m_imports) {
            if (imp.kind == ExternalKind::Function) {
                if (seen == funcIndex)
                    return imp.typeIndex < m_types.size() ? &m_types[imp.typeIndex] : nullptr;
                ++seen;
            }
        }
        return nullptr;
    }
    u32 localIdx = funcIndex - m_importedFuncs;
    if (localIdx >= m_funcTypes.size())
        return nullptr;
    u32 typeIdx = m_funcTypes[localIdx];
    return typeIdx < m_types.size() ? &m_types[typeIdx] : nullptr;
}

bool Module::parse(const u8* data, usize size, Error& error)
{
    if (!data || size < 8) {
        error.set(ErrorKind::Compile, "WebAssembly module is truncated (< 8 bytes)");
        return false;
    }
    if (memcmp(data, "\0asm\x01\x00\x00\x00", 8) != 0) {
        error.set(ErrorKind::Compile, "Invalid WebAssembly magic header or version");
        return false;
    }

    m_bytes.resize(size);
    memcpy(m_bytes.data(), data, size);

    BinaryReader r(m_bytes.data(), m_bytes.size());
    r.skip(8);

    u8 lastKnownSection = 0;
    auto sectionOrderValue = [](u8 id) -> u8 {
        if (id == 12) return 9;
        if (id >= 10) return static_cast<u8>(id + 1);
        return id;
    };

    while (!r.atEnd()) {
        u8 sectionId = 0;
        u32 sectionLen = 0;
        if (!r.readByte(sectionId) || !r.readVarU32(sectionLen) || sectionLen > r.remaining()) {
            error.set(ErrorKind::Compile, "Malformed WebAssembly section header");
            return false;
        }
        usize sectionStart = r.position();
        usize sectionEnd = sectionStart + sectionLen;

        if (sectionId == 0) {
            BinaryReader sub(m_bytes.data() + sectionStart, sectionLen);
            CustomSection cs;
            if (!sub.readName(cs.name)) {
                error.set(ErrorKind::Compile, "Invalid custom section name");
                return false;
            }
            cs.payloadOffset = static_cast<u32>(sectionStart + sub.position());
            cs.payloadLength = static_cast<u32>(sub.remaining());
            m_customSections.push(move(cs));
            r.setPosition(sectionEnd);
            continue;
        }

        if (sectionId > 12) {
            error.set(ErrorKind::Compile, "Unknown WebAssembly section id");
            return false;
        }
        u8 orderVal = sectionOrderValue(sectionId);
        if (orderVal < lastKnownSection || (orderVal == lastKnownSection && sectionId != 12)) {
            error.set(ErrorKind::Compile, "Out-of-order or duplicate WebAssembly section");
            return false;
        }
        lastKnownSection = orderVal;

        switch (sectionId) {
        case 1: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 65536) {
                error.set(ErrorKind::Compile, "Invalid type section count");
                return false;
            }
            m_types.reserve(count);
            for (u32 i = 0; i < count; ++i) {
                u8 form = 0;
                if (!r.readByte(form) || form != 0x60) {
                    error.set(ErrorKind::Compile, "Expected functype 0x60");
                    return false;
                }
                FuncType ft;
                u32 paramCount = 0;
                if (!r.readVarU32(paramCount) || paramCount > 1024) {
                    error.set(ErrorKind::Compile, "Invalid parameter count");
                    return false;
                }
                for (u32 p = 0; p < paramCount; ++p) {
                    u8 b = 0;
                    ValType vt;
                    if (!r.readByte(b) || !isValidValType(b, vt)) {
                        error.set(ErrorKind::Compile, "Invalid parameter value type");
                        return false;
                    }
                    ft.params.push(vt);
                }
                u32 resCount = 0;
                if (!r.readVarU32(resCount) || resCount > 1024) {
                    error.set(ErrorKind::Compile, "Invalid result count");
                    return false;
                }
                for (u32 q = 0; q < resCount; ++q) {
                    u8 b = 0;
                    ValType vt;
                    if (!r.readByte(b) || !isValidValType(b, vt)) {
                        error.set(ErrorKind::Compile, "Invalid result value type");
                        return false;
                    }
                    ft.results.push(vt);
                }
                m_types.push(move(ft));
            }
            break;
        }
        case 2: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 65536) {
                error.set(ErrorKind::Compile, "Invalid import count");
                return false;
            }
            for (u32 i = 0; i < count; ++i) {
                ImportDesc imp;
                u8 kind = 0;
                if (!r.readName(imp.moduleName) || !r.readName(imp.fieldName) || !r.readByte(kind) || kind > 3) {
                    error.set(ErrorKind::Compile, "Malformed import entry");
                    return false;
                }
                imp.kind = static_cast<ExternalKind>(kind);
                switch (imp.kind) {
                case ExternalKind::Function:
                    if (!r.readVarU32(imp.typeIndex) || imp.typeIndex >= m_types.size()) {
                        error.set(ErrorKind::Compile, "Import function type index out of bounds");
                        return false;
                    }
                    ++m_importedFuncs;
                    break;
                case ExternalKind::Table: {
                    u8 elemByte = 0;
                    if (!r.readByte(elemByte) || (elemByte != 0x70 && elemByte != 0x6F)
                        || !r.readLimits(imp.tableType.limits, kMaxTableEntries)) {
                        error.set(ErrorKind::Compile, "Invalid imported table type");
                        return false;
                    }
                    imp.tableType.elemType = static_cast<ValType>(elemByte);
                    ++m_importedTables;
                    break;
                }
                case ExternalKind::Memory:
                    if (!r.readLimits(imp.memoryLimits, 65536u)) {
                        error.set(ErrorKind::Compile, "Invalid imported memory limits");
                        return false;
                    }
                    ++m_importedMemories;
                    break;
                case ExternalKind::Global: {
                    u8 vtByte = 0, mutByte = 0;
                    if (!r.readByte(vtByte) || !isValidValType(vtByte, imp.globalType.type)
                        || !r.readByte(mutByte) || mutByte > 1) {
                        error.set(ErrorKind::Compile, "Invalid imported global type");
                        return false;
                    }
                    imp.globalType.isMutable = mutByte == 1;
                    ++m_importedGlobals;
                    break;
                }
                }
                m_imports.push(move(imp));
            }
            break;
        }
        case 3: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 65536) {
                error.set(ErrorKind::Compile, "Invalid function count");
                return false;
            }
            m_funcTypes.reserve(count);
            for (u32 i = 0; i < count; ++i) {
                u32 typeIdx = 0;
                if (!r.readVarU32(typeIdx) || typeIdx >= m_types.size()) {
                    error.set(ErrorKind::Compile, "Function type index out of bounds");
                    return false;
                }
                m_funcTypes.push(typeIdx);
            }
            break;
        }
        case 4: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 256) {
                error.set(ErrorKind::Compile, "Invalid table count");
                return false;
            }
            for (u32 i = 0; i < count; ++i) {
                TableType tt;
                u8 elemByte = 0;
                if (!r.readByte(elemByte) || (elemByte != 0x70 && elemByte != 0x6F)
                    || !r.readLimits(tt.limits, kMaxTableEntries)) {
                    error.set(ErrorKind::Compile, "Invalid table descriptor");
                    return false;
                }
                tt.elemType = static_cast<ValType>(elemByte);
                m_tables.push(tt);
            }
            break;
        }
        case 5: {
            u32 count = 0;
            if (!r.readVarU32(count) || count + m_importedMemories > 1) {
                error.set(ErrorKind::Compile, "Multiple memories are not allowed in Wasm 1.0/2.0");
                return false;
            }
            for (u32 i = 0; i < count; ++i) {
                Limits lim;
                if (!r.readLimits(lim, 65536u)) {
                    error.set(ErrorKind::Compile, "Invalid memory limits");
                    return false;
                }
                m_memories.push(lim);
            }
            break;
        }
        case 6: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 65536) {
                error.set(ErrorKind::Compile, "Invalid global count");
                return false;
            }
            for (u32 i = 0; i < count; ++i) {
                GlobalDecl g;
                u8 vtByte = 0, mutByte = 0;
                if (!r.readByte(vtByte) || !isValidValType(vtByte, g.type.type)
                    || !r.readByte(mutByte) || mutByte > 1
                    || !readConstantExpr(r, g.init)) {
                    error.set(ErrorKind::Compile, "Malformed global declaration");
                    return false;
                }
                g.type.isMutable = mutByte == 1;
                m_globals.push(g);
            }
            break;
        }
        case 7: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 65536) {
                error.set(ErrorKind::Compile, "Invalid export count");
                return false;
            }
            for (u32 i = 0; i < count; ++i) {
                ExportDesc exp;
                u8 kind = 0;
                if (!r.readName(exp.name) || !r.readByte(kind) || kind > 3 || !r.readVarU32(exp.index)) {
                    error.set(ErrorKind::Compile, "Malformed export entry");
                    return false;
                }
                exp.kind = static_cast<ExternalKind>(kind);
                m_exports.push(move(exp));
            }
            break;
        }
        case 8: {
            if (!r.readVarU32(m_startFunc) || m_startFunc >= m_importedFuncs + m_funcTypes.size()) {
                error.set(ErrorKind::Compile, "Invalid start function index");
                return false;
            }
            m_hasStart = true;
            break;
        }
        case 9: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 65536) {
                error.set(ErrorKind::Compile, "Invalid element segment count");
                return false;
            }
            for (u32 i = 0; i < count; ++i) {
                ElemSegment seg;
                u32 flags = 0;
                if (!r.readVarU32(flags) || flags > 7) {
                    error.set(ErrorKind::Compile, "Invalid element segment flags");
                    return false;
                }
                seg.passive = (flags & 1u) != 0;
                seg.dropped = (flags & 3u) == 3u;
                bool hasExplicitIdx = !seg.passive && ((flags & 2u) != 0);
                bool exprElements = (flags & 4u) != 0;

                if (!seg.passive) {
                    if (hasExplicitIdx && !r.readVarU32(seg.tableIndex)) {
                        error.set(ErrorKind::Compile, "Invalid element table index");
                        return false;
                    }
                    if (!readConstantExpr(r, seg.offset)) {
                        error.set(ErrorKind::Compile, "Invalid element offset expression");
                        return false;
                    }
                }

                if (seg.passive || hasExplicitIdx) {
                    if (exprElements) {
                        u8 rt = 0;
                        if (!r.readByte(rt) || (rt != 0x70 && rt != 0x6F)) {
                            error.set(ErrorKind::Compile, "Invalid element reftype");
                            return false;
                        }
                        seg.elemType = static_cast<ValType>(rt);
                    } else {
                        u8 elemKind = 0;
                        if (!r.readByte(elemKind) || elemKind != 0x00) {
                            error.set(ErrorKind::Compile, "Invalid elemkind");
                            return false;
                        }
                    }
                }

                u32 elemCount = 0;
                if (!r.readVarU32(elemCount) || elemCount > 262144) {
                    error.set(ErrorKind::Compile, "Invalid element vector length");
                    return false;
                }
                for (u32 e = 0; e < elemCount; ++e) {
                    InitExpr item;
                    if (exprElements) {
                        if (!readConstantExpr(r, item)) {
                            error.set(ErrorKind::Compile, "Invalid element init expr");
                            return false;
                        }
                    } else {
                        u32 funcIdx = 0;
                        if (!r.readVarU32(funcIdx)) {
                            error.set(ErrorKind::Compile, "Invalid element function index");
                            return false;
                        }
                        item.kind = InitExpr::Kind::RefFunc;
                        item.index = funcIdx;
                    }
                    seg.elements.push(item);
                }
                m_elements.push(move(seg));
            }
            break;
        }
        case 12: {
            if (!r.readVarU32(m_declaredDataCount)) {
                error.set(ErrorKind::Compile, "Invalid datacount section");
                return false;
            }
            m_hasDataCount = true;
            break;
        }
        case 10: {
            u32 count = 0;
            if (!r.readVarU32(count) || count != m_funcTypes.size()) {
                error.set(ErrorKind::Compile, "Code section count does not match function section");
                return false;
            }
            m_codes.reserve(count);
            for (u32 i = 0; i < count; ++i) {
                u32 bodySize = 0;
                if (!r.readVarU32(bodySize) || bodySize == 0 || bodySize > r.remaining()) {
                    error.set(ErrorKind::Compile, "Invalid function body size");
                    return false;
                }
                usize bodyStart = r.position();
                usize bodyEnd = bodyStart + bodySize;

                CodeBody body;
                u32 localDecls = 0;
                if (!r.readVarU32(localDecls) || localDecls > 4096) {
                    error.set(ErrorKind::Compile, "Invalid local declarations");
                    return false;
                }
                u64 totalLocals = 0;
                for (u32 l = 0; l < localDecls; ++l) {
                    u32 n = 0;
                    u8 tb = 0;
                    ValType vt;
                    if (!r.readVarU32(n) || !r.readByte(tb) || !isValidValType(tb, vt)) {
                        error.set(ErrorKind::Compile, "Malformed local declaration");
                        return false;
                    }
                    totalLocals += n;
                    if (totalLocals > 32768) {
                        error.set(ErrorKind::Compile, "Too many locals in WebAssembly function");
                        return false;
                    }
                    for (u32 k = 0; k < n; ++k)
                        body.locals.push(vt);
                }
                if (r.position() >= bodyEnd || m_bytes[bodyEnd - 1] != 0x0B) {
                    error.set(ErrorKind::Compile, "Function body missing terminating end (0x0B)");
                    return false;
                }
                body.codeOffset = static_cast<u32>(r.position());
                body.codeLength = static_cast<u32>(bodyEnd - r.position());
                m_codes.push(move(body));
                r.setPosition(bodyEnd);
            }
            break;
        }
        case 11: {
            u32 count = 0;
            if (!r.readVarU32(count) || count > 65536) {
                error.set(ErrorKind::Compile, "Invalid data segment count");
                return false;
            }
            if (m_hasDataCount && count != m_declaredDataCount) {
                error.set(ErrorKind::Compile, "Data segment count mismatches DataCount section");
                return false;
            }
            for (u32 i = 0; i < count; ++i) {
                DataSegment seg;
                u32 mode = 0;
                if (!r.readVarU32(mode) || mode > 2) {
                    error.set(ErrorKind::Compile, "Invalid data segment mode");
                    return false;
                }
                seg.passive = (mode == 1);
                if (mode == 2 && !r.readVarU32(seg.memoryIndex)) {
                    error.set(ErrorKind::Compile, "Invalid data segment memory index");
                    return false;
                }
                if (!seg.passive && !readConstantExpr(r, seg.offset)) {
                    error.set(ErrorKind::Compile, "Invalid data segment offset expression");
                    return false;
                }
                u32 byteLen = 0;
                if (!r.readVarU32(byteLen) || byteLen > r.remaining()) {
                    error.set(ErrorKind::Compile, "Data segment payload out of bounds");
                    return false;
                }
                seg.dataOffset = static_cast<u32>(r.position());
                seg.dataLength = byteLen;
                r.skip(byteLen);
                m_datas.push(seg);
            }
            break;
        }
        }

        if (r.position() != sectionEnd) {
            error.set(ErrorKind::Compile, "WebAssembly section size mismatch");
            return false;
        }
    }

    if (m_codes.size() != m_funcTypes.size()) {
        error.set(ErrorKind::Compile, "Missing code section for declared functions");
        return false;
    }
    if (m_hasDataCount && m_datas.size() != m_declaredDataCount) {
        error.set(ErrorKind::Compile, "Missing data section required by DataCount");
        return false;
    }
    return true;
}

bool Module::blockArity(i64 blockType, u16& params, u16& results) const
{
    params = 0;
    results = 0;
    if (blockType == -64)
        return true;
    if (blockType < 0) {
        ValType type;
        results = 1;
        return isValidValType(static_cast<u8>(blockType & 0x7F), type);
    }
    if (static_cast<u64>(blockType) >= m_types.size())
        return false;
    const FuncType& type = m_types[static_cast<usize>(blockType)];
    if (type.params.size() > 0xFFFF || type.results.size() > 0xFFFF)
        return false;
    params = static_cast<u16>(type.params.size());
    results = static_cast<u16>(type.results.size());
    return true;
}

ValType Module::blockValueType(i64 blockType, bool parameter, u32 index) const
{
    if (blockType >= 0) {
        const FuncType& type = m_types[static_cast<usize>(blockType)];
        return parameter ? type.params[index] : type.results[index];
    }
    ValType type = ValType::I32;
    isValidValType(static_cast<u8>(blockType & 0x7F), type);
    return type;
}

bool Module::validateCodeBodies(Error& error) const
{
    struct OpenBlock {
        u8 opcode;
        u16 paramCount;
        u16 resultCount;
        bool seenElse;
    };

    Vector<OpenBlock, Pool::Script> stack;
    for (const CodeBody& body : m_codes) {
        BinaryReader r(m_bytes.data() + body.codeOffset, body.codeLength);
        stack.clear();
        stack.push({ 0x02, 0, 0, false });

        while (!r.atEnd()) {
            u8 op = 0;
            r.readByte(op);
            if (op == 0x02 || op == 0x03 || op == 0x04) {
                i64 blockType = 0;
                OpenBlock block { op, 0, 0, false };
                if (!r.readVarS64(blockType) || !blockArity(blockType, block.paramCount, block.resultCount)) {
                    error.set(ErrorKind::Compile, "Invalid blocktype in WebAssembly function");
                    return false;
                }
                stack.push(block);
            } else if (op == 0x05) {
                if (stack.last().opcode != 0x04 || stack.last().seenElse) {
                    error.set(ErrorKind::Compile, "Unmatched else opcode in WebAssembly function");
                    return false;
                }
                stack.last().seenElse = true;
            } else if (op == 0x0B) {
                const OpenBlock block = stack.last();
                stack.pop();
                if (block.opcode == 0x04 && !block.seenElse && block.paramCount != block.resultCount) {
                    error.set(ErrorKind::Compile, "If without else must have identical param/result arity");
                    return false;
                }
                if (stack.isEmpty()) {
                    if (!r.atEnd()) {
                        error.set(ErrorKind::Compile, "Trailing bytes after function end");
                        return false;
                    }
                    break;
                }
            } else if (!skipInstructionOperands(r, op)) {
                error.set(ErrorKind::Compile, "Invalid instruction encoding in WebAssembly function");
                return false;
            }
        }
        if (!stack.isEmpty()) {
            error.set(ErrorKind::Compile, "Unclosed structured block in WebAssembly function");
            return false;
        }
    }
    return true;
}

namespace {

constexpr u32 kMinimumSparePages = 128;

u32 reservationPages(u32 pages, u32 maximum, bool movable)
{
    if (!movable || sizeof(void*) > 4)
        return maximum;
    u32 target = pages + (pages / 2 > kMinimumSparePages ? pages / 2 : kMinimumSparePages);
    return target < maximum ? target : maximum;
}

void* mapRegion(usize reservedBytes, usize committedBytes)
{
#if defined(__APPLE__)
    constexpr int anonymous = MAP_ANON;
#else
    constexpr int anonymous = MAP_ANONYMOUS;
#endif
    void* mapped = mmap(nullptr, reservedBytes, PROT_NONE, MAP_PRIVATE | anonymous, -1, 0);
    if (mapped == MAP_FAILED)
        return nullptr;
    if (committedBytes && mprotect(mapped, committedBytes, PROT_READ | PROT_WRITE) != 0) {
        munmap(mapped, reservedBytes);
        return nullptr;
    }
    return mapped;
}

}

bool Memory::mapPages(u32 pages, Region& region) const
{
    const bool movable = !m_limits.isShared;
    const usize committed = static_cast<usize>(pages) * kPageSize;
    const usize required = committed ? committed : kPageSize;
    usize reserved = static_cast<usize>(reservationPages(pages, m_maxPages, movable)) * kPageSize;
    if (reserved < required)
        reserved = required;
    void* mapped = mapRegion(reserved, committed);
    if (!mapped && movable && reserved > required) {
        reserved = required;
        mapped = mapRegion(reserved, committed);
    }
    if (!mapped)
        return false;
    region.base = static_cast<u8*>(mapped);
    region.bytes = reserved;
    return true;
}

Ref<Memory> Memory::create(const Limits& limits, Error& error)
{
    if (limits.initial > kMaxMemoryPages) {
        error.set(ErrorKind::Runtime, "WebAssembly.Memory initial size exceeds engine limit");
        return {};
    }
    u32 effectiveMax = limits.hasMax
        ? (limits.maximum < kMaxMemoryPages ? limits.maximum : kMaxMemoryPages)
        : kMaxMemoryPages;
    if (effectiveMax < limits.initial)
        effectiveMax = limits.initial;

    Ref<Memory> memory = Ref<Memory>::adopt(constructAt<Memory>(memory::allocate(Pool::Script, sizeof(Memory))));
    memory->m_maxPages = effectiveMax;
    memory->m_limits = limits;
    if (!memory->mapPages(limits.initial, memory->m_region)) {
        error.set(ErrorKind::Runtime, "Failed to reserve virtual address space for WebAssembly.Memory");
        return {};
    }
    memory->m_pages = limits.initial;
    return memory;
}

Memory::~Memory()
{
    if (m_region.base)
        munmap(m_region.base, m_region.bytes);
    for (const Region& region : m_retiredRegions)
        munmap(region.base, region.bytes);
}

void Memory::destroy(Memory* memory)
{
    destroyAt(memory);
    memory::deallocate(Pool::Script, memory, sizeof(Memory));
}

void Memory::addGrowthObserver(MemoryGrowthObserver& observer)
{
    observer.next = m_growthObservers;
    m_growthObservers = &observer;
}

void Memory::removeGrowthObserver(MemoryGrowthObserver& observer)
{
    for (auto** entry = &m_growthObservers; *entry; entry = &(*entry)->next) {
        if (*entry == &observer) {
            *entry = observer.next;
            observer.next = nullptr;
            return;
        }
    }
}

i32 Memory::grow(u32 deltaPages)
{
    const u64 nextPages = static_cast<u64>(m_pages) + deltaPages;
    if (nextPages > m_maxPages || (m_limits.hasMax && nextPages > m_limits.maximum))
        return -1;

    const usize oldBytes = static_cast<usize>(m_pages) * kPageSize;
    const usize addBytes = static_cast<usize>(deltaPages) * kPageSize;
    Region previousRegion;
    if (oldBytes + addBytes > m_region.bytes) {
        Region grown;
        if (!mapPages(static_cast<u32>(nextPages), grown))
            return -1;
        if (oldBytes)
            memcpy(grown.base, m_region.base, oldBytes);
        previousRegion = m_region;
        m_region = grown;
    } else if (addBytes && mprotect(m_region.base + oldBytes, addBytes, PROT_READ | PROT_WRITE) != 0) {
        return -1;
    }

    const i32 previous = static_cast<i32>(m_pages);
    m_pages = static_cast<u32>(nextPages);
    for (auto* observer = m_growthObservers; observer; observer = observer->next)
        observer->didGrow(*observer);
    if (previousRegion.base) {
        if (m_hasUnobservedViews)
            m_retiredRegions.push(previousRegion);
        else
            munmap(previousRegion.base, previousRegion.bytes);
    }
    return previous;
}

Ref<Table> Table::create(const TableType& type, Error& error)
{
    if (type.limits.initial > kMaxTableEntries) {
        error.set(ErrorKind::Runtime, "WebAssembly.Table initial size exceeds limit");
        return {};
    }
    Table* tbl = constructAt<Table>(memory::allocate(Pool::Script, sizeof(Table)));
    tbl->m_type = type;
    tbl->m_entries.resize(type.limits.initial);
    tbl->m_funcs.resize(type.limits.initial);
    for (u32 i = 0; i < type.limits.initial; ++i)
        tbl->m_entries[i] = kNullRef;
    return Ref<Table>::adopt(tbl);
}

void Table::destroy(Table* table)
{
    destroyAt(table);
    memory::deallocate(Pool::Script, table, sizeof(Table));
}

i32 Table::grow(u32 delta, u64 fillValue)
{
    u64 next = static_cast<u64>(m_entries.size()) + delta;
    if (next > kMaxTableEntries || (m_type.limits.hasMax && next > m_type.limits.maximum))
        return -1;
    u32 oldSize = static_cast<u32>(m_entries.size());
    m_entries.resize(static_cast<usize>(next));
    m_funcs.resize(static_cast<usize>(next));
    for (u32 i = oldSize; i < next; ++i)
        m_entries[i] = fillValue;
    return static_cast<i32>(oldSize);
}

bool Table::setRaw(u32 index, u64 value)
{
    if (index >= m_entries.size())
        return false;
    m_entries[index] = value;
    if (value == kNullRef)
        m_funcs[index] = FuncRefEntry {};
    return true;
}

bool Table::setFunc(u32 index, const FuncRefEntry& entry, u64 rawHandle)
{
    if (index >= m_entries.size())
        return false;
    m_funcs[index] = entry;
    m_funcs[index].hasCallable = false;
    m_entries[index] = entry.isNull ? kNullRef : rawHandle;
    return true;
}

bool Table::addReferencedInstance(Instance& instance)
{
    for (usize index = m_referencedInstances.size(); index > 0; --index) {
        if (m_referencedInstances[index - 1] == &instance)
            return false;
    }
    m_referencedInstances.push(&instance);
    return true;
}

bool Table::pruneReferencedInstances()
{
    if (m_referencedInstances.size() < m_pruneThreshold)
        return false;
    for (const FuncRefEntry& entry : m_funcs) {
        if (entry.instance)
            entry.instance->setReferenced(true);
    }
    usize kept = 0;
    for (usize index = 0; index < m_referencedInstances.size(); ++index) {
        Instance* instance = m_referencedInstances[index];
        if (instance->isReferenced() || instance->isExecuting())
            m_referencedInstances[kept++] = instance;
        instance->setReferenced(false);
    }
    const bool removed = kept < m_referencedInstances.size();
    m_referencedInstances.resize(kept);
    m_pruneThreshold = kept * 2 > 16 ? kept * 2 : 16;
    return removed;
}

Ref<Global> Global::create(const GlobalType& type, Value initial)
{
    Global* g = constructAt<Global>(memory::allocate(Pool::Script, sizeof(Global)), type, initial);
    return Ref<Global>::adopt(g);
}

void Global::destroy(Global* global)
{
    destroyAt(global);
    memory::deallocate(Pool::Script, global, sizeof(Global));
}

Ref<Instance> Instance::create(Ref<Module> module, const HostInterface& host, const ImportedObjects& imports, Error& error)
{
    if (!module) {
        error.set(ErrorKind::Link, "Invalid WebAssembly.Module");
        return {};
    }
    Instance* inst = constructAt<Instance>(memory::allocate(Pool::Script, sizeof(Instance)), move(module));
    Ref<Instance> ref = Ref<Instance>::adopt(inst);
    inst->m_host = host;
    if (!inst->allocateState(imports, error))
        return {};
    return ref;
}

void Instance::destroy(Instance* instance)
{
    destroyAt(instance);
    memory::deallocate(Pool::Script, instance, sizeof(Instance));
}

bool Instance::evalInitExpr(const InitExpr& expr, Value& out, Error& error)
{
    switch (expr.kind) {
    case InitExpr::Kind::I32Const:
    case InitExpr::Kind::I64Const:
    case InitExpr::Kind::F32Const:
    case InitExpr::Kind::F64Const:
    case InitExpr::Kind::V128Const:
    case InitExpr::Kind::RefNull:
        out = expr.value;
        return true;
    case InitExpr::Kind::RefFunc:
        out = Value::makeRef(expr.index);
        return true;
    case InitExpr::Kind::GlobalGet:
        if (expr.index >= m_globals.size()) {
            error.set(ErrorKind::Link, "Constant expression global.get index out of bounds");
            return false;
        }
        out = m_globals[expr.index]->get();
        return true;
    case InitExpr::Kind::Bytecode: {
        BinaryReader r(m_module->bytes().data() + expr.codeOffset, expr.codeLength);
        Vector<Value, Pool::Script> stack;
        for (;;) {
            u8 op = 0;
            if (!r.readByte(op)) {
                error.set(ErrorKind::Link, "Malformed extended constant expression");
                return false;
            }
            if (op == 0x0B)
                break;
            if (op == 0x41) { i32 v = 0; r.readVarS32(v); stack.push(Value::makeI32(static_cast<u32>(v))); }
            else if (op == 0x42) { i64 v = 0; r.readVarS64(v); stack.push(Value::makeI64(static_cast<u64>(v))); }
            else if (op == 0x43) { float v = 0; r.readF32(v); stack.push(Value::makeF32(v)); }
            else if (op == 0x44) { double v = 0; r.readF64(v); stack.push(Value::makeF64(v)); }
            else if (op == 0x23) {
                u32 idx = 0;
                if (!r.readVarU32(idx) || idx >= m_globals.size()) {
                    error.set(ErrorKind::Link, "Extended const global.get out of bounds");
                    return false;
                }
                stack.push(m_globals[idx]->get());
            } else if (op == 0x6A && stack.size() >= 2) {
                u32 b = stack.last().i32_; stack.pop();
                stack.last().i32_ += b;
            } else if (op == 0x6B && stack.size() >= 2) {
                u32 b = stack.last().i32_; stack.pop();
                stack.last().i32_ -= b;
            } else if (op == 0x6C && stack.size() >= 2) {
                u32 b = stack.last().i32_; stack.pop();
                stack.last().i32_ *= b;
            } else if (op == 0x7C && stack.size() >= 2) {
                u64 b = stack.last().i64_; stack.pop();
                stack.last().i64_ += b;
            } else if (op == 0x7D && stack.size() >= 2) {
                u64 b = stack.last().i64_; stack.pop();
                stack.last().i64_ -= b;
            } else if (op == 0x7E && stack.size() >= 2) {
                u64 b = stack.last().i64_; stack.pop();
                stack.last().i64_ *= b;
            } else {
                error.set(ErrorKind::Link, "Unsupported opcode in constant expression");
                return false;
            }
        }
        if (stack.isEmpty()) {
            error.set(ErrorKind::Link, "Empty constant expression result");
            return false;
        }
        out = stack.last();
        return true;
    }
    }
    return false;
}

void Instance::storeFunc(Table& table, u32 index, u64 functionReference)
{
    FuncRefEntry entry {};
    if (functionReference != kNullRef) {
        entry.isNull = false;
        entry.instance = this;
        entry.funcIndex = static_cast<u32>(functionReference);
        m_host.retainInTable(m_activation, table, *this);
    }
    table.setFunc(index, entry, functionReference);
}

void Instance::copyTableEntry(Table& destination, u32 destinationIndex, const Table& source, u32 sourceIndex)
{
    const FuncRefEntry entry = *source.getFunc(sourceIndex);
    if (entry.instance && &destination != &source)
        m_host.retainInTable(m_activation, destination, *entry.instance);
    destination.setRaw(destinationIndex, source.getRaw(sourceIndex));
    if (destination.type().elemType == ValType::FuncRef)
        destination.setFunc(destinationIndex, entry, source.getRaw(sourceIndex));
}

bool Instance::allocateState(const ImportedObjects& imports, Error& error)
{
    if (imports.memories.size() != m_module->importedMemoryCount()
        || imports.tables.size() != m_module->importedTableCount()
        || imports.globals.size() != m_module->importedGlobalCount()) {
        error.set(ErrorKind::Link, "Imported memories/tables/globals count mismatch");
        return false;
    }

    for (const auto& mem : imports.memories)
        m_memories.push(mem);
    for (const Limits& lim : m_module->memories()) {
        Ref<Memory> mem = Memory::create(lim, error);
        if (!mem)
            return false;
        m_memories.push(move(mem));
    }

    for (const auto& tbl : imports.tables)
        m_tables.push(tbl);
    for (const TableType& tt : m_module->tables()) {
        Ref<Table> tbl = Table::create(tt, error);
        if (!tbl)
            return false;
        m_tables.push(move(tbl));
    }

    for (const auto& glb : imports.globals)
        m_globals.push(glb);
    for (const GlobalDecl& decl : m_module->globals()) {
        Value initVal {};
        if (!evalInitExpr(decl.init, initVal, error))
            return false;
        m_globals.push(Global::create(decl.type, initVal));
    }

    return true;
}

bool Instance::initialize(void* activation, Error& error)
{
    void* previousActivation = m_activation;
    m_activation = activation;
    const bool initialized = fillState(error);
    m_activation = previousActivation;
    return initialized && (!m_module->hasStart() || invoke(activation, m_module->startFunc(), nullptr, 0, nullptr, 0, error));
}

bool Instance::fillState(Error& error)
{
    m_droppedData.resize(m_module->datas().size());
    for (usize i = 0; i < m_module->datas().size(); ++i)
        m_droppedData[i] = m_module->datas()[i].dropped;

    m_droppedElem.resize(m_module->elements().size());
    for (usize i = 0; i < m_module->elements().size(); ++i)
        m_droppedElem[i] = m_module->elements()[i].dropped;

    for (usize i = 0; i < m_module->elements().size(); ++i) {
        const ElemSegment& seg = m_module->elements()[i];
        if (seg.passive || seg.dropped)
            continue;
        if (seg.tableIndex >= m_tables.size()) {
            error.set(ErrorKind::Link, "Element segment table index out of bounds");
            return false;
        }
        Value offVal {};
        if (!evalInitExpr(seg.offset, offVal, error))
            return false;
        u64 offset = offVal.i32_;
        Table& tbl = *m_tables[seg.tableIndex];
        if (offset + seg.elements.size() > tbl.size()) {
            error.set(ErrorKind::Runtime, "Element segment does not fit in WebAssembly.Table");
            return false;
        }
        for (usize k = 0; k < seg.elements.size(); ++k) {
            Value elemVal {};
            if (!evalInitExpr(seg.elements[k], elemVal, error))
                return false;
            u32 slot = static_cast<u32>(offset + k);
            if (seg.elemType == ValType::FuncRef) {
                storeFunc(tbl, slot, elemVal.ref_);
            } else {
                tbl.setRaw(slot, elemVal.ref_);
            }
        }
        m_droppedElem[i] = true;
    }

    for (usize i = 0; i < m_module->datas().size(); ++i) {
        const DataSegment& seg = m_module->datas()[i];
        if (seg.passive || seg.dropped)
            continue;
        if (seg.memoryIndex >= m_memories.size()) {
            error.set(ErrorKind::Link, "Data segment memory index out of bounds");
            return false;
        }
        Value offVal {};
        if (!evalInitExpr(seg.offset, offVal, error))
            return false;
        u64 offset = offVal.i32_;
        Memory& mem = *m_memories[seg.memoryIndex];
        if (offset + seg.dataLength > mem.byteLength()) {
            error.set(ErrorKind::Runtime, "Data segment out of WebAssembly.Memory bounds");
            return false;
        }
        if (seg.dataLength > 0)
            memcpy(mem.data() + offset, m_module->bytes().data() + seg.dataOffset, seg.dataLength);
        m_droppedData[i] = true;
    }

    return true;
}

namespace {

constexpr u32 kNoInstruction = ~0u;
constexpr u32 kValueStackSize = 65536;
constexpr u32 kMaximumSlot = 0xFFFF;
constexpr u32 kBackwardBranchesPerCheck = 1u << 20;
constexpr u32 kMaxBranchTableSize = 65536;

enum : u16 {
    kUnreachable = 0x00,
    kCall = 0x10,
    kCallIndirect = 0x11,
    kEqualZeroI32 = 0x45,
    kFirstComparisonI32 = 0x46,
    kLastComparisonI32 = 0x4F,
    kFirstImmediateForm = 0x106,
    kLastImmediateComparison = 0x10F,
    kFirstComparisonJump = 0x140,
    kFirstImmediateComparisonJump = 0x150,
    kJump = 0x160,
    kJumpIfZero,
    kJumpIfNotZero,
    kBranch,
    kBranchTable,
    kReturnVoid,
    kReturnWord,
    kReturnDouble,
    kReturnMultiple,
    kMoveWord,
    kMoveDouble,
    kMoveQuad,
    kSelectWord,
    kSelectDouble,
    kSelectQuad,
    kConstantWord,
    kConstantDouble,
    kGlobalGetWord,
    kGlobalGet,
    kGlobalSetWord,
    kGlobalSet,
    kTableGet,
    kTableSet,
    kMemorySize,
    kMemoryGrow,
    kMiscOperation,
    kSimdOperation,
    kSaturatingTruncation,
};

enum class Width : u8 {
    Word,
    Double,
    Quad,
};

struct StackEffect {
    u32 pops;
    u32 pushes;
};

Width widthOf(ValType type)
{
    if (type == ValType::I32 || type == ValType::F32)
        return Width::Word;
    return type == ValType::V128 ? Width::Quad : Width::Double;
}

Width plainResultWidth(u8 op)
{
    if (op == 0x29 || op == 0x2B || (op >= 0x30 && op <= 0x35) || (op >= 0x79 && op <= 0x8A) || (op >= 0x99 && op <= 0xA6)
        || (op >= 0xAC && op <= 0xB1) || (op >= 0xB7 && op <= 0xBB) || op == 0xBD || op == 0xBF || (op >= 0xC2 && op <= 0xC4))
        return Width::Double;
    return Width::Word;
}

Width simdResultWidth(u32 sub)
{
    if (sub == 0x15 || sub == 0x16 || sub == 0x18 || sub == 0x19 || sub == 0x1B || sub == 0x1F)
        return Width::Word;
    return sub == 0x1D || sub == 0x21 ? Width::Double : Width::Quad;
}

bool hasImmediateForm(u8 op)
{
    return (op >= 0x46 && op <= 0x4F) || (op >= 0x6A && op <= 0x6C) || (op >= 0x71 && op <= 0x76);
}

bool isComparison(u16 op)
{
    return (op >= kFirstComparisonI32 && op <= kLastComparisonI32) || (op >= kFirstImmediateForm && op <= kLastImmediateComparison);
}

u16 invertedComparison(u16 op)
{
    static constexpr u8 inverted[] { 1, 0, 8, 9, 6, 7, 4, 5, 2, 3 };
    const u16 first = op >= kFirstImmediateForm ? kFirstImmediateForm : kFirstComparisonI32;
    return static_cast<u16>(first + inverted[op - first]);
}

u16 comparisonJump(u16 op)
{
    if (op >= kFirstImmediateForm)
        return static_cast<u16>(kFirstImmediateComparisonJump + (op - kFirstImmediateForm));
    return static_cast<u16>(kFirstComparisonJump + (op - kFirstComparisonI32));
}

bool plainEffect(u8 op, StackEffect& effect)
{
    if (op >= 0x28 && op <= 0x35)
        effect = { 1, 1 };
    else if (op >= 0x36 && op <= 0x3E)
        effect = { 2, 0 };
    else if (op == 0x45 || op == 0x50 || (op >= 0x67 && op <= 0x69) || (op >= 0x79 && op <= 0x7B)
        || (op >= 0x8B && op <= 0x91) || (op >= 0x99 && op <= 0x9F) || (op >= 0xA7 && op <= 0xC4) || op == 0xD1)
        effect = { 1, 1 };
    else if (op >= 0x46 && op <= 0xA6)
        effect = { 2, 1 };
    else
        return false;
    return true;
}

bool miscEffect(u32 sub, StackEffect& effect)
{
    if (sub <= 7)
        effect = { 1, 1 };
    else if (sub == 9 || sub == 13)
        effect = { 0, 0 };
    else if (sub == 15)
        effect = { 2, 1 };
    else if (sub == 16)
        effect = { 0, 1 };
    else if (sub <= 17)
        effect = { 3, 0 };
    else
        return false;
    return true;
}

StackEffect simdEffect(u32 sub)
{
    if (sub == 0x0C)
        return { 0, 1 };
    if (sub == 0x0B || (sub >= 0x58 && sub <= 0x5B))
        return { 2, 0 };
    if (sub == 0x52)
        return { 3, 1 };
    if (sub <= 0x0A || (sub >= 0x0F && sub <= 0x16) || sub == 0x18 || sub == 0x19 || sub == 0x1B || sub == 0x1D
        || sub == 0x1F || sub == 0x21 || sub == 0x4D || sub == 0x53 || (sub >= 0x5C && sub <= 0x64)
        || (sub >= 0x67 && sub <= 0x6A) || sub == 0x74 || sub == 0x75 || sub == 0x7A || (sub >= 0x7C && sub <= 0x81)
        || sub == 0x83 || sub == 0x84 || (sub >= 0x87 && sub <= 0x8A) || sub == 0x94 || sub == 0xA0 || sub == 0xA1
        || sub == 0xA3 || sub == 0xA4 || (sub >= 0xA7 && sub <= 0xAA) || sub == 0xC0 || sub == 0xC1 || sub == 0xC3
        || sub == 0xC4 || (sub >= 0xC7 && sub <= 0xCA) || sub == 0xE0 || sub == 0xE1 || sub == 0xE3 || sub == 0xEC
        || sub == 0xED || sub == 0xEF || sub >= 0xF8)
        return { 1, 1 };
    return { 2, 1 };
}

struct TranslationContext {
    const Module& module;
    const CodeBody& body;
    const FuncType& signature;
    const Vector<Ref<Global>, Pool::Script>& globals;
    usize memories;
    usize tables;
};

class FunctionTranslator {
public:
    FunctionTranslator(const TranslationContext& context, CompiledFunction& output)
        : m_context(context)
        , m_module(context.module)
        , m_reader(context.module.bytes().data() + context.body.codeOffset, context.body.codeLength)
        , m_locals(static_cast<u32>(context.signature.params.size() + context.body.locals.size()))
        , m_resultCount(static_cast<u32>(context.signature.results.size()))
        , m_output(output)
        , m_code(output.code)
    {
    }

    bool translate()
    {
        m_controls.push({ 0x02, true, 0, -64, 0, 0, 0, kNoInstruction, kNoInstruction });
        while (!m_controls.isEmpty()) {
            u8 op = 0;
            if (!m_reader.readByte(op) || !translateInstruction(op))
                return false;
        }
        m_output.maximumHeight = m_maximumHeight;
        return static_cast<usize>(m_locals) + m_maximumHeight <= kMaximumSlot;
    }

private:
    struct Control {
        u8 opcode;
        bool entryReachable;
        u32 height;
        i64 blockType;
        u16 paramCount;
        u16 resultCount;
        u32 start;
        u32 pendingBranches;
        u32 pendingElse;
    };

    struct Operand {
        Width width;
        bool isLocal;
        u32 slot;
    };

    u32 height() const { return static_cast<u32>(m_stack.size()); }
    u32 slotAt(u32 position) const { return m_locals + position; }
    bool available(u32 count) const { return height() - m_controls.last().height >= count; }

    ValType localType(u32 index) const
    {
        const usize params = m_context.signature.params.size();
        return index < params ? m_context.signature.params[index] : m_context.body.locals[index - params];
    }

    void pushValue(Width width)
    {
        m_stack.push({ width, false, slotAt(height()) });
        if (height() > m_maximumHeight)
            m_maximumHeight = height();
    }

    void pushLocal(u32 index)
    {
        m_stack.push({ widthOf(localType(index)), true, index });
        if (height() > m_maximumHeight)
            m_maximumHeight = height();
    }

    Operand popOperand() { return m_stack.takeLast(); }

    void pushBlockValues(const Control& control, bool parameters)
    {
        const u16 count = parameters ? control.paramCount : control.resultCount;
        for (u16 index = 0; index < count; ++index)
            pushValue(widthOf(m_module.blockValueType(control.blockType, parameters, index)));
    }

    u32 emit(u16 op, u32 a = 0, u32 b = 0, u32 c = 0)
    {
        m_producer = kNoInstruction;
        m_code.push({ op, static_cast<u16>(c), a, b });
        return static_cast<u32>(m_code.size() - 1);
    }

    void emitResult(u16 op, Width width, u32 a = 0, u32 b = 0)
    {
        const u32 instruction = emit(op, a, b, slotAt(height()));
        pushValue(width);
        m_producer = instruction;
    }

    void removeLast()
    {
        m_code.pop();
        m_producer = kNoInstruction;
    }

    bool producedLast(const Operand& operand) const
    {
        return !operand.isLocal && m_producer != kNoInstruction && m_producer >= m_barrier
            && m_producer + 1 == m_code.size() && m_code.last().c == operand.slot;
    }

    void emitMove(u32 destination, u32 source, Width width)
    {
        emit(static_cast<u16>(kMoveWord + static_cast<u16>(width)), source, 0, destination);
    }

    void materialize(u32 position)
    {
        Operand& operand = m_stack[position];
        if (!operand.isLocal)
            return;
        emitMove(slotAt(position), operand.slot, operand.width);
        operand.isLocal = false;
        operand.slot = slotAt(position);
    }

    void materializeFrom(u32 position)
    {
        for (; position < height(); ++position)
            materialize(position);
    }

    void placeLabel() { m_barrier = static_cast<u32>(m_code.size()); }

    void resolve(u32 pending)
    {
        while (pending != kNoInstruction) {
            const u32 next = m_code[pending].a;
            m_code[pending].a = static_cast<u32>(m_code.size());
            pending = next;
        }
    }

    u32 emitConditionalJump(const Operand& condition, bool whenZero)
    {
        if (producedLast(condition)) {
            const Instruction last = m_code.last();
            if (last.op == kEqualZeroI32) {
                removeLast();
                return emit(whenZero ? kJumpIfNotZero : kJumpIfZero, kNoInstruction, 0, last.a);
            }
            if (isComparison(last.op)) {
                removeLast();
                return emit(comparisonJump(whenZero ? invertedComparison(last.op) : last.op), kNoInstruction, last.b, last.a);
            }
        }
        return emit(whenZero ? kJumpIfZero : kJumpIfNotZero, kNoInstruction, 0, condition.slot);
    }

    bool emitReturn()
    {
        if (height() < m_resultCount)
            return false;
        if (m_resultCount == 0) {
            emit(kReturnVoid);
            return true;
        }
        const Width width = widthOf(m_context.signature.results[0]);
        if (m_resultCount == 1 && width != Width::Quad) {
            emit(width == Width::Word ? kReturnWord : kReturnDouble, m_stack.last().slot);
            return true;
        }
        materializeFrom(height() - m_resultCount);
        emit(kReturnMultiple, slotAt(height() - m_resultCount));
        return true;
    }

    void linkBranch(Control& control, u32 instruction)
    {
        if (control.opcode == 0x03) {
            m_code[instruction].a = control.start;
            return;
        }
        m_code[instruction].a = control.pendingBranches;
        control.pendingBranches = instruction;
    }

    bool emitBranch(u32 depth, bool singleInstruction)
    {
        if (depth >= m_controls.size())
            return false;
        if (depth == m_controls.size() - 1)
            return emitReturn();
        Control& control = m_controls[m_controls.size() - 1 - depth];
        const u16 arity = control.opcode == 0x03 ? control.paramCount : control.resultCount;
        if (height() < control.height + arity)
            return false;
        const u32 source = height() - arity;
        if (arity == 0 || source == control.height) {
            linkBranch(control, emit(kJump));
        } else if (arity == 1 && !singleInstruction) {
            emitMove(slotAt(control.height), slotAt(source), m_stack.last().width);
            linkBranch(control, emit(kJump));
        } else {
            linkBranch(control, emit(kBranch, 0, slotAt(control.height) | slotAt(source) << 16, arity));
        }
        return true;
    }

    bool emitConditionalBranch(u32 depth)
    {
        if (depth >= m_controls.size() || !available(1))
            return false;
        const Operand condition = popOperand();
        materializeFrom(0);
        Control& control = m_controls[m_controls.size() - 1 - depth];
        const u16 arity = control.opcode == 0x03 ? control.paramCount : control.resultCount;
        if (depth != m_controls.size() - 1 && height() >= control.height + arity && (arity == 0 || height() == control.height + arity)) {
            linkBranch(control, emitConditionalJump(condition, false));
            return true;
        }
        const u32 skip = emitConditionalJump(condition, true);
        if (!emitBranch(depth, false))
            return false;
        resolve(skip);
        placeLabel();
        return true;
    }

    bool beginBlock(u8 op)
    {
        Control control { op, m_reachable, 0, 0, 0, 0, 0, kNoInstruction, kNoInstruction };
        if (!m_reader.readVarS64(control.blockType) || !m_module.blockArity(control.blockType, control.paramCount, control.resultCount))
            return false;
        control.height = height();
        if (m_reachable) {
            if (!available(control.paramCount + (op == 0x04 ? 1u : 0u)))
                return false;
            if (op == 0x04) {
                const Operand condition = popOperand();
                materializeFrom(0);
                control.pendingElse = emitConditionalJump(condition, true);
            } else {
                materializeFrom(0);
            }
            if (op == 0x03) {
                control.start = static_cast<u32>(m_code.size());
                placeLabel();
            }
            control.height = height() - control.paramCount;
        }
        m_controls.push(control);
        return true;
    }

    bool finishBlockBody(const Control& control)
    {
        if (!m_reachable)
            return true;
        if (height() != control.height + control.resultCount)
            return false;
        materializeFrom(0);
        return true;
    }

    bool beginElse()
    {
        Control& control = m_controls.last();
        if (control.opcode != 0x04 || !finishBlockBody(control))
            return false;
        control.opcode = 0x05;
        if (m_reachable)
            linkBranch(control, emit(kJump));
        m_stack.resize(control.height);
        if (control.entryReachable) {
            resolve(control.pendingElse);
            control.pendingElse = kNoInstruction;
            placeLabel();
            pushBlockValues(control, true);
        }
        m_reachable = control.entryReachable;
        return true;
    }

    bool endBlock()
    {
        const Control control = m_controls.last();
        if (m_controls.size() == 1) {
            if (m_reachable && (height() != m_resultCount || !emitReturn()))
                return false;
            if (!m_reachable)
                emit(kUnreachable);
            m_controls.pop();
            return true;
        }
        if (!finishBlockBody(control))
            return false;
        m_stack.resize(control.height);
        m_reachable = control.entryReachable;
        if (control.entryReachable) {
            resolve(control.pendingElse);
            resolve(control.pendingBranches);
            placeLabel();
            pushBlockValues(control, false);
        }
        m_controls.pop();
        return true;
    }

    bool emitBranchTable()
    {
        u32 count = 0;
        if (!available(1) || !m_reader.readVarU32(count) || count > kMaxBranchTableSize)
            return false;
        const Operand selector = popOperand();
        materializeFrom(0);
        emit(kBranchTable, count, 0, selector.slot);
        for (u32 index = 0; index <= count; ++index) {
            u32 depth = 0;
            if (!m_reader.readVarU32(depth) || !emitBranch(depth, true))
                return false;
        }
        m_reachable = false;
        return true;
    }

    bool emitCall(u8 op)
    {
        u32 index = 0;
        u32 table = 0;
        const FuncType* signature = nullptr;
        if (!m_reader.readVarU32(index))
            return false;
        if (op == kCall) {
            signature = m_module.funcSignature(index);
        } else {
            if (!m_reader.readVarU32(table) || table >= m_context.tables || index >= m_module.types().size())
                return false;
            signature = &m_module.types()[index];
        }
        if (!signature)
            return false;
        const usize operands = signature->params.size() + (op == kCall ? 0 : 1);
        if (operands > kMaximumSlot || !available(static_cast<u32>(operands)))
            return false;
        const u32 position = height() - static_cast<u32>(operands);
        materializeFrom(position);
        emit(op, index, table, slotAt(position));
        m_stack.resize(position);
        for (usize result = 0; result < signature->results.size(); ++result)
            pushValue(widthOf(signature->results[result]));
        return true;
    }

    bool emitLocalSet(u32 index, bool keepsValue)
    {
        if (index >= m_locals || !available(1))
            return false;
        const Operand value = popOperand();
        if (!value.isLocal || value.slot != index) {
            for (u32 position = 0; position < height(); ++position) {
                if (m_stack[position].isLocal && m_stack[position].slot == index)
                    materialize(position);
            }
            if (producedLast(value)) {
                m_code.last().c = static_cast<u16>(index);
                m_producer = kNoInstruction;
            } else {
                emitMove(index, value.slot, widthOf(localType(index)));
            }
        }
        if (keepsValue)
            pushLocal(index);
        return true;
    }

    bool emitSelect()
    {
        if (!available(3))
            return false;
        const Operand condition = popOperand();
        const Operand alternative = popOperand();
        const Operand value = popOperand();
        const Width width = value.width > alternative.width ? value.width : alternative.width;
        emitResult(static_cast<u16>(kSelectWord + static_cast<u16>(width)), width, condition.slot, value.slot | alternative.slot << 16);
        return true;
    }

    bool emitPlain(u8 op, const StackEffect& effect)
    {
        if (!available(effect.pops))
            return false;
        if (op >= 0x28 && op <= 0x3E) {
            u32 alignment = 0;
            u32 offset = 0;
            if (!m_reader.readVarU32(alignment) || !m_reader.readVarU32(offset))
                return false;
            if (effect.pushes) {
                emitResult(op, plainResultWidth(op), popOperand().slot, offset);
            } else {
                const Operand value = popOperand();
                emit(op, popOperand().slot, offset, value.slot);
            }
            return true;
        }
        if (effect.pops == 1) {
            const Operand operand = popOperand();
            if (op == kEqualZeroI32 && producedLast(operand) && isComparison(m_code.last().op)) {
                m_code.last().op = invertedComparison(m_code.last().op);
                pushValue(Width::Word);
                return true;
            }
            emitResult(op, plainResultWidth(op), operand.slot);
            return true;
        }
        const Operand right = popOperand();
        const Operand left = popOperand();
        if (hasImmediateForm(op) && producedLast(right) && m_code.last().op == kConstantWord) {
            const u32 immediate = m_code.last().a;
            removeLast();
            emitResult(static_cast<u16>(kFirstImmediateForm + (op - kFirstComparisonI32)), Width::Word, left.slot, immediate);
            return true;
        }
        emitResult(op, plainResultWidth(op), left.slot, right.slot);
        return true;
    }

    bool emitStackOperation(u16 op, const StackEffect& effect, Width width, u32 a, u32 b)
    {
        if (!available(effect.pops))
            return false;
        materializeFrom(height() - effect.pops);
        emit(op, a, b, slotAt(height()));
        m_stack.resize(height() - effect.pops);
        for (u32 index = 0; index < effect.pushes; ++index)
            pushValue(width);
        return true;
    }

    bool translateMisc()
    {
        u32 sub = 0;
        StackEffect effect {};
        if (!m_reader.readVarU32(sub) || !miscEffect(sub, effect))
            return false;
        if (sub <= 7) {
            if (!available(1))
                return false;
            emitResult(static_cast<u16>(kSaturatingTruncation + sub), sub <= 3 ? Width::Word : Width::Double, popOperand().slot);
            return true;
        }
        u32 a = 0;
        u32 b = 0;
        if (!m_reader.readVarU32(a))
            return false;
        if ((sub == 8 || sub == 10 || sub == 12 || sub == 14) && !m_reader.readVarU32(b))
            return false;
        bool valid = b <= 0xFFFF;
        if (sub == 8)
            valid = valid && a < m_module.datas().size() && b < m_context.memories;
        else if (sub == 10)
            valid = valid && a < m_context.memories && b < m_context.memories;
        else if (sub == 11)
            valid = a < m_context.memories;
        else if (sub == 14)
            valid = valid && a < m_context.tables && b < m_context.tables;
        else if (sub >= 15)
            valid = a < m_context.tables;
        return valid && emitStackOperation(kMiscOperation, effect, Width::Word, a, b | sub << 16);
    }

    bool translateInstruction(u8 op)
    {
        switch (op) {
        case 0x02:
        case 0x03:
        case 0x04:
            return beginBlock(op);
        case 0x05:
            return beginElse();
        case 0x0B:
            return endBlock();
        default:
            break;
        }
        if (!m_reachable)
            return skipInstructionOperands(m_reader, op);

        u32 index = 0;
        switch (op) {
        case 0x00:
            emit(kUnreachable);
            m_reachable = false;
            return true;
        case 0x01:
            return true;
        case 0x0C:
            if (!m_reader.readVarU32(index))
                return false;
            materializeFrom(0);
            m_reachable = false;
            return emitBranch(index, false);
        case 0x0D:
            return m_reader.readVarU32(index) && emitConditionalBranch(index);
        case 0x0E:
            return emitBranchTable();
        case 0x0F:
            m_reachable = false;
            return emitReturn();
        case 0x10:
        case 0x11:
            return emitCall(op);
        case 0x1A:
            if (!available(1))
                return false;
            m_stack.pop();
            return true;
        case 0x1B:
            return emitSelect();
        case 0x1C:
            return skipInstructionOperands(m_reader, op) && emitSelect();
        case 0x20:
            if (!m_reader.readVarU32(index) || index >= m_locals)
                return false;
            pushLocal(index);
            return true;
        case 0x21:
        case 0x22:
            return m_reader.readVarU32(index) && emitLocalSet(index, op == 0x22);
        case 0x23:
        case 0x24: {
            if (!m_reader.readVarU32(index) || index >= m_context.globals.size())
                return false;
            const Width width = widthOf(m_context.globals[index]->type().type);
            if (op == 0x23) {
                emitResult(width == Width::Word ? kGlobalGetWord : kGlobalGet, width, index);
                return true;
            }
            if (!available(1))
                return false;
            emit(width == Width::Word ? kGlobalSetWord : kGlobalSet, index, 0, popOperand().slot);
            return true;
        }
        case 0x25:
            return m_reader.readVarU32(index) && emitStackOperation(kTableGet, { 1, 1 }, Width::Double, index, 0);
        case 0x26:
            return m_reader.readVarU32(index) && emitStackOperation(kTableSet, { 2, 0 }, Width::Double, index, 0);
        case 0x3F:
            if (!m_reader.readVarU32(index) || index >= m_context.memories)
                return false;
            emitResult(kMemorySize, Width::Word, index);
            return true;
        case 0x40:
            if (!m_reader.readVarU32(index) || index >= m_context.memories || !available(1))
                return false;
            emitResult(kMemoryGrow, Width::Word, index, popOperand().slot);
            return true;
        case 0x41: {
            i32 value = 0;
            if (!m_reader.readVarS32(value))
                return false;
            emitResult(kConstantWord, Width::Word, static_cast<u32>(value));
            return true;
        }
        case 0x42: {
            i64 value = 0;
            if (!m_reader.readVarS64(value))
                return false;
            emitConstantDouble(static_cast<u64>(value));
            return true;
        }
        case 0x43:
            if (!m_reader.readBytes(&index, sizeof(index)))
                return false;
            emitResult(kConstantWord, Width::Word, index);
            return true;
        case 0x44: {
            u64 bits = 0;
            if (!m_reader.readBytes(&bits, sizeof(bits)))
                return false;
            emitConstantDouble(bits);
            return true;
        }
        case 0xD0:
            if (!skipInstructionOperands(m_reader, op))
                return false;
            emitConstantDouble(kNullRef);
            return true;
        case 0xD2:
            if (!m_reader.readVarU32(index))
                return false;
            emitConstantDouble(index);
            return true;
        case 0xFC:
            return translateMisc();
        case 0xFD: {
            if (!m_reader.readVarU32(index))
                return false;
            const u32 position = static_cast<u32>(m_reader.position());
            return skipSimdOperands(m_reader, index) && emitStackOperation(kSimdOperation, simdEffect(index), simdResultWidth(index), index, position);
        }
        default:
            break;
        }

        StackEffect effect {};
        return plainEffect(op, effect) && emitPlain(op, effect);
    }

    void emitConstantDouble(u64 bits)
    {
        emitResult(kConstantDouble, Width::Double, static_cast<u32>(bits), static_cast<u32>(bits >> 32));
    }

    const TranslationContext& m_context;
    const Module& m_module;
    BinaryReader m_reader;
    u32 m_locals;
    u32 m_resultCount;
    CompiledFunction& m_output;
    Vector<Instruction, Pool::Script>& m_code;
    Vector<Control, Pool::Script> m_controls;
    Vector<Operand, Pool::Script> m_stack;
    u32 m_maximumHeight { 0 };
    u32 m_barrier { 0 };
    u32 m_producer { kNoInstruction };
    bool m_reachable { true };
};

MH_ALWAYS_INLINE bool accessMemory(u8* base, usize size, u32 address, u32 offset, u32 bytes, u8*& pointer, Error& error)
{
    const u64 effective = static_cast<u64>(address) + offset;
    if (MH_UNLIKELY(effective + bytes > size)) {
        error.set(ErrorKind::Runtime, "Out of bounds memory access");
        return false;
    }
    pointer = base + static_cast<usize>(effective);
    return true;
}

}

Instance::~Instance()
{
    if (m_valueStack)
        munmap(m_valueStack, kValueStackSize * sizeof(Value));
}

bool Instance::invoke(void* activation, u32 funcIndex, const Value* args, u32 argCount, Value* results, u32 resultCount, Error& error)
{
    const FuncType* sig = m_module->funcSignature(funcIndex);
    if (!sig || sig->params.size() != argCount || sig->results.size() != resultCount) {
        error.set(ErrorKind::Runtime, "WebAssembly function signature mismatch");
        return false;
    }
    void* previousActivation = m_activation;
    m_activation = activation;
    const bool succeeded = enterFunction(funcIndex, args, argCount, results, resultCount, 0, error);
    m_activation = previousActivation;
    return succeeded;
}

bool Instance::enterFunction(u32 funcIndex, const Value* args, u32 argCount, Value* results, u32 resultCount, u32 depth, Error& error)
{
    if (!m_valueStack) {
        m_valueStack = static_cast<Value*>(mapRegion(kValueStackSize * sizeof(Value), kValueStackSize * sizeof(Value)));
        if (!m_valueStack) {
            error.set(ErrorKind::Runtime, "Failed to allocate the WebAssembly value stack");
            return false;
        }
        m_valueStackTop = m_valueStack;
    }
    Value* frame = m_valueStackTop;
    const u32 frameSize = argCount > resultCount ? argCount : resultCount;
    if (frameSize > static_cast<usize>(m_valueStack + kValueStackSize - frame)) {
        error.set(ErrorKind::Runtime, "Maximum WebAssembly call stack depth exceeded");
        return false;
    }
    for (u32 i = 0; i < argCount; ++i)
        frame[i] = args[i];
    ++m_activeEntries;
    const bool succeeded = callFunctionIndex(funcIndex, frame, depth, error);
    --m_activeEntries;
    m_valueStackTop = frame;
    if (!succeeded)
        return false;
    for (u32 i = 0; i < resultCount; ++i)
        results[i] = frame[i];
    return true;
}

bool Instance::callFunctionIndex(u32 funcIndex, Value* frame, u32 depth, Error& error)
{
    if (depth >= kMaxCallDepth) {
        error.set(ErrorKind::Runtime, "Maximum WebAssembly call stack depth exceeded");
        return false;
    }
    if (funcIndex < m_module->importedFuncCount()) {
        if (!m_host.call) {
            error.set(ErrorKind::Runtime, "Missing host import callback");
            return false;
        }
        const FuncType* sig = m_module->funcSignature(funcIndex);
        if (!sig) {
            error.set(ErrorKind::Runtime, "Invalid imported function index");
            return false;
        }
        m_valueStackTop = frame + (sig->params.size() > sig->results.size() ? sig->params.size() : sig->results.size());
        return m_host.call(m_host.context, m_activation, funcIndex, *sig, frame, frame, error);
    }
    u32 localIdx = funcIndex - m_module->importedFuncCount();
    if (localIdx >= m_module->codes().size()) {
        error.set(ErrorKind::Runtime, "WebAssembly function index out of bounds");
        return false;
    }
    return executeFunction(localIdx, frame, depth + 1, error);
}

const CompiledFunction* Instance::compiledFunction(u32 localFuncIndex, Error& error)
{
    if (m_compiledFunctions.isEmpty())
        m_compiledFunctions.resize(m_module->codes().size());
    CompiledFunction& function = m_compiledFunctions[localFuncIndex];
    if (!function.code.isEmpty())
        return &function;
    const FuncType& sig = m_module->types()[m_module->funcTypes()[localFuncIndex]];
    const CodeBody& body = m_module->codes()[localFuncIndex];
    const TranslationContext context { *m_module, body, sig, m_globals, m_memories.size(), m_tables.size() };
    FunctionTranslator translator(context, function);
    if (!translator.translate()) {
        function.code.clear();
        error.set(ErrorKind::Runtime, "Invalid WebAssembly function body");
        return nullptr;
    }
    return &function;
}

bool Instance::executeFunction(u32 localFuncIndex, Value* frame, u32 depth, Error& error)
{
    const CompiledFunction* function = compiledFunction(localFuncIndex, error);
    if (!function)
        return false;
    const FuncType& sig = m_module->types()[m_module->funcTypes()[localFuncIndex]];
    const CodeBody& body = m_module->codes()[localFuncIndex];
    const u32 paramCount = static_cast<u32>(sig.params.size());
    const u32 extraLocals = static_cast<u32>(body.locals.size());
    const u32 resultCount = static_cast<u32>(sig.results.size());
    if (static_cast<usize>(paramCount) + extraLocals + function->maximumHeight > static_cast<usize>(m_valueStack + kValueStackSize - frame)) {
        error.set(ErrorKind::Runtime, "Maximum WebAssembly call stack depth exceeded");
        return false;
    }
    for (u32 i = 0; i < extraLocals; ++i) {
        if (widthOf(body.locals[i]) == Width::Quad)
            frame[paramCount + i] = Value::zero(ValType::V128);
        else
            frame[paramCount + i].i64_ = body.locals[i] == ValType::FuncRef || body.locals[i] == ValType::ExternRef ? kNullRef : 0;
    }

    u8* memoryBase = nullptr;
    usize memorySize = 0;
    auto refreshMemory = [&] {
        if (m_memories.isEmpty())
            return;
        memoryBase = m_memories[0]->data();
        memorySize = m_memories[0]->byteLength();
    };
    refreshMemory();

    const Instruction* const code = function->code.data();
    const Instruction* next = code;
    u32 branchesUntilCheck = kBackwardBranchesPerCheck;
    for (;;) {
        const Instruction& instruction = *next++;
        switch (instruction.op) {
        case kUnreachable:
            error.set(ErrorKind::Runtime, "unreachable executed");
            return false;

        case kJumpIfZero:
            if (frame[instruction.c].i32_ == 0)
                goto jump;
            break;
        case kJumpIfNotZero:
            if (frame[instruction.c].i32_ != 0)
                goto jump;
            break;
        case kFirstComparisonJump:
            if (frame[instruction.c].i32_ == frame[instruction.b].i32_)
                goto jump;
            break;
        case kFirstComparisonJump + 1:
            if (frame[instruction.c].i32_ != frame[instruction.b].i32_)
                goto jump;
            break;
        case kFirstComparisonJump + 2:
            if (static_cast<i32>(frame[instruction.c].i32_) < static_cast<i32>(frame[instruction.b].i32_))
                goto jump;
            break;
        case kFirstComparisonJump + 3:
            if (frame[instruction.c].i32_ < frame[instruction.b].i32_)
                goto jump;
            break;
        case kFirstComparisonJump + 4:
            if (static_cast<i32>(frame[instruction.c].i32_) > static_cast<i32>(frame[instruction.b].i32_))
                goto jump;
            break;
        case kFirstComparisonJump + 5:
            if (frame[instruction.c].i32_ > frame[instruction.b].i32_)
                goto jump;
            break;
        case kFirstComparisonJump + 6:
            if (static_cast<i32>(frame[instruction.c].i32_) <= static_cast<i32>(frame[instruction.b].i32_))
                goto jump;
            break;
        case kFirstComparisonJump + 7:
            if (frame[instruction.c].i32_ <= frame[instruction.b].i32_)
                goto jump;
            break;
        case kFirstComparisonJump + 8:
            if (static_cast<i32>(frame[instruction.c].i32_) >= static_cast<i32>(frame[instruction.b].i32_))
                goto jump;
            break;
        case kFirstComparisonJump + 9:
            if (frame[instruction.c].i32_ >= frame[instruction.b].i32_)
                goto jump;
            break;
        case kFirstImmediateComparisonJump:
            if (frame[instruction.c].i32_ == instruction.b)
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 1:
            if (frame[instruction.c].i32_ != instruction.b)
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 2:
            if (static_cast<i32>(frame[instruction.c].i32_) < static_cast<i32>(instruction.b))
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 3:
            if (frame[instruction.c].i32_ < instruction.b)
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 4:
            if (static_cast<i32>(frame[instruction.c].i32_) > static_cast<i32>(instruction.b))
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 5:
            if (frame[instruction.c].i32_ > instruction.b)
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 6:
            if (static_cast<i32>(frame[instruction.c].i32_) <= static_cast<i32>(instruction.b))
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 7:
            if (frame[instruction.c].i32_ <= instruction.b)
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 8:
            if (static_cast<i32>(frame[instruction.c].i32_) >= static_cast<i32>(instruction.b))
                goto jump;
            break;
        case kFirstImmediateComparisonJump + 9:
            if (frame[instruction.c].i32_ >= instruction.b)
                goto jump;
            break;
        case kBranch: {
            const Value* source = frame + (instruction.b >> 16);
            Value* destination = frame + (instruction.b & 0xFFFF);
            for (u32 i = 0; i < instruction.c; ++i)
                destination[i] = source[i];
            goto jump;
        }
        case kJump:
        jump: {
            const Instruction* target = code + instruction.a;
            if (target < next && MH_UNLIKELY(--branchesUntilCheck == 0)) {
                branchesUntilCheck = kBackwardBranchesPerCheck;
                if (!m_host.shouldContinue(m_activation)) {
                    error.set(ErrorKind::Runtime, "WebAssembly execution was interrupted");
                    return false;
                }
                refreshMemory();
            }
            next = target;
            break;
        }
        case kBranchTable: {
            const u32 index = frame[instruction.c].i32_;
            next += index < instruction.a ? index : instruction.a;
            break;
        }
        case kReturnVoid:
            return true;
        case kReturnWord:
            frame[0].i32_ = frame[instruction.a].i32_;
            return true;
        case kReturnDouble:
            frame[0].i64_ = frame[instruction.a].i64_;
            return true;
        case kReturnMultiple:
            for (u32 i = 0; i < resultCount; ++i)
                frame[i] = frame[instruction.a + i];
            return true;

        case kCall:
            if (!callFunctionIndex(instruction.a, frame + instruction.c, depth, error))
                return false;
            refreshMemory();
            break;
        case kCallIndirect: {
            const FuncType& expected = m_module->types()[instruction.a];
            const u32 params = static_cast<u32>(expected.params.size());
            Value* arguments = frame + instruction.c;
            const FuncRefEntry* entry = m_tables[instruction.b]->getFunc(arguments[params].i32_);
            if (!entry || entry->isNull || !entry->instance) {
                error.set(ErrorKind::Runtime, "indirect call to null or uninitialized table element");
                return false;
            }
            Instance* callee = entry->instance;
            const u32 funcIndex = entry->funcIndex;
            const FuncType* actual = callee->m_module->funcSignature(funcIndex);
            if (!actual || (actual != &expected && !expected.equals(*actual))) {
                error.set(ErrorKind::Runtime, "indirect call signature mismatch");
                return false;
            }
            if (callee == this) {
                if (!callFunctionIndex(funcIndex, arguments, depth, error))
                    return false;
            } else {
                m_valueStackTop = arguments + params;
                void* previousActivation = callee->m_activation;
                callee->m_activation = m_activation;
                const bool succeeded = callee->enterFunction(funcIndex, arguments, params, arguments, static_cast<u32>(expected.results.size()), depth, error);
                callee->m_activation = previousActivation;
                if (!succeeded)
                    return false;
            }
            refreshMemory();
            break;
        }

        case kMoveWord: frame[instruction.c].i32_ = frame[instruction.a].i32_; break;
        case kMoveDouble: frame[instruction.c].i64_ = frame[instruction.a].i64_; break;
        case kMoveQuad: frame[instruction.c] = frame[instruction.a]; break;
        case kSelectWord: frame[instruction.c].i32_ = frame[frame[instruction.a].i32_ ? instruction.b & 0xFFFF : instruction.b >> 16].i32_; break;
        case kSelectDouble: frame[instruction.c].i64_ = frame[frame[instruction.a].i32_ ? instruction.b & 0xFFFF : instruction.b >> 16].i64_; break;
        case kSelectQuad: frame[instruction.c] = frame[frame[instruction.a].i32_ ? instruction.b & 0xFFFF : instruction.b >> 16]; break;
        case kConstantWord: frame[instruction.c].i32_ = instruction.a; break;
        case kConstantDouble: frame[instruction.c].i64_ = instruction.a | static_cast<u64>(instruction.b) << 32; break;
        case kGlobalGetWord: frame[instruction.c].i32_ = m_globals[instruction.a]->get().i32_; break;
        case kGlobalGet: frame[instruction.c] = m_globals[instruction.a]->get(); break;
        case kGlobalSetWord: m_globals[instruction.a]->setWord(frame[instruction.c].i32_); break;
        case kGlobalSet: m_globals[instruction.a]->set(frame[instruction.c]); break;

        case kFirstImmediateForm: frame[instruction.c].i32_ = frame[instruction.a].i32_ == instruction.b ? 1u : 0u; break;
        case kFirstImmediateForm + 1: frame[instruction.c].i32_ = frame[instruction.a].i32_ != instruction.b ? 1u : 0u; break;
        case kFirstImmediateForm + 2: frame[instruction.c].i32_ = static_cast<i32>(frame[instruction.a].i32_) < static_cast<i32>(instruction.b) ? 1u : 0u; break;
        case kFirstImmediateForm + 3: frame[instruction.c].i32_ = frame[instruction.a].i32_ < instruction.b ? 1u : 0u; break;
        case kFirstImmediateForm + 4: frame[instruction.c].i32_ = static_cast<i32>(frame[instruction.a].i32_) > static_cast<i32>(instruction.b) ? 1u : 0u; break;
        case kFirstImmediateForm + 5: frame[instruction.c].i32_ = frame[instruction.a].i32_ > instruction.b ? 1u : 0u; break;
        case kFirstImmediateForm + 6: frame[instruction.c].i32_ = static_cast<i32>(frame[instruction.a].i32_) <= static_cast<i32>(instruction.b) ? 1u : 0u; break;
        case kFirstImmediateForm + 7: frame[instruction.c].i32_ = frame[instruction.a].i32_ <= instruction.b ? 1u : 0u; break;
        case kFirstImmediateForm + 8: frame[instruction.c].i32_ = static_cast<i32>(frame[instruction.a].i32_) >= static_cast<i32>(instruction.b) ? 1u : 0u; break;
        case kFirstImmediateForm + 9: frame[instruction.c].i32_ = frame[instruction.a].i32_ >= instruction.b ? 1u : 0u; break;
        case kFirstImmediateForm + 36: frame[instruction.c].i32_ = frame[instruction.a].i32_ + instruction.b; break;
        case kFirstImmediateForm + 37: frame[instruction.c].i32_ = frame[instruction.a].i32_ - instruction.b; break;
        case kFirstImmediateForm + 38: frame[instruction.c].i32_ = frame[instruction.a].i32_ * instruction.b; break;
        case kFirstImmediateForm + 43: frame[instruction.c].i32_ = frame[instruction.a].i32_ & instruction.b; break;
        case kFirstImmediateForm + 44: frame[instruction.c].i32_ = frame[instruction.a].i32_ | instruction.b; break;
        case kFirstImmediateForm + 45: frame[instruction.c].i32_ = frame[instruction.a].i32_ ^ instruction.b; break;
        case kFirstImmediateForm + 46: frame[instruction.c].i32_ = frame[instruction.a].i32_ << (instruction.b & 31u); break;
        case kFirstImmediateForm + 47: frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(frame[instruction.a].i32_) >> (instruction.b & 31u)); break;
        case kFirstImmediateForm + 48: frame[instruction.c].i32_ = frame[instruction.a].i32_ >> (instruction.b & 31u); break;

        case kTableGet: {
            OperandStack stack(frame + instruction.c);
            const u32 tIdx = instruction.a;
            u32 eIdx = stack.last().i32_; stack.pop();
            if (tIdx >= m_tables.size() || eIdx >= m_tables[tIdx]->size()) {
                error.set(ErrorKind::Runtime, "Out of bounds table.get");
                return false;
            }
            stack.push(Value::makeRef(m_tables[tIdx]->getRaw(eIdx)));
            break;
        }
        case kTableSet: {
            OperandStack stack(frame + instruction.c);
            const u32 tIdx = instruction.a;
            Value refVal = stack.last(); stack.pop();
            u32 eIdx = stack.last().i32_; stack.pop();
            if (tIdx >= m_tables.size() || eIdx >= m_tables[tIdx]->size()) {
                error.set(ErrorKind::Runtime, "Out of bounds table.set");
                return false;
            }
            if (m_tables[tIdx]->type().elemType == ValType::FuncRef) {
                storeFunc(*m_tables[tIdx], eIdx, refVal.ref_);
            } else {
                m_tables[tIdx]->setRaw(eIdx, refVal.ref_);
            }
            break;
        }

        case 0x28: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 4, p, error)) return false; u32 v; memcpy(&v, p, 4); frame[instruction.c].i32_ = v; break; }
        case 0x29: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 8, p, error)) return false; u64 v; memcpy(&v, p, 8); frame[instruction.c].i64_ = v; break; }
        case 0x2A: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 4, p, error)) return false; float v; memcpy(&v, p, 4); frame[instruction.c].f32_ = v; break; }
        case 0x2B: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 8, p, error)) return false; double v; memcpy(&v, p, 8); frame[instruction.c].f64_ = v; break; }
        case 0x2C: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 1, p, error)) return false; frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(static_cast<i8>(*p))); break; }
        case 0x2D: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 1, p, error)) return false; frame[instruction.c].i32_ = static_cast<u32>(*p); break; }
        case 0x2E: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 2, p, error)) return false; i16 v; memcpy(&v, p, 2); frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(v)); break; }
        case 0x2F: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 2, p, error)) return false; u16 v; memcpy(&v, p, 2); frame[instruction.c].i32_ = static_cast<u32>(v); break; }
        case 0x30: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 1, p, error)) return false; frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(static_cast<i8>(*p))); break; }
        case 0x31: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 1, p, error)) return false; frame[instruction.c].i64_ = static_cast<u64>(*p); break; }
        case 0x32: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 2, p, error)) return false; i16 v; memcpy(&v, p, 2); frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(v)); break; }
        case 0x33: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 2, p, error)) return false; u16 v; memcpy(&v, p, 2); frame[instruction.c].i64_ = static_cast<u64>(v); break; }
        case 0x34: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 4, p, error)) return false; i32 v; memcpy(&v, p, 4); frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(v)); break; }
        case 0x35: { const u32 off = instruction.b; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 4, p, error)) return false; u32 v; memcpy(&v, p, 4); frame[instruction.c].i64_ = static_cast<u64>(v); break; }

        case 0x36: { const u32 off = instruction.b; u32 v = frame[instruction.c].i32_; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 4, p, error)) return false; memcpy(p, &v, 4); break; }
        case 0x37: { const u32 off = instruction.b; u64 v = frame[instruction.c].i64_; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 8, p, error)) return false; memcpy(p, &v, 8); break; }
        case 0x38: { const u32 off = instruction.b; float v = frame[instruction.c].f32_; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 4, p, error)) return false; memcpy(p, &v, 4); break; }
        case 0x39: { const u32 off = instruction.b; double v = frame[instruction.c].f64_; u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 8, p, error)) return false; memcpy(p, &v, 8); break; }
        case 0x3A: { const u32 off = instruction.b; u8 v = static_cast<u8>(frame[instruction.c].i32_); u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 1, p, error)) return false; *p = v; break; }
        case 0x3B: { const u32 off = instruction.b; u16 v = static_cast<u16>(frame[instruction.c].i32_); u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 2, p, error)) return false; memcpy(p, &v, 2); break; }
        case 0x3C: { const u32 off = instruction.b; u8 v = static_cast<u8>(frame[instruction.c].i64_); u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 1, p, error)) return false; *p = v; break; }
        case 0x3D: { const u32 off = instruction.b; u16 v = static_cast<u16>(frame[instruction.c].i64_); u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 2, p, error)) return false; memcpy(p, &v, 2); break; }
        case 0x3E: { const u32 off = instruction.b; u32 v = static_cast<u32>(frame[instruction.c].i64_); u32 addr = frame[instruction.a].i32_; u8* p; if (!accessMemory(memoryBase, memorySize, addr, off, 4, p, error)) return false; memcpy(p, &v, 4); break; }

        case kMemorySize:
            frame[instruction.c].i32_ = m_memories[instruction.a]->pages();
            break;
        case kMemoryGrow:
            frame[instruction.c].i32_ = static_cast<u32>(m_memories[instruction.a]->grow(frame[instruction.b].i32_));
            refreshMemory();
            break;

        case 0x45: frame[instruction.c].i32_ = (frame[instruction.a].i32_ == 0) ? 1u : 0u; break;
        case 0x46: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = (frame[instruction.a].i32_ == b) ? 1u : 0u; break; }
        case 0x47: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = (frame[instruction.a].i32_ != b) ? 1u : 0u; break; }
        case 0x48: { i32 b = static_cast<i32>(frame[instruction.b].i32_); frame[instruction.c].i32_ = (static_cast<i32>(frame[instruction.a].i32_) < b) ? 1u : 0u; break; }
        case 0x49: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = (frame[instruction.a].i32_ < b) ? 1u : 0u; break; }
        case 0x4A: { i32 b = static_cast<i32>(frame[instruction.b].i32_); frame[instruction.c].i32_ = (static_cast<i32>(frame[instruction.a].i32_) > b) ? 1u : 0u; break; }
        case 0x4B: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = (frame[instruction.a].i32_ > b) ? 1u : 0u; break; }
        case 0x4C: { i32 b = static_cast<i32>(frame[instruction.b].i32_); frame[instruction.c].i32_ = (static_cast<i32>(frame[instruction.a].i32_) <= b) ? 1u : 0u; break; }
        case 0x4D: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = (frame[instruction.a].i32_ <= b) ? 1u : 0u; break; }
        case 0x4E: { i32 b = static_cast<i32>(frame[instruction.b].i32_); frame[instruction.c].i32_ = (static_cast<i32>(frame[instruction.a].i32_) >= b) ? 1u : 0u; break; }
        case 0x4F: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = (frame[instruction.a].i32_ >= b) ? 1u : 0u; break; }

        case 0x50: frame[instruction.c].i32_ = frame[instruction.a].i64_ == 0 ? 1u : 0u; break;
        case 0x51: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i32_ = frame[instruction.a].i64_ == b ? 1u : 0u; break; }
        case 0x52: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i32_ = frame[instruction.a].i64_ != b ? 1u : 0u; break; }
        case 0x53: { i64 b = static_cast<i64>(frame[instruction.b].i64_); frame[instruction.c].i32_ = static_cast<i64>(frame[instruction.a].i64_) < b ? 1u : 0u; break; }
        case 0x54: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i32_ = frame[instruction.a].i64_ < b ? 1u : 0u; break; }
        case 0x55: { i64 b = static_cast<i64>(frame[instruction.b].i64_); frame[instruction.c].i32_ = static_cast<i64>(frame[instruction.a].i64_) > b ? 1u : 0u; break; }
        case 0x56: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i32_ = frame[instruction.a].i64_ > b ? 1u : 0u; break; }
        case 0x57: { i64 b = static_cast<i64>(frame[instruction.b].i64_); frame[instruction.c].i32_ = static_cast<i64>(frame[instruction.a].i64_) <= b ? 1u : 0u; break; }
        case 0x58: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i32_ = frame[instruction.a].i64_ <= b ? 1u : 0u; break; }
        case 0x59: { i64 b = static_cast<i64>(frame[instruction.b].i64_); frame[instruction.c].i32_ = static_cast<i64>(frame[instruction.a].i64_) >= b ? 1u : 0u; break; }
        case 0x5A: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i32_ = frame[instruction.a].i64_ >= b ? 1u : 0u; break; }

        case 0x5B: { float b = frame[instruction.b].f32_; frame[instruction.c].i32_ = frame[instruction.a].f32_ == b ? 1u : 0u; break; }
        case 0x5C: { float b = frame[instruction.b].f32_; frame[instruction.c].i32_ = frame[instruction.a].f32_ != b ? 1u : 0u; break; }
        case 0x5D: { float b = frame[instruction.b].f32_; frame[instruction.c].i32_ = frame[instruction.a].f32_ < b ? 1u : 0u; break; }
        case 0x5E: { float b = frame[instruction.b].f32_; frame[instruction.c].i32_ = frame[instruction.a].f32_ > b ? 1u : 0u; break; }
        case 0x5F: { float b = frame[instruction.b].f32_; frame[instruction.c].i32_ = frame[instruction.a].f32_ <= b ? 1u : 0u; break; }
        case 0x60: { float b = frame[instruction.b].f32_; frame[instruction.c].i32_ = frame[instruction.a].f32_ >= b ? 1u : 0u; break; }

        case 0x61: { double b = frame[instruction.b].f64_; frame[instruction.c].i32_ = frame[instruction.a].f64_ == b ? 1u : 0u; break; }
        case 0x62: { double b = frame[instruction.b].f64_; frame[instruction.c].i32_ = frame[instruction.a].f64_ != b ? 1u : 0u; break; }
        case 0x63: { double b = frame[instruction.b].f64_; frame[instruction.c].i32_ = frame[instruction.a].f64_ < b ? 1u : 0u; break; }
        case 0x64: { double b = frame[instruction.b].f64_; frame[instruction.c].i32_ = frame[instruction.a].f64_ > b ? 1u : 0u; break; }
        case 0x65: { double b = frame[instruction.b].f64_; frame[instruction.c].i32_ = frame[instruction.a].f64_ <= b ? 1u : 0u; break; }
        case 0x66: { double b = frame[instruction.b].f64_; frame[instruction.c].i32_ = frame[instruction.a].f64_ >= b ? 1u : 0u; break; }

        case 0x67: { u32 v = frame[instruction.a].i32_; frame[instruction.c].i32_ = v ? static_cast<u32>(__builtin_clz(v)) : 32u; break; }
        case 0x68: { u32 v = frame[instruction.a].i32_; frame[instruction.c].i32_ = v ? static_cast<u32>(__builtin_ctz(v)) : 32u; break; }
        case 0x69: { u32 v = frame[instruction.a].i32_; frame[instruction.c].i32_ = static_cast<u32>(__builtin_popcount(v)); break; }
        case 0x6A: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = frame[instruction.a].i32_ + b; break; }
        case 0x6B: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = frame[instruction.a].i32_ - b; break; }
        case 0x6C: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = frame[instruction.a].i32_ * b; break; }
        case 0x6D: {
            i32 b = static_cast<i32>(frame[instruction.b].i32_);
            i32 a = static_cast<i32>(frame[instruction.a].i32_);
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            if (a == (-2147483647 - 1) && b == -1) { error.set(ErrorKind::Runtime, "integer overflow"); return false; }
            frame[instruction.c].i32_ = static_cast<u32>(a / b);
            break;
        }
        case 0x6E: {
            u32 b = frame[instruction.b].i32_;
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            frame[instruction.c].i32_ = frame[instruction.a].i32_ / b;
            break;
        }
        case 0x6F: {
            i32 b = static_cast<i32>(frame[instruction.b].i32_);
            i32 a = static_cast<i32>(frame[instruction.a].i32_);
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            frame[instruction.c].i32_ = (a == (-2147483647 - 1) && b == -1) ? 0u : static_cast<u32>(a % b);
            break;
        }
        case 0x70: {
            u32 b = frame[instruction.b].i32_;
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            frame[instruction.c].i32_ = frame[instruction.a].i32_ % b;
            break;
        }
        case 0x71: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = frame[instruction.a].i32_ & b; break; }
        case 0x72: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = frame[instruction.a].i32_ | b; break; }
        case 0x73: { u32 b = frame[instruction.b].i32_; frame[instruction.c].i32_ = frame[instruction.a].i32_ ^ b; break; }
        case 0x74: { u32 b = frame[instruction.b].i32_ & 31u; frame[instruction.c].i32_ = frame[instruction.a].i32_ << b; break; }
        case 0x75: { u32 b = frame[instruction.b].i32_ & 31u; frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(frame[instruction.a].i32_) >> b); break; }
        case 0x76: { u32 b = frame[instruction.b].i32_ & 31u; frame[instruction.c].i32_ = frame[instruction.a].i32_ >> b; break; }
        case 0x77: { u32 b = frame[instruction.b].i32_ & 31u; u32 a = frame[instruction.a].i32_; frame[instruction.c].i32_ = b ? ((a << b) | (a >> (32u - b))) : a; break; }
        case 0x78: { u32 b = frame[instruction.b].i32_ & 31u; u32 a = frame[instruction.a].i32_; frame[instruction.c].i32_ = b ? ((a >> b) | (a << (32u - b))) : a; break; }

        case 0x79: { u64 v = frame[instruction.a].i64_; frame[instruction.c].i64_ = v ? static_cast<u64>(__builtin_clzll(v)) : 64ull; break; }
        case 0x7A: { u64 v = frame[instruction.a].i64_; frame[instruction.c].i64_ = v ? static_cast<u64>(__builtin_ctzll(v)) : 64ull; break; }
        case 0x7B: { u64 v = frame[instruction.a].i64_; frame[instruction.c].i64_ = static_cast<u64>(__builtin_popcountll(v)); break; }
        case 0x7C: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i64_ = frame[instruction.a].i64_ + b; break; }
        case 0x7D: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i64_ = frame[instruction.a].i64_ - b; break; }
        case 0x7E: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i64_ = frame[instruction.a].i64_ * b; break; }
        case 0x7F: {
            i64 b = static_cast<i64>(frame[instruction.b].i64_);
            i64 a = static_cast<i64>(frame[instruction.a].i64_);
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            if (a == (-9223372036854775807ll - 1ll) && b == -1ll) { error.set(ErrorKind::Runtime, "integer overflow"); return false; }
            frame[instruction.c].i64_ = static_cast<u64>(a / b);
            break;
        }
        case 0x80: {
            u64 b = frame[instruction.b].i64_;
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            frame[instruction.c].i64_ = frame[instruction.a].i64_ / b;
            break;
        }
        case 0x81: {
            i64 b = static_cast<i64>(frame[instruction.b].i64_);
            i64 a = static_cast<i64>(frame[instruction.a].i64_);
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            frame[instruction.c].i64_ = (a == (-9223372036854775807ll - 1ll) && b == -1ll) ? 0ull : static_cast<u64>(a % b);
            break;
        }
        case 0x82: {
            u64 b = frame[instruction.b].i64_;
            if (b == 0) { error.set(ErrorKind::Runtime, "integer divide by zero"); return false; }
            frame[instruction.c].i64_ = frame[instruction.a].i64_ % b;
            break;
        }
        case 0x83: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i64_ = frame[instruction.a].i64_ & b; break; }
        case 0x84: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i64_ = frame[instruction.a].i64_ | b; break; }
        case 0x85: { u64 b = frame[instruction.b].i64_; frame[instruction.c].i64_ = frame[instruction.a].i64_ ^ b; break; }
        case 0x86: { u32 b = static_cast<u32>(frame[instruction.b].i64_ & 63ull); frame[instruction.c].i64_ = frame[instruction.a].i64_ << b; break; }
        case 0x87: { u32 b = static_cast<u32>(frame[instruction.b].i64_ & 63ull); frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(frame[instruction.a].i64_) >> b); break; }
        case 0x88: { u32 b = static_cast<u32>(frame[instruction.b].i64_ & 63ull); frame[instruction.c].i64_ = frame[instruction.a].i64_ >> b; break; }
        case 0x89: { u32 b = static_cast<u32>(frame[instruction.b].i64_ & 63ull); u64 a = frame[instruction.a].i64_; frame[instruction.c].i64_ = b ? ((a << b) | (a >> (64u - b))) : a; break; }
        case 0x8A: { u32 b = static_cast<u32>(frame[instruction.b].i64_ & 63ull); u64 a = frame[instruction.a].i64_; frame[instruction.c].i64_ = b ? ((a >> b) | (a << (64u - b))) : a; break; }

        case 0x8B: frame[instruction.c].f32_ = fabsf(frame[instruction.a].f32_); break;
        case 0x8C: frame[instruction.c].f32_ = -frame[instruction.a].f32_; break;
        case 0x8D: frame[instruction.c].f32_ = ceilf(frame[instruction.a].f32_); break;
        case 0x8E: frame[instruction.c].f32_ = floorf(frame[instruction.a].f32_); break;
        case 0x8F: frame[instruction.c].f32_ = truncf(frame[instruction.a].f32_); break;
        case 0x90: frame[instruction.c].f32_ = wasmNearestF(frame[instruction.a].f32_); break;
        case 0x91: frame[instruction.c].f32_ = sqrtf(frame[instruction.a].f32_); break;
        case 0x92: { float b = frame[instruction.b].f32_; frame[instruction.c].f32_ = frame[instruction.a].f32_ + b; break; }
        case 0x93: { float b = frame[instruction.b].f32_; frame[instruction.c].f32_ = frame[instruction.a].f32_ - b; break; }
        case 0x94: { float b = frame[instruction.b].f32_; frame[instruction.c].f32_ = frame[instruction.a].f32_ * b; break; }
        case 0x95: { float b = frame[instruction.b].f32_; frame[instruction.c].f32_ = frame[instruction.a].f32_ / b; break; }
        case 0x96: { float b = frame[instruction.b].f32_; frame[instruction.c].f32_ = wasmMinF(frame[instruction.a].f32_, b); break; }
        case 0x97: { float b = frame[instruction.b].f32_; frame[instruction.c].f32_ = wasmMaxF(frame[instruction.a].f32_, b); break; }
        case 0x98: { float b = frame[instruction.b].f32_; frame[instruction.c].f32_ = copysignf(frame[instruction.a].f32_, b); break; }

        case 0x99: frame[instruction.c].f64_ = fabs(frame[instruction.a].f64_); break;
        case 0x9A: frame[instruction.c].f64_ = -frame[instruction.a].f64_; break;
        case 0x9B: frame[instruction.c].f64_ = ceil(frame[instruction.a].f64_); break;
        case 0x9C: frame[instruction.c].f64_ = floor(frame[instruction.a].f64_); break;
        case 0x9D: frame[instruction.c].f64_ = trunc(frame[instruction.a].f64_); break;
        case 0x9E: frame[instruction.c].f64_ = wasmNearest(frame[instruction.a].f64_); break;
        case 0x9F: frame[instruction.c].f64_ = sqrt(frame[instruction.a].f64_); break;
        case 0xA0: { double b = frame[instruction.b].f64_; frame[instruction.c].f64_ = frame[instruction.a].f64_ + b; break; }
        case 0xA1: { double b = frame[instruction.b].f64_; frame[instruction.c].f64_ = frame[instruction.a].f64_ - b; break; }
        case 0xA2: { double b = frame[instruction.b].f64_; frame[instruction.c].f64_ = frame[instruction.a].f64_ * b; break; }
        case 0xA3: { double b = frame[instruction.b].f64_; frame[instruction.c].f64_ = frame[instruction.a].f64_ / b; break; }
        case 0xA4: { double b = frame[instruction.b].f64_; frame[instruction.c].f64_ = wasmMinD(frame[instruction.a].f64_, b); break; }
        case 0xA5: { double b = frame[instruction.b].f64_; frame[instruction.c].f64_ = wasmMaxD(frame[instruction.a].f64_, b); break; }
        case 0xA6: { double b = frame[instruction.b].f64_; frame[instruction.c].f64_ = copysign(frame[instruction.a].f64_, b); break; }

        case 0xA7: frame[instruction.c].i32_ = static_cast<u32>(frame[instruction.a].i64_); break;
        case 0xA8: {
            double v = trunc(static_cast<double>(frame[instruction.a].f32_));
            if (isnan(v) || v < -2147483648.0 || v >= 2147483648.0) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(v));
            break;
        }
        case 0xA9: {
            double v = trunc(static_cast<double>(frame[instruction.a].f32_));
            if (isnan(v) || v < 0.0 || v >= 4294967296.0) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i32_ = static_cast<u32>(v);
            break;
        }
        case 0xAA: {
            double v = trunc(frame[instruction.a].f64_);
            if (isnan(v) || v < -2147483648.0 || v >= 2147483648.0) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(v));
            break;
        }
        case 0xAB: {
            double v = trunc(frame[instruction.a].f64_);
            if (isnan(v) || v < 0.0 || v >= 4294967296.0) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i32_ = static_cast<u32>(v);
            break;
        }
        case 0xAC: frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(static_cast<i32>(frame[instruction.a].i32_))); break;
        case 0xAD: frame[instruction.c].i64_ = static_cast<u64>(frame[instruction.a].i32_); break;
        case 0xAE: {
            float v = truncf(frame[instruction.a].f32_);
            if (isnan(v) || v < -9223372036854775808.0f || v >= 9223372036854775808.0f) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(v));
            break;
        }
        case 0xAF: {
            float v = truncf(frame[instruction.a].f32_);
            if (isnan(v) || v < 0.0f || v >= 18446744073709551616.0f) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i64_ = static_cast<u64>(v);
            break;
        }
        case 0xB0: {
            double v = trunc(frame[instruction.a].f64_);
            if (isnan(v) || v < -9223372036854775808.0 || v >= 9223372036854775808.0) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(v));
            break;
        }
        case 0xB1: {
            double v = trunc(frame[instruction.a].f64_);
            if (isnan(v) || v < 0.0 || v >= 18446744073709551616.0) { error.set(ErrorKind::Runtime, "invalid conversion to integer"); return false; }
            frame[instruction.c].i64_ = static_cast<u64>(v);
            break;
        }
        case 0xB2: frame[instruction.c].f32_ = static_cast<float>(static_cast<i32>(frame[instruction.a].i32_)); break;
        case 0xB3: frame[instruction.c].f32_ = static_cast<float>(frame[instruction.a].i32_); break;
        case 0xB4: frame[instruction.c].f32_ = static_cast<float>(static_cast<i64>(frame[instruction.a].i64_)); break;
        case 0xB5: frame[instruction.c].f32_ = static_cast<float>(frame[instruction.a].i64_); break;
        case 0xB6: frame[instruction.c].f32_ = static_cast<float>(frame[instruction.a].f64_); break;
        case 0xB7: frame[instruction.c].f64_ = static_cast<double>(static_cast<i32>(frame[instruction.a].i32_)); break;
        case 0xB8: frame[instruction.c].f64_ = static_cast<double>(frame[instruction.a].i32_); break;
        case 0xB9: frame[instruction.c].f64_ = static_cast<double>(static_cast<i64>(frame[instruction.a].i64_)); break;
        case 0xBA: frame[instruction.c].f64_ = static_cast<double>(frame[instruction.a].i64_); break;
        case 0xBB: frame[instruction.c].f64_ = static_cast<double>(frame[instruction.a].f32_); break;
        case 0xBC: { u32 bits; memcpy(&bits, &frame[instruction.a].f32_, 4); frame[instruction.c].i32_ = bits; break; }
        case 0xBD: { u64 bits; memcpy(&bits, &frame[instruction.a].f64_, 8); frame[instruction.c].i64_ = bits; break; }
        case 0xBE: { float f; memcpy(&f, &frame[instruction.a].i32_, 4); frame[instruction.c].f32_ = f; break; }
        case 0xBF: { double d; memcpy(&d, &frame[instruction.a].i64_, 8); frame[instruction.c].f64_ = d; break; }

        case 0xC0: frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(static_cast<i8>(frame[instruction.a].i32_))); break;
        case 0xC1: frame[instruction.c].i32_ = static_cast<u32>(static_cast<i32>(static_cast<i16>(frame[instruction.a].i32_))); break;
        case 0xC2: frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(static_cast<i8>(frame[instruction.a].i64_))); break;
        case 0xC3: frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(static_cast<i16>(frame[instruction.a].i64_))); break;
        case 0xC4: frame[instruction.c].i64_ = static_cast<u64>(static_cast<i64>(static_cast<i32>(frame[instruction.a].i64_))); break;

        case 0xD1: frame[instruction.c].i32_ = frame[instruction.a].ref_ == kNullRef ? 1u : 0u; break;

        case kSaturatingTruncation: {
            double v = static_cast<double>(frame[instruction.a].f32_);
            i32 out = isnan(v) ? 0 : (v <= -2147483648.0 ? (-2147483647 - 1) : (v >= 2147483647.0 ? 2147483647 : static_cast<i32>(trunc(v))));
            frame[instruction.c].i32_ = static_cast<u32>(out);
            break;
        }
        case kSaturatingTruncation + 1: {
            double v = static_cast<double>(frame[instruction.a].f32_);
            u32 out = (isnan(v) || v <= 0.0) ? 0u : (v >= 4294967295.0 ? 0xFFFFFFFFu : static_cast<u32>(trunc(v)));
            frame[instruction.c].i32_ = out;
            break;
        }
        case kSaturatingTruncation + 2: {
            double v = frame[instruction.a].f64_;
            i32 out = isnan(v) ? 0 : (v <= -2147483648.0 ? (-2147483647 - 1) : (v >= 2147483647.0 ? 2147483647 : static_cast<i32>(trunc(v))));
            frame[instruction.c].i32_ = static_cast<u32>(out);
            break;
        }
        case kSaturatingTruncation + 3: {
            double v = frame[instruction.a].f64_;
            u32 out = (isnan(v) || v <= 0.0) ? 0u : (v >= 4294967295.0 ? 0xFFFFFFFFu : static_cast<u32>(trunc(v)));
            frame[instruction.c].i32_ = out;
            break;
        }
        case kSaturatingTruncation + 4: {
            float v = frame[instruction.a].f32_;
            i64 out = isnan(v) ? 0ll : (v <= -9223372036854775808.0f ? (-9223372036854775807ll - 1ll) : (v >= 9223372036854775808.0f ? 9223372036854775807ll : static_cast<i64>(truncf(v))));
            frame[instruction.c].i64_ = static_cast<u64>(out);
            break;
        }
        case kSaturatingTruncation + 5: {
            float v = frame[instruction.a].f32_;
            u64 out = (isnan(v) || v <= 0.0f) ? 0ull : (v >= 18446744073709551616.0f ? ~0ull : static_cast<u64>(truncf(v)));
            frame[instruction.c].i64_ = out;
            break;
        }
        case kSaturatingTruncation + 6: {
            double v = frame[instruction.a].f64_;
            i64 out = isnan(v) ? 0ll : (v <= -9223372036854775808.0 ? (-9223372036854775807ll - 1ll) : (v >= 9223372036854775808.0 ? 9223372036854775807ll : static_cast<i64>(trunc(v))));
            frame[instruction.c].i64_ = static_cast<u64>(out);
            break;
        }
        case kSaturatingTruncation + 7: {
            double v = frame[instruction.a].f64_;
            u64 out = (isnan(v) || v <= 0.0) ? 0ull : (v >= 18446744073709551616.0 ? ~0ull : static_cast<u64>(trunc(v)));
            frame[instruction.c].i64_ = out;
            break;
        }

        case kMiscOperation: {
            OperandStack stack(frame + instruction.c);
            switch (instruction.b >> 16) {
            case 8: {
                const u32 dataIdx = instruction.a, memIdx = instruction.b & 0xFFFF;
                u32 len = stack.last().i32_; stack.pop();
                u32 srcOff = stack.last().i32_; stack.pop();
                u32 dstOff = stack.last().i32_; stack.pop();
                const DataSegment& seg = m_module->datas()[dataIdx];
                u32 avail = m_droppedData[dataIdx] ? 0u : seg.dataLength;
                if (static_cast<u64>(srcOff) + len > avail || static_cast<u64>(dstOff) + len > m_memories[memIdx]->byteLength()) {
                    error.set(ErrorKind::Runtime, "Out of bounds memory.init");
                    return false;
                }
                if (len > 0)
                    memcpy(m_memories[memIdx]->data() + dstOff, m_module->bytes().data() + seg.dataOffset + srcOff, len);
                break;
            }
            case 9: {
                const u32 dataIdx = instruction.a;
                if (dataIdx < m_droppedData.size())
                    m_droppedData[dataIdx] = true;
                break;
            }
            case 10: {
                const u32 dstMem = instruction.a, srcMem = instruction.b & 0xFFFF;
                u32 len = stack.last().i32_; stack.pop();
                u32 srcOff = stack.last().i32_; stack.pop();
                u32 dstOff = stack.last().i32_; stack.pop();
                if (static_cast<u64>(srcOff) + len > m_memories[srcMem]->byteLength()
                    || static_cast<u64>(dstOff) + len > m_memories[dstMem]->byteLength()) {
                    error.set(ErrorKind::Runtime, "Out of bounds memory.copy");
                    return false;
                }
                if (len > 0)
                    memmove(m_memories[dstMem]->data() + dstOff, m_memories[srcMem]->data() + srcOff, len);
                break;
            }
            case 11: {
                const u32 memIdx = instruction.a;
                u32 len = stack.last().i32_; stack.pop();
                u8 val = static_cast<u8>(stack.last().i32_); stack.pop();
                u32 dstOff = stack.last().i32_; stack.pop();
                if (static_cast<u64>(dstOff) + len > m_memories[memIdx]->byteLength()) {
                    error.set(ErrorKind::Runtime, "Out of bounds memory.fill");
                    return false;
                }
                if (len > 0)
                    memset(m_memories[memIdx]->data() + dstOff, val, len);
                break;
            }
            case 13: {
                const u32 elemIdx = instruction.a;
                if (elemIdx < m_droppedElem.size())
                    m_droppedElem[elemIdx] = true;
                break;
            }
            case 14: {
                const u32 dstT = instruction.a, srcT = instruction.b & 0xFFFF;
                u32 len = stack.last().i32_; stack.pop();
                u32 sOff = stack.last().i32_; stack.pop();
                u32 dOff = stack.last().i32_; stack.pop();
                if (static_cast<u64>(sOff) + len > m_tables[srcT]->size()
                    || static_cast<u64>(dOff) + len > m_tables[dstT]->size()) {
                    error.set(ErrorKind::Runtime, "Out of bounds table.copy");
                    return false;
                }
                if (dOff <= sOff) {
                    for (u32 k = 0; k < len; ++k)
                        copyTableEntry(*m_tables[dstT], dOff + k, *m_tables[srcT], sOff + k);
                } else {
                    for (u32 k = len; k > 0; --k)
                        copyTableEntry(*m_tables[dstT], dOff + k - 1, *m_tables[srcT], sOff + k - 1);
                }
                break;
            }
            case 15: {
                const u32 tIdx = instruction.a;
                u32 delta = stack.last().i32_; stack.pop();
                u64 fillVal = stack.last().ref_;
                Table& table = *m_tables[tIdx];
                const i32 previousSize = table.grow(delta, fillVal);
                if (previousSize >= 0 && table.type().elemType == ValType::FuncRef) {
                    for (u32 k = static_cast<u32>(previousSize); k < table.size(); ++k)
                        storeFunc(table, k, fillVal);
                }
                stack.last() = Value::makeI32(static_cast<u32>(previousSize));
                break;
            }
            case 16: {
                const u32 tIdx = instruction.a;
                stack.push(Value::makeI32(m_tables[tIdx]->size()));
                break;
            }
            case 17: {
                const u32 tIdx = instruction.a;
                u32 len = stack.last().i32_; stack.pop();
                u64 val = stack.last().ref_; stack.pop();
                u32 off = stack.last().i32_; stack.pop();
                if (static_cast<u64>(off) + len > m_tables[tIdx]->size()) {
                    error.set(ErrorKind::Runtime, "Out of bounds table.fill");
                    return false;
                }
                Table& table = *m_tables[tIdx];
                for (u32 k = 0; k < len; ++k) {
                    if (table.type().elemType == ValType::FuncRef)
                        storeFunc(table, off + k, val);
                    else
                        table.setRaw(off + k, val);
                }
                break;
            }
            default:
                error.set(ErrorKind::Runtime, "Unsupported 0xFC WebAssembly instruction");
                return false;
            }
            break;
        }

        case kSimdOperation: {
            BinaryReader reader(m_module->bytes().data() + body.codeOffset, body.codeLength);
            reader.setPosition(instruction.b);
            OperandStack stack(frame + instruction.c);
            if (!executeSimd(reader, instruction.a, stack, m_memories.isEmpty() ? nullptr : m_memories[0].get(), error))
                return false;
            break;
        }

        default:
            error.set(ErrorKind::Runtime, "Unsupported WebAssembly opcode");
            return false;
        }
    }
}

}
