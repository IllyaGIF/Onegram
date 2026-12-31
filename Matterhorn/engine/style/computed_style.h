#pragma once

#include "base/atom.h"
#include "base/vector.h"
#include "style/style_data.h"

namespace mh::style {

struct CustomProperty {
    Atom name;
    TreeRef value;
};

struct CustomPropertyMap {
    u32 refCount;
    u32 count;
    u32 cachedHash;
    CustomProperty* items;
    CustomPropertyMap* base;

    static void destroy(CustomPropertyMap* map);
    static CustomPropertyMap* create(const CustomProperty* items, u32 count, CustomPropertyMap* base = nullptr);
    static CustomPropertyMap* extend(CustomPropertyMap* inherited, const Vector<CustomProperty, Pool::Style>& changes);
    const TreeRef* find(Atom name) const;
    bool equals(const CustomPropertyMap& other) const;
};

enum ComputedStyleFlag : u32 {
    kStyleViewportUnits = 1u << 0,
    kStyleContainerUnits = 1u << 1,
    kStyleRootUnits = 1u << 2,
    kStyleIsLink = 1u << 3,
    kStyleInsideLink = 1u << 4,
    kStyleVisitedLink = 1u << 5,
    kStyleHasBefore = 1u << 6,
    kStyleHasAfter = 1u << 7,
    kStyleHasMarker = 1u << 8,
    kStyleHasFirstLine = 1u << 9,
    kStyleHasFirstLetter = 1u << 10,
    kStyleDependsOnParentColor = 1u << 11,
    kStyleIsRoot = 1u << 12,
    kStyleBlockified = 1u << 13,
    kStyleUsedDarkScheme = 1u << 14,
    kStyleInheritsExplicitly = 1u << 15,
};

struct ComputedStyle {
    u32 refCount;
    u32 cachedHash;
    void* groups[kStyleGroupCount];
    CustomPropertyMap* inheritedCustom;
    CustomPropertyMap* plainCustom;
    float effectiveZoom;
    u32 flags;

#define MH_STYLE_GROUP_ACCESSOR(Name, name) \
    const Style##Name##Data& name() const { return *static_cast<const Style##Name##Data*>(groups[static_cast<u32>(StyleGroup::Name)]); }
    MH_STYLE_GROUPS(MH_STYLE_GROUP_ACCESSOR)
#undef MH_STYLE_GROUP_ACCESSOR

    Keyword display() const { return box().display; }
    Keyword position() const { return box().position; }
    u32 color() const { return text().color.rgba; }
    float fontSize() const { return font().fontSize; }
    bool has(u32 flag) const { return flags & flag; }
    bool uprightDirection() const {
        return text().textOrientation == Keyword::Upright
            && (text().writingMode == Keyword::VerticalRl || text().writingMode == Keyword::VerticalLr);
    }
    bool rightToLeft() const { return text().direction == Keyword::Rtl && !uprightDirection(); }
    const TreeRef* customProperty(Atom name) const;

    static void destroy(ComputedStyle* style);
};

using StyleRef = Ref<ComputedStyle>;

css::PropertyId physicalProperty(css::PropertyId, Keyword writingMode, Keyword direction);

class StyleCache {
public:
    StyleCache();
    ~StyleCache();

    StyleCache(const StyleCache&) = delete;
    StyleCache& operator=(const StyleCache&) = delete;

    void* internGroup(StyleGroup group, void* data);
    ComputedStyle* internStyle(ComputedStyle* style);
    CustomPropertyMap* internCustom(CustomPropertyMap* map);
    void sweep();
    usize entryCount() const;

private:
    struct Table {
        Vector<void*, Pool::Style> slots;
        u32 count { 0 };
    };

    void* intern(Table& table, void* item, u32 hash, bool (*equals)(const void*, const void*), u32 (*hashOf)(const void*));
    void sweepTable(Table& table, u32 (*refCount)(const void*), void (*release)(void*), u32 (*hashOf)(const void*));

    Table m_groups[kStyleGroupCount];
    Table m_styles;
    Table m_custom;
};

class StyleBuilder {
public:
    StyleBuilder(const ComputedStyle& base, const ComputedStyle* parent);
    ~StyleBuilder();

    StyleBuilder(const StyleBuilder&) = delete;
    StyleBuilder& operator=(const StyleBuilder&) = delete;

    void* mutableGroup(StyleGroup group);
    const void* group(StyleGroup group) const { return m_groups[static_cast<u32>(group)]; }
    void snapshotGroup(StyleGroup group, const StyleBuilder& from);
    void snapshotGroups(const StyleBuilder& from);
    void inheritGroup(StyleGroup group, const ComputedStyle& from);
    void resetGroup(StyleGroup group, const ComputedStyle& initial);

#define MH_STYLE_GROUP_MUTABLE(Name, name) \
    Style##Name##Data& mutable##Name() { return *static_cast<Style##Name##Data*>(mutableGroup(StyleGroup::Name)); } \
    const Style##Name##Data& name() const { return *static_cast<const Style##Name##Data*>(m_groups[static_cast<u32>(StyleGroup::Name)]); }
    MH_STYLE_GROUPS(MH_STYLE_GROUP_MUTABLE)
#undef MH_STYLE_GROUP_MUTABLE

    void setCustom(CustomPropertyMap* inherited, CustomPropertyMap* plain);
    CustomPropertyMap* inheritedCustom() const { return m_inheritedCustom; }
    CustomPropertyMap* plainCustom() const { return m_plainCustom; }
    const TreeRef* customProperty(Atom name) const;
    void setZoom(float zoom) { m_zoom = zoom; }
    float zoom() const { return m_zoom; }
    void addFlags(u32 flags) { m_flags |= flags; }
    void clearFlags(u32 flags) { m_flags &= ~flags; }
    u32 flags() const { return m_flags; }

    void shareGroups(StyleCache& cache);
    StyleRef finish(StyleCache& cache);

private:
    void* m_groups[kStyleGroupCount];
    bool m_owned[kStyleGroupCount];
    CustomPropertyMap* m_inheritedCustom { nullptr };
    CustomPropertyMap* m_plainCustom { nullptr };
    float m_zoom { 1 };
    u32 m_flags { 0 };
};

void retainGroup(StyleGroup group, void* data);
void releaseGroup(StyleGroup group, void* data);
ComputedStyle* createComputedStyle(void* const groups[kStyleGroupCount]);

}
