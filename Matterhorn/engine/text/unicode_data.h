#pragma once

#include "base/compiler.h"

namespace mh::text {

inline constexpr const char* kUnicodeVersion = "18.0.0";

enum class LineBreakClass : u8 {
    XX,
    BK,
    CR,
    LF,
    CM,
    NL,
    SG,
    WJ,
    ZW,
    GL,
    SP,
    ZWJ,
    B2,
    BA,
    BB,
    HY,
    CB,
    CL,
    CP,
    EX,
    IN,
    NS,
    OP,
    QU,
    IS,
    NU,
    PO,
    PR,
    SY,
    AI,
    AK,
    AL,
    AP,
    AS,
    CJ,
    EB,
    EM,
    H2,
    H3,
    HL,
    ID,
    JL,
    JV,
    JT,
    RI,
    SA,
    VF,
    VI,
    HH,
    Count,
};

enum class BidiClass : u8 {
    L,
    R,
    AL,
    EN,
    ES,
    ET,
    AN,
    CS,
    NSM,
    BN,
    B,
    S,
    WS,
    ON,
    LRE,
    LRO,
    RLE,
    RLO,
    PDF,
    LRI,
    RLI,
    FSI,
    PDI,
    Count,
};

enum class GraphemeBreak : u8 {
    XX,
    CR,
    LF,
    CN,
    EX,
    ZWJ,
    RI,
    PP,
    SM,
    L,
    V,
    T,
    LV,
    LVT,
    Count,
};

enum class EastAsianWidth : u8 {
    N,
    A,
    F,
    H,
    Na,
    W,
    Count,
};

enum class GeneralCategory : u8 {
    Cn,
    Lu,
    Ll,
    Lt,
    Lm,
    Lo,
    Mn,
    Mc,
    Me,
    Nd,
    Nl,
    No,
    Pc,
    Pd,
    Ps,
    Pe,
    Pi,
    Pf,
    Po,
    Sm,
    Sc,
    Sk,
    So,
    Zs,
    Zl,
    Zp,
    Cc,
    Cf,
    Cs,
    Co,
    Count,
};

enum class Script : u8 {
    Zzzz,
    Zyyy,
    Zinh,
    Latn,
    Grek,
    Cyrl,
    Armn,
    Hebr,
    Arab,
    Hani,
    Hira,
    Kana,
    Hang,
    Thai,
    Adlm,
    Aghb,
    Ahom,
    Armi,
    Avst,
    Bali,
    Bamu,
    Bass,
    Batk,
    Beng,
    Berf,
    Bhks,
    Bopo,
    Brah,
    Brai,
    Bugi,
    Buhd,
    Cakm,
    Cans,
    Cari,
    Cham,
    Cher,
    Chrs,
    Copt,
    Cpmn,
    Cprt,
    Deva,
    Diak,
    Dogr,
    Dsrt,
    Dupl,
    Egyp,
    Elba,
    Elym,
    Ethi,
    Gara,
    Geor,
    Glag,
    Gong,
    Gonm,
    Goth,
    Gran,
    Gujr,
    Gukh,
    Guru,
    Hano,
    Hatr,
    Hluw,
    Hmng,
    Hmnp,
    Hung,
    Ital,
    Java,
    Jurc,
    Kali,
    Kawi,
    Khar,
    Khmr,
    Khoj,
    Kits,
    Knda,
    Krai,
    Kthi,
    Lana,
    Laoo,
    Lepc,
    Limb,
    Lina,
    Linb,
    Lisu,
    Lyci,
    Lydi,
    Mahj,
    Maka,
    Mand,
    Mani,
    Marc,
    Medf,
    Mend,
    Merc,
    Mero,
    Mlym,
    Modi,
    Mong,
    Mroo,
    Mtei,
    Mult,
    Mymr,
    Nagm,
    Nand,
    Narb,
    Nbat,
    Newa,
    Nkoo,
    Nshu,
    Ogam,
    Olck,
    Onao,
    Orkh,
    Orya,
    Osge,
    Osma,
    Ougr,
    Palm,
    Pauc,
    Pcun,
    Perm,
    Phag,
    Phli,
    Phlp,
    Phnx,
    Plrd,
    Prti,
    Rjng,
    Rohg,
    Runr,
    Samr,
    Sarb,
    Saur,
    Seal,
    Sgnw,
    Shaw,
    Shrd,
    Sidd,
    Sidt,
    Sind,
    Sinh,
    Sogd,
    Sogo,
    Sora,
    Soyo,
    Sund,
    Sunu,
    Sylo,
    Syrc,
    Tagb,
    Takr,
    Tale,
    Talu,
    Taml,
    Tang,
    Tavt,
    Tayo,
    Telu,
    Tfng,
    Tglg,
    Thaa,
    Tibt,
    Tirh,
    Tnsa,
    Todr,
    Tols,
    Toto,
    Tutg,
    Ugar,
    Vaii,
    Vith,
    Wara,
    Wcho,
    Xpeo,
    Xsux,
    Yezi,
    Yiii,
    Zanb,
    Count,
};

enum class ConjunctBreak : u8 {
    None,
    Linker,
    Consonant,
    Extend,
};

enum class BracketType : u8 {
    None,
    Open,
    Close,
};

enum class JoiningType : u8 {
    U,
    C,
    D,
    L,
    R,
    T,
    Count,
};

enum class NfcQuickCheck : u8 {
    Yes,
    No,
    Maybe,
    Count,
};

enum class WordBreak : u8 {
    XX,
    CR,
    LF,
    NL,
    Extend,
    ZWJ,
    RI,
    FO,
    KA,
    HL,
    LE,
    SQ,
    DQ,
    MB,
    ML,
    MN,
    NU,
    EX,
    WSegSpace,
    Count,
};

enum class VerticalOrientation : u8 {
    R,
    U,
    Tu,
    Tr,
    Count,
};

namespace detail {
inline constexpr u32 kPropertyBlockBits = 4;
inline constexpr u32 kPropertyMiddleBits = 5;
inline constexpr u32 kScriptBlockBits = 7;
extern const u16 kPropertyIndex[2176];
extern const u16 kPropertyMiddle[4096];
extern const u16 kPropertyBlocks[17952];
extern const u32 kPropertyRecords[604];
extern const u32 kPropertyExtras[604];
extern const u16 kScriptIndex[8704];
extern const u8 kScriptBlocks[33536];
}

MH_ALWAYS_INLINE u32 unicodeRecord(u32 code)
{
    if (code >= 0x110000)
        code = 0xfffd;
    u32 middle = detail::kPropertyIndex[code >> (detail::kPropertyBlockBits + detail::kPropertyMiddleBits)];
    u32 block = detail::kPropertyMiddle[(middle << detail::kPropertyMiddleBits) | ((code >> detail::kPropertyBlockBits) & ((1u << detail::kPropertyMiddleBits) - 1))];
    return detail::kPropertyBlocks[(block << detail::kPropertyBlockBits) | (code & ((1u << detail::kPropertyBlockBits) - 1))];
}

MH_ALWAYS_INLINE u32 unicodeProperties(u32 code) { return detail::kPropertyRecords[unicodeRecord(code)]; }
MH_ALWAYS_INLINE u32 unicodeExtras(u32 code) { return detail::kPropertyExtras[unicodeRecord(code)]; }

MH_ALWAYS_INLINE LineBreakClass lineBreakClass(u32 code) { return static_cast<LineBreakClass>(unicodeProperties(code) & 63); }
MH_ALWAYS_INLINE BidiClass bidiClass(u32 code) { return static_cast<BidiClass>((unicodeProperties(code) >> 6) & 31); }
MH_ALWAYS_INLINE GraphemeBreak graphemeBreak(u32 code) { return static_cast<GraphemeBreak>((unicodeProperties(code) >> 11) & 15); }
MH_ALWAYS_INLINE EastAsianWidth eastAsianWidth(u32 code) { return static_cast<EastAsianWidth>((unicodeProperties(code) >> 15) & 7); }
MH_ALWAYS_INLINE GeneralCategory generalCategory(u32 code) { return static_cast<GeneralCategory>((unicodeProperties(code) >> 18) & 31); }
MH_ALWAYS_INLINE bool isExtendedPictographic(u32 code) { return (unicodeProperties(code) >> 23) & 1; }
MH_ALWAYS_INLINE bool isEmojiPresentation(u32 code) { return (unicodeProperties(code) >> 24) & 1; }
MH_ALWAYS_INLINE bool isEmoji(u32 code) { return (unicodeProperties(code) >> 25) & 1; }
MH_ALWAYS_INLINE ConjunctBreak conjunctBreak(u32 code) { return static_cast<ConjunctBreak>((unicodeProperties(code) >> 26) & 3); }
MH_ALWAYS_INLINE BracketType bracketType(u32 code) { return static_cast<BracketType>((unicodeProperties(code) >> 28) & 3); }
MH_ALWAYS_INLINE bool isBidiMirrored(u32 code) { return (unicodeProperties(code) >> 30) & 1; }
MH_ALWAYS_INLINE bool isDefaultIgnorable(u32 code) { return (unicodeProperties(code) >> 31) & 1; }
MH_ALWAYS_INLINE u8 combiningClass(u32 code) { return static_cast<u8>(unicodeExtras(code)); }
MH_ALWAYS_INLINE NfcQuickCheck nfcQuickCheck(u32 code) { return static_cast<NfcQuickCheck>((unicodeExtras(code) >> 8) & 3); }
MH_ALWAYS_INLINE JoiningType joiningType(u32 code) { return static_cast<JoiningType>((unicodeExtras(code) >> 10) & 7); }
MH_ALWAYS_INLINE WordBreak wordBreak(u32 code) { return static_cast<WordBreak>((unicodeExtras(code) >> 13) & 31); }
MH_ALWAYS_INLINE VerticalOrientation verticalOrientation(u32 code) { return static_cast<VerticalOrientation>((unicodeExtras(code) >> 18) & 3); }

MH_ALWAYS_INLINE Script script(u32 code)
{
    if (code >= 0x110000)
        return Script::Zzzz;
    u32 block = detail::kScriptIndex[code >> detail::kScriptBlockBits];
    return static_cast<Script>(detail::kScriptBlocks[(block << detail::kScriptBlockBits) | (code & ((1u << detail::kScriptBlockBits) - 1))]);
}

u32 scriptExtensions(u32 code, Script* scripts, u32 capacity);
u32 mirroredCodePoint(u32 code);
u32 pairedBracket(u32 code);
u32 toLower(u32 code);
u32 toUpper(u32 code);
u32 toTitle(u32 code);
u32 specialUpper(u32 code, u32* output);
u32 specialLower(u32 code, u32* output);
u32 specialTitle(u32 code, u32* output);
const char* scriptTag(Script script);
u32 canonicalDecomposition(u32 code, const u32*& data);
u32 primaryComposite(u32 first, u32 second);

}
