#include "dom/document.h"
#include "dom/xml.h"
#include "dom/form_control.h"

#include "base/memory.h"

#include <lexbor/core/lexbor.h>
#include <lexbor/html/parser.h>
#include <lexbor/html/tokenizer/state.h>
#include <lexbor/html/interfaces/template_element.h>

namespace mh::dom {

namespace {

void* lexborMalloc(size_t size)
{
    return memory::tryAllocateSized(Pool::Dom, size);
}

void* lexborRealloc(void* pointer, size_t size)
{
    if (!size) {
        memory::deallocateSized(Pool::Dom, pointer);
        return nullptr;
    }
    return memory::tryReallocateSized(Pool::Dom, pointer, size);
}

void* lexborCalloc(size_t count, size_t size)
{
    return memory::tryAllocateSizedZeroed(Pool::Dom, count, size);
}

void lexborFree(void* pointer)
{
    memory::deallocateSized(Pool::Dom, pointer);
}

bool g_memoryReady = false;

const lxb_encoding_data_t* encodingFromBom(const u8* bytes, usize size, usize& skip)
{
    skip = 0;
    if (size >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf) {
        skip = 3;
        return lxb_encoding_data(LXB_ENCODING_UTF_8);
    }
    if (size >= 2 && bytes[0] == 0xfe && bytes[1] == 0xff) {
        skip = 2;
        return lxb_encoding_data(LXB_ENCODING_UTF_16BE);
    }
    if (size >= 2 && bytes[0] == 0xff && bytes[1] == 0xfe) {
        skip = 2;
        return lxb_encoding_data(LXB_ENCODING_UTF_16LE);
    }
    return nullptr;
}

bool canHostShadow(Element* element)
{
    if (!isHtml(element))
        return false;
    switch (tagId(element)) {
    case LXB_TAG_ARTICLE: case LXB_TAG_ASIDE: case LXB_TAG_BLOCKQUOTE:
    case LXB_TAG_BODY: case LXB_TAG_DIV: case LXB_TAG_FOOTER:
    case LXB_TAG_H1: case LXB_TAG_H2: case LXB_TAG_H3: case LXB_TAG_H4:
    case LXB_TAG_H5: case LXB_TAG_H6: case LXB_TAG_HEADER: case LXB_TAG_MAIN:
    case LXB_TAG_NAV: case LXB_TAG_P: case LXB_TAG_SECTION: case LXB_TAG_SPAN:
        return true;
    default:
        break;
    }
    StringView name = localName(element);
    if (name.isEmpty() || name[0] < 'a' || name[0] > 'z')
        return false;
    if (name == "annotation-xml" || name == "color-profile" || name == "font-face" || name == "font-face-src" || name == "font-face-uri" || name == "font-face-format" || name == "font-face-name" || name == "missing-glyph")
        return false;
    struct NameSink {
        bool valid { true };
        bool dash { false };
        void appendAscii(const char* bytes, usize size) {
            for (usize i = 0; i < size; ++i) {
                char c = bytes[i];
                if (c == '-') dash = true;
                if (!(c == '-' || c == '.' || c == '_' || isAsciiDigit(c) || (c >= 'a' && c <= 'z'))) valid = false;
            }
        }
        void appendCodePoint(u32 c) {
            if (!(c == 0xb7 || (c >= 0xc0 && c <= 0xd6) || (c >= 0xd8 && c <= 0xf6) || (c >= 0xf8 && c <= 0x37d) || (c >= 0x37f && c <= 0x1fff) || (c >= 0x200c && c <= 0x200d) || (c >= 0x203f && c <= 0x2040) || (c >= 0x2070 && c <= 0x218f) || (c >= 0x2c00 && c <= 0x2fef) || (c >= 0x3001 && c <= 0xd7ff) || (c >= 0xf900 && c <= 0xfdcf) || (c >= 0xfdf0 && c <= 0xfffd) || (c >= 0x10000 && c <= 0xeffff))) valid = false;
        }
    } sink;
    Utf8Decoder decoder;
    decoder.decode(reinterpret_cast<const u8*>(name.data()), name.length(), sink);
    decoder.finish(sink);
    return sink.dash && sink.valid;
}

class OutputSink {
public:
    explicit OutputSink(Vector<u8, Pool::Dom>& output)
        : m_output(output)
    {
    }
    void appendAscii(const char* data, usize length) { m_output.append(reinterpret_cast<const u8*>(data), length); }
    void appendCodePoint(u32 codePoint)
    {
        u8 encoded[4];
        m_output.append(encoded, encodeUtf8(codePoint, encoded));
    }

private:
    Vector<u8, Pool::Dom>& m_output;
};

bool decodeBytes(const lxb_encoding_data_t& encoding, LegacyDecoder& legacy, Utf8Decoder& utf8, Vector<u8, Pool::Dom>& output, const u8* data, usize length)
{
    if (encoding.encoding != LXB_ENCODING_UTF_8)
        return legacy.decode(data, length, output);
    OutputSink sink(output);
    utf8.decode(data, length, sink);
    return true;
}

bool finishDecoding(const lxb_encoding_data_t& encoding, LegacyDecoder& legacy, Utf8Decoder& utf8, Vector<u8, Pool::Dom>& output)
{
    if (encoding.encoding != LXB_ENCODING_UTF_8)
        return legacy.finish(output);
    OutputSink sink(output);
    utf8.finish(sink);
    return true;
}

}

void initializeMemory()
{
    if (g_memoryReady)
        return;
    lexbor_memory_setup(&lexborMalloc, &lexborRealloc, &lexborCalloc, &lexborFree);
    g_memoryReady = true;
}

Document::Document(AtomTable& atoms)
    : m_atoms(atoms)
    , m_arena(Pool::Dom, 32 * 1024)
{
    initializeMemory();
    m_releaseMode = defaultNodeReleaseMode();
}

Document::~Document()
{
    if (m_document && m_ownsDocument) {
        restoreParserCallback();
        if (m_releaseQueue && m_releaseQueue->releasedElements)
            recycleElementData();
        for (ElementData* data : m_elementData) {
            releaseClasses(*data);
            releaseFormControl(*data);
            if (m_releaser)
                m_releaser(*data, m_releaserContext);
        }
        lxb_html_document_destroy(m_document);
    }
    destroyReleaseQueue();
}

void Document::setCustomStates(Element* element, Vector<Atom, Pool::Dom>&& states)
{
    ElementData* data = ensureData(element);
    if (!data)
        return;
    if (states.isEmpty()) {
        data->customFlags &= ~kCustomStates;
        m_customStates.remove(element);
        return;
    }
    data->customFlags |= kCustomStates;
    m_customStates.set(element, move(states));
}

bool Document::hasCustomState(Element* element, Atom name) const
{
    const ElementData* data = dom::data(element);
    if (!data || !(data->customFlags & kCustomStates))
        return false;
    const auto* states = m_customStates.find(element);
    if (!states)
        return false;
    for (Atom state : *states) {
        if (state == name)
            return true;
    }
    return false;
}

Element* Document::manualSlot(Node* node) const
{
    const auto* slot = m_manualSlots.find(node);
    return slot ? *slot : nullptr;
}

const Vector<Node*, Pool::Dom>* Document::manualSlotNodes(Element* slot) const
{
    return m_manualSlotNodes.find(slot);
}

void Document::assignSlotNodes(Element* slot, Vector<Node*, Pool::Dom>&& nodes)
{
    if (const auto* previous = m_manualSlotNodes.find(slot)) {
        for (Node* node : *previous)
            m_manualSlots.remove(node);
        m_manualSlotNodes.remove(slot);
    }
    for (Node* node : nodes) {
        if (Element* other = manualSlot(node)) {
            auto* previous = m_manualSlotNodes.find(other);
            if (previous) {
                for (usize index = 0; index < previous->size(); ++index) {
                    if ((*previous)[index] == node) {
                        previous->remove(index);
                        break;
                    }
                }
                if (previous->isEmpty())
                    m_manualSlotNodes.remove(other);
            }
        }
        m_manualSlots.set(node, slot);
    }
    if (!nodes.isEmpty())
        m_manualSlotNodes.add(slot, move(nodes));
}

void Document::releaseClasses(ElementData& data)
{
    if (data.classCount > 1)
        memory::deallocate(Pool::Dom, const_cast<Atom*>(data.classes), sizeof(Atom) * data.classCount);
    data.classes = nullptr;
    data.classCount = 0;
}

bool Document::beginXml(StringView transportCharset)
{
    MH_CHECK(!m_document);
    m_document = lxb_html_document_create();
    if (!m_document)
        return false;
    m_document->dom_document.user = this;
    m_document->dom_document.type = LXB_DOM_DOCUMENT_DTYPE_XML;
    m_transport = transportCharset;
    return true;
}

bool Document::begin(StringView transportCharset, StringView fallbackCharset)
{
    MH_CHECK(!m_document);
    m_document = lxb_html_document_create();
    if (!m_document)
        return false;
    m_document->dom_document.user = this;
    m_document->iframe_srcdoc = m_srcdoc ? m_document : nullptr;
    lxb_html_document_scripting_set(m_document, m_scripting);
    m_transport = transportCharset;
    m_fallback = fallbackCharset;
    m_sniffing = true;
    return beginParser();
}

bool Document::beginParser()
{
    if (lxb_html_document_parse_chunk_begin(m_document) != LXB_STATUS_OK)
        return false;
    auto* parser = static_cast<lxb_html_parser_t*>(m_document->dom_document.parser);
    m_parserCallback = parser->tkz->callback_token_done;
    m_parserContext = parser->tkz->callback_token_ctx;
    lxb_html_tokenizer_callback_token_done_set(parser->tkz, &Document::parserToken, this);
    parser->tree->element_hook = &Document::parserElementCreated;
    parser->tree->element_hook_ctx = this;
    parser->tree->move_hook = m_recordsParserMoves ? &Document::parserMoved : nullptr;
    m_started = false;
    m_failed = false;
    return true;
}

void resetHtmlDocumentTree(lxb_html_document_t* document)
{
    auto* root = &document->dom_document.node;
    while (root->first_child)
        lxb_dom_node_remove(root->first_child);
    document->dom_document.element = nullptr;
    document->dom_document.doctype = nullptr;
    document->dom_document.compat_mode = LXB_DOM_DOCUMENT_CMODE_NO_QUIRKS;
    document->head = nullptr;
    document->body = nullptr;
    document->ready_state = LXB_HTML_DOCUMENT_READY_STATE_UNDEF;
}

bool Document::beginPlainText()
{
    static constexpr char kPrefix[] = "<pre style=\"word-wrap: break-word; white-space: pre-wrap;\">\n";
    if (lxb_html_document_parse_chunk(m_document, reinterpret_cast<const lxb_char_t*>(kPrefix), sizeof(kPrefix) - 1) != LXB_STATUS_OK)
        return false;
    auto* parser = static_cast<lxb_html_parser_t*>(m_document->dom_document.parser);
    parser->tkz->state = lxb_html_tokenizer_state_plaintext_before;
    return true;
}

bool Document::restartHtmlParser()
{
    restoreParserCallback();
    resetHtmlDocumentTree(m_document);
    m_pendingMarkup.clear();
    m_sniffBuffer.clear();
    m_output.clear();
    m_utf8 = {};
    m_decoder = {};
    m_parserOffset = 0;
    m_pausedScript = nullptr;
    m_parserElements.clear();
    m_parserMoves.clear();
    m_parserEnded = false;
    m_inputEnded = false;
    m_sniffing = false;
    m_pauseForScripts = true;
    return beginParser() && startDecoding(lxb_encoding_data(LXB_ENCODING_UTF_8));
}
void Document::linkForm(lxb_html_tree_t* tree, Element* element)
{
    if (!tree->form || isFormAssociatedCustomElement(element) || (!isListedControl(element) && tagId(element) != LXB_TAG_IMG))
        return;
    Node* form = lxb_dom_interface_node(tree->form);
    Node* root = lxb_html_tree_current_node(tree);
    for (; root->parent; root = root->parent) {
        if (root == form)
            return;
    }
    if (root != form && root == treeRoot(form))
        m_formLinks.set(element, asElement(form));
}

Element* Document::linkedForm(Element* control) const
{
    Element* const* form = m_formLinks.find(control);
    return form ? *form : nullptr;
}

void Document::dropFormLinks(Node* removed)
{
    if (m_formLinks.isEmpty())
        return;
    const auto within = [removed](Element* element) {
        Node* node = asNode(element);
        while (node && node != removed)
            node = node->parent;
        return node != nullptr;
    };
    Vector<Element*, Pool::Dom> dropped;
    m_formLinks.forEach([&](Element* control, Element* form) {
        if (within(control) != within(form))
            dropped.push(control);
    });
    for (Element* control : dropped)
        m_formLinks.remove(control);
}

void Document::recordParserMoves(bool records)
{
    m_recordsParserMoves = records;
    if (m_parserCallback)
        static_cast<lxb_html_parser_t*>(m_document->dom_document.parser)->tree->move_hook = records ? &Document::parserMoved : nullptr;
}

void Document::parserMoved(lxb_html_tree_t*, Node* node, bool inserted, void* context)
{
    static_cast<Document*>(context)->m_parserMoves.push({ node->parent, node, node->prev, node->next, inserted });
}

Element* Document::parserElementCreated(lxb_html_tree_t* tree, Element* element, lxb_html_token_t* token, bool attributesDone, void* context)
{
    if (token)
        element = parserElement(tree, element, token, attributesDone, context);
    if (attributesDone && element)
        static_cast<Document*>(context)->refreshElement(element);
    return element;
}

Element* Document::parserElement(lxb_html_tree_t* tree, Element* element, lxb_html_token_t* token, bool attributesDone, void* context)
{
    auto& self = *static_cast<Document*>(context);
    if (!isHtml(element))
        return element;
    for (usize i = 0; i < tree->open_elements->length; ++i) {
        auto* node = static_cast<Node*>(tree->open_elements->list[i]);
        if (node->ns != LXB_NS_HTML || node->local_name != LXB_TAG_TEMPLATE)
            continue;
        bool declarative = false;
        for (auto* marker : self.m_parserTemplates)
            declarative |= node == marker;
        if (!declarative)
            return element;
    }
    if (attributesDone)
        self.linkForm(tree, element);
    if (!self.m_parserElementHook)
        return element;
    if (!attributesDone) {
        bool formatting = false;
        switch (tagId(element)) {
        case LXB_TAG_A: case LXB_TAG_B: case LXB_TAG_BIG: case LXB_TAG_CODE:
        case LXB_TAG_EM: case LXB_TAG_FONT: case LXB_TAG_I: case LXB_TAG_NOBR:
        case LXB_TAG_S: case LXB_TAG_SMALL: case LXB_TAG_STRIKE:
        case LXB_TAG_STRONG: case LXB_TAG_TT: case LXB_TAG_U:
            formatting = true;
            break;
        default:
            break;
        }
        if (formatting) {
            Element* snapshot = nullptr;
            if (token->base_element) {
                if (auto* saved = self.m_parserTokenElements.find(static_cast<Element*>(token->base_element))) {
                    snapshot = *saved;
                    token->base_element = snapshot;
                }
            } else {
                const auto name = localName(element);
                snapshot = lxb_dom_document_create_element(&self.m_document->dom_document,
                    reinterpret_cast<const lxb_char_t*>(name.data()), name.length(), nullptr);
                if (!snapshot)
                    return nullptr;
                self.m_parserTokenSnapshots.push(snapshot);
                for (auto* attr = token->attr_first; attr; attr = attr->next) {
                    size_t length = 0;
                    const auto* attributeName = lxb_html_token_attr_name(attr, &length);
                    if (lxb_dom_element_attr_by_name(snapshot, attributeName, length))
                        continue;
                    if (!lxb_dom_element_set_attribute(snapshot, attributeName, length, attr->value, attr->value_size))
                        return nullptr;
                }
            }
            if (snapshot)
                self.m_parserTokenElements.set(element, snapshot);
        }
    }
    StringView is = token->base_element ? attribute(static_cast<Element*>(token->base_element), "is") : StringView {};
    for (auto* attribute = token->attr_first; attribute; attribute = attribute->next) {
        if (attribute->name->attr_id == LXB_DOM_ATTR_IS) {
            is = StringView(reinterpret_cast<const char*>(attribute->value), attribute->value_size);
            break;
        }
    }
    const auto name = localName(element);
    bool candidate = !is.isEmpty();
    for (usize i = 0; i < name.length(); ++i)
        candidate |= name[i] == '-';
    if (!candidate)
        return element;
    element = self.m_parserElementHook(self.m_parserElementContext, element, is, attributesDone, token);
    if (attributesDone && element)
        self.m_parserElements.push(element);
    return element;
}

static bool rearrangesOpenElements(const lxb_html_tree_t& tree, const lxb_html_token_t& token)
{
    const usize depth = tree.open_elements->length;
    const bool closes = token.type & LXB_HTML_TOKEN_TYPE_CLOSE;
    switch (token.tag_id) {
    case LXB_TAG_HTML:
        return !closes && depth;
    case LXB_TAG_BODY:
    case LXB_TAG_FRAMESET:
        return !closes && depth > 1;
    case LXB_TAG_A: case LXB_TAG_NOBR:
        break;
    case LXB_TAG_B: case LXB_TAG_BIG: case LXB_TAG_CODE: case LXB_TAG_EM:
    case LXB_TAG_FONT: case LXB_TAG_I: case LXB_TAG_S: case LXB_TAG_SMALL:
    case LXB_TAG_STRIKE: case LXB_TAG_STRONG: case LXB_TAG_TT: case LXB_TAG_U:
        if (!closes)
            return false;
        break;
    default:
        return false;
    }
    const auto opens = [&](usize index) {
        const auto* node = static_cast<const Node*>(tree.open_elements->list[index]);
        return node->ns == LXB_NS_HTML && node->local_name == token.tag_id;
    };
    if (closes && depth && opens(depth - 1))
        return false;
    for (usize index = depth; index-- > 0;) {
        if (opens(index))
            return true;
    }
    return false;
}

bool Document::takeParserRearranged()
{
    const bool rearranged = m_parserRearranged;
    m_parserRearranged = false;
    return rearranged;
}

void Document::collectOpenElements(Vector<Element*, Pool::Dom>& elements) const
{
    const auto* parser = m_document ? static_cast<const lxb_html_parser_t*>(m_document->dom_document.parser) : nullptr;
    if (!parser || m_parserEnded)
        return;
    const lexbor_array_t& open = *parser->tree->open_elements;
    for (usize index = 0; index < open.length; ++index) {
        auto* node = static_cast<Node*>(open.list[index]);
        if (isElement(node))
            elements.push(asElement(node));
    }
}

lxb_html_token_t* Document::parserToken(lxb_html_tokenizer_t* tokenizer, lxb_html_token_t* token, void* context)
{
    auto& self = *static_cast<Document*>(context);
    auto* tree = tokenizer->tree;
    Node* current = lxb_html_tree_current_node(tree);
    bool candidate = token->tag_id == LXB_TAG_TEMPLATE && !(token->type & LXB_HTML_TOKEN_TYPE_CLOSE) && isElement(current);
    const bool scriptEnd = self.m_pauseForScripts && (token->type & LXB_HTML_TOKEN_TYPE_CLOSE)
        && token->tag_id == LXB_TAG_SCRIPT && isElement(current) && current->local_name == LXB_TAG_SCRIPT
        && (current->ns == LXB_NS_HTML || current->ns == LXB_NS_SVG);
    const bool rearranges = rearrangesOpenElements(*tree, *token);
    self.m_parserRearranged |= rearranges;
    lxb_html_token_t* result = self.m_parserCallback(tokenizer, token, self.m_parserContext);
    self.m_parserRearranged |= rearranges;
    if (result && !self.m_parserElements.isEmpty())
        tokenizer->pause_after_token = true;
    if (result && scriptEnd && lxb_html_tree_current_node(tree) != current && shadowIncludingRoot(current) == self.root()) {
        self.m_pausedScript = asElement(current);
        tokenizer->pause_after_token = true;
    }
    if (!result || !candidate)
        return result;
    Node* marker = lxb_html_tree_current_node(tree);
    if (!marker || marker == current || marker->parent != current || !isElement(marker) || marker->ns != LXB_NS_HTML || marker->local_name != LXB_TAG_TEMPLATE)
        return result;
    Element* host = asElement(current);
    Element* element = asElement(marker);
    StringView mode = attribute(element, "shadowrootmode");
    if ((!mode.equalsIgnoringAsciiCase("open") && !mode.equalsIgnoringAsciiCase("closed")) || !canHostShadow(host) || shadowRoot(host))
        return result;
    auto* templ = lxb_html_interface_template(marker);
    auto* fragment = templ->content;
    ElementData* entry = self.ensureData(host);
    entry->shadowRoot = &fragment->node;
    entry->shadowFlags = kShadowDeclarative
        | (mode.equalsIgnoringAsciiCase("closed") ? kShadowClosed : 0)
        | (hasAttribute(element, "shadowrootdelegatesfocus") ? kShadowDelegatesFocus : 0)
        | (hasAttribute(element, "shadowrootclonable") ? kShadowClonable : 0)
        | (hasAttribute(element, "shadowrootserializable") ? kShadowSerializable : 0);
    fragment->host = host;
    fragment->node.user = host;
    self.noteShadowRoot();
    lxb_dom_node_remove(marker);
    if (!self.m_parserMoves.isEmpty() && self.m_parserMoves.last().node == marker)
        self.m_parserMoves.pop();
    self.m_parserTemplates.push(marker);
    return result;
}

void Document::restoreParserCallback()
{
    if (!m_parserCallback)
        return;
    auto* parser = static_cast<lxb_html_parser_t*>(m_document->dom_document.parser);
    lxb_html_tokenizer_callback_token_done_set(parser->tkz, m_parserCallback, m_parserContext);
    parser->tree->element_hook = nullptr;
    parser->tree->element_hook_ctx = nullptr;
    parser->tree->move_hook = nullptr;
    m_parserCallback = nullptr;
    m_parserTokenElements.clear();
    for (auto* snapshot : m_parserTokenSnapshots)
        lxb_dom_element_interface_destroy(snapshot);
    m_parserTokenSnapshots.clear();
    for (Node* marker : m_parserTemplates)
        lxb_dom_element_interface_destroy(asElement(marker));
    m_parserTemplates.clear();
}

bool Document::startDecoding(const lxb_encoding_data_t* encoding)
{
    m_encoding = encoding;
    m_started = true;
    if (encoding->encoding == LXB_ENCODING_UTF_8)
        return true;
    return m_decoder.begin(*encoding, LegacyDecoder::Errors::Replace);
}

bool Document::feedUtf8(const u8* data, usize length)
{
    if (!length)
        return true;
    if (m_markupObserver)
        m_markupObserver(m_markupContext, StringView(reinterpret_cast<const char*>(data), length));
    if (!m_pauseForScripts)
        return lxb_html_document_parse_chunk(m_document, data, length) == LXB_STATUS_OK;
    m_pendingMarkup.append(data, length);
    return true;
}

bool Document::pumpParser(usize leave, bool canFinish)
{
    if (m_failed || m_parserEnded)
        return !m_failed;
    m_pausedScript = nullptr;
    if (pendingMarkup() > leave) {
        auto* parser = static_cast<lxb_html_parser_t*>(m_document->dom_document.parser);
        const u8* first = m_pendingMarkup.data() + m_parserOffset;
        const usize remaining = pendingMarkup() - leave;
        if (lxb_html_document_parse_chunk(m_document, first, remaining) != LXB_STATUS_OK) {
            m_failed = true;
            return false;
        }
        m_parserOffset += parser->tkz->last - first;
        if (!canFinish && !m_pausedScript && pendingMarkup() <= leave && lxb_html_tokenizer_flush_text(parser->tkz) != LXB_STATUS_OK) {
            m_failed = true;
            return false;
        }
    }
    if (!m_pausedScript && m_parserElements.isEmpty() && !parserHasInput()) {
        m_pendingMarkup.clear();
        m_parserOffset = 0;
        if (m_inputEnded && leave == 0 && canFinish) {
            const auto status = lxb_html_document_parse_chunk_end(m_document);
            restoreParserCallback();
            m_parserEnded = true;
            if (status != LXB_STATUS_OK) {
                m_failed = true;
                return false;
            }
            refreshSubtree(root());
        }
    }
    return true;
}

void Document::discardInput()
{
    m_pendingMarkup.clear();
    m_parserOffset = 0;
    m_sniffing = false;
    m_sniffBuffer.clear();
    m_inputEnded = true;
}

bool Document::insertMarkup(StringView markup, usize leave)
{
    if (m_parserEnded || m_failed || leave > pendingMarkup())
        return false;
    Vector<u8, Pool::Dom> pending;
    const usize before = pendingMarkup() - leave;
    if (before)
        pending.append(m_pendingMarkup.data() + m_parserOffset, before);
    pending.append(reinterpret_cast<const u8*>(markup.data()), markup.length());
    if (leave)
        pending.append(m_pendingMarkup.data() + m_pendingMarkup.size() - leave, leave);
    m_pendingMarkup = move(pending);
    m_parserOffset = 0;
    return true;
}

bool Document::feed(const u8* data, usize length)
{
    m_output.clear();
    return decodeBytes(*m_encoding, m_decoder, m_utf8, m_output, data, length) && feedUtf8(m_output.data(), m_output.size());
}

bool Document::resolveEncoding()
{
    const u8* bytes = m_sniffBuffer.data();
    usize size = m_sniffBuffer.size();
    usize skip = 0;
    const auto* chosen = encodingFromBom(bytes, size, skip);
    if (!chosen)
        chosen = encodingForLabel(m_transport);
    if (!chosen) {
        m_charsetScanner.scan(bytes, size);
        chosen = m_charsetScanner.encoding();
    }
    if (!chosen)
        chosen = encodingForLabel(m_fallback);
    if (!chosen)
        chosen = lxb_encoding_data(LXB_ENCODING_WINDOWS_1252);
    bool ok = startDecoding(chosen) && feed(skip ? bytes + skip : bytes, size - skip);
    m_sniffBuffer.clear();
    if (!ok)
        m_failed = true;
    return ok;
}

bool Document::append(const u8* data, usize length)
{
    if (isXml()) {
        m_sniffBuffer.append(data, length);
        return true;
    }
    if (m_failed || !m_document)
        return false;
    if (m_sniffing) {
        m_sniffBuffer.append(data, length);
        const usize size = m_sniffBuffer.size();
        const u8* bytes = m_sniffBuffer.data();
        usize skip = 0;
        const bool couldBeBom = size == 0
            || (size == 1 && (bytes[0] == 0xef || bytes[0] == 0xfe || bytes[0] == 0xff))
            || (size == 2 && bytes[0] == 0xef && bytes[1] == 0xbb);
        if (couldBeBom)
            return true;
        if (!encodingFromBom(bytes, size, skip) && !encodingForLabel(m_transport)
            && (size < MetaCharsetScanner::kPrescanLength || !m_charsetScanner.scan(bytes, size)))
            return true;
        m_sniffing = false;
        return resolveEncoding();
    }
    if (!feed(data, length)) {
        m_failed = true;
        return false;
    }
    return true;
}

bool Document::finish()
{
    if (isXml()) {
        Vector<char> error;
        const auto result = parseXml(*m_document, m_sniffBuffer.data(), m_sniffBuffer.size(), m_transport, m_xmlEncoding, error);
        m_sniffBuffer = {};
        if (result == XmlParseResult::AllocationFailure || (result == XmlParseResult::Malformed
            && !appendXmlParseError(*m_document, StringView(error.data(), error.size()))))
            return false;
        m_parserEnded = true;
        refreshSubtree(root());
        return true;
    }
    if (!m_document || m_failed)
        return false;
    if (m_sniffing) {
        m_sniffing = false;
        if (!resolveEncoding())
            return false;
    }
    m_output.clear();
    if (!finishDecoding(*m_encoding, m_decoder, m_utf8, m_output) || !feedUtf8(m_output.data(), m_output.size()))
        return false;
    if (m_pauseForScripts) {
        m_inputEnded = true;
        return true;
    }
    lxb_status_t status = lxb_html_document_parse_chunk_end(m_document);
    restoreParserCallback();
    m_parserEnded = true;
    if (status != LXB_STATUS_OK)
        return false;
    if (m_ownsDocument)
        refreshSubtree(root());
    return true;
}

bool Document::parseInert(lxb_html_document_t& target, const u8* bytes, usize length, StringView charset)
{
    MH_CHECK(!m_document && target.dom_document.parser);
    m_ownsDocument = false;
    m_document = &target;
    m_transport = charset;
    m_fallback = "utf-8";
    m_sniffing = true;
    return lxb_html_document_parse_chunk_begin(m_document) == LXB_STATUS_OK
        && append(bytes, length) && finish();
}

bool Document::knowsEncoding(StringView label)
{
    return encodingForLabel(label);
}

StringView Document::declaredSheetEncoding(const u8* bytes, usize length)
{
    constexpr usize kDeclarationLimit = 1024;
    constexpr StringView opening = "@charset \"";
    const StringView start(reinterpret_cast<const char*>(bytes), length < kDeclarationLimit ? length : kDeclarationLimit);
    if (!start.startsWith(opening))
        return {};
    usize end = opening.length();
    while (end < start.length() && start[end] != '"')
        ++end;
    if (end + 1 >= start.length() || start[end + 1] != ';')
        return {};
    const auto* encoding = encodingForLabel(start.substring(opening.length(), end - opening.length()));
    if (!encoding)
        return {};
    if (encoding->encoding == LXB_ENCODING_UTF_16BE || encoding->encoding == LXB_ENCODING_UTF_16LE)
        encoding = lxb_encoding_data(LXB_ENCODING_UTF_8);
    return StringView::fromCString(reinterpret_cast<const char*>(encoding->name));
}

bool Document::decodeText(const u8* bytes, usize length, StringView charset, Vector<u8, Pool::Dom>& output)
{
    usize skip;
    const auto* encoding = encodingFromBom(bytes, length, skip);
    if (!encoding)
        encoding = encodingForLabel(charset);
    if (!encoding)
        encoding = lxb_encoding_data(LXB_ENCODING_UTF_8);
    LegacyDecoder legacy;
    if (encoding->encoding != LXB_ENCODING_UTF_8 && !legacy.begin(*encoding, LegacyDecoder::Errors::Replace))
        return false;
    Utf8Decoder utf8;
    return decodeBytes(*encoding, legacy, utf8, output, skip ? bytes + skip : bytes, length - skip) && finishDecoding(*encoding, legacy, utf8, output);
}

bool Document::parse(StringView html)
{
    if (!begin(StringView("utf-8")))
        return false;
    if (!append(reinterpret_cast<const u8*>(html.data()), html.length()))
        return false;
    return finish();
}

Element* Document::documentElement() const
{
    if (!m_document)
        return nullptr;
    Node* child = lxb_dom_interface_node(m_document)->first_child;
    while (child && child->type != LXB_DOM_NODE_TYPE_ELEMENT)
        child = child->next;
    return child ? lxb_dom_interface_element(child) : nullptr;
}

bool Document::quirks() const
{
    return m_document && m_document->dom_document.compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS;
}

StringView Document::encodingName() const
{
    if (isXml())
        return m_xmlEncoding.isEmpty() ? StringView("UTF-8") : StringView(m_xmlEncoding.data(), m_xmlEncoding.size());
    if (!m_encoding)
        return StringView();
    return StringView::fromCString(reinterpret_cast<const char*>(m_encoding->name));
}

void Document::setDataReleaser(DataReleaser releaser, void* context)
{
    m_releaser = releaser;
    m_releaserContext = context;
}

ElementData* Document::ensureData(Element* element)
{
    ElementData* data = static_cast<ElementData*>(element->node.user);
    if (data)
        return data;
    if (m_spareElementData.isEmpty()) {
        data = m_arena.make<ElementData>();
    } else {
        data = m_spareElementData.last();
        m_spareElementData.pop();
        *data = ElementData {};
    }
    element->node.user = data;
    m_elementData.push(data);
    return data;
}

void Document::discardElementsAfter(usize count)
{
    while (m_elementData.size() > count) {
        releaseClasses(*m_elementData.last());
        m_spareElementData.push(m_elementData.last());
        m_elementData.pop();
    }
}

void Document::setClasses(ElementData& data, StringView value)
{
    releaseClasses(data);
    usize unbroken = 0;
    while (unbroken < value.length() && !isAsciiWhitespace(value[unbroken]))
        ++unbroken;
    if (unbroken == value.length()) {
        if (unbroken) {
            data.inlineClass = m_atoms.intern(value);
            data.classes = &data.inlineClass;
            data.classCount = 1;
        }
        return;
    }
    usize count = 0;
    for (usize index = 0; index < value.length();) {
        while (index < value.length() && isAsciiWhitespace(value[index]))
            ++index;
        if (index >= value.length())
            break;
        while (index < value.length() && !isAsciiWhitespace(value[index]))
            ++index;
        ++count;
    }
    if (!count)
        return;
    Atom* storage = count == 1 ? &data.inlineClass : static_cast<Atom*>(memory::allocate(Pool::Dom, sizeof(Atom) * count));
    usize written = 0;
    for (usize index = 0; index < value.length();) {
        while (index < value.length() && isAsciiWhitespace(value[index]))
            ++index;
        if (index >= value.length())
            break;
        usize start = index;
        while (index < value.length() && !isAsciiWhitespace(value[index]))
            ++index;
        storage[written++] = m_atoms.intern(value.substring(start, index - start));
    }
    data.classes = storage;
    data.classCount = static_cast<u32>(count);
}

Atom Document::tagAtom(Element* element)
{
    const uintptr_t id = asNode(element)->local_name;
    if (id >= LXB_TAG__LAST_ENTRY) {
        const Atom atom = m_atoms.internAsciiLowercase(localName(element));
        m_hasMixedCaseTags |= m_atoms.string(atom) != localName(element);
        return atom;
    }
    Atom& known = m_tagAtoms[id];
    if (known == Atom())
        known = m_atoms.internAsciiLowercase(localName(element));
    return known;
}

bool Document::hasMetTag(Atom name) const
{
    if (m_hasMixedCaseTags)
        return true;
    const StringView text = m_atoms.string(name);
    const auto* tag = lxb_tag_data_by_name(m_document->dom_document.tags, reinterpret_cast<const lxb_char_t*>(text.data()), text.length());
    return !tag || tag->tag_id >= LXB_TAG__LAST_ENTRY || m_tagAtoms[tag->tag_id] != Atom();
}

void Document::announceDetails(Element* element)
{
    if (m_detailsHook && isHtml(element) && tagId(element) == LXB_TAG_DETAILS && (hasAttribute(element, "open") || hasAttribute(element, "name")))
        m_detailsHook(m_detailsContext, element);
}

void Document::refreshElement(Element* element, bool announces)
{
    ElementData* data = ensureData(element);
    if (data->tag == Atom()) {
        data->tag = tagAtom(element);
        if (announces)
            announceDetails(element);
    }
    if (!m_hasMediaElements && (tagId(element) == LXB_TAG_AUDIO || tagId(element) == LXB_TAG_VIDEO)) {
        m_hasMediaElements = true;
        if (m_mediaElementHook)
            m_mediaElementHook(m_mediaElementContext);
    }
    size_t idLength = 0;
    const lxb_char_t* id = lxb_dom_element_id(element, &idLength);
    data->id = id && idLength ? m_atoms.intern(StringView(reinterpret_cast<const char*>(id), idLength)) : Atom();
    size_t classLength = 0;
    const lxb_char_t* classes = lxb_dom_element_class(element, &classLength);
    if (classes && classLength)
        setClasses(*data, StringView(reinterpret_cast<const char*>(classes), classLength));
    else
        releaseClasses(*data);
    element->class_marks = 0;
    for (u32 index = 0; index < data->classCount; ++index)
        element->class_marks |= classMark(data->classes[index]);
}

static bool staysInTopLayer(Element* element, ElementState kind)
{
    return kind == kStateFullscreen || hasAttribute(element, kind == kStateModal ? StringView("open") : StringView("popover"));
}

void Document::setTopLayer(Element* element, ElementState kind, bool present)
{
    ElementData* entry = ensureData(element);
    for (usize i = 0; i < m_topLayer.size(); ++i) {
        if (m_topLayer[i] == element) {
            if (!present && (entry->state & kind)) {
                m_topLayer.remove(i);
                entry->state &= ~kind;
                if (kind == kStateFullscreen)
                    markFullscreenAncestors();
            }
            return;
        }
    }
    if (present && shadowIncludingRoot(asNode(element)) == root() && staysInTopLayer(element, kind)) {
        m_topLayer.push(element);
        entry->state |= kind;
        if (kind == kStateFullscreen)
            markFullscreenAncestors();
    }
}

void Document::markFullscreenAncestors()
{
    for (ElementData* data : m_elementData)
        data->state &= ~kStateFullscreenAncestor;
    for (Element* element : m_topLayer) {
        if (!(data(element)->state & kStateFullscreen))
            continue;
        for (Node* node = asNode(element)->parent; node;) {
            if (isElement(node))
                ensureData(asElement(node))->state |= kStateFullscreenAncestor;
            Element* host = shadowHost(node);
            node = host ? asNode(host) : node->parent;
        }
    }
}

void Document::setFullscreen(Element* element, bool fullscreen, bool requestedFrame)
{
    u32& state = ensureData(element)->state;
    state = requestedFrame ? state | kStateFullscreenFrame : state & ~kStateFullscreenFrame;
    if (element != documentElement()) {
        setTopLayer(element, kStateFullscreen, fullscreen);
        return;
    }
    ElementData* entry = ensureData(element);
    entry->state = fullscreen ? entry->state | kStateFullscreen : entry->state & ~kStateFullscreen;
}

bool Document::hasModal() const
{
    for (Element* element : m_topLayer) {
        if (data(element)->state & kStateModal)
            return true;
    }
    return false;
}

void Document::pruneTopLayer()
{
    for (usize i = 0; i < m_topLayer.size();) {
        Element* element = m_topLayer[i];
        const u32 state = data(element)->state;
        const ElementState kind = state & kStateFullscreen ? kStateFullscreen : state & kStateModal ? kStateModal : kStatePopoverOpen;
        if (shadowIncludingRoot(asNode(element)) != root() || !staysInTopLayer(element, kind))
            setTopLayer(element, kind, false);
        else
            ++i;
    }
}

void Document::prepareSubtree(Node* root)
{
    for (Node* node = root; node; node = nextInTree(root, node)) {
        if (!isElement(node))
            continue;
        auto* element = asElement(node);
        const auto* known = data(element);
        if (!known || known->tag == Atom())
            refreshElement(element);
        if (Node* shadow = shadowRoot(element))
            prepareSubtree(shadow);
    }
}

void Document::refreshSubtree(Node* node)
{
    if (isElement(node)) {
        if (Node* shadow = shadowRoot(asElement(node)))
            refreshSubtree(shadow);
    }
    for (Node* child = node->first_child; child; child = child->next) {
        if (isElement(child))
            refreshElement(asElement(child));
        if (child->first_child || isElement(child))
            refreshSubtree(child);
    }
}

}
