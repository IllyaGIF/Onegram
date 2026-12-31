#pragma once

#include "base/atom.h"
#include "base/vector.h"
#include "dom/element.h"
#include "dom/node_release.h"

#include "js/js.h"

namespace mh::script {

class ScriptDocument;
class ScriptRuntime;

class NodeCollection {
public:
    enum class Kind : u8 {
        Static,
        ChildNodes,
        Children,
        TagName,
        TagNameNS,
        ClassName,
        Reader,
        CachedReader,
        Count,
    };

    static js::ClassId registerClass(js::Runtime*, bool named);
    static js::Value createBindings(js::Context*);
    static void collectHeldRoots(ScriptRuntime&);
    static void forgetDocument(ScriptRuntime&, const ScriptDocument&);
    static void releaseMoved(ScriptDocument& former, const dom::Node* root);
    static void followMoved(ScriptDocument& former);
    static js::Value createStatic(js::Context*, js::Value prototype, js::Value root, const Vector<dom::Node*, Pool::Script>& nodes);

private:
    enum Slot : u32 {
        Root,
        ReaderFunction,
        Elements,
        Wrappers,
        Writer = Wrappers,
        SlotCount,
    };

    static NodeCollection* from(js::Runtime*, js::Value object);
    static js::Value create(js::Context*, js::Value, int count, js::Value* arguments);
    static js::Value readLength(js::Context*, js::Value self);
    static js::Value readItem(js::Context*, js::Value self, int count, js::Value* arguments);
    static js::Value readNamedItem(js::Context*, js::Value self, int count, js::Value* arguments);
    static js::Value elementAt(js::Context*, void* opaque, u32 index);
    static bool knowsElement(const void* opaque, u32 index);
    static int ownProperty(js::Context*, js::Value object, js::Key key, js::Property*);
    static int ownPropertyNames(js::Context*, js::Value object, Vector<js::PropertyName>& names);
    static int reservesProperty(js::Context*, js::Value object, js::Key key);
    static int assignProperty(js::Context*, js::Value object, js::Key key, js::Value value);
    static js::Value instantiate(js::Context*, js::Value prototype, bool named, NodeCollection*& collection);

    bool isLive() const { return m_kind != Kind::Static && m_kind != Kind::Reader && m_kind != Kind::CachedReader; }
    bool usesReader() const { return m_kind == Kind::Reader || m_kind == Kind::CachedReader; }
    bool isCollected() const { return js::isUndefined(m_object.get()); }
    js::Value slot(Slot index) const { return js::slot(m_object.get(), index); }
    void setSlot(Slot index, js::Value value) { js::setSlot(m_object.get(), index, value); }
    void setRoot(js::Value root);
    void forgetNodes();
    void beginWalk(ScriptDocument&, dom::Node* root);
    dom::Node* advance(dom::Node* root);
    bool matches(dom::Element* element) const;
    dom::Node* nodeAt(ScriptDocument&, u32 index);
    js::Value readElements(js::Context*);
    js::Value at(js::Context*, u32 index);
    int length(js::Context*, u32& length);
    js::Value namedValue(js::Context*, StringView name);
    int visibleName(js::Context*, js::Value object, js::Key key, js::Value* value);

    ScriptRuntime* m_runtime { nullptr };
    ScriptDocument* m_document { nullptr };
    usize m_position { 0 };
    Kind m_kind { Kind::Static };
    bool m_named { false };
    bool m_writable { false };
    bool m_complete { false };
    bool m_quirks { false };
    bool m_simpleTag { false };
    bool m_html { false };
    bool m_validVersion { false };
    u32 m_version { 0 };
    js::Weak m_object;
    dom::Node* m_cursor { nullptr };
    uintptr_t m_tag { 0 };
    const lxb_dom_document_t* m_tagOwner { nullptr };
    const AtomTable* m_atoms { nullptr };
    Vector<Atom, Pool::Script> m_classes;
    Vector<char, Pool::Script> m_name;
    Vector<char, Pool::Script> m_namespace;
    Vector<dom::Node*, Pool::Script> m_nodes;
};

}
