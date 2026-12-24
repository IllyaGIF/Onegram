#include "dom/document.h"
#include "dom/xml.h"
#include "dom/form_control.h"

#include "base/memory.h"

#include <lexbor/core/lexbor.h>
#include <lexbor/html/encoding.h>
#include <lexbor/html/parser.h>
#include <lexbor/html/interfaces/template_element.h>

namespace mh::dom {

namespace {

constexpr usize kSniffLimit = 1024;
constexpr usize kDecodeBatch = 1024;
const lxb_codepoint_t kReplacement[] = { 0xfffd };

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

const lxb_encoding_data_t* encodingForLabel(StringView label)
{
    label = label.trimmedAsciiWhitespace();
    if (label.isEmpty())
        return nullptr;
    const lxb_encoding_data_t* data = lxb_encoding_data_by_pre_name(reinterpret_cast<const lxb_char_t*>(label.data()), label.length());
    if (!data || data->encoding == LXB_ENCODING_DEFAULT || data->encoding == LXB_ENCODING_AUTO || data->encoding == LXB_ENCODING_UNDEFINED)
        return nullptr;
    return data;
}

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

void appendCodePoints(Vector<u8, Pool::Dom>& output, const lxb_codepoint_t* points, usize count)
{
    for (usize index = 0; index < count; ++index) {
        u8 encoded[4];
        output.append(encoded, encodeUtf8(points[index], encoded));
    }
}

void decodeBytes(const lxb_encoding_data_t& encoding, lxb_encoding_decode_t& legacy,
    Utf8Decoder& utf8, Vector<u8, Pool::Dom>& output, const u8* data, usize length)
{
    if (!length)
        return;
    if (encoding.encoding == LXB_ENCODING_UTF_8) {
        OutputSink sink(output);
        utf8.decode(data, length, sink);
        return;
    }
    lxb_codepoint_t buffer[kDecodeBatch];
    const lxb_char_t* cursor = data;
    const lxb_char_t* end = data + length;
    while (true) {
        lxb_encoding_decode_buf_set(&legacy, buffer, kDecodeBatch);
        lxb_encoding_decode_replace_set(&legacy, kReplacement, 1);
        const auto status = encoding.decode(&legacy, &cursor, end);
        appendCodePoints(output, buffer, lxb_encoding_decode_buf_used(&legacy));
        if (status != LXB_STATUS_SMALL_BUFFER)
            break;
    }
}

void finishDecoding(const lxb_encoding_data_t& encoding, lxb_encoding_decode_t& legacy, Utf8Decoder& utf8, Vector<u8, Pool::Dom>& output)
{
    if (encoding.encoding == LXB_ENCODING_UTF_8) {
        OutputSink sink(output);
        utf8.finish(sink);
    } else {
        lxb_codepoint_t buffer[4];
        lxb_encoding_decode_buf_set(&legacy, buffer, 4);
        lxb_encoding_decode_replace_set(&legacy, kReplacement, 1);
        lxb_encoding_decode_finish(&legacy);
        appendCodePoints(output, buffer, lxb_encoding_decode_buf_used(&legacy));
    }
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
}

Document::~Document()
{
    if (m_document && m_ownsDocument) {
        restoreParserCallback();
        for (ElementData* data : m_elementData) {
            releaseClasses(*data);
            releaseFormControl(*data);
            if (m_releaser)
                m_releaser(*data, m_releaserContext);
        }
        lxb_html_document_destroy(m_document);
    }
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
    parser->tree->element_hook = &Document::parserElement;
    parser->tree->element_hook_ctx = this;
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
    m_parserEnded = false;
    m_inputEnded = false;
    m_sniffing = false;
    m_pauseForScripts = true;
    return beginParser() && startDecoding(lxb_encoding_data(LXB_ENCODING_UTF_8));
}
Element* Document::parserElement(lxb_html_tree_t* tree, Element* element, lxb_html_token_t* token, bool attributesDone, void* context)
{
    auto& self = *static_cast<Document*>(context);
    if (!self.m_parserElementHook || !isHtml(element))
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

lxb_html_token_t* Document::parserToken(lxb_html_tokenizer_t* tokenizer, lxb_html_token_t* token, void* context)
{
    auto& self = *static_cast<Document*>(context);
    auto* tree = tokenizer->tree;
    Node* current = lxb_html_tree_current_node(tree);
    bool candidate = token->tag_id == LXB_TAG_TEMPLATE && !(token->type & LXB_HTML_TOKEN_TYPE_CLOSE) && isElement(current);
    const bool scriptEnd = self.m_pauseForScripts && (token->type & LXB_HTML_TOKEN_TYPE_CLOSE)
        && token->tag_id == LXB_TAG_SCRIPT && isElement(current) && current->local_name == LXB_TAG_SCRIPT
        && (current->ns == LXB_NS_HTML || current->ns == LXB_NS_SVG);
    lxb_html_token_t* result = self.m_parserCallback(tokenizer, token, self.m_parserContext);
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
    return lxb_encoding_decode_init(&m_decoder, encoding, nullptr, 0) == LXB_STATUS_OK;
}

bool Document::feedUtf8(const u8* data, usize length)
{
    if (!length)
        return true;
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
    decodeBytes(*m_encoding, m_decoder, m_utf8, m_output, data, length);
    return feedUtf8(m_output.data(), m_output.size());
}

bool Document::resolveEncoding()
{
    const u8* bytes = m_sniffBuffer.data();
    usize size = m_sniffBuffer.size();
    usize skip = 0;
    const auto* chosen = encodingFromBom(bytes, size, skip);
    if (!chosen)
        chosen = encodingForLabel(m_transport);
    if (!chosen && size) {
        lxb_html_encoding_t sniff;
        if (lxb_html_encoding_init(&sniff) == LXB_STATUS_OK) {
            usize limit = size < kSniffLimit ? size : kSniffLimit;
            if (lxb_html_encoding_determine(&sniff, bytes, bytes + limit) == LXB_STATUS_OK && lxb_html_encoding_meta_length(&sniff)) {
                lxb_html_encoding_entry_t* entry = lxb_html_encoding_meta_entry(&sniff, 0);
                chosen = encodingForLabel(StringView(reinterpret_cast<const char*>(entry->name), static_cast<usize>(entry->end - entry->name)));
                if (chosen && (chosen->encoding == LXB_ENCODING_UTF_16BE || chosen->encoding == LXB_ENCODING_UTF_16LE))
                    chosen = lxb_encoding_data(LXB_ENCODING_UTF_8);
                if (chosen && chosen->encoding == LXB_ENCODING_X_USER_DEFINED)
                    chosen = lxb_encoding_data(LXB_ENCODING_WINDOWS_1252);
            }
            lxb_html_encoding_destroy(&sniff, false);
        }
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
        if (m_sniffBuffer.size() < kSniffLimit) {
            const usize size = m_sniffBuffer.size();
            const u8* bytes = m_sniffBuffer.data();
            const bool couldBeBom = size == 0
                || (size == 1 && (bytes[0] == 0xef || bytes[0] == 0xfe || bytes[0] == 0xff))
                || (size == 2 && bytes[0] == 0xef && bytes[1] == 0xbb);
            if (couldBeBom || !encodingForLabel(m_transport))
                return true;
        }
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
    finishDecoding(*m_encoding, m_decoder, m_utf8, m_output);
    if (!feedUtf8(m_output.data(), m_output.size()))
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

bool Document::decodeText(const u8* bytes, usize length, StringView charset, Vector<u8, Pool::Dom>& output)
{
    usize skip;
    const auto* encoding = encodingFromBom(bytes, length, skip);
    if (!encoding)
        encoding = encodingForLabel(charset);
    if (!encoding)
        encoding = lxb_encoding_data(LXB_ENCODING_UTF_8);
    lxb_encoding_decode_t legacy {};
    if (encoding->encoding != LXB_ENCODING_UTF_8 && lxb_encoding_decode_init(&legacy, encoding, nullptr, 0) != LXB_STATUS_OK)
        return false;
    Utf8Decoder utf8;
    decodeBytes(*encoding, legacy, utf8, output, skip ? bytes + skip : bytes, length - skip);
    finishDecoding(*encoding, legacy, utf8, output);
    return true;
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
    return m_document ? lxb_dom_document_element(&m_document->dom_document) : nullptr;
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
    data = m_arena.make<ElementData>();
    *data = ElementData {};
    element->node.user = data;
    m_elementData.push(data);
    return data;
}

void Document::setClasses(ElementData& data, StringView value)
{
    releaseClasses(data);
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

void Document::refreshElement(Element* element)
{
    ElementData* data = ensureData(element);
    StringView name = localName(element);
    data->tag = m_atoms.internAsciiLowercase(name);
    size_t idLength = 0;
    const lxb_char_t* id = lxb_dom_element_id(element, &idLength);
    data->id = id && idLength ? m_atoms.intern(StringView(reinterpret_cast<const char*>(id), idLength)) : Atom();
    size_t classLength = 0;
    const lxb_char_t* classes = lxb_dom_element_class(element, &classLength);
    if (classes && classLength)
        setClasses(*data, StringView(reinterpret_cast<const char*>(classes), classLength));
    else
        releaseClasses(*data);
}

void Document::setModal(Element* element, bool modal)
{
    ElementData* entry = ensureData(element);
    for (usize i = 0; i < m_topLayer.size(); ++i) {
        if (m_topLayer[i] == element) {
            if (!modal) {
                m_topLayer.remove(i);
                entry->state &= ~kStateModal;
            }
            return;
        }
    }
    if (modal && shadowIncludingRoot(asNode(element)) == root() && hasAttribute(element, "open")) {
        m_topLayer.push(element);
        entry->state |= kStateModal;
    }
}

void Document::pruneTopLayer()
{
    for (usize i = 0; i < m_topLayer.size();) {
        Element* element = m_topLayer[i];
        if (shadowIncludingRoot(asNode(element)) != root() || !hasAttribute(element, "open"))
            setModal(element, false);
        else
            ++i;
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
