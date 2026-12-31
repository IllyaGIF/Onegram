#pragma once

#include "platform/thread.h"
#include "text/font_database.h"

namespace mh::text {

struct FontFeature {
    u32 tag;
    u32 value;
};

constexpr u32 kMaxFamilies = 16;
constexpr u32 kMaxFeatures = 24;
constexpr u32 kMaxVariations = 8;

struct FontFamilyName {
    u32 hash;
    u16 offset;
    u8 length;
    bool generic;
    GenericFamily genericFamily;
};

constexpr u8 kAllowSyntheticBold = 1;
constexpr u8 kAllowSyntheticOblique = 2;

struct FontDescription {
    FontFamilyName families[kMaxFamilies];
    char names[512];
    u16 namesLength { 0 };
    u8 familyCount { 0 };
    u8 featureCount { 0 };
    u8 variationCount { 0 };
    u8 synthesis { kAllowSyntheticBold | kAllowSyntheticOblique };
    bool opticalSizing { true };
    float size { 16 };
    FontRequest request;
    FontFeature features[kMaxFeatures];
    FontVariation variations[kMaxVariations];
    char language[16] {};

    bool addFamily(StringView name);
    bool addGeneric(GenericFamily generic);
    bool addFeature(u32 tag, u32 value);
    bool addVariation(u32 tag, float value);
    void setLanguage(StringView tag);
    StringView familyName(u32 index) const { return StringView(names + families[index].offset, families[index].length); }
    u32 hash() const;
    bool operator==(const FontDescription& other) const;
};

class FontSelector {
public:
    virtual ~FontSelector() = default;
    virtual bool hasFamily(StringView family) const = 0;
    virtual Ref<FontFace> selectFace(StringView family, const FontRequest& request, u32 code) = 0;
    virtual u32 generation() const = 0;
};

class FontContext;
class Shaper;

class FontCascade {
public:
    static void destroy(FontCascade* cascade);

    FontCascade() = default;

    u32 refCount { 1 };

    const FontDescription& description() const { return m_description; }
    Font* primaryFont();
    Font* leadingFont();
    Font* fontForCluster(const u32* codes, u32 count, bool emojiPresentation);
    FontContext& context() const { return *m_context; }
    bool isStale() const;

private:
    friend class FontContext;

    struct Slot {
        Ref<Font> font;
        Ref<FontFace> face;
        bool resolved;
        bool web;
    };

    Font* resolveSlot(u32 index);
    Font* fontForFace(Ref<FontFace> face);
    bool fontCovers(Font* font, const u32* codes, u32 count) const;

    FontContext* m_context { nullptr };
    FontSelector* m_selector { nullptr };
    u32 m_generation { 0 };
    FontDescription m_description;
    Slot m_slots[kMaxFamilies];
    Ref<Font> m_primary;
    Vector<Ref<Font>, Pool::Font> m_fallbacks;
};

class FontContext {
public:
    FontContext();
    ~FontContext();

    FontContext(const FontContext&) = delete;
    FontContext& operator=(const FontContext&) = delete;

    void preloadPlatformFonts();
    FontDatabase& database();
    Shaper& shaper() { return *m_shaper; }
    Ref<FontCascade> cascade(const FontDescription& description, FontSelector* selector);
    Ref<Font> font(Ref<FontFace> face, const FontDescription& description);
    void removeSelector(FontSelector* selector);
    void purge();

private:
    struct FontKey {
        const FontFace* face;
        u32 descriptionHash;
        u32 size;
        u8 synthesis;
    };

    struct CachedFont {
        FontKey key;
        Ref<Font> font;
        FontRequest request;
    };

    static void loadPlatformFonts(void* database);

    Shaper* m_shaper;

    FontDatabase m_database;
    platform::Thread m_platformFontLoader;
    bool m_platformFontsStarted { false };
    Vector<CachedFont, Pool::Font> m_fonts;
    HashMap<u32, Vector<Ref<FontCascade>, Pool::Font>, DefaultHash<u32>, Pool::Font> m_cascades;
};

}
