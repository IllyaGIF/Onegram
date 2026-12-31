#include "webgl/shader_compiler.h"

#include "base/utility.h"

namespace mh::webgl {

namespace {

constexpr u32 kColumns = 4;

struct Slot {
    u32 columns;
    u32 rows;
};

bool sameStructure(const Structure& first, const Structure& second, bool comparePrecision);

bool sameType(const Type& first, const Type& second, bool comparePrecision)
{
    if (first.basic != second.basic || first.columns != second.columns || first.rows != second.rows || first.elements != second.elements)
        return false;
    if (comparePrecision && first.precision != second.precision)
        return false;
    if (!first.structure || !second.structure)
        return first.structure == second.structure;
    return sameStructure(*first.structure, *second.structure, comparePrecision);
}

bool sameStructure(const Structure& first, const Structure& second, bool comparePrecision)
{
    if (first.count != second.count || first.name != second.name)
        return false;
    for (u32 index = 0; index < first.count; ++index) {
        if (first.fields[index].name != second.fields[index].name || !sameType(first.fields[index].type, second.fields[index].type, comparePrecision))
            return false;
    }
    return true;
}

Slot slotOf(const Type& type)
{
    const u32 elements = max(type.elements, 1u);
    if (type.isMatrix())
        return { type.columns == 2 && type.rows == 2 ? kColumns : type.rows, elements * type.columns };
    return { type.rows, elements };
}

class Packing {
public:
    explicit Packing(u32 rows)
        : m_limit(rows)
    {
    }

    void add(const Type& type)
    {
        if (type.structure) {
            for (u32 element = 0; element < max(type.elements, 1u) && !m_overflow; ++element) {
                for (u32 index = 0; index < type.structure->count; ++index)
                    add(type.structure->fields[index].type);
            }
            return;
        }
        if (type.isSampler())
            return;
        const Slot slot = slotOf(type);
        if (slot.rows > m_limit) {
            m_overflow = true;
            return;
        }
        m_slots[slot.columns - 1].push(slot.rows);
        m_components += slot.columns * slot.rows;
        m_overflow |= m_components > m_limit * kColumns;
    }

    bool fits()
    {
        if (m_overflow)
            return false;
        for (auto& rows : m_slots) {
            for (usize index = 1; index < rows.size(); ++index) {
                const u32 moved = rows[index];
                usize position = index;
                for (; position && rows[position - 1] < moved; --position)
                    rows[position] = rows[position - 1];
                rows[position] = moved;
            }
        }
        m_used.resize(m_limit);
        for (u8& row : m_used)
            row = 0;
        u32 top = 0;
        for (const u32 rows : m_slots[3]) {
            if (!place(top, rows, 0xf))
                return false;
            top += rows;
        }
        for (const u32 rows : m_slots[2]) {
            if (!place(top, rows, 0x7))
                return false;
            top += rows;
        }
        for (const u32 rows : m_slots[1]) {
            if (!placeAnywhere(rows, 0x3, false) && !placeAnywhere(rows, 0xc, true))
                return false;
        }
        for (const u32 rows : m_slots[0]) {
            if (!placeInTightestColumn(rows))
                return false;
        }
        return true;
    }

private:
    bool isFree(u32 first, u32 rows, u8 mask) const
    {
        if (first + rows > m_limit)
            return false;
        for (u32 row = first; row < first + rows; ++row) {
            if (m_used[row] & mask)
                return false;
        }
        return true;
    }

    bool place(u32 first, u32 rows, u8 mask)
    {
        if (!isFree(first, rows, mask))
            return false;
        for (u32 row = first; row < first + rows; ++row)
            m_used[row] |= mask;
        return true;
    }

    bool placeAnywhere(u32 rows, u8 mask, bool fromEnd)
    {
        for (u32 offset = 0; offset + rows <= m_limit; ++offset) {
            if (place(fromEnd ? m_limit - rows - offset : offset, rows, mask))
                return true;
        }
        return false;
    }

    bool placeInTightestColumn(u32 rows)
    {
        u32 bestRow = 0, bestSpace = ~0u;
        u8 bestMask = 0;
        for (u32 column = 0; column < kColumns; ++column) {
            const u8 mask = static_cast<u8>(1u << column);
            for (u32 row = 0; row < m_limit;) {
                u32 end = row;
                while (end < m_limit && !(m_used[end] & mask))
                    ++end;
                if (end - row >= rows && end - row < bestSpace) {
                    bestSpace = end - row;
                    bestRow = row;
                    bestMask = mask;
                }
                row = end + 1;
            }
        }
        return bestMask && place(bestRow, rows, bestMask);
    }

    Vector<u32, Pool::Script> m_slots[kColumns];
    Vector<u8, Pool::Script> m_used;
    u32 m_limit;
    u32 m_components { 0 };
    bool m_overflow { false };
};

const ShaderVariable* findVariable(const Vector<ShaderVariable, Pool::Script>& variables, StringView name)
{
    for (const ShaderVariable& variable : variables) {
        if (variable.name == name)
            return &variable;
    }
    return nullptr;
}

class Linker {
public:
    Linker(const CompiledShader& vertex, const CompiledShader& fragment, const ShaderLimits& limits, Vector<AttributeBinding, Pool::Script>& locations, Vector<char, Pool::Script>& log)
        : m_vertex(vertex)
        , m_fragment(fragment)
        , m_limits(limits)
        , m_locations(locations)
        , m_log(log)
    {
    }

    bool run(Span<const AttributeBinding> bindings)
    {
        if (m_vertex.version != m_fragment.version)
            return fail("shader versions differ", {});
        return checkVaryings() && checkUniforms() && checkBlocks() && checkOutputs() && checkAttributes(bindings);
    }

private:
    bool fail(const char* message, StringView name)
    {
        const StringView text = StringView::fromCString(message);
        m_log.append(text.data(), text.length());
        if (!name.isEmpty()) {
            m_log.append(": ", 2);
            m_log.append(name.data(), name.length());
        }
        m_log.push('\n');
        return false;
    }

    bool checkVaryings()
    {
        const bool old = m_vertex.version == 100;
        Packing packing(static_cast<u32>(old ? m_limits.varyingVectors : min(m_limits.fragmentInputVectors, m_limits.vertexOutputVectors)));
        for (const ShaderVariable& input : m_fragment.varyings) {
            const ShaderVariable* const output = findVariable(m_vertex.varyings, input.name);
            if (!output) {
                if (input.used)
                    return fail("varying is not declared in the vertex shader", input.name);
                continue;
            }
            if (!sameType(output->type, input.type, false))
                return fail("varying has different types", input.name);
            if (old && output->invariant != input.invariant)
                return fail("varying has different invariance", input.name);
            if (!old && output->interpolation != input.interpolation)
                return fail("varying has different interpolation", input.name);
            if (input.used)
                packing.add(input.type);
        }
        if (old) {
            if (m_fragment.fragmentCoordinateInvariant && !m_vertex.positionInvariant)
                return fail("gl_FragCoord is invariant but gl_Position is not", {});
            if (m_fragment.pointCoordinateInvariant && !m_vertex.pointCoordinateInvariant)
                return fail("gl_PointCoord is invariant but gl_PointSize is not", {});
            const Type special[] = { Type::vector(Basic::Float, 4), Type::vector(Basic::Float, 2), Type::scalar(Basic::Float) };
            if (m_fragment.usesFragmentCoordinate)
                packing.add(special[0]);
            if (m_fragment.usesPointCoordinate)
                packing.add(special[1]);
            if (m_fragment.usesFrontFacing)
                packing.add(special[2]);
        }
        return packing.fits() || fail("too many varyings", {});
    }

    bool checkUniforms()
    {
        for (const ShaderVariable& uniform : m_fragment.uniforms) {
            const ShaderVariable* const other = findVariable(m_vertex.uniforms, uniform.name);
            if (other && !sameType(other->type, uniform.type, true))
                return fail("uniform has different types or precisions", uniform.name);
        }
        const CompiledShader* const shaders[] = { &m_vertex, &m_fragment };
        for (const CompiledShader* shader : shaders) {
            Packing packing(static_cast<u32>(shader == &m_vertex ? m_limits.vertexUniformVectors : m_limits.fragmentUniformVectors));
            for (const ShaderVariable& uniform : shader->uniforms) {
                if (uniform.used)
                    packing.add(uniform.type);
                if (findVariable(m_vertex.attributes, uniform.name))
                    return fail("name is used for a uniform and an attribute", uniform.name);
            }
            if (!packing.fits())
                return fail("too many uniforms", {});
        }
        return true;
    }

    bool checkBlocks()
    {
        for (const ShaderBlock& block : m_fragment.blocks) {
            for (const ShaderBlock& other : m_vertex.blocks) {
                if (block.name != other.name)
                    continue;
                bool same = block.count == other.count && block.elements == other.elements && block.layout == other.layout && block.rowMajor == other.rowMajor
                    && block.instance.isEmpty() == other.instance.isEmpty();
                for (u32 index = 0; same && index < block.count; ++index)
                    same = block.fields[index].name == other.fields[index].name && sameType(block.fields[index].type, other.fields[index].type, true);
                if (!same)
                    return fail("uniform block differs between shaders", block.name);
            }
        }
        return true;
    }

    bool checkOutputs()
    {
        u64 taken = 0;
        for (const ShaderVariable& output : m_fragment.outputs) {
            if (output.location < 0 && m_fragment.outputs.size() > 1)
                return fail("fragment output has no location", output.name);
            const u32 first = static_cast<u32>(max(output.location, 0));
            for (u32 index = first; index < first + max(output.type.elements, 1u); ++index) {
                if (index >= static_cast<u32>(m_limits.drawBuffers) || (taken >> index & 1))
                    return fail("invalid fragment output location", output.name);
                taken |= 1ull << index;
            }
        }
        return true;
    }

    bool checkAttributes(Span<const AttributeBinding> bindings)
    {
        const u32 limit = static_cast<u32>(m_limits.vertexAttributes);
        u64 taken = 0;
        Vector<const ShaderVariable*, Pool::Script> free;
        for (const ShaderVariable& attribute : m_vertex.attributes) {
            if (!attribute.used && m_vertex.version == 100)
                continue;
            i64 location = attribute.location;
            for (const AttributeBinding& binding : bindings) {
                if (location < 0 && binding.name == attribute.name)
                    location = binding.location;
            }
            const u32 columns = attribute.type.columns;
            if (location < 0) {
                free.push(&attribute);
                continue;
            }
            const u64 mask = ((1ull << columns) - 1) << location;
            if (location + columns > limit)
                return fail("attribute location is out of range", attribute.name);
            if (taken & mask)
                return fail("attributes share a location", attribute.name);
            taken |= mask;
            m_locations.push({ attribute.name, static_cast<u32>(location) });
        }
        for (u32 columns = kColumns; columns; --columns) {
            for (const ShaderVariable* attribute : free) {
                if (attribute->type.columns != columns)
                    continue;
                const u64 mask = (1ull << columns) - 1;
                u32 position = 0;
                while (position + columns <= limit && (taken & mask << position))
                    ++position;
                if (position + columns > limit)
                    return fail("too many attributes", {});
                taken |= mask << position;
                m_locations.push({ attribute->name, position });
            }
        }
        return true;
    }

    const CompiledShader& m_vertex;
    const CompiledShader& m_fragment;
    const ShaderLimits& m_limits;
    Vector<AttributeBinding, Pool::Script>& m_locations;
    Vector<char, Pool::Script>& m_log;
};

}

bool linkShaders(const CompiledShader& vertex, const CompiledShader& fragment, const ShaderLimits& limits,
    Span<const AttributeBinding> bindings, Vector<AttributeBinding, Pool::Script>& locations, Vector<char, Pool::Script>& log)
{
    return Linker(vertex, fragment, limits, locations, log).run(bindings);
}

}
