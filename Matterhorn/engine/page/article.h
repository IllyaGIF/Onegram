#pragma once

#include "base/hash_map.h"
#include "dom/element.h"
#include "net/url.h"
#include "style/computed_style.h"

namespace mh::page {

class Content;

struct ReaderStyle {
    static constexpr i32 kLargestStep = 2;

    i32 textStep { 0 };
    bool dark { false };

    bool operator==(const ReaderStyle&) const = default;
};

class ArticleParser {
public:
    explicit ArticleParser(Content& content);

    bool find();
    void write(const ReaderStyle& style, Vector<char>& output);

private:
    using Text = Vector<char>;

    static constexpr u32 kNone = ~0u;
    static constexpr u32 kMaximumDepth = 256;

    struct Block {
        dom::Element* element;
        u32 parent;
        float text { 0 };
        float linkedText { 0 };
        float weight { 0 };
        u32 paragraphs { 0 };
        u32 headings { 0 };
        bool ownParagraph { false };
        bool dropped { false };
    };

    struct Picture {
        net::Url url;
        float width { 0 };
        float height { 0 };
        bool small { false };
    };

    enum class Pieces : u8 {
        All,
        WithoutTime,
        Links,
        Rest,
    };

    struct Details {
        dom::Element* author { nullptr };
        dom::Element* authorHint { nullptr };
        dom::Element* date { nullptr };
        bool finished { false };
    };

    bool isSkipped(dom::Element* element) const;
    bool isRevealed(dom::Element* element) const;
    bool isDropped(dom::Element* element) const;
    const Block* blockOf(dom::Element* element) const;
    bool answersQuery() const;
    bool describesProduct() const;
    void collectControlledSections();
    void measure(dom::Element* element, u32 block, bool linked, u32 depth);
    void weigh(Block& block) const;
    void sumBlocks();
    void dropSurroundings();
    void dropCards();
    bool leadsElsewhere(dom::Element* heading) const;
    bool selectRoot();
    void selectTitle();
    void findDetails(dom::Element* element, Details& details, u32 depth);
    void selectDetails();
    void collectFragments(dom::Element* element);
    bool isPageFragment(const net::Url& url) const;

    void readText(dom::Element* element, Text& output, Pieces pieces = Pieces::All, bool linked = false, u32 depth = 0) const;
    StringView metaContent(StringView name) const;
    bool pictureOf(dom::Element* element, Picture& picture) const;
    bool holdsBlock(dom::Element* element, u32 depth) const;
    bool isLinkList(const Block& block) const;

    void writeHeader();
    void writeLead(dom::Element* element, bool& started, bool& finished, u32 depth);
    void writeChildren(dom::Element* element, u32 depth);
    void writeElement(dom::Element* element, u32 depth);
    void writeText(StringView text);
    void writeVerbatim(dom::Element* element, u32 depth);
    void writePicture(dom::Element* element);
    void writeInline(StringView tag, dom::Element* element, u32 depth);
    void writeLink(dom::Element* element, u32 depth);
    void writeGroup(StringView tag, dom::Element* element, u32 depth, StringView attributes = {});
    void writeFigure(dom::Element* element, u32 depth);
    void writeHeading(u32 level, dom::Element* element, u32 depth);
    void writeList(StringView tag, dom::Element* element, u32 depth);
    void writeTable(dom::Element* element, u32 depth);
    void writeTableParts(dom::Element* element, u32 depth);
    void openParagraph();
    void closeParagraph();
    void put(StringView text) { m_output->append(text.data(), text.length()); }
    void putEscaped(StringView text);
    void putAnchor();

    Content& m_content;
    Vector<Block, Pool::Dom> m_blocks;
    HashMap<dom::Element*, u32, DefaultHash<dom::Element*>, Pool::Dom> m_blockIndex;
    Vector<StringView, Pool::Dom> m_controlledSections;
    Vector<net::Url, Pool::Dom> m_fragments;
    Vector<net::Url, Pool::Dom> m_pictures;
    u32 m_root { kNone };
    dom::Element* m_titleElement { nullptr };
    Text m_title;
    dom::Element* m_authorElement { nullptr };
    Text m_author;
    dom::Element* m_dateElement { nullptr };
    Text m_date;
    Vector<char>* m_output { nullptr };
    StringView m_anchor;
    usize m_ink { 0 };
    usize m_lastHeading { 0 };
    usize m_lastHeadingInk { 0 };
    u32 m_inlineDepth { 0 };
    bool m_started { true };
    bool m_introduced { false };
    bool m_plainText { false };
    bool m_paragraphOpen { false };
    bool m_spacePending { false };
    bool m_lineStarted { false };
};

}
