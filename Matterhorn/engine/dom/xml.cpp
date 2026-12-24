#include "dom/xml.h"

#include "base/utility.h"

#include <lexbor/dom/interfaces/attr.h>
#include <lexbor/dom/interfaces/document_type.h>
#include <lexbor/dom/interfaces/element.h>
#include <libxml/parser.h>
#include <libxml/SAX2.h>

#include <limits.h>
#include <pthread.h>
#include <string.h>

namespace mh::dom {

namespace {

const lxb_char_t* bytes(StringView value)
{
    return reinterpret_cast<const lxb_char_t*>(value.data() ? value.data() : "");
}

StringView view(const xmlChar* value)
{
    return value ? StringView::fromCString(reinterpret_cast<const char*>(value)) : StringView();
}

xmlParserInputPtr ignoreExternalSubset(void*, const xmlChar*, const xmlChar*)
{
    return nullptr;
}

xmlEntityPtr internalEntity(void* context, const xmlChar* name)
{
    auto* entity = xmlSAX2GetEntity(context, name);
    return entity && (entity->etype == XML_INTERNAL_GENERAL_ENTITY || entity->etype == XML_INTERNAL_PREDEFINED_ENTITY) ? entity : nullptr;
}

xmlEntityPtr internalParameterEntity(void* context, const xmlChar* name)
{
    auto* entity = xmlSAX2GetParameterEntity(context, name);
    return entity && entity->etype == XML_INTERNAL_PARAMETER_ENTITY ? entity : nullptr;
}

pthread_once_t xmlInitialization = PTHREAD_ONCE_INIT;

constexpr StringView kXmlns = "http://www.w3.org/2000/xmlns/";
constexpr StringView kErrorNamespace = "http://www.mozilla.org/newlayout/xml/parsererror.xml";

bool appendAttribute(lxb_dom_element_t& element, StringView uri, StringView prefix, StringView name, StringView value)
{
    Vector<char, Pool::Dom> qualified;
    if (!prefix.isEmpty()) {
        qualified.append(prefix.data(), prefix.length());
        qualified.push(':');
    }
    qualified.append(name.data(), name.length());
    auto* attr = lxb_dom_attr_interface_create(element.node.owner_document);
    if (!attr)
        return false;
    if (lxb_dom_attr_set_name_ns(attr, bytes(uri), uri.length(), reinterpret_cast<const lxb_char_t*>(qualified.data()),
            qualified.size()) != LXB_STATUS_OK
        || lxb_dom_attr_set_value(attr, bytes(value), value.length()) != LXB_STATUS_OK) {
        lxb_dom_attr_interface_destroy(attr);
        return false;
    }
    lxb_dom_element_attr_append(&element, attr);
    return true;
}

lxb_dom_element_t* createElement(lxb_dom_document_t& document, StringView name, StringView uri, StringView prefix)
{
    return lxb_dom_element_create(&document, bytes(name), name.length(), uri.isEmpty() ? nullptr : bytes(uri), uri.length(),
        prefix.isEmpty() ? nullptr : bytes(prefix), prefix.length(), nullptr, 0, false);
}

bool appendNodes(lxb_dom_document_t& document, lxb_dom_node_t* parent, xmlNodePtr node)
{
    for (; node; node = node->next) {
        lxb_dom_node_t* output = nullptr;
        const auto content = node->type == XML_TEXT_NODE || node->type == XML_CDATA_SECTION_NODE
            || node->type == XML_COMMENT_NODE || node->type == XML_PI_NODE ? view(node->content) : StringView();
        const auto name = view(node->name);
        switch (node->type) {
        case XML_ELEMENT_NODE: {
            auto* element = createElement(document, name, node->ns ? view(node->ns->href) : StringView(),
                node->ns ? view(node->ns->prefix) : StringView());
            if (!element)
                return false;
            output = &element->node;
            lxb_dom_node_insert_child(parent, output);
            if (parent == &document.node)
                document.element = element;
            for (auto* ns = node->nsDef; ns; ns = ns->next) {
                const auto prefix = view(ns->prefix);
                if (!appendAttribute(*element, kXmlns, prefix.isEmpty() ? StringView() : StringView("xmlns"),
                        prefix.isEmpty() ? StringView("xmlns") : prefix, view(ns->href)))
                    return false;
            }
            for (auto* attr = node->properties; attr; attr = attr->next) {
                xmlChar* value = xmlNodeListGetString(node->doc, attr->children, 1);
                const bool copied = appendAttribute(*element, attr->ns ? view(attr->ns->href) : StringView(),
                    attr->ns ? view(attr->ns->prefix) : StringView(), view(attr->name), view(value));
                xmlFree(value);
                if (!copied)
                    return false;
            }
            if (!appendNodes(document, output, node->children))
                return false;
            continue;
        }
        case XML_TEXT_NODE:
            output = lxb_dom_interface_node(lxb_dom_document_create_text_node(&document, bytes(content), content.length()));
            break;
        case XML_CDATA_SECTION_NODE:
            output = lxb_dom_interface_node(lxb_dom_document_create_cdata_section(&document, bytes(content), content.length()));
            break;
        case XML_COMMENT_NODE:
            output = lxb_dom_interface_node(lxb_dom_document_create_comment(&document, bytes(content), content.length()));
            break;
        case XML_PI_NODE:
            output = lxb_dom_interface_node(lxb_dom_document_create_processing_instruction(&document, bytes(name), name.length(),
                bytes(content), content.length()));
            break;
        case XML_DTD_NODE: {
            const auto* dtd = reinterpret_cast<xmlDtdPtr>(node);
            const auto publicId = view(dtd->ExternalID);
            const auto systemId = view(dtd->SystemID);
            auto* doctype = lxb_dom_document_type_create(&document, bytes(name), name.length(), bytes(publicId),
                publicId.length(), bytes(systemId), systemId.length(), nullptr);
            document.doctype = doctype;
            output = lxb_dom_interface_node(doctype);
            break;
        }
        default:
            continue;
        }
        if (!output)
            return false;
        lxb_dom_node_insert_child(parent, output);
    }
    return true;
}

}

bool isXmlMimeType(StringView mime)
{
    return mime == "text/xml" || mime == "application/xml" || mime.endsWith("+xml");
}

bool validXmlName(StringView name)
{
    if (name.isEmpty() || name.find('\0') != StringView::kNotFound)
        return false;
    Vector<char, Pool::Dom> terminated;
    terminated.append(name.data(), name.length());
    terminated.push(0);
    pthread_once(&xmlInitialization, xmlInitParser);
    return xmlValidateName(reinterpret_cast<const xmlChar*>(terminated.data()), 0) == 0;
}

XmlParseResult parseXml(lxb_html_document_t& target, const u8* bytes, usize length, StringView charset,
    Vector<char>& encoding, Vector<char>& error)
{
    auto& document = target.dom_document;
    document.type = LXB_DOM_DOCUMENT_DTYPE_XML;
    if (length > INT_MAX)
        return XmlParseResult::AllocationFailure;
    pthread_once(&xmlInitialization, xmlInitParser);
    auto* parser = xmlNewParserCtxt();
    if (!parser)
        return XmlParseResult::AllocationFailure;
    parser->sax->resolveEntity = &ignoreExternalSubset;
    parser->sax->getEntity = &internalEntity;
    parser->sax->getParameterEntity = &internalParameterEntity;
    Vector<char> forced;
    if (!charset.isEmpty()) {
        forced.append(charset.data(), charset.length());
        forced.push(0);
    }
    auto* source = xmlCtxtReadMemory(parser, length ? reinterpret_cast<const char*>(bytes) : "", static_cast<int>(length),
        nullptr, forced.isEmpty() ? nullptr : forced.data(), XML_PARSE_NONET | XML_PARSE_NOENT | XML_PARSE_NOERROR | XML_PARSE_NOWARNING);
    XmlParseResult result = XmlParseResult::Malformed;
    if (source && parser->wellFormed && parser->nsWellFormed && xmlDocGetRootElement(source)) {
        const auto name = source->encoding ? view(source->encoding) : charset.isEmpty() ? StringView("UTF-8") : charset;
        encoding.append(name.data(), name.length());
        result = appendNodes(document, &document.node, source->children) ? XmlParseResult::Success : XmlParseResult::AllocationFailure;
    } else {
        const auto* detail = xmlCtxtGetLastError(parser);
        if (detail && detail->code == XML_ERR_NO_MEMORY)
            result = XmlParseResult::AllocationFailure;
        const auto message = detail && detail->message ? StringView::fromCString(detail->message).trimmedAsciiWhitespace()
                                                      : StringView("The document does not contain a root element.");
        error.append(message.data(), message.length());
    }
    xmlFreeDoc(source);
    xmlFreeParserCtxt(parser);
    return result;
}

XmlParseResult parseXmlFragment(lxb_dom_document_t& document, lxb_dom_node_t& target, StringView wrapped)
{
    if (wrapped.length() > INT_MAX)
        return XmlParseResult::AllocationFailure;
    pthread_once(&xmlInitialization, xmlInitParser);
    auto* parser = xmlNewParserCtxt();
    if (!parser)
        return XmlParseResult::AllocationFailure;
    parser->sax->resolveEntity = &ignoreExternalSubset;
    parser->sax->getEntity = &internalEntity;
    parser->sax->getParameterEntity = &internalParameterEntity;
    auto* source = xmlCtxtReadMemory(parser, wrapped.data(), static_cast<int>(wrapped.length()), nullptr, "UTF-8",
        XML_PARSE_NONET | XML_PARSE_NOERROR | XML_PARSE_NOWARNING);
    const auto* error = xmlCtxtGetLastError(parser);
    auto result = error && error->code == XML_ERR_NO_MEMORY ? XmlParseResult::AllocationFailure : XmlParseResult::Malformed;
    if (source && parser->wellFormed && parser->nsWellFormed && !source->intSubset && !source->extSubset) {
        const auto* root = xmlDocGetRootElement(source);
        if (root && view(root->name) == "mh-fragment" && !root->prev && !root->next)
            result = appendNodes(document, &target, root->children) ? XmlParseResult::Success : XmlParseResult::AllocationFailure;
    }
    xmlFreeDoc(source);
    xmlFreeParserCtxt(parser);
    return result;
}

bool parseXmlPseudoAttributes(StringView data, Vector<XmlPseudoAttribute>& output)
{
    Vector<char> wrapped;
    const StringView start = "<mh ";
    const StringView end = "/>";
    wrapped.append(start.data(), start.length());
    wrapped.append(data.data(), data.length());
    wrapped.append(end.data(), end.length());
    if (wrapped.size() > INT_MAX)
        return false;
    pthread_once(&xmlInitialization, xmlInitParser);
    auto* parser = xmlNewParserCtxt();
    if (!parser)
        return false;
    auto* document = xmlCtxtReadMemory(parser, wrapped.data(), static_cast<int>(wrapped.size()), nullptr, "UTF-8",
        XML_PARSE_NONET | XML_PARSE_NOERROR | XML_PARSE_NOWARNING);
    auto* root = document ? xmlDocGetRootElement(document) : nullptr;
    const bool valid = root && parser->wellFormed && parser->nsWellFormed && !root->children && !root->next && !root->prev
        && view(root->name) == "mh" && !root->nsDef;
    if (valid) {
        for (auto* attr = root->properties; attr; attr = attr->next) {
            XmlPseudoAttribute entry;
            const auto name = view(attr->name);
            entry.name.append(name.data(), name.length());
            auto* value = xmlNodeListGetString(document, attr->children, 1);
            const auto text = view(value);
            entry.value.append(text.data(), text.length());
            xmlFree(value);
            output.push(move(entry));
        }
    }
    xmlFreeDoc(document);
    xmlFreeParserCtxt(parser);
    return valid;
}

bool appendXmlParseError(lxb_html_document_t& target, StringView error)
{
    auto& document = target.dom_document;
    auto* element = createElement(document, "parsererror", kErrorNamespace, {});
    if (!element)
        return false;
    lxb_dom_node_insert_child(&document.node, &element->node);
    document.element = element;
    auto* text = lxb_dom_document_create_text_node(&document, bytes(error), error.length());
    if (!text)
        return false;
    lxb_dom_node_insert_child(&element->node, lxb_dom_interface_node(text));
    return true;
}

}
