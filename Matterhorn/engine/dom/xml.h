#pragma once

#include "base/string_view.h"
#include "base/vector.h"

#include <lexbor/html/interfaces/document.h>

namespace mh::dom {

struct XmlPseudoAttribute {
    Vector<char> name;
    Vector<char> value;
};
bool parseXmlPseudoAttributes(StringView, Vector<XmlPseudoAttribute>&);

enum class XmlParseResult : u8 { Success, Malformed, AllocationFailure };

XmlParseResult parseXml(lxb_html_document_t&, const u8*, usize, StringView charset, Vector<char>& encoding, Vector<char>& error);
XmlParseResult parseXmlFragment(lxb_dom_document_t&, lxb_dom_node_t&, StringView wrapped);
bool appendXmlParseError(lxb_html_document_t&, StringView error);
bool isXmlMimeType(StringView);
bool validXmlName(StringView);

}
