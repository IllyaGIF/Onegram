#pragma once

#include "base/string_view.h"
#include "dom/document.h"

namespace mh::dom {

Node* parseWellFormedFragment(Document& document, const Node& context, StringView markup);
bool parseWellFormedDocument(Document& document, lxb_html_document_t& target, StringView markup);

}
