#pragma once

#include "base/hash_map.h"
#include "base/arena.h"
#include "base/atom.h"
#include "base/utf8.h"
#include "dom/element.h"
#include "dom/meta_charset.h"
#include "dom/node_release.h"
#include "dom/text_decoder.h"

#include <lexbor/html/interfaces/document.h>
#include <lexbor/html/tokenizer.h>

namespace mh::dom {

void resetHtmlDocumentTree(lxb_html_document_t* document);

void initializeMemory();

struct ParserMove {
    Node* target;
    Node* node;
    Node* previous;
    Node* next;
    bool inserted;
};

class Document {
public:
    explicit Document(AtomTable& atoms);
    ~Document();

    Document(const Document&) = delete;
    Document& operator=(const Document&) = delete;

    void setScripting(bool scripting) { m_scripting = scripting; }
    bool beginPlainText();
    void setSrcdoc(bool enabled) { m_srcdoc = enabled; }
    bool beginXml(StringView transportCharset);
    bool isXml() const { return m_document && m_document->dom_document.type == LXB_DOM_DOCUMENT_DTYPE_XML; }
    bool begin(StringView transportCharset = StringView(), StringView fallbackCharset = StringView());
    bool restartHtmlParser();
    bool append(const u8* data, usize length);
    bool finish();
    void pauseForScripts() { m_pauseForScripts = true; }
    Element* pausedScript() const { return m_pausedScript; }
    bool pumpParser(usize leave = 0, bool canFinish = true);
    void discardInput();
    bool insertMarkup(StringView html, usize leave);
    using MarkupObserver = void (*)(void* context, StringView markup);
    void observeMarkup(MarkupObserver observer, void* context)
    {
        m_markupObserver = observer;
        m_markupContext = context;
    }
    usize pendingMarkup() const { return m_pendingMarkup.size() - m_parserOffset; }
    bool parserHasInput() const { return m_parserOffset < m_pendingMarkup.size(); }
    bool parserEnded() const { return m_parserEnded; }
    bool parsesShadowTree() const { return !m_parserTemplates.isEmpty(); }
    bool takeParserRearranged();
    void collectOpenElements(Vector<Element*, Pool::Dom>& elements) const;
    using ParserElementHook = Element* (*)(void*, Element*, StringView, bool, lxb_html_token_t*);
    void setParserElementHook(ParserElementHook hook, void* context) { m_parserElementHook = hook; m_parserElementContext = context; }
    Vector<Element*, Pool::Dom> takeParserElements() { return move(m_parserElements); }
    void recordParserMoves(bool records);
    Vector<ParserMove, Pool::Dom> takeParserMoves() { return move(m_parserMoves); }
    bool parse(StringView html);
    bool parseInert(lxb_html_document_t& target, const u8* bytes, usize length, StringView charset);
    static bool knowsEncoding(StringView label);
    static StringView declaredSheetEncoding(const u8* bytes, usize length);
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
    using MediaElementHook = void (*)(void*);
    void setMediaElementHook(MediaElementHook hook, void* context) { m_mediaElementHook = hook; m_mediaElementContext = context; }
    using DetailsHook = void (*)(void*, Element*);
    void setDetailsHook(DetailsHook hook, void* context) { m_detailsHook = hook; m_detailsContext = context; }
    bool hasMediaElements() const { return m_hasMediaElements; }
    u32 formState(Element* element) { return m_formStateResolver ? m_formStateResolver(m_formStateContext, element) : 0; }
    static void setDefaultNodeReleaseMode(NodeReleaseMode mode);
    static NodeReleaseMode defaultNodeReleaseMode();
    void setNodeReleaseMode(NodeReleaseMode mode);
    NodeReleaseMode nodeReleaseMode() const { return m_releaseMode; }
    void setNodeReleaseHooks(NodeReleaseOwner owner, const NodeReleaseHooks& hooks);
    void noteDetached(Node* node);
    void noteDetachedRoot(Node* root);
    bool hasTreesHeldByScript() const { return m_releaseQueue && m_releaseQueue->treesHeldByScript; }
    bool awaitsRelease() const { return m_releaseQueue && m_releaseQueue->hasNodes(); }
    bool releaseDetached(u64 deadline);
    usize liveMemory() const;
    ElementData* ensureData(Element* element);
    void refreshElement(Element* element, bool announces = true);
    void announceDetails(Element* element);
    void prepareSubtree(Node* node);
    void refreshSubtree(Node* node);
    bool hasShadowRoots() const { return m_hasShadowRoots; }
    bool hasSlots() const { return m_document->has_slots; }
    Element* manualSlot(Node* node) const;
    const Vector<Node*, Pool::Dom>* manualSlotNodes(Element* slot) const;
    void assignSlotNodes(Element* slot, Vector<Node*, Pool::Dom>&& nodes);
    void noteShadowRoot() { m_hasShadowRoots = true; }
    usize elementCount() const { return m_elementData.size(); }
    bool hasMetTag(Atom name) const;
    void discardElementsAfter(usize count);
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
    Element* linkedForm(Element* control) const;
    void dropFormLinks(Node* removed);
    const auto& formLinks() const { return m_formLinks; }
    void setCustomStates(Element* element, Vector<Atom, Pool::Dom>&& states);
    bool hasCustomState(Element* element, Atom name) const;
    void setModal(Element* element, bool modal) { setTopLayer(element, kStateModal, modal); }
    void setPopover(Element* element, bool open) { setTopLayer(element, kStatePopoverOpen, open); }
    void setFullscreen(Element* element, bool fullscreen, bool requestedFrame = false);
    bool hasModal() const;
    void pruneTopLayer();
    const Vector<Element*, Pool::Dom>& topLayer() const { return m_topLayer; }

private:
    void setTopLayer(Element* element, ElementState kind, bool present);
    void markFullscreenAncestors();
    bool beginParser();
    static lxb_html_token_t* parserToken(lxb_html_tokenizer_t*, lxb_html_token_t*, void*);
    void linkForm(lxb_html_tree_t*, Element*);
    static void parserMoved(lxb_html_tree_t*, Node*, bool, void*);
    static Element* parserElementCreated(lxb_html_tree_t*, Element*, lxb_html_token_t*, bool, void*);
    static Element* parserElement(lxb_html_tree_t*, Element*, lxb_html_token_t*, bool, void*);
    void restoreParserCallback();
    bool resolveEncoding();
    bool startDecoding(const lxb_encoding_data_t* encoding);
    bool feed(const u8* data, usize length);
    bool feedUtf8(const u8* data, usize length);
    Atom tagAtom(Element* element);
    void setClasses(ElementData& data, StringView value);
    void releaseClasses(ElementData& data);
    bool nodeReleaseReady() const;
    bool detachedTreeBusy(const DetachedTree& tree) const;
    void forgetDetachedTree(const DetachedTree& tree);
    void destroyDetachedTree(const DetachedTree& tree);
    void releaseTree(DetachedTree& tree);
    void sortNotedNodes();
    ReleaseQueue& releaseQueue();
    void destroyReleaseQueue();
    void recycleElementData();

    HashMap<Element*, Element*, DefaultHash<Element*>, Pool::Dom> m_formLinks;
    HashMap<Element*, Vector<Atom, Pool::Dom>, DefaultHash<Element*>, Pool::Dom> m_customStates;
    Vector<Element*, Pool::Dom> m_topLayer;
    HashMap<Node*, Element*, DefaultHash<Node*>, Pool::Dom> m_manualSlots;
    HashMap<Element*, Vector<Node*, Pool::Dom>, DefaultHash<Element*>, Pool::Dom> m_manualSlotNodes;
    MediaElementHook m_mediaElementHook { nullptr };
    void* m_mediaElementContext { nullptr };
    bool m_hasMediaElements { false };
    bool m_hasMixedCaseTags { false };
    DetailsHook m_detailsHook { nullptr };
    void* m_detailsContext { nullptr };
    Atom m_tagAtoms[LXB_TAG__LAST_ENTRY];
    AtomTable& m_atoms;
    Arena m_arena;
    lxb_html_document_t* m_document { nullptr };
    const lxb_encoding_data_t* m_encoding { nullptr };
    LegacyDecoder m_decoder;
    Utf8Decoder m_utf8;
    Vector<u8, Pool::Dom> m_sniffBuffer;
    MetaCharsetScanner m_charsetScanner;
    Vector<char> m_xmlEncoding;
    Vector<u8, Pool::Dom> m_output;
    Vector<u8, Pool::Dom> m_pendingMarkup;
    usize m_parserOffset { 0 };
    Element* m_pausedScript { nullptr };
    bool m_pauseForScripts { false };
    bool m_parserEnded { false };
    bool m_parserRearranged { false };
    bool m_inputEnded { false };
    StringView m_transport;
    StringView m_fallback;
    DataReleaser m_releaser { nullptr };
    void* m_releaserContext { nullptr };
    FormStateResolver m_formStateResolver { nullptr };
    void* m_formStateContext { nullptr };
    Vector<ElementData*, Pool::Dom> m_elementData;
    Vector<ElementData*, Pool::Dom> m_spareElementData;
    HashMap<Node*, DetachedRoot, DefaultHash<Node*>, Pool::Dom> m_detachedRoots;
    NodeReleaseHooks m_releaseHooks[static_cast<usize>(NodeReleaseOwner::Count)];
    NodeReleaseMode m_releaseMode { NodeReleaseMode::Off };
    bool m_releasingNodes { false };
    lxb_html_tokenizer_token_f m_parserCallback { nullptr };
    void* m_parserContext { nullptr };
    Vector<Node*, Pool::Dom> m_parserTemplates;
    Vector<Element*, Pool::Dom> m_parserElements;
    Vector<ParserMove, Pool::Dom> m_parserMoves;
    bool m_recordsParserMoves { false };
    HashMap<Element*, Element*, DefaultHash<Element*>, Pool::Dom> m_parserTokenElements;
    Vector<Element*, Pool::Dom> m_parserTokenSnapshots;
    MarkupObserver m_markupObserver { nullptr };
    void* m_markupContext { nullptr };
    ParserElementHook m_parserElementHook { nullptr };
    void* m_parserElementContext { nullptr };
    u32 m_layoutEpoch { 1 };
    bool m_layoutTreeInvalid { true };
    bool m_hasShadowRoots { false };
    bool m_scripting { false };
    bool m_srcdoc { false };
    bool m_sniffing { false };
    bool m_started { false };
    bool m_failed { false };
    bool m_ownsDocument { true };
    ReleaseQueue* m_releaseQueue { nullptr };
};

}
