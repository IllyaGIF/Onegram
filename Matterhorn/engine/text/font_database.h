#pragma once

#include "base/hash_map.h"
#include "base/string_view.h"
#include "text/font.h"
#include "text/unicode_data.h"

namespace mh::text {

enum class GenericFamily : u8 {
    Serif,
    SansSerif,
    Monospace,
    Cursive,
    Fantasy,
    SystemUi,
    UiSerif,
    UiSansSerif,
    UiMonospace,
    UiRounded,
    Emoji,
    Math,
    Fangsong,
    Count,
};

struct FaceEntry {
    u32 path;
    u32 index;
    u32 family;
    u32 fullName;
    u32 postscriptName;
    FontTraits traits;
};

struct FamilyEntry {
    u32 name;
    u32 next;
    Vector<u32, Pool::Font> faces;
};

class FontDatabase {
public:
    FontDatabase();
    ~FontDatabase();

    FontDatabase(const FontDatabase&) = delete;
    FontDatabase& operator=(const FontDatabase&) = delete;

    u32 addFile(const char* path);
    u32 addDirectory(const char* path, u32 depth);
    void addPlatformFonts();
    void setGenericFamily(GenericFamily generic, const char* const* names, u32 count);

    u32 faceCount() const { return static_cast<u32>(m_faces.size()); }
    const FaceEntry& faceEntry(u32 face) const { return m_faces[face]; }
    StringView string(u32 offset) const;

    const FamilyEntry* findFamily(StringView name) const;
    const FamilyEntry* genericFamily(GenericFamily generic) const;
    const FaceEntry* findLocal(StringView name) const;
    StringView postscriptName(const FontFace& face) const;
    u32 matchFace(const FamilyEntry& family, const FontRequest& request) const;
    u32 fallbackFace(u32 code, Script script, bool emoji, const FontRequest& request);
    Ref<FontFace> loadFace(u32 face);

private:
    u32 storeString(StringView value);
    void registerFamily(StringView name, u32 face);
    FamilyEntry* familyFor(StringView name);
    u32 matchInFamilies(const char* const* names, u32 count, u32 code, const FontRequest& request);

    Vector<char, Pool::Font> m_strings;
    Vector<FaceEntry, Pool::Font> m_faces;
    Vector<FamilyEntry, Pool::Font> m_families;
    HashMap<u32, u32, DefaultHash<u32>, Pool::Font> m_familyIndex;
    HashMap<u32, Ref<FontData>, DefaultHash<u32>, Pool::Font> m_data;
    HashMap<u32, Ref<FontFace>, DefaultHash<u32>, Pool::Font> m_loaded;
    HashMap<u32, u32, DefaultHash<u32>, Pool::Font> m_fallbackCache;
    i32 m_generic[static_cast<u32>(GenericFamily::Count)];
};

constexpr u32 kNoFace = 0xffffffffu;

u32 hashFamilyName(StringView name);
bool shouldSynthesizeBold(const FontTraits& traits, const FontRequest& request);
bool shouldSynthesizeOblique(const FontTraits& traits, const FontRequest& request);

}
