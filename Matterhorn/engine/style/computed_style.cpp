#include "style/computed_style.h"

#include "base/memory.h"

#include <string.h>

namespace mh::style {

namespace {

struct GroupOps {
    void* (*clone)(const void* data);
    void (*destroy)(void* data);
    u32 (*hash)(const void* data);
    bool (*equals)(const void* first, const void* second);
    u32 (*refCount)(const void* data);
    void (*retain)(void* data);
    void (*release)(void* data);
};

template <typename T> GroupOps opsFor()
{
    GroupOps ops;
    ops.clone = [](const void* data) -> void* { return T::clone(*static_cast<const T*>(data)); };
    ops.destroy = [](void* data) { T::destroy(static_cast<T*>(data)); };
    ops.hash = [](const void* data) -> u32 {
        T* item = const_cast<T*>(static_cast<const T*>(data));
        if (!item->cachedHash)
            item->cachedHash = item->computeHash() | 1;
        return item->cachedHash;
    };
    ops.equals = [](const void* first, const void* second) { return static_cast<const T*>(first)->equals(*static_cast<const T*>(second)); };
    ops.refCount = [](const void* data) { return static_cast<const T*>(data)->refCount; };
    ops.retain = [](void* data) { ++static_cast<T*>(data)->refCount; };
    ops.release = [](void* data) {
        T* item = static_cast<T*>(data);
        if (--item->refCount == 0)
            T::destroy(item);
    };
    return ops;
}

const GroupOps& groupOps(StyleGroup group)
{
#define MH_STYLE_GROUP_OPS(Name, name) opsFor<Style##Name##Data>(),
    static const GroupOps kOps[kStyleGroupCount] = { MH_STYLE_GROUPS(MH_STYLE_GROUP_OPS) };
#undef MH_STYLE_GROUP_OPS
    return kOps[static_cast<u32>(group)];
}

void retainCustom(CustomPropertyMap* map)
{
    if (map)
        ++map->refCount;
}

void releaseCustom(CustomPropertyMap* map)
{
    if (map && --map->refCount == 0)
        CustomPropertyMap::destroy(map);
}

u32 styleHash(const ComputedStyle& style)
{
    u32 hash = mixHash(style.flags);
    for (u32 index = 0; index < kStyleGroupCount; ++index)
        hash = combineHash(hash, DefaultHash<void*>::hash(style.groups[index]));
    hash = combineHash(hash, DefaultHash<CustomPropertyMap*>::hash(style.inheritedCustom));
    hash = combineHash(hash, DefaultHash<CustomPropertyMap*>::hash(style.plainCustom));
    u32 zoom;
    memcpy(&zoom, &style.effectiveZoom, sizeof(zoom));
    return combineHash(hash, zoom) | 1;
}

bool styleEquals(const ComputedStyle& first, const ComputedStyle& second)
{
    if (first.flags != second.flags || first.effectiveZoom != second.effectiveZoom || first.inheritedCustom != second.inheritedCustom || first.plainCustom != second.plainCustom)
        return false;
    for (u32 index = 0; index < kStyleGroupCount; ++index) {
        if (first.groups[index] != second.groups[index])
            return false;
    }
    return true;
}

constexpr u32 kMinimumSharedCustomProperties = 32;
constexpr u32 kSharedCustomPropertyRatio = 4;

void mergeCustomProperties(const CustomProperty* items, u32 count, const Vector<CustomProperty, Pool::Style>& changes, Vector<CustomProperty, Pool::Style>& merged)
{
    u32 index = 0;
    for (const CustomProperty& change : changes) {
        while (index < count && items[index].name.id() < change.name.id())
            merged.push(items[index++]);
        if (index < count && items[index].name == change.name)
            ++index;
        merged.push(change);
    }
    while (index < count)
        merged.push(items[index++]);
}

template <typename Keep> void keepCustomProperties(Vector<CustomProperty, Pool::Style>& items, Keep&& keep)
{
    usize kept = 0;
    for (usize index = 0; index < items.size(); ++index) {
        if (!keep(items[index]))
            continue;
        if (kept != index)
            items[kept] = move(items[index]);
        ++kept;
    }
    items.resize(kept);
}

u32 customHash(const CustomPropertyMap& map)
{
    u32 hash = combineHash(mixHash(map.count), DefaultHash<CustomPropertyMap*>::hash(map.base));
    for (u32 index = 0; index < map.count; ++index) {
        hash = combineHash(hash, map.items[index].name.id());
        hash = combineHash(hash, map.items[index].value.hash());
    }
    return hash | 1;
}

}

void retainGroup(StyleGroup group, void* data)
{
    groupOps(group).retain(data);
}

void releaseGroup(StyleGroup group, void* data)
{
    groupOps(group).release(data);
}

void CustomPropertyMap::destroy(CustomPropertyMap* map)
{
    for (u32 index = 0; index < map->count; ++index)
        destroyAt(&map->items[index]);
    releaseCustom(map->base);
    memory::deallocateSized(Pool::Style, map);
}

CustomPropertyMap* CustomPropertyMap::create(const CustomProperty* items, u32 count, CustomPropertyMap* base)
{
    usize header = (sizeof(CustomPropertyMap) + 7) & ~static_cast<usize>(7);
    u8* memory = static_cast<u8*>(memory::tryAllocateSized(Pool::Style, header + sizeof(CustomProperty) * count));
    MH_CHECK(memory);
    CustomPropertyMap* map = reinterpret_cast<CustomPropertyMap*>(memory);
    map->refCount = 1;
    map->count = count;
    map->items = reinterpret_cast<CustomProperty*>(memory + header);
    for (u32 index = 0; index < count; ++index)
        constructAt<CustomProperty>(&map->items[index], items[index]);
    map->base = base;
    retainCustom(base);
    map->cachedHash = customHash(*map);
    return map;
}

CustomPropertyMap* CustomPropertyMap::extend(CustomPropertyMap* inherited, const Vector<CustomProperty, Pool::Style>& changes)
{
    CustomPropertyMap* base = inherited && inherited->base ? inherited->base : inherited;
    Vector<CustomProperty, Pool::Style> own;
    const bool layered = inherited && inherited->base;
    mergeCustomProperties(layered ? inherited->items : nullptr, layered ? inherited->count : 0, changes, own);
    bool removes = false;
    keepCustomProperties(own, [&](const CustomProperty& property) {
        const TreeRef* shared = base ? base->find(property.name) : nullptr;
        const bool removed = property.value.isNull();
        removes |= removed && shared;
        return removed ? shared != nullptr : !shared || *shared != property.value;
    });
    if (base && own.isEmpty()) {
        retainCustom(base);
        return base;
    }
    if (base && !removes && base->count >= kMinimumSharedCustomProperties && own.size() <= base->count / kSharedCustomPropertyRatio)
        return create(own.data(), static_cast<u32>(own.size()), base);
    Vector<CustomProperty, Pool::Style> all;
    mergeCustomProperties(base ? base->items : nullptr, base ? base->count : 0, own, all);
    keepCustomProperties(all, [](const CustomProperty& property) { return !property.value.isNull(); });
    return all.isEmpty() ? nullptr : create(all.data(), static_cast<u32>(all.size()));
}

const TreeRef* CustomPropertyMap::find(Atom name) const
{
    u32 low = 0;
    u32 high = count;
    while (low < high) {
        u32 middle = (low + high) / 2;
        u32 id = items[middle].name.id();
        if (id == name.id())
            return &items[middle].value;
        if (id < name.id())
            low = middle + 1;
        else
            high = middle;
    }
    return base ? base->find(name) : nullptr;
}

bool CustomPropertyMap::equals(const CustomPropertyMap& other) const
{
    if (this == &other)
        return true;
    if (count != other.count || base != other.base || cachedHash != other.cachedHash)
        return false;
    for (u32 index = 0; index < count; ++index) {
        if (items[index].name != other.items[index].name || items[index].value != other.items[index].value)
            return false;
    }
    return true;
}

const TreeRef* ComputedStyle::customProperty(Atom name) const
{
    if (plainCustom) {
        if (const TreeRef* value = plainCustom->find(name))
            return value;
    }
    return inheritedCustom ? inheritedCustom->find(name) : nullptr;
}

void ComputedStyle::destroy(ComputedStyle* style)
{
    for (u32 index = 0; index < kStyleGroupCount; ++index)
        releaseGroup(static_cast<StyleGroup>(index), style->groups[index]);
    releaseCustom(style->inheritedCustom);
    releaseCustom(style->plainCustom);
    memory::deallocate(Pool::Style, style, sizeof(ComputedStyle));
}

ComputedStyle* createComputedStyle(void* const groups[kStyleGroupCount])
{
    ComputedStyle* style = static_cast<ComputedStyle*>(memory::allocate(Pool::Style, sizeof(ComputedStyle)));
    style->refCount = 1;
    style->cachedHash = 0;
    for (u32 index = 0; index < kStyleGroupCount; ++index)
        style->groups[index] = groups[index];
    style->inheritedCustom = nullptr;
    style->plainCustom = nullptr;
    style->effectiveZoom = 1;
    style->flags = 0;
    return style;
}

StyleCache::StyleCache() = default;

StyleCache::~StyleCache()
{
    for (u32 group = 0; group < kStyleGroupCount; ++group) {
        for (void* item : m_groups[group].slots) {
            if (item)
                releaseGroup(static_cast<StyleGroup>(group), item);
        }
    }
    for (void* item : m_styles.slots) {
        if (item) {
            ComputedStyle* style = static_cast<ComputedStyle*>(item);
            if (--style->refCount == 0)
                ComputedStyle::destroy(style);
        }
    }
    for (void* item : m_custom.slots)
        releaseCustom(static_cast<CustomPropertyMap*>(item));
}

void* StyleCache::intern(Table& table, void* item, u32 hash, bool (*equals)(const void*, const void*), u32 (*hashOf)(const void*))
{
    if (table.slots.isEmpty() || (table.count + 1) * 4 > table.slots.size() * 3) {
        usize capacity = table.slots.isEmpty() ? 64 : table.slots.size() * 2;
        Vector<void*, Pool::Style> grown;
        grown.resize(capacity);
        for (usize index = 0; index < capacity; ++index)
            grown[index] = nullptr;
        for (void* existing : table.slots) {
            if (!existing)
                continue;
            usize slot = hashOf(existing) & (capacity - 1);
            while (grown[slot])
                slot = (slot + 1) & (capacity - 1);
            grown[slot] = existing;
        }
        table.slots = static_cast<Vector<void*, Pool::Style>&&>(grown);
    }
    usize mask = table.slots.size() - 1;
    usize slot = hash & mask;
    while (void* existing = table.slots[slot]) {
        if (hashOf(existing) == hash && equals(existing, item))
            return existing;
        slot = (slot + 1) & mask;
    }
    table.slots[slot] = item;
    ++table.count;
    return nullptr;
}

void* StyleCache::internGroup(StyleGroup group, void* data)
{
    const GroupOps& ops = groupOps(group);
    u32 hash = ops.hash(data);
    void* existing = intern(m_groups[static_cast<u32>(group)], data, hash, ops.equals, ops.hash);
    if (existing) {
        ops.retain(existing);
        releaseGroup(group, data);
        return existing;
    }
    ops.retain(data);
    return data;
}

ComputedStyle* StyleCache::internStyle(ComputedStyle* style)
{
    style->cachedHash = styleHash(*style);
    void* existing = intern(m_styles, style, style->cachedHash, [](const void* first, const void* second) { return styleEquals(*static_cast<const ComputedStyle*>(first), *static_cast<const ComputedStyle*>(second)); }, [](const void* item) { return static_cast<const ComputedStyle*>(item)->cachedHash; });
    if (existing) {
        ComputedStyle* found = static_cast<ComputedStyle*>(existing);
        ++found->refCount;
        if (--style->refCount == 0)
            ComputedStyle::destroy(style);
        return found;
    }
    ++style->refCount;
    return style;
}

CustomPropertyMap* StyleCache::internCustom(CustomPropertyMap* map)
{
    void* existing = intern(m_custom, map, map->cachedHash, [](const void* first, const void* second) { return static_cast<const CustomPropertyMap*>(first)->equals(*static_cast<const CustomPropertyMap*>(second)); }, [](const void* item) { return static_cast<const CustomPropertyMap*>(item)->cachedHash; });
    if (existing) {
        CustomPropertyMap* found = static_cast<CustomPropertyMap*>(existing);
        ++found->refCount;
        releaseCustom(map);
        return found;
    }
    ++map->refCount;
    return map;
}

void StyleCache::sweepTable(Table& table, u32 (*refCount)(const void*), void (*release)(void*), u32 (*hashOf)(const void*))
{
    bool removed = false;
    for (void*& item : table.slots) {
        if (item && refCount(item) == 1) {
            release(item);
            item = nullptr;
            --table.count;
            removed = true;
        }
    }
    if (!removed)
        return;
    Vector<void*, Pool::Style> live;
    for (void* item : table.slots) {
        if (item)
            live.push(item);
    }
    for (void*& item : table.slots)
        item = nullptr;
    usize mask = table.slots.size() - 1;
    for (void* item : live) {
        usize slot = hashOf(item) & mask;
        while (table.slots[slot])
            slot = (slot + 1) & mask;
        table.slots[slot] = item;
    }
}

void StyleCache::sweep()
{
    sweepTable(m_styles, [](const void* item) { return static_cast<const ComputedStyle*>(item)->refCount; }, [](void* item) {
        ComputedStyle* style = static_cast<ComputedStyle*>(item);
        if (--style->refCount == 0)
            ComputedStyle::destroy(style);
    }, [](const void* item) { return static_cast<const ComputedStyle*>(item)->cachedHash; });
    sweepTable(m_custom, [](const void* item) { return static_cast<const CustomPropertyMap*>(item)->refCount; }, [](void* item) { releaseCustom(static_cast<CustomPropertyMap*>(item)); }, [](const void* item) { return static_cast<const CustomPropertyMap*>(item)->cachedHash; });
    for (u32 group = 0; group < kStyleGroupCount; ++group) {
        const GroupOps& ops = groupOps(static_cast<StyleGroup>(group));
        sweepTable(m_groups[group], ops.refCount, ops.release, ops.hash);
    }
}

usize StyleCache::entryCount() const
{
    usize total = m_styles.count + m_custom.count;
    for (u32 group = 0; group < kStyleGroupCount; ++group)
        total += m_groups[group].count;
    return total;
}

StyleBuilder::StyleBuilder(const ComputedStyle& base, const ComputedStyle* parent)
{
    for (u32 index = 0; index < kStyleGroupCount; ++index) {
        const ComputedStyle& source = parent && index < kInheritedGroupCount ? *parent : base;
        m_groups[index] = source.groups[index];
        m_owned[index] = false;
        retainGroup(static_cast<StyleGroup>(index), m_groups[index]);
    }
    if (parent) {
        m_inheritedCustom = parent->inheritedCustom;
        retainCustom(m_inheritedCustom);
        m_zoom = parent->effectiveZoom;
    }
}

StyleBuilder::~StyleBuilder()
{
    for (u32 index = 0; index < kStyleGroupCount; ++index) {
        if (m_groups[index])
            releaseGroup(static_cast<StyleGroup>(index), m_groups[index]);
    }
    releaseCustom(m_inheritedCustom);
    releaseCustom(m_plainCustom);
}

void* StyleBuilder::mutableGroup(StyleGroup group)
{
    u32 index = static_cast<u32>(group);
    if (!m_owned[index]) {
        void* copy = groupOps(group).clone(m_groups[index]);
        releaseGroup(group, m_groups[index]);
        m_groups[index] = copy;
        m_owned[index] = true;
    }
    return m_groups[index];
}

void StyleBuilder::snapshotGroup(StyleGroup group, const StyleBuilder& from)
{
    const auto index = static_cast<u32>(group);
    if (m_groups[index] == from.m_groups[index])
        return;
    releaseGroup(group, m_groups[index]);
    m_owned[index] = from.m_owned[index];
    m_groups[index] = m_owned[index] ? groupOps(group).clone(from.m_groups[index]) : from.m_groups[index];
    if (!m_owned[index])
        retainGroup(group, m_groups[index]);
}

void StyleBuilder::snapshotGroups(const StyleBuilder& from)
{
    for (u32 index = 0; index < kStyleGroupCount; ++index)
        snapshotGroup(static_cast<StyleGroup>(index), from);
}

const TreeRef* StyleBuilder::customProperty(Atom name) const
{
    if (m_plainCustom) {
        if (const TreeRef* value = m_plainCustom->find(name))
            return value;
    }
    return m_inheritedCustom ? m_inheritedCustom->find(name) : nullptr;
}

void StyleBuilder::inheritGroup(StyleGroup group, const ComputedStyle& from)
{
    u32 index = static_cast<u32>(group);
    releaseGroup(group, m_groups[index]);
    m_groups[index] = from.groups[index];
    retainGroup(group, m_groups[index]);
    m_owned[index] = false;
}

void StyleBuilder::resetGroup(StyleGroup group, const ComputedStyle& initial)
{
    inheritGroup(group, initial);
}

void StyleBuilder::setCustom(CustomPropertyMap* inherited, CustomPropertyMap* plain)
{
    retainCustom(inherited);
    retainCustom(plain);
    releaseCustom(m_inheritedCustom);
    releaseCustom(m_plainCustom);
    m_inheritedCustom = inherited;
    m_plainCustom = plain;
}

void StyleBuilder::shareGroups(StyleCache& cache)
{
    for (u32 index = 0; index < kStyleGroupCount; ++index) {
        if (!m_owned[index])
            continue;
        m_groups[index] = cache.internGroup(static_cast<StyleGroup>(index), m_groups[index]);
        m_owned[index] = false;
    }
}

StyleRef StyleBuilder::finish(StyleCache& cache)
{
    shareGroups(cache);
    void* groups[kStyleGroupCount];
    for (u32 index = 0; index < kStyleGroupCount; ++index) {
        groups[index] = m_groups[index];
        m_groups[index] = nullptr;
    }
    ComputedStyle* style = createComputedStyle(groups);
    style->inheritedCustom = m_inheritedCustom ? cache.internCustom(m_inheritedCustom) : nullptr;
    style->plainCustom = m_plainCustom ? cache.internCustom(m_plainCustom) : nullptr;
    m_inheritedCustom = nullptr;
    m_plainCustom = nullptr;
    style->effectiveZoom = m_zoom;
    style->flags = m_flags;
    return StyleRef::adopt(cache.internStyle(style));
}

css::PropertyId physicalProperty(css::PropertyId property, Keyword writingMode, Keyword direction)
{
    const css::PropertyInfo& info = css::propertyInfo(property);
    if (!info.logical())
        return property;
    const css::LogicalGroup& group = css::kLogicalGroups[info.logicalGroup];
    bool vertical = writingMode != Keyword::HorizontalTb && writingMode != Keyword::Lr && writingMode != Keyword::LrTb && writingMode != Keyword::Rl && writingMode != Keyword::RlTb;
    bool verticalLeftToRight = writingMode == Keyword::VerticalLr || writingMode == Keyword::SidewaysLr;
    bool rtl = direction == Keyword::Rtl;
    bool sidewaysLr = writingMode == Keyword::SidewaysLr;
    auto sideIndex = [&](u8 logical) -> u32 {
        switch (logical) {
        case 0:
            return !vertical ? 0 : verticalLeftToRight ? 3 : 1;
        case 1:
            return !vertical ? 2 : verticalLeftToRight ? 1 : 3;
        case 2:
            if (!vertical)
                return rtl ? 1 : 3;
            return (rtl != sidewaysLr) ? 2 : 0;
        default:
            if (!vertical)
                return rtl ? 3 : 1;
            return (rtl != sidewaysLr) ? 0 : 2;
        }
    };
    switch (group.kind) {
    case css::LogicalKind::Side:
        return group.physical[sideIndex(info.logicalSlot)];
    case css::LogicalKind::Axis: {
        bool block = info.logicalSlot == 0;
        bool horizontal = vertical ? block : !block;
        return group.physical[horizontal ? 0 : 1];
    }
    case css::LogicalKind::Corner: {
        u32 blockSide = sideIndex(info.logicalSlot < 2 ? 0 : 1);
        u32 inlineSide = sideIndex(info.logicalSlot % 2 == 0 ? 2 : 3);
        bool top = blockSide == 0 || inlineSide == 0;
        bool left = blockSide == 3 || inlineSide == 3;
        if (top)
            return group.physical[left ? 0 : 1];
        return group.physical[left ? 3 : 2];
    }
    }
    return property;
}

}
