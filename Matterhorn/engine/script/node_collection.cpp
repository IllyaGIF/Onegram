#include "script/node_collection.h"

#include "script/script_document.h"

#include <lexbor/ns/ns.h>
#include <lexbor/tag/tag.h>

namespace mh::script {

namespace {

ScriptRuntime& scriptRuntime(js::Runtime* runtime)
{
    return *static_cast<ScriptRuntime*>(js::runtimeOpaque(runtime));
}

StringView view(const lxb_char_t* data, usize length)
{
    return StringView(reinterpret_cast<const char*>(data), length);
}

StringView view(const Vector<char, Pool::Script>& text)
{
    return StringView(text.data(), text.size());
}

StringView nextToken(StringView& tokens)
{
    usize begin = 0;
    while (begin < tokens.length() && isAsciiWhitespace(tokens[begin]))
        ++begin;
    usize end = begin;
    while (end < tokens.length() && !isAsciiWhitespace(tokens[end]))
        ++end;
    const StringView token = tokens.substring(begin, end - begin);
    tokens = tokens.substring(end);
    return token;
}

bool hasClassNames(dom::Element* element, StringView names, bool ignoreCase)
{
    if (!element->attr_class || !element->attr_class->value)
        return false;
    const StringView classes = view(element->attr_class->value->data, element->attr_class->value->length);
    for (StringView name = nextToken(names); !name.isEmpty(); name = nextToken(names)) {
        StringView remaining = classes;
        for (;;) {
            const StringView token = nextToken(remaining);
            if (token.isEmpty())
                return false;
            if (ignoreCase ? token.equalsIgnoringAsciiCase(name) : token == name)
                break;
        }
    }
    return true;
}

bool copyText(js::Context* context, js::Value value, Vector<char, Pool::Script>& output)
{
    size_t length = 0;
    const char* data = js::toCStringLen(context, &length, value);
    if (!data)
        return false;
    output.append(data, length);
    js::freeCString(context, data);
    return true;
}

js::Value invalidReceiver(js::Context* context)
{
    return js::throwTypeError(context, "Invalid collection receiver.");
}

}

NodeCollection* NodeCollection::from(js::Runtime* runtime, js::Value object)
{
    ScriptRuntime& owner = scriptRuntime(runtime);
    void* collection = js::opaque(object, owner.classId(ScriptClass::NodeList));
    return static_cast<NodeCollection*>(collection ? collection : js::opaque(object, owner.classId(ScriptClass::NodeCollection)));
}

void NodeCollection::setRoot(js::Value root)
{
    setSlot(Root, root);
    m_document = ScriptDocument::wrapperDocument(*m_runtime, root);
}

void NodeCollection::forgetDocument(ScriptRuntime& runtime, const ScriptDocument& document)
{
    for (NodeCollection* collection : runtime.m_collections) {
        if (collection->m_document != &document)
            continue;
        collection->m_document = nullptr;
        collection->forgetNodes();
    }
}

void NodeCollection::forgetNodes()
{
    if (m_kind == Kind::Static) {
        for (dom::Node*& node : m_nodes)
            node = nullptr;
        return;
    }
    m_nodes.clear();
    m_cursor = nullptr;
    m_atoms = nullptr;
    m_tagOwner = nullptr;
    m_validVersion = false;
    m_complete = false;
}

void NodeCollection::releaseMoved(ScriptDocument& former, const dom::Node* root)
{
    struct Entry {
        js::Value wrappers;
        u32 index;
        dom::Node* node;
    };
    Vector<Entry, Pool::Script> unwrapped;
    for (NodeCollection* collection : former.m_runtime.m_collections) {
        if (collection->m_kind != Kind::Static || collection->m_document != &former || collection->isCollected())
            continue;
        js::Value wrappers = collection->slot(Wrappers);
        for (usize index = 0; index < collection->m_nodes.size(); ++index) {
            dom::Node*& node = collection->m_nodes[index];
            if (!node || dom::releasableRoot(node) != root)
                continue;
            if (js::isUndefined(js::element(former.m_context, wrappers, static_cast<u32>(index))))
                unwrapped.push({ wrappers, static_cast<u32>(index), node });
            node = nullptr;
        }
    }
    for (const Entry& entry : unwrapped)
        js::setElement(former.m_context, entry.wrappers, entry.index, former.wrap(entry.node));
}

void NodeCollection::followMoved(ScriptDocument& former)
{
    for (NodeCollection* collection : former.m_runtime.m_collections) {
        if (!collection->isLive() || collection->m_document != &former || collection->isCollected())
            continue;
        js::Value root = collection->slot(Root);
        ScriptDocument* document = ScriptDocument::wrapperDocument(former.m_runtime, root);
        if (document == &former)
            continue;
        collection->m_document = document;
        collection->forgetNodes();
    }
}

js::Value NodeCollection::instantiate(js::Context* context, js::Value prototype, bool named, NodeCollection*& collection)
{
    ScriptRuntime& runtime = scriptRuntime(js::runtimeOf(context));
    js::Value object = js::newObjectOfClass(context, prototype, runtime.classId(named ? ScriptClass::NodeCollection : ScriptClass::NodeList));
    if (js::isException(object))
        return object;
    collection = constructAt<NodeCollection>(memory::allocate(Pool::Script, sizeof(NodeCollection)));
    collection->m_runtime = &runtime;
    collection->m_named = named;
    collection->m_position = collection->m_runtime->m_collections.size();
    collection->m_runtime->m_collections.push(collection);
    collection->m_object.set(object);
    js::setOpaque(object, collection);
    return object;
}

void NodeCollection::collectHeldRoots(ScriptRuntime& runtime)
{
    runtime.m_heldRoots.clear();
    for (const NodeCollection* collection : runtime.m_collections) {
        if (collection->m_kind != Kind::Static)
            continue;
        for (dom::Node* node : collection->m_nodes) {
            dom::Node* root = node ? dom::releasableRoot(node) : nullptr;
            if (root)
                runtime.m_heldRoots.set(root, true);
        }
    }
}

js::Value NodeCollection::createStatic(js::Context* context, js::Value prototype, js::Value root, const Vector<dom::Node*, Pool::Script>& nodes)
{
    NodeCollection* collection = nullptr;
    js::Value object = instantiate(context, prototype, false, collection);
    if (js::isException(object))
        return object;
    collection->setRoot(root);
    auto* owner = collection->m_document;
    Vector<js::Value, Pool::Script> wrappers;
    collection->m_nodes.reserve(nodes.size());
    for (dom::Node* node : nodes) {
        if (owner && owner->hasWrapper(node)) {
            while (wrappers.size() < collection->m_nodes.size())
                wrappers.push(js::kUndefined);
            wrappers.push(owner->wrap(node));
        }
        collection->m_nodes.push(node);
    }
    collection->setSlot(Wrappers, js::newArrayFrom(context, static_cast<int>(wrappers.size()), wrappers.data()));
    return object;
}

js::Value NodeCollection::create(js::Context* context, js::Value, int count, js::Value* arguments)
{
    u32 kind = 0;
    if (count < 4 || js::toUint32(context, &kind, arguments[1]) < 0 || kind >= static_cast<u32>(Kind::Count))
        return js::throwTypeError(context, "Invalid collection");
    NodeCollection* collection = nullptr;
    js::Value object = instantiate(context, arguments[0], js::toBool(context, arguments[2]) > 0, collection);
    if (js::isException(object))
        return object;
    collection->m_kind = static_cast<Kind>(kind);
    if (collection->usesReader()) {
        collection->setSlot(ReaderFunction, arguments[3]);
        if (count > 4) {
            collection->m_writable = true;
            collection->setSlot(Writer, arguments[4]);
        }
        return object;
    }
    collection->setRoot(arguments[3]);
    if (!collection->m_document)
        return js::throwTypeError(context, "Invalid collection root");
    if ((count > 4 && !copyText(context, arguments[4], collection->m_name))
        || (count > 5 && !js::isNull(arguments[5]) && !copyText(context, arguments[5], collection->m_namespace))) {
        return js::kException;
    }
    return object;
}

void NodeCollection::beginWalk(ScriptDocument& script, dom::Node* root)
{
    m_nodes.clear();
    m_complete = false;
    m_cursor = root->first_child;
    if (m_kind != Kind::TagName && m_kind != Kind::ClassName && m_kind != Kind::TagNameNS)
        return;
    const auto* owner = lxb_dom_interface_document(script.ownerDocument(root));
    m_html = owner->type == LXB_DOM_DOCUMENT_DTYPE_HTML;
    m_quirks = owner->compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS;
    if (m_kind == Kind::TagName) {
        m_tagOwner = root->type == LXB_DOM_NODE_TYPE_DOCUMENT ? lxb_dom_interface_document(root) : root->owner_document;
        m_tag = 0;
        m_simpleTag = m_html && m_name.size() && view(m_name).find(':') == StringView::kNotFound;
        if (m_simpleTag) {
            const auto* known = lxb_tag_data_by_name(m_tagOwner->tags, reinterpret_cast<const lxb_char_t*>(m_name.data()), m_name.size());
            m_tag = known ? known->tag_id : 0;
        }
        return;
    }
    AtomTable& atoms = script.m_host->scriptDocument().atoms();
    if (m_kind == Kind::ClassName && m_atoms != &atoms) {
        m_atoms = &atoms;
        m_classes.clear();
        StringView names = view(m_name);
        for (StringView name = nextToken(names); !name.isEmpty(); name = nextToken(names))
            m_classes.push(atoms.intern(name));
        if (m_classes.isEmpty())
            m_complete = true;
    }
    if (m_kind == Kind::ClassName && m_classes.isEmpty())
        m_complete = true;
}

bool NodeCollection::matches(dom::Element* element) const
{
    size_t length = 0;
    const StringView name = view(m_name);
    switch (m_kind) {
    case Kind::ClassName: {
        if (!element->attr_class)
            return false;
        const auto* data = dom::data(element);
        if (m_quirks || !data)
            return hasClassNames(element, name, m_quirks);
        for (Atom wanted : m_classes) {
            u32 index = 0;
            while (index < data->classCount && data->classes[index] != wanted)
                ++index;
            if (index == data->classCount)
                return false;
        }
        return true;
    }
    case Kind::TagNameNS: {
        const StringView uri = view(m_namespace);
        if (name != "*" && dom::localName(element) != name)
            return false;
        if (uri == "*")
            return true;
        if (element->node.ns == LXB_NS__UNDEF)
            return uri.isEmpty();
        const auto* bytes = lxb_ns_by_id(element->node.owner_document->ns, element->node.ns, &length);
        return bytes && view(bytes, length) == uri;
    }
    default:
        break;
    }
    if (name == "*")
        return true;
    if (name.isEmpty())
        return false;
    const bool html = m_html && dom::isHtml(element);
    if (html && m_simpleTag && !element->node.prefix && (element->node.local_name < LXB_TAG__LAST_ENTRY || element->node.owner_document == m_tagOwner))
        return element->node.local_name == m_tag;
    const auto* bytes = lxb_dom_element_qualified_name(element, &length);
    if (!bytes)
        return false;
    const StringView qualified = view(bytes, length);
    return html ? qualified.equalsIgnoringAsciiCase(name) : qualified == name;
}

dom::Node* NodeCollection::advance(dom::Node* root)
{
    while (dom::Node* current = m_cursor) {
        const bool shallow = m_kind == Kind::ChildNodes || m_kind == Kind::Children;
        m_cursor = shallow ? current->next : dom::nextInTree(root, current);
        if (m_kind == Kind::ChildNodes || (dom::isElement(current) && (m_kind == Kind::Children || matches(dom::asElement(current)))))
            return current;
    }
    m_complete = true;
    return nullptr;
}

dom::Node* NodeCollection::nodeAt(ScriptDocument& owner, u32 index)
{
    const u32 version = lxb_dom_mutation_version(m_kind == Kind::ClassName);
    if (m_validVersion && m_version == version) {
        if (index < m_nodes.size())
            return m_nodes[index];
        if (m_complete)
            return nullptr;
    }
    dom::Node* root = owner.unwrap(slot(Root));
    if (!root)
        return nullptr;
    if (!m_validVersion || m_version != version) {
        m_validVersion = true;
        m_version = version;
        beginWalk(owner, root);
    }
    while (!m_complete && m_nodes.size() <= index) {
        if (dom::Node* node = advance(root))
            m_nodes.push(node);
    }
    return index < m_nodes.size() ? m_nodes[index] : nullptr;
}

js::Value NodeCollection::readElements(js::Context* context)
{
    const u32 version = lxb_dom_mutation_version(true);
    if (m_kind == Kind::CachedReader && m_validVersion && m_version == version)
        return slot(Elements);
    js::Value elements = js::call(context, slot(ReaderFunction), js::kUndefined, 0, nullptr);
    if (js::isException(elements) || m_kind == Kind::Reader)
        return elements;
    setSlot(Elements, elements);
    m_validVersion = true;
    m_version = version;
    return elements;
}

js::Value NodeCollection::at(js::Context* context, u32 index)
{
    if (usesReader()) {
        js::Value elements = readElements(context);
        if (js::isException(elements))
            return elements;
        js::Value value = js::element(context, elements, index);
        return value;
    }
    if (m_kind == Kind::Static) {
        if (index >= m_nodes.size())
            return js::kUndefined;
        js::Value wrappers = slot(Wrappers);
        js::Value known = js::element(context, wrappers, index);
        if (!js::isUndefined(known))
            return known;
        if (!m_document || !m_nodes[index])
            return js::kUndefined;
        js::Value wrapped = m_document->wrap(m_nodes[index]);
        if (!js::isException(wrapped))
            js::setElement(context, wrappers, index, wrapped);
        return wrapped;
    }
    dom::Node* node = m_document ? nodeAt(*m_document, index) : nullptr;
    return node ? m_document->wrap(node) : js::kUndefined;
}

int NodeCollection::length(js::Context* context, u32& length)
{
    if (usesReader()) {
        js::Value elements = readElements(context);
        if (js::isException(elements))
            return -1;
        int64_t total = 0;
        const int status = js::length(context, elements, &total);
        length = static_cast<u32>(total);
        return status;
    }
    if (m_kind == Kind::Static) {
        length = static_cast<u32>(m_nodes.size());
        return 0;
    }
    if (m_document)
        nodeAt(*m_document, 0xffffffffu);
    length = m_validVersion && m_document ? static_cast<u32>(m_nodes.size()) : 0;
    return 0;
}

js::Value NodeCollection::namedValue(js::Context* context, StringView name)
{
    if (name.isEmpty())
        return js::kUndefined;
    u32 total = 0;
    if (length(context, total) < 0)
        return js::kException;
    for (u32 index = 0; index < total; ++index) {
        dom::Node* node = nullptr;
        js::Value value = js::kUndefined;
        if (isLive()) {
            node = m_nodes[index];
        } else {
            value = at(context, index);
            if (js::isException(value))
                return value;
            auto* owner = ScriptDocument::wrapperDocument(*m_runtime, value);
            node = owner ? owner->unwrap(value) : nullptr;
        }
        if (dom::isElement(node)) {
            auto* element = dom::asElement(node);
            if (dom::attribute(element, "id") == name || (dom::isHtml(element) && dom::attribute(element, "name") == name))
                return isLive() ? m_document->wrap(node) : value;
        }
    }
    return js::kUndefined;
}

int NodeCollection::visibleName(js::Context* context, js::Value object, js::Key key, js::Value* value)
{
    if (!m_named)
        return 0;
    js::Value name = js::keyToValue(context, key);
    if (js::isException(name))
        return -1;
    if (!js::isString(name))
        return 0;
    js::Value prototype = js::prototypeOf(context, object);
    const int inherited = js::isObject(prototype) ? js::hasProperty(context, prototype, key) : 0;
    if (inherited)
        return inherited < 0 ? -1 : 0;
    size_t length = 0;
    const char* text = js::toCStringLen(context, &length, name);
    if (!text)
        return -1;
    js::Value found = namedValue(context, StringView(text, length));
    js::freeCString(context, text);
    if (js::isException(found))
        return -1;
    const bool visible = !js::isUndefined(found);
    if (value)
        *value = found;
    return visible;
}

js::Value NodeCollection::elementAt(js::Context* context, void* opaque, u32 index)
{
    return static_cast<NodeCollection*>(opaque)->at(context, index);
}

bool NodeCollection::knowsElement(const void* opaque, u32 index)
{
    const auto* collection = static_cast<const NodeCollection*>(opaque);
    return collection->m_kind == Kind::Static && collection->m_document && index < collection->m_nodes.size();
}

int NodeCollection::ownProperty(js::Context* context, js::Value object, js::Key key, js::Property* descriptor)
{
    auto* collection = from(js::runtimeOf(context), object);
    if (!collection)
        return 0;
    u32 index;
    js::Value value = js::kUndefined;
    int flags = js::kConfigurable;
    if (js::isArrayIndex(context, &index, key)) {
        value = collection->at(context, index);
        if (js::isException(value))
            return -1;
        if (js::isUndefined(value))
            return 0;
        flags |= js::kEnumerable | (collection->m_writable ? js::kWritable : 0);
    } else {
        const int visible = collection->visibleName(context, object, key, &value);
        if (visible <= 0)
            return visible;
    }
    if (descriptor)
        *descriptor = { flags, value, js::kUndefined, js::kUndefined };
    return 1;
}

int NodeCollection::ownPropertyNames(js::Context* context, js::Value object, Vector<js::PropertyName>& names)
{
    auto* collection = from(js::runtimeOf(context), object);
    u32 total = 0;
    if (!collection)
        return 0;
    if (collection->length(context, total) < 0)
        return -1;
    for (u32 index = 0; index < total; ++index)
        names.push({ true, js::newKeyUint32(context, index) });
    for (u32 index = 0; collection->m_named && index < total; ++index) {
        js::Value value = collection->at(context, index);
        if (js::isException(value))
            return -1;
        auto* owner = ScriptDocument::wrapperDocument(*collection->m_runtime, value);
        dom::Node* node = owner ? owner->unwrap(value) : nullptr;
        if (!dom::isElement(node))
            continue;
        auto* element = dom::asElement(node);
        const StringView candidates[] = { dom::attribute(element, "id"), dom::isHtml(element) ? dom::attribute(element, "name") : StringView() };
        for (StringView name : candidates) {
            if (name.isEmpty())
                continue;
            const js::Key key = js::newKeyLen(context, name.data(), name.length());
            if (!key)
                return -1;
            u32 ignored;
            bool known = js::isArrayIndex(context, &ignored, key);
            for (usize position = total; position < names.size() && !known; ++position)
                known = js::sameKey(names[position].key, key);
            const int visible = known ? 0 : collection->visibleName(context, object, key, nullptr);
            if (visible < 0)
                return -1;
            if (visible)
                names.push({ false, key });
        }
    }
    return 0;
}

int NodeCollection::reservesProperty(js::Context* context, js::Value object, js::Key key)
{
    u32 index;
    auto* collection = from(js::runtimeOf(context), object);
    return !collection ? 0 : js::isArrayIndex(context, &index, key) ? 1 : collection->visibleName(context, object, key, nullptr);
}

int NodeCollection::assignProperty(js::Context* context, js::Value object, js::Key key, js::Value value)
{
    u32 index;
    auto* collection = from(js::runtimeOf(context), object);
    if (!collection || !collection->m_writable || !js::isArrayIndex(context, &index, key))
        return 0;
    js::Value arguments[] = { js::newUint32(context, index), value };
    return js::isException(js::call(context, collection->slot(Writer), js::kUndefined, 2, arguments)) ? -1 : 1;
}

js::Value NodeCollection::readLength(js::Context* context, js::Value self)
{
    auto* collection = from(js::runtimeOf(context), self);
    u32 total = 0;
    if (!collection)
        return invalidReceiver(context);
    return collection->length(context, total) < 0 ? js::kException : js::newUint32(context, total);
}

js::Value NodeCollection::readItem(js::Context* context, js::Value self, int count, js::Value* arguments)
{
    auto* collection = from(js::runtimeOf(context), self);
    if (!collection)
        return invalidReceiver(context);
    if (!count)
        return js::throwTypeError(context, "An index is required.");
    u32 index = 0;
    if (js::toUint32(context, &index, arguments[0]) < 0)
        return js::kException;
    js::Value value = collection->at(context, index);
    return js::isUndefined(value) ? js::kNull : value;
}

js::Value NodeCollection::readNamedItem(js::Context* context, js::Value self, int count, js::Value* arguments)
{
    auto* collection = from(js::runtimeOf(context), self);
    if (!collection)
        return invalidReceiver(context);
    if (!count)
        return js::throwTypeError(context, "A name is required.");
    size_t length = 0;
    const char* text = js::toCStringLen(context, &length, arguments[0]);
    if (!text)
        return js::kException;
    js::Value value = collection->namedValue(context, StringView(text, length));
    js::freeCString(context, text);
    return js::isUndefined(value) ? js::kNull : value;
}

js::ClassId NodeCollection::registerClass(js::Runtime* runtime, bool named)
{
    static constexpr js::Exotic listProperties {
        .find = &ownProperty,
        .at = &elementAt,
        .knows = &knowsElement,
        .names = &ownPropertyNames,
        .reserves = &reservesProperty,
        .refusal = "Cannot define a collection element",
        .indexed = true,
        .named = false,
    };
    static constexpr js::Exotic collectionProperties {
        .find = &ownProperty,
        .at = &elementAt,
        .knows = &knowsElement,
        .names = &ownPropertyNames,
        .reserves = &reservesProperty,
        .assign = &assignProperty,
        .refusal = "Cannot define a collection element",
        .indexed = true,
        .yieldsToProperties = true,
    };
    js::ClassDefinition definition;
    definition.name = named ? "NodeCollection" : "NodeList";
    definition.exotic = named ? &collectionProperties : &listProperties;
    definition.slots = SlotCount;
    definition.finalize = [](js::Runtime*, void* opaque) {
        auto* collection = static_cast<NodeCollection*>(opaque);
        auto& collections = collection->m_runtime->m_collections;
        collections.last()->m_position = collection->m_position;
        collections.removeUnordered(collection->m_position);
        destroyAt(collection);
        memory::deallocate(Pool::Script, collection, sizeof(NodeCollection));
    };
    return js::newClass(runtime, definition);
}

js::Value NodeCollection::createBindings(js::Context* context)
{
    js::Value bindings = js::newObject(context);
    js::setProperty(context, bindings, "create", js::newFunction(context, &create, "create", 4));
    js::setProperty(context, bindings, "length", js::newGetter(context, &readLength, "get length"));
    js::setProperty(context, bindings, "item", js::newFunction(context, &readItem, "item", 1));
    js::setProperty(context, bindings, "namedItem", js::newFunction(context, &readNamedItem, "namedItem", 1));
    return bindings;
}

}
