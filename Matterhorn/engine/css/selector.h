#pragma once

#include "base/arena.h"
#include "base/atom.h"
#include "css/syntax.h"

namespace mh::css {

enum class SimpleKind : u8 {
    Universal,
    Tag,
    Id,
    Class,
    Attribute,
    PseudoClass,
    Nesting,
    Part,
};

enum class AttributeMatch : u8 {
    Exists,
    Equals,
    Includes,
    DashMatch,
    Prefix,
    Suffix,
    Substring,
};

enum class PseudoClass : u8 {
    Root,
    Host,
    Empty,
    FirstChild,
    LastChild,
    OnlyChild,
    FirstOfType,
    LastOfType,
    OnlyOfType,
    NthChild,
    NthLastChild,
    NthOfType,
    NthLastOfType,
    Not,
    Is,
    Where,
    Has,
    Link,
    AnyLink,
    Visited,
    Hover,
    Active,
    Focus,
    FocusVisible,
    FocusWithin,
    Target,
    Checked,
    Disabled,
    Enabled,
    Required,
    Optional,
    ReadOnly,
    ReadWrite,
    PlaceholderShown,
    Default,
    Indeterminate,
    Valid,
    Invalid,
    InRange,
    OutOfRange,
    Lang,
    Dir,
    Scope,
    Defined,
    Autofill,
    Playing,
    Paused,
    Fullscreen,
    FullscreenAncestor,
    Modal,
    PopoverOpen,
    State,
    Past,
    Future,
};

enum class PseudoElement : u8 {
    None,
    Before,
    After,
    FirstLine,
    FirstLetter,
    Marker,
    Placeholder,
    Selection,
    Backdrop,
    FileSelectorButton,
    Cue,
};

enum class Combinator : u8 {
    None,
    Descendant,
    Child,
    NextSibling,
    SubsequentSibling,
};

enum class InnerSubject : u8 {
    None,
    Slotted,
    Part,
};

struct SelectorList;

struct SimpleSelector {
    const SelectorList* list;
    StringView value;
    Atom name;
    Atom atom;
    i32 a;
    i32 b;
    SimpleKind kind;
    u8 detail;
    bool caseInsensitive;
    bool htmlCaseInsensitive;
    bool anyNamespace;
};

struct Compound {
    u16 first;
    u16 count;
    Combinator combinator;
};

struct Selector {
    const Compound* compounds;
    const SimpleSelector* simples;
    u32 specificity;
    u32 ancestorHashes[4];
    u16 compoundCount;
    PseudoElement pseudoElement;
    bool relative;
    Combinator leadingCombinator;
    InnerSubject innerSubject;
    const SelectorList* cueList;
    const SelectorList* innerList;
};

struct SelectorList {
    const Selector* selectors;
    u32 count;
};

struct SelectorParseContext {
    Arena& arena;
    AtomTable& atoms;
    const SelectorList* parent { nullptr };
    const Vector<Atom, Pool::Style>* namespacePrefixes { nullptr };
    bool nested { false };
    bool scoped { false };
};

PseudoElement pseudoElementForName(StringView);
StringView pseudoElementName(PseudoElement);

const SelectorList* parseSelectorList(const TokenList& tokens, TokenRange range, SelectorParseContext& context);
const SelectorList* parseRelativeSelectorList(const TokenList& tokens, TokenRange range, SelectorParseContext& context);
bool parseNth(const TokenList& tokens, TokenRange range, i32& a, i32& b);

u32 maximumSpecificity(const SelectorList& list);

constexpr u32 kBloomTagSalt = 0x9e3779b9u;
constexpr u32 kBloomIdSalt = 0x85ebca6bu;
constexpr u32 kBloomClassSalt = 0xc2b2ae35u;

constexpr u32 specificityA = 1u << 20;
constexpr u32 specificityB = 1u << 10;
constexpr u32 specificityC = 1u;

}
