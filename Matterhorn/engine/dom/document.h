#pragma once

#include "base/hash_map.h"
#include "base/arena.h"
#include "base/atom.h"
#include "base/utf8.h"
#include "dom/element.h"

#include <lexbor/encoding/encoding.h>
#include <lexbor/html/interfaces/document.h>
#include <lexbor/html/tokenizer.h>

namespace mh::dom {

void resetHtmlDocumentTree(lxb_html_document_t* document);

void initializeMemory();

class Document {
public:
    explicit Document(AtomTable& atoms);
    ~Document();

    Document(const Document&) = delete;
    Document& operator=(const Document&) = delete;

    void setScripting(bool scripting) { m_scripting = scripting; }
    bool beginXml(StringView transportCharset);
    bool isXml() const { return m_document && m_document->dom_document.type == LXB_DOM_DOCUMENT_DTYPE_XML; }
    bool begin(StringView transportCharset = StringView(), StringView fallbackCharset = StringView());
    bool restartHtmlParser();
    bool append(const u8* data, usize length);
    bool finish();
    void pauseForScripts() { m_pauseForScripts = true; }
    Element* pausedScript() const { return m_pausedScript; }
    bool pumpParser(usize leave = 0, bool canFinish = true);
    bool insertMarkup(StringView html, usize leave);
    usize pendingMarkup() const { return m_pendingMarkup.size() - m_parserOffset; }
    bool parserHasInput() const { return m_parserOffset < m_pendingMarkup.size(); }
    bool parserEnded() const { return m_parserEnded; }
    using ParserElementHook = Element* (*)(void*, Element*, StringView, bool, lxb_html_token_t*);
    void setParserElementHook(ParserElementHook hook, void* context) { m_parserElementHook = hook; m_parserElementContext = context; }
    Vector<Element*, Pool::Dom> takeParserElements() { return move(m_parserElements); }
    bool parse(StringView html);
    bool parseInert(lxb_html_document_t& target, const u8* bytes, usize length, StringView charset);
    static bool decodeText(const u8* bytes, usize length, StringView charset, Vector<u8, Pool::Dom>& output);

    lxb_html_document_t* raw() { return m_document; }
    Node* root() const { return &m_document->dom_document.node; }
    Element* documentElement() const;
    bool quirks() const;
    StringView encodingName() const;
    AtomTable& atoms() { return m_atoms; }

    using DataReleaser = void (*)(ElementData& data, void* context);

    void setDataReleaser(DataReleaser releaser, void* context);
    using FormStateResolver = u32 (*)(void*, Element*);
    void setFormStateResolver(FormStateResolver resolver, void* context) { m_formStateResolver = resolver; m_formStateContext = context; }
    u32 formState(Element* element) { return m_formStateResolver ? m_formStateResolver(m_formStateContext, element) : 0; }
    ElementData* ensureData(Element* element);
    void refreshElement(Element* element);
    void refreshSubtree(Node* node);
    bool hasShadowRoots() const { return m_hasShadowRoots; }
    Element* manualSlot(Node* node) const;
    const Vector<Node*, Pool::Dom>* manualSlotNodes(Element* slot) const;
    void assignSlotNodes(Element* slot, Vector<Node*, Pool::Dom>&& nodes);
    void noteShadowRoot() { m_hasShadowRoots = true; }
    usize elementCount() const { return m_elementData.size(); }
    u32 layoutEpoch() const { return m_layoutEpoch; }
    void advanceLayoutEpoch()
    {
        ++m_layoutEpoch;
        m_layoutTreeInvalid = false;
    }
    void invalidateLayoutTree() { m_layoutTreeInvalid = true; }
    bool layoutTreeInvalid() const { return m_layoutTreeInvalid; }
    void noteLayoutChange(Node* node) { dom::noteLayoutChange(node, m_layoutEpoch); }
    void noteLayoutInsertion(Node* node) { dom::noteLayoutInsertion(node, m_layoutEpoch); }
    void setModal(Element* element, bool modal);
    void pruneTopLayer();
    const Vector<Element*, Pool::Dom>& topLayer() const { return m_topLayer; }

private:
    bool beginParser();
    static lxb_html_token_t* parserToken(lxb_html_tokenizer_t*, lxb_html_token_t*, void*);
    static Element* parserElement(lxb_html_tree_t*, Element*, lxb_html_token_t*, bool, void*);
    void restoreParserCallback();
    bool resolveEncoding();
    bool startDecoding(const lxb_encoding_data_t* encoding);
    bool feed(const u8* data, usize length);
    bool feedUtf8(const u8* data, usize length);
    void setClasses(ElementData& data, StringView value);
    void releaseClasses(ElementData& data);

    Vector<Element*, Pool::Dom> m_topLayer;
    HashMap<Node*, Element*, DefaultHash<Node*>, Pool::Dom> m_manualSlots;
    HashMap<Element*, Vector<Node*, Pool::Dom>, DefaultHash<Element*>, Pool::Dom> m_manualSlotNodes;
    AtomTable& m_atoms;
    Arena m_arena;
    lxb_html_document_t* m_document { nullptr };
    const lxb_encoding_data_t* m_encoding { nullptr };
    lxb_encoding_decode_t m_decoder {};
    Utf8Decoder m_utf8;
    Vector<u8, Pool::Dom> m_sniffBuffer;
    Vector<char> m_xmlEncoding;
    Vector<u8, Pool::Dom> m_output;
    Vector<u8, Pool::Dom> m_pendingMarkup;
    usize m_parserOffset { 0 };
    Element* m_pausedScript { nullptr };
    bool m_pauseForScripts { false };
    bool m_parserEnded { false };
    bool m_inputEnded { false };
    StringView m_transport;
    StringView m_fallback;
    DataReleaser m_releaser { nullptr };
    void* m_releaserContext { nullptr };
    FormStateResolver m_formStateResolver { nullptr };
    void* m_formStateContext { nullptr };
    Vector<ElementData*, Pool::Dom> m_elementData;
    lxb_html_tokenizer_token_f m_parserCallback { nullptr };
    void* m_parserContext { nullptr };
    Vector<Node*, Pool::Dom> m_parserTemplates;
    Vector<Element*, Pool::Dom> m_parserElements;
    HashMap<Element*, Element*, DefaultHash<Element*>, Pool::Dom> m_parserTokenElements;
    Vector<Element*, Pool::Dom> m_parserTokenSnapshots;
    ParserElementHook m_parserElementHook { nullptr };
    void* m_parserElementContext { nullptr };
    u32 m_layoutEpoch { 1 };
    bool m_layoutTreeInvalid { true };
    bool m_hasShadowRoots { false };
    bool m_scripting { false };
    bool m_sniffing { false };
    bool m_started { false };
    bool m_failed { false };
    bool m_ownsDocument { true };
};

}
