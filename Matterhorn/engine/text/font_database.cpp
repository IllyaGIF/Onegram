#include "text/font_database.h"

#include <stdio.h>
#include <string.h>

namespace mh::text {

namespace {

#if defined(__ANDROID__)
constexpr const char* kSerifFamilies[] = { "Times New Roman", "Times", "Georgia", "Noto Serif", "Droid Serif", "Liberation Serif", "Tinos", "DejaVu Serif", "FreeSerif" };
constexpr const char* kSansFamilies[] = { "Roboto", "Helvetica", "Helvetica Neue", "Arial", "Liberation Sans", "Arimo", "DejaVu Sans", "Noto Sans", "Droid Sans", "FreeSans" };
constexpr const char* kMonospaceFamilies[] = { "Roboto Mono", "Droid Sans Mono", "Cutive Mono", "Courier", "Courier New", "Menlo", "Liberation Mono", "Cousine", "DejaVu Sans Mono", "Noto Sans Mono", "FreeMono" };
constexpr const char* kCursiveFamilies[] = { "Dancing Script", "Coming Soon", "Snell Roundhand", "Zapfino", "Apple Chancery", "Comic Sans MS", "URW Chancery L" };
constexpr const char* kFantasyFamilies[] = { "Carrois Gothic SC", "Papyrus", "Marker Felt", "Party LET", "Impact" };
constexpr const char* kSystemUiFamilies[] = { "Roboto", ".SF UI Text", ".Helvetica NeueUI", ".HelveticaNeueUI", "Helvetica Neue", "Helvetica", "Cantarell", "Noto Sans", "Droid Sans", "DejaVu Sans" };
constexpr const char* kUiSerifFamilies[] = { "Noto Serif", "Droid Serif", "New York", "Times New Roman", "Georgia" };
constexpr const char* kUiMonospaceFamilies[] = { "Roboto Mono", "Droid Sans Mono", "Cutive Mono", "SF Mono", "Menlo", "Courier" };
constexpr const char* kUiRoundedFamilies[] = { ".SF UI Rounded", "Roboto", "Arial Rounded MT Bold" };
constexpr const char* kEmojiFamilies[] = { "Noto Color Emoji", "Apple Color Emoji", "Segoe UI Emoji", "Twemoji Mozilla" };
#else
constexpr const char* kSerifFamilies[] = { "Times New Roman", "Times", "Georgia", "Liberation Serif", "Tinos", "DejaVu Serif", "Noto Serif", "FreeSerif" };
constexpr const char* kSansFamilies[] = { "Helvetica", "Helvetica Neue", "Arial", "Liberation Sans", "Arimo", "DejaVu Sans", "Noto Sans", "FreeSans" };
constexpr const char* kMonospaceFamilies[] = { "Courier", "Courier New", "Menlo", "Liberation Mono", "Cousine", "DejaVu Sans Mono", "Noto Sans Mono", "FreeMono" };
constexpr const char* kCursiveFamilies[] = { "Snell Roundhand", "Zapfino", "Apple Chancery", "Comic Sans MS", "URW Chancery L" };
constexpr const char* kFantasyFamilies[] = { "Papyrus", "Marker Felt", "Party LET", "Impact" };
constexpr const char* kSystemUiFamilies[] = { ".SF UI Text", ".Helvetica NeueUI", ".HelveticaNeueUI", "Helvetica Neue", "Helvetica", "Cantarell", "Noto Sans", "DejaVu Sans" };
constexpr const char* kUiSerifFamilies[] = { "New York", "Times New Roman", "Georgia" };
constexpr const char* kUiMonospaceFamilies[] = { "SF Mono", "Menlo", "Courier" };
constexpr const char* kUiRoundedFamilies[] = { ".SF UI Rounded", "Arial Rounded MT Bold" };
constexpr const char* kEmojiFamilies[] = { "Apple Color Emoji", "Noto Color Emoji", "Segoe UI Emoji", "Twemoji Mozilla" };
#endif
constexpr const char* kMathFamilies[] = { "STIX Two Math", "Cambria Math", "Latin Modern Math", "STIXGeneral" };
constexpr const char* kFangsongFamilies[] = { "STFangsong", "FangSong" };

constexpr const char* kArabicFamilies[] = { "Geeza Pro", "Damascus", "Noto Naskh Arabic", "Noto Sans Arabic", "DejaVu Sans" };
constexpr const char* kHebrewFamilies[] = { "Arial Hebrew", "Noto Sans Hebrew", "DejaVu Sans" };
constexpr const char* kThaiFamilies[] = { "Thonburi", "Noto Sans Thai", "Loma" };
constexpr const char* kHanFamilies[] = { "PingFang SC", "Hiragino Sans", "Hiragino Kaku Gothic ProN", "Heiti SC", "STHeiti", "Noto Sans CJK SC", "Noto Serif CJK SC", "WenQuanYi Zen Hei", "Droid Sans Fallback" };
constexpr const char* kHangulFamilies[] = { "Apple SD Gothic Neo", "AppleGothic", "Noto Sans CJK KR", "Noto Serif CJK KR", "NanumGothic" };
constexpr const char* kDevanagariFamilies[] = { "Kohinoor Devanagari", "Devanagari Sangam MN", "Noto Sans Devanagari" };
constexpr const char* kBengaliFamilies[] = { "Kohinoor Bangla", "Bangla Sangam MN", "Noto Sans Bengali" };
constexpr const char* kTamilFamilies[] = { "Tamil Sangam MN", "Noto Sans Tamil" };
constexpr const char* kTeluguFamilies[] = { "Kohinoor Telugu", "Telugu Sangam MN", "Noto Sans Telugu" };
constexpr const char* kKannadaFamilies[] = { "Kannada Sangam MN", "Noto Sans Kannada" };
constexpr const char* kMalayalamFamilies[] = { "Malayalam Sangam MN", "Noto Sans Malayalam" };
constexpr const char* kGujaratiFamilies[] = { "Gujarati Sangam MN", "Noto Sans Gujarati" };
constexpr const char* kGurmukhiFamilies[] = { "Gurmukhi MN", "Noto Sans Gurmukhi" };
constexpr const char* kOriyaFamilies[] = { "Oriya Sangam MN", "Noto Sans Oriya" };
constexpr const char* kSinhalaFamilies[] = { "Sinhala Sangam MN", "Noto Sans Sinhala" };
constexpr const char* kKhmerFamilies[] = { "Khmer Sangam MN", "Noto Sans Khmer" };
constexpr const char* kLaoFamilies[] = { "Lao Sangam MN", "Noto Sans Lao" };
constexpr const char* kMyanmarFamilies[] = { "Myanmar Sangam MN", "Noto Sans Myanmar" };
constexpr const char* kTibetanFamilies[] = { "Kailasa", "Noto Serif Tibetan" };
constexpr const char* kEthiopicFamilies[] = { "Kefa", "Noto Sans Ethiopic" };
constexpr const char* kSymbolFamilies[] = { "Apple Symbols", "Arial Unicode MS", "DejaVu Sans", "FreeSerif", "Noto Sans Symbols", "Noto Sans Symbols 2", "Noto Sans Math" };

struct ScriptFallback {
    Script script;
    const char* const* families;
    u32 count;
};

template <usize N> constexpr ScriptFallback fallback(Script script, const char* const (&families)[N])
{
    return { script, families, static_cast<u32>(N) };
}

constexpr ScriptFallback kScriptFallbacks[] = {
    fallback(Script::Arab, kArabicFamilies),
    fallback(Script::Hebr, kHebrewFamilies),
    fallback(Script::Thai, kThaiFamilies),
    fallback(Script::Hani, kHanFamilies),
    fallback(Script::Hira, kHanFamilies),
    fallback(Script::Kana, kHanFamilies),
    fallback(Script::Bopo, kHanFamilies),
    fallback(Script::Hang, kHangulFamilies),
    fallback(Script::Deva, kDevanagariFamilies),
    fallback(Script::Beng, kBengaliFamilies),
    fallback(Script::Taml, kTamilFamilies),
    fallback(Script::Telu, kTeluguFamilies),
    fallback(Script::Knda, kKannadaFamilies),
    fallback(Script::Mlym, kMalayalamFamilies),
    fallback(Script::Gujr, kGujaratiFamilies),
    fallback(Script::Guru, kGurmukhiFamilies),
    fallback(Script::Orya, kOriyaFamilies),
    fallback(Script::Sinh, kSinhalaFamilies),
    fallback(Script::Khmr, kKhmerFamilies),
    fallback(Script::Laoo, kLaoFamilies),
    fallback(Script::Mymr, kMyanmarFamilies),
    fallback(Script::Tibt, kTibetanFamilies),
    fallback(Script::Ethi, kEthiopicFamilies),
};

struct GenericDefaults {
    const char* const* families;
    u32 count;
    GenericFamily fallback;
};

template <usize N> constexpr GenericDefaults generic(const char* const (&families)[N], GenericFamily fallback)
{
    return { families, static_cast<u32>(N), fallback };
}

constexpr GenericDefaults kGenericDefaults[] = {
    generic(kSerifFamilies, GenericFamily::SansSerif),
    generic(kSansFamilies, GenericFamily::Serif),
    generic(kMonospaceFamilies, GenericFamily::SansSerif),
    generic(kCursiveFamilies, GenericFamily::Serif),
    generic(kFantasyFamilies, GenericFamily::Serif),
    generic(kSystemUiFamilies, GenericFamily::SansSerif),
    generic(kUiSerifFamilies, GenericFamily::Serif),
    generic(kSystemUiFamilies, GenericFamily::SansSerif),
    generic(kUiMonospaceFamilies, GenericFamily::Monospace),
    generic(kUiRoundedFamilies, GenericFamily::SansSerif),
    generic(kEmojiFamilies, GenericFamily::SansSerif),
    generic(kMathFamilies, GenericFamily::Serif),
    generic(kFangsongFamilies, GenericFamily::Serif),
};

static_assert(sizeof(kGenericDefaults) / sizeof(kGenericDefaults[0]) == static_cast<usize>(GenericFamily::Count));

bool hasFontExtension(const char* name)
{
    usize length = strlen(name);
    if (length < 5 || name[length - 4] != '.')
        return false;
    char extension[4];
    for (int index = 0; index < 3; ++index) {
        char value = name[length - 3 + index];
        extension[index] = value >= 'A' && value <= 'Z' ? static_cast<char>(value + 32) : value;
    }
    extension[3] = 0;
    return !strcmp(extension, "ttf") || !strcmp(extension, "otf") || !strcmp(extension, "ttc") || !strcmp(extension, "otc");
}

enum class SlopeClass : u8 {
    Normal,
    Italic,
    Oblique,
};

SlopeClass slopeClass(const FontTraits& traits)
{
    if (traits.flags & (kFaceItalic | kFaceItalicAxis))
        return (traits.flags & kFaceOblique) && !(traits.flags & kFaceItalicAxis) ? SlopeClass::Oblique : SlopeClass::Italic;
    if ((traits.flags & kFaceOblique) || traits.slopeMax > 0)
        return SlopeClass::Oblique;
    return SlopeClass::Normal;
}

struct Rank {
    u32 tier;
    float distance;

    bool operator<(const Rank& other) const { return tier != other.tier ? tier < other.tier : distance < other.distance; }
    bool operator==(const Rank& other) const { return tier == other.tier && distance == other.distance; }
};

Rank stretchRank(const FontTraits& traits, float desired)
{
    if (desired >= traits.stretchMin && desired <= traits.stretchMax)
        return { 0, 0 };
    bool below = traits.stretchMax < desired;
    if (desired <= 100)
        return below ? Rank { 1, desired - traits.stretchMax } : Rank { 2, traits.stretchMin - desired };
    return below ? Rank { 2, desired - traits.stretchMax } : Rank { 1, traits.stretchMin - desired };
}

Rank slopeRank(const FontTraits& traits, const FontRequest& request)
{
    SlopeClass slope = slopeClass(traits);
    switch (request.slope) {
    case FontSlope::Normal:
        if (slope == SlopeClass::Normal)
            return { 0, 0 };
        if (slope == SlopeClass::Oblique)
            return { traits.slopeMin <= 0 ? 0u : 1u, traits.slopeMin <= 0 ? 0 : traits.slopeMin };
        return { 2, 0 };
    case FontSlope::Italic:
        if (slope == SlopeClass::Italic)
            return { 0, 0 };
        if (slope == SlopeClass::Oblique)
            return { 1, traits.slopeMax >= 11 ? 0 : 11 - traits.slopeMax };
        return { 2, 0 };
    case FontSlope::Oblique: {
        float angle = request.obliqueAngle;
        if (slope == SlopeClass::Oblique || (slope == SlopeClass::Normal && traits.slopeMax > 0)) {
            if (angle >= traits.slopeMin && angle <= traits.slopeMax)
                return { 0, 0 };
            if (angle >= 0)
                return traits.slopeMin > angle ? Rank { 1, traits.slopeMin - angle } : Rank { 2, angle - traits.slopeMax };
            return traits.slopeMax < angle ? Rank { 1, angle - traits.slopeMax } : Rank { 2, traits.slopeMin - angle };
        }
        if (slope == SlopeClass::Italic)
            return { 3, 0 };
        return { 4, 0 };
    }
    }
    return { 5, 0 };
}

Rank weightRank(const FontTraits& traits, float desired)
{
    if (desired >= traits.weightMin && desired <= traits.weightMax)
        return { 0, 0 };
    bool below = traits.weightMax < desired;
    if (desired >= 400 && desired <= 500) {
        if (!below && traits.weightMin <= 500)
            return { 1, traits.weightMin - desired };
        if (below)
            return { 2, desired - traits.weightMax };
        return { 3, traits.weightMin - desired };
    }
    if (desired < 400)
        return below ? Rank { 1, desired - traits.weightMax } : Rank { 2, traits.weightMin - desired };
    return below ? Rank { 2, desired - traits.weightMax } : Rank { 1, traits.weightMin - desired };
}

}

u32 hashFamilyName(StringView name)
{
    u32 hash = 2166136261u;
    for (usize index = 0; index < name.length(); ++index) {
        u8 value = static_cast<u8>(name[index]);
        if (value >= 'A' && value <= 'Z')
            value = static_cast<u8>(value + 32);
        hash = (hash ^ value) * 16777619u;
    }
    return hash;
}

bool shouldSynthesizeBold(const FontTraits& traits, const FontRequest& request)
{
    return request.weight >= 600 && traits.weightMax < 600;
}

bool shouldSynthesizeOblique(const FontTraits& traits, const FontRequest& request)
{
    return request.slope != FontSlope::Normal && slopeClass(traits) == SlopeClass::Normal && traits.slopeMax <= 0;
}

FontDatabase::FontDatabase()
{
    m_strings.push(0);
    for (i32& generic : m_generic)
        generic = -1;
}

FontDatabase::~FontDatabase() = default;

u32 FontDatabase::storeString(StringView value)
{
    u32 offset = static_cast<u32>(m_strings.size());
    m_strings.append(value.data(), value.length());
    m_strings.push(0);
    return offset;
}

StringView FontDatabase::string(u32 offset) const
{
    return StringView::fromCString(m_strings.data() + offset);
}

FamilyEntry* FontDatabase::familyFor(StringView name)
{
    u32 hash = hashFamilyName(name);
    u32* first = m_familyIndex.find(hash);
    if (first) {
        for (u32 family = *first; family != kNoFace; family = m_families[family].next) {
            if (string(m_families[family].name).equalsIgnoringAsciiCase(name))
                return &m_families[family];
        }
    }
    u32 index = static_cast<u32>(m_families.size());
    FamilyEntry& entry = m_families.emplace();
    entry.name = storeString(name);
    entry.next = first ? *first : kNoFace;
    m_familyIndex.set(hash, index);
    return &m_families[index];
}

void FontDatabase::registerFamily(StringView name, u32 face)
{
    if (name.isEmpty())
        return;
    FamilyEntry* family = familyFor(name);
    for (u32 existing : family->faces) {
        if (existing == face)
            return;
    }
    family->faces.push(face);
}

u32 FontDatabase::addFile(const char* path)
{
    platform::MappedFile file;
    if (!file.map(path, 256u << 20))
        return 0;
    u32 faces = sfntFaceCount(file.data(), file.size());
    if (faces > 64)
        faces = 64;
    u32 pathOffset = 0;
    u32 added = 0;
    for (u32 index = 0; index < faces; ++index) {
        SfntFont font;
        FaceDescription description;
        if (!font.open(file.data(), file.size(), index) || !describeFace(font, description) || !description.names[kFaceNameFamily][0])
            continue;
        if (!pathOffset)
            pathOffset = storeString(StringView::fromCString(path));
        u32 face = static_cast<u32>(m_faces.size());
        FaceEntry& entry = m_faces.emplace();
        entry.path = pathOffset;
        entry.index = index;
        entry.family = storeString(StringView::fromCString(description.names[kFaceNameTypographicFamily]));
        entry.fullName = storeString(StringView::fromCString(description.names[kFaceNameFull]));
        entry.postscriptName = storeString(StringView::fromCString(description.names[kFaceNamePostscript]));
        entry.traits = { description.weightMin, description.weightMax, description.weightDefault, description.stretchMin, description.stretchMax, description.stretchDefault, description.slopeMin, description.slopeMax, description.flags };
        registerFamily(StringView::fromCString(description.names[kFaceNameTypographicFamily]), face);
        registerFamily(StringView::fromCString(description.names[kFaceNameFamily]), face);
        ++added;
    }
    return added;
}

u32 FontDatabase::addDirectory(const char* path, u32 depth)
{
    struct Context {
        FontDatabase* database;
        const char* directory;
        u32 depth;
        u32 added;
    };
    Context context { this, path, depth, 0 };
    platform::listDirectory(
        path,
        [](const char* name, void* opaque) {
            Context& context = *static_cast<Context*>(opaque);
            if (name[0] == '.')
                return;
            char child[1024];
            int length = snprintf(child, sizeof(child), "%s/%s", context.directory, name);
            if (length <= 0 || static_cast<usize>(length) >= sizeof(child))
                return;
            if (hasFontExtension(name))
                context.added += context.database->addFile(child);
            else if (context.depth > 0)
                context.added += context.database->addDirectory(child, context.depth - 1);
        },
        &context);
    return context.added;
}

void FontDatabase::addPlatformFonts()
{
#if defined(__APPLE__)
    addDirectory("/System/Library/Fonts", 3);
    addDirectory("/Library/Fonts", 1);
#elif defined(__ANDROID__)
    addDirectory("/system/fonts", 2);
    addDirectory("/product/fonts", 2);
    addDirectory("/system_ext/fonts", 2);
    addDirectory("/apex/com.android.i18n/etc/fonts", 2);
#else
    addDirectory("/usr/share/fonts", 4);
    addDirectory("/usr/local/share/fonts", 3);
#endif
    for (u32 generic = 0; generic < static_cast<u32>(GenericFamily::Count); ++generic)
        setGenericFamily(static_cast<GenericFamily>(generic), kGenericDefaults[generic].families, kGenericDefaults[generic].count);
}

void FontDatabase::setGenericFamily(GenericFamily generic, const char* const* names, u32 count)
{
    i32& slot = m_generic[static_cast<u32>(generic)];
    slot = -1;
    for (u32 index = 0; index < count; ++index) {
        const FamilyEntry* family = findFamily(StringView::fromCString(names[index]));
        if (family) {
            slot = static_cast<i32>(family - m_families.data());
            return;
        }
    }
}

const FamilyEntry* FontDatabase::findFamily(StringView name) const
{
    const u32* first = m_familyIndex.find(hashFamilyName(name));
    if (!first)
        return nullptr;
    for (u32 family = *first; family != kNoFace; family = m_families[family].next) {
        if (string(m_families[family].name).equalsIgnoringAsciiCase(name))
            return &m_families[family];
    }
    return nullptr;
}

const FamilyEntry* FontDatabase::genericFamily(GenericFamily generic) const
{
    u32 current = static_cast<u32>(generic);
    for (u32 attempt = 0; attempt < 3 && current < static_cast<u32>(GenericFamily::Count); ++attempt) {
        if (m_generic[current] >= 0)
            return &m_families[static_cast<u32>(m_generic[current])];
        current = static_cast<u32>(kGenericDefaults[current].fallback);
    }
    return m_families.isEmpty() ? nullptr : &m_families[0];
}

const FaceEntry* FontDatabase::findLocal(StringView name) const
{
    for (const FaceEntry& face : m_faces) {
        if (string(face.fullName).equalsIgnoringAsciiCase(name) || string(face.postscriptName).equalsIgnoringAsciiCase(name))
            return &face;
    }
    return nullptr;
}

u32 FontDatabase::matchFace(const FamilyEntry& family, const FontRequest& request) const
{
    u32 count = static_cast<u32>(family.faces.size());
    if (!count)
        return kNoFace;
    u32 candidates[256];
    u32 remaining = 0;
    for (u32 index = 0; index < count && remaining < 256; ++index)
        candidates[remaining++] = family.faces[index];
    auto filter = [&](auto rankOf) {
        Rank best { ~0u, 0 };
        for (u32 index = 0; index < remaining; ++index) {
            Rank rank = rankOf(m_faces[candidates[index]].traits);
            if (rank < best)
                best = rank;
        }
        u32 kept = 0;
        for (u32 index = 0; index < remaining; ++index) {
            if (rankOf(m_faces[candidates[index]].traits) == best)
                candidates[kept++] = candidates[index];
        }
        remaining = kept;
    };
    filter([&](const FontTraits& traits) { return stretchRank(traits, request.stretch); });
    filter([&](const FontTraits& traits) { return slopeRank(traits, request); });
    filter([&](const FontTraits& traits) { return weightRank(traits, request.weight); });
    return candidates[0];
}

u32 FontDatabase::matchInFamilies(const char* const* names, u32 count, u32 code, const FontRequest& request)
{
    for (u32 index = 0; index < count; ++index) {
        const FamilyEntry* family = findFamily(StringView::fromCString(names[index]));
        if (!family)
            continue;
        u32 face = matchFace(*family, request);
        if (face == kNoFace)
            continue;
        Ref<FontFace> loaded = loadFace(face);
        if (loaded && loaded->covers(code))
            return face;
        for (u32 member : family->faces) {
            Ref<FontFace> other = loadFace(member);
            if (other && other->covers(code))
                return member;
        }
    }
    return kNoFace;
}

u32 FontDatabase::fallbackFace(u32 code, Script script, bool emoji, const FontRequest& request)
{
    u32 key = code | (emoji ? 0x80000000u : 0);
    if (const u32* cached = m_fallbackCache.find(key)) {
        if (*cached == kNoFace)
            return kNoFace;
        const FaceEntry& entry = m_faces[*cached];
        const FamilyEntry* family = findFamily(string(entry.family));
        if (family) {
            u32 face = matchFace(*family, request);
            if (face != kNoFace) {
                Ref<FontFace> loaded = loadFace(face);
                if (loaded && loaded->covers(code))
                    return face;
            }
        }
        return *cached;
    }
    u32 face = kNoFace;
    if (emoji)
        face = matchInFamilies(kEmojiFamilies, sizeof(kEmojiFamilies) / sizeof(kEmojiFamilies[0]), code, request);
    if (face == kNoFace) {
        for (const ScriptFallback& entry : kScriptFallbacks) {
            if (entry.script == script) {
                face = matchInFamilies(entry.families, entry.count, code, request);
                break;
            }
        }
    }
    if (face == kNoFace) {
        const FamilyEntry* sans = genericFamily(GenericFamily::SansSerif);
        if (sans) {
            u32 candidate = matchFace(*sans, request);
            Ref<FontFace> loaded = candidate == kNoFace ? Ref<FontFace>() : loadFace(candidate);
            if (loaded && loaded->covers(code))
                face = candidate;
        }
    }
    if (face == kNoFace)
        face = matchInFamilies(kSymbolFamilies, sizeof(kSymbolFamilies) / sizeof(kSymbolFamilies[0]), code, request);
    if (face == kNoFace && !emoji)
        face = matchInFamilies(kEmojiFamilies, sizeof(kEmojiFamilies) / sizeof(kEmojiFamilies[0]), code, request);
    if (face == kNoFace) {
        for (u32 candidate = 0; candidate < m_faces.size(); ++candidate) {
            Ref<FontFace> loaded = loadFace(candidate);
            if (loaded && loaded->covers(code)) {
                face = candidate;
                break;
            }
        }
    }
    if (m_fallbackCache.size() < 8192)
        m_fallbackCache.set(key, face);
    return face;
}

Ref<FontFace> FontDatabase::loadFace(u32 face)
{
    if (face >= m_faces.size())
        return {};
    if (Ref<FontFace>* loaded = m_loaded.find(face))
        return *loaded;
    const FaceEntry& entry = m_faces[face];
    Ref<FontData> data;
    if (Ref<FontData>* mapped = m_data.find(entry.path)) {
        data = *mapped;
    } else {
        data = FontData::mapFile(m_strings.data() + entry.path);
        if (!data)
            return {};
        m_data.set(entry.path, data);
    }
    Ref<FontFace> result = FontFace::create(move(data), entry.index);
    m_loaded.set(face, result);
    return result;
}

StringView FontDatabase::postscriptName(const FontFace& face) const
{
    StringView name;
    m_loaded.forEach([&](u32 index, const Ref<FontFace>& loaded) {
        if (loaded.get() == &face)
            name = string(m_faces[index].postscriptName);
    });
    return name;
}

}
