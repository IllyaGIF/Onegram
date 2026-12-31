#include "text/font_cascade.h"

#include "text/shaper.h"

#include "base/hash.h"
#include "base/memory.h"
#include "platform/trace.h"

#include <string.h>

namespace mh::text {

namespace {

u32 floatBits(float value)
{
    u32 bits;
    memcpy(&bits, &value, sizeof(bits));
    return bits;
}

u32 hashRequest(const FontRequest& request)
{
    u32 hash = floatBits(request.weight);
    hash = combineHash(hash, floatBits(request.stretch));
    hash = combineHash(hash, static_cast<u32>(request.slope));
    return combineHash(hash, floatBits(request.obliqueAngle));
}

bool sameRequest(const FontRequest& a, const FontRequest& b)
{
    return a.weight == b.weight && a.stretch == b.stretch && a.slope == b.slope && a.obliqueAngle == b.obliqueAngle;
}

}

bool FontDescription::addFamily(StringView name)
{
    if (familyCount >= kMaxFamilies || name.isEmpty() || name.length() > 255 || namesLength + name.length() > sizeof(names))
        return false;
    FontFamilyName& family = families[familyCount++];
    family.hash = hashFamilyName(name);
    family.offset = namesLength;
    family.length = static_cast<u8>(name.length());
    family.generic = false;
    family.genericFamily = GenericFamily::SansSerif;
    memcpy(names + namesLength, name.data(), name.length());
    namesLength = static_cast<u16>(namesLength + name.length());
    return true;
}

bool FontDescription::addGeneric(GenericFamily generic)
{
    if (familyCount >= kMaxFamilies)
        return false;
    FontFamilyName& family = families[familyCount++];
    family.hash = static_cast<u32>(generic) + 1;
    family.offset = namesLength;
    family.length = 0;
    family.generic = true;
    family.genericFamily = generic;
    return true;
}

bool FontDescription::addFeature(u32 tag, u32 value)
{
    for (u32 index = 0; index < featureCount; ++index) {
        if (features[index].tag == tag) {
            features[index].value = value;
            return true;
        }
    }
    if (featureCount >= kMaxFeatures)
        return false;
    features[featureCount++] = { tag, value };
    return true;
}

bool FontDescription::addVariation(u32 tag, float value)
{
    for (u32 index = 0; index < variationCount; ++index) {
        if (variations[index].tag == tag) {
            variations[index].value = value;
            return true;
        }
    }
    if (variationCount >= kMaxVariations)
        return false;
    variations[variationCount++] = { tag, value };
    return true;
}

void FontDescription::setLanguage(StringView tag)
{
    usize length = tag.length() < sizeof(language) - 1 ? tag.length() : sizeof(language) - 1;
    memset(language, 0, sizeof(language));
    for (usize index = 0; index < length; ++index) {
        char value = tag[index];
        language[index] = value >= 'A' && value <= 'Z' ? static_cast<char>(value + 32) : value;
    }
}

u32 FontDescription::hash() const
{
    u32 hash = combineHash(familyCount, floatBits(size));
    for (u32 index = 0; index < familyCount; ++index)
        hash = combineHash(hash, families[index].hash);
    hash = combineHash(hash, hashRequest(request));
    hash = combineHash(hash, synthesis | (opticalSizing ? 0x100u : 0));
    for (u32 index = 0; index < featureCount; ++index)
        hash = combineHash(combineHash(hash, features[index].tag), features[index].value);
    for (u32 index = 0; index < variationCount; ++index)
        hash = combineHash(combineHash(hash, variations[index].tag), floatBits(variations[index].value));
    return combineHash(hash, hashBytes(language, strlen(language)));
}

bool FontDescription::operator==(const FontDescription& other) const
{
    if (familyCount != other.familyCount || featureCount != other.featureCount || variationCount != other.variationCount || synthesis != other.synthesis || opticalSizing != other.opticalSizing || size != other.size || !sameRequest(request, other.request) || strcmp(language, other.language))
        return false;
    for (u32 index = 0; index < familyCount; ++index) {
        if (families[index].generic != other.families[index].generic)
            return false;
        if (families[index].generic ? families[index].genericFamily != other.families[index].genericFamily : familyName(index) != other.familyName(index))
            return false;
    }
    for (u32 index = 0; index < featureCount; ++index) {
        if (features[index].tag != other.features[index].tag || features[index].value != other.features[index].value)
            return false;
    }
    for (u32 index = 0; index < variationCount; ++index) {
        if (variations[index].tag != other.variations[index].tag || variations[index].value != other.variations[index].value)
            return false;
    }
    return true;
}

void FontCascade::destroy(FontCascade* cascade)
{
    destroyAt(cascade);
    memory::deallocate(Pool::Font, cascade, sizeof(FontCascade));
}

bool FontCascade::isStale() const
{
    return m_selector && m_selector->generation() != m_generation;
}

Font* FontCascade::fontForFace(Ref<FontFace> face)
{
    if (!face)
        return nullptr;
    for (Ref<Font>& font : m_fallbacks) {
        if (&font->face() == face.get())
            return font.get();
    }
    Ref<Font> font = m_context->font(move(face), m_description);
    if (!font)
        return nullptr;
    Font* result = font.get();
    m_fallbacks.push(move(font));
    return result;
}

Font* FontCascade::resolveSlot(u32 index)
{
    Slot& slot = m_slots[index];
    if (slot.resolved)
        return slot.font.get();
    slot.resolved = true;
    const FontFamilyName& name = m_description.families[index];
    if (!name.generic && m_selector && m_selector->hasFamily(m_description.familyName(index))) {
        slot.web = true;
        return nullptr;
    }
    FontDatabase& database = m_context->database();
    const FamilyEntry* family = name.generic ? database.genericFamily(name.genericFamily) : database.findFamily(m_description.familyName(index));
    if (!family)
        return nullptr;
    u32 face = database.matchFace(*family, m_description.request);
    if (face == kNoFace)
        return nullptr;
    slot.face = database.loadFace(face);
    if (slot.face)
        slot.font = m_context->font(slot.face, m_description);
    return slot.font.get();
}

Font* FontCascade::primaryFont()
{
    if (m_primary)
        return m_primary.get();
    for (u32 index = 0; index < m_description.familyCount; ++index) {
        Font* font = resolveSlot(index);
        if (!font && m_slots[index].web) {
            Ref<FontFace> face = m_selector->selectFace(m_description.familyName(index), m_description.request, ' ');
            font = fontForFace(move(face));
        }
        if (font) {
            m_primary = Ref<Font>::retain(font);
            return font;
        }
    }
    FontDatabase& database = m_context->database();
    const FamilyEntry* family = database.genericFamily(GenericFamily::SansSerif);
    if (!family)
        return nullptr;
    u32 face = database.matchFace(*family, m_description.request);
    Font* font = face == kNoFace ? nullptr : fontForFace(database.loadFace(face));
    if (font)
        m_primary = Ref<Font>::retain(font);
    return font;
}

bool FontCascade::fontCovers(Font* font, const u32* codes, u32 count) const
{
    for (u32 index = 0; index < count; ++index) {
        u32 code = codes[index];
        if (isDefaultIgnorable(code))
            continue;
        if (!font->glyphFor(code))
            return false;
    }
    return true;
}

Font* FontCascade::leadingFont()
{
    for (u32 index = 0; index < m_description.familyCount; ++index) {
        Font* font = resolveSlot(index);
        if (font || m_slots[index].web)
            return font;
    }
    return nullptr;
}

Font* FontCascade::fontForCluster(const u32* codes, u32 count, bool emojiPresentation)
{
    u32 base = codes[0];
    for (u32 index = 0; index < count; ++index) {
        if (!isDefaultIgnorable(codes[index])) {
            base = codes[index];
            break;
        }
    }
    Font* partial = nullptr;
    FontDatabase& database = m_context->database();
    const auto familyFont = [&](u32 index) {
        Font* font = resolveSlot(index);
        return font || !m_slots[index].web ? font : fontForFace(m_selector->selectFace(m_description.familyName(index), m_description.request, base));
    };
    if (emojiPresentation) {
        for (u32 index = 0; index < m_description.familyCount; ++index) {
            Font* font = familyFont(index);
            if (font && (font->face().traits().flags & kFaceColor) && fontCovers(font, codes, count))
                return font;
        }
        u32 face = database.fallbackFace(base, script(base), true, m_description.request);
        if (face != kNoFace) {
            Font* font = fontForFace(database.loadFace(face));
            if (font && (font->face().traits().flags & kFaceColor) && font->glyphFor(base))
                return font;
        }
    }
    for (u32 index = 0; index < m_description.familyCount; ++index) {
        Font* font = familyFont(index);
        if (!font)
            continue;
        if (fontCovers(font, codes, count))
            return font;
        if (!partial && font->glyphFor(base))
            partial = font;
    }
    Font* primary = primaryFont();
    if (primary && fontCovers(primary, codes, count))
        return primary;
    u32 face = database.fallbackFace(base, script(base), emojiPresentation, m_description.request);
    if (face != kNoFace) {
        Font* font = fontForFace(database.loadFace(face));
        if (font && fontCovers(font, codes, count))
            return font;
        if (font && !partial && font->glyphFor(base))
            partial = font;
    }
    return partial ? partial : primary;
}

FontContext::FontContext()
    : m_shaper(constructAt<Shaper>(memory::allocate(Pool::Font, sizeof(Shaper))))
{
}

FontContext::~FontContext()
{
    m_platformFontLoader.join();
    destroyAt(m_shaper);
    memory::deallocate(Pool::Font, m_shaper, sizeof(Shaper));
}

void FontContext::loadPlatformFonts(void* database)
{
    platform::trace::Scope timing("fonts.load", 0, {}, true);
    static_cast<FontDatabase*>(database)->addPlatformFonts();
}

void FontContext::preloadPlatformFonts()
{
    if (m_platformFontsStarted)
        return;
    m_platformFontsStarted = true;
    if (!m_platformFontLoader.start(&loadPlatformFonts, &m_database, 0, "matterhorn.font"))
        loadPlatformFonts(&m_database);
}

FontDatabase& FontContext::database()
{
    m_platformFontLoader.join();
    return m_database;
}

Ref<Font> FontContext::font(Ref<FontFace> face, const FontDescription& description)
{
    if (!face)
        return {};
    const FontTraits& traits = face->traits();
    u8 synthesis = 0;
    if ((description.synthesis & kAllowSyntheticBold) && shouldSynthesizeBold(traits, description.request))
        synthesis |= kSyntheticBold;
    if ((description.synthesis & kAllowSyntheticOblique) && shouldSynthesizeOblique(traits, description.request))
        synthesis |= kSyntheticOblique;
    FontVariation variations[kMaxVariations + 1];
    u32 variationCount = 0;
    if (description.opticalSizing && (traits.flags & kFaceVariable))
        variations[variationCount++] = { makeTag('o', 'p', 's', 'z'), description.size };
    for (u32 index = 0; index < description.variationCount; ++index)
        variations[variationCount++] = description.variations[index];
    u32 hash = combineHash(static_cast<u32>(reinterpret_cast<uptr>(face.get())), floatBits(description.size));
    hash = combineHash(hash, hashRequest(description.request));
    hash = combineHash(hash, synthesis);
    for (u32 index = 0; index < variationCount; ++index)
        hash = combineHash(combineHash(hash, variations[index].tag), floatBits(variations[index].value));
    for (CachedFont& cached : m_fonts) {
        if (cached.key.face == face.get() && cached.key.descriptionHash == hash && cached.key.size == floatBits(description.size) && cached.key.synthesis == synthesis && sameRequest(cached.request, description.request))
            return cached.font;
    }
    Ref<Font> created = Font::create(face, description.size, description.request, synthesis, variations, variationCount);
    if (!created)
        return {};
    CachedFont& entry = m_fonts.emplace();
    entry.key = { face.get(), hash, floatBits(description.size), synthesis };
    entry.font = created;
    entry.request = description.request;
    return created;
}

Ref<FontCascade> FontContext::cascade(const FontDescription& description, FontSelector* selector)
{
    u32 hash = description.hash();
    Vector<Ref<FontCascade>, Pool::Font>& bucket = *m_cascades.add(hash).value;
    for (usize index = 0; index < bucket.size(); ++index) {
        Ref<FontCascade>& cached = bucket[index];
        if (cached->m_selector == selector && cached->m_description == description) {
            if (cached->isStale()) {
                bucket.removeUnordered(index);
                break;
            }
            return cached;
        }
    }
    FontCascade* cascade = constructAt<FontCascade>(memory::allocate(Pool::Font, sizeof(FontCascade)));
    cascade->m_context = this;
    cascade->m_selector = selector;
    cascade->m_generation = selector ? selector->generation() : 0;
    cascade->m_description = description;
    Ref<FontCascade> result = Ref<FontCascade>::adopt(cascade);
    bucket.push(result);
    return result;
}

void FontContext::removeSelector(FontSelector* selector)
{
    m_cascades.forEach([selector](u32, Vector<Ref<FontCascade>, Pool::Font>& bucket) {
        for (usize index = bucket.size(); index > 0; --index) {
            if (bucket[index - 1]->m_selector == selector)
                bucket.removeUnordered(index - 1);
        }
    });
}

void FontContext::purge()
{
    m_shaper->clearCache();
    m_cascades.forEach([](u32, Vector<Ref<FontCascade>, Pool::Font>& bucket) {
        for (usize index = bucket.size(); index > 0; --index) {
            if (bucket[index - 1]->refCount == 1)
                bucket.removeUnordered(index - 1);
        }
    });
    for (usize index = m_fonts.size(); index > 0; --index) {
        if (m_fonts[index - 1].font->refCount == 1)
            m_fonts.removeUnordered(index - 1);
    }
}

}
