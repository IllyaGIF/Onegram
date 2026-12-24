#include "script/script_document.h"
#include "dom/xml.h"
#include "style/animation.h"
#include "style/computed_value.h"
#include "style/value_converter.h"

#include "audio/web_audio.h"
#include "media_backend.h"
#include "media/media_source.h"
#include "base/utf8.h"
#include "dom/form_control.h"
#include "css/color.h"
#include "css/selector_matcher.h"
#include "css/stylesheet.h"
#include "css/syntax.h"
#include "css/tokenizer.h"
#include "image/image.h"
#include "net/cookie_jar.h"
#include "net/http_cache.h"
#include "net/mime_type.h"
#include "net/websocket.h"
#include "paint/canvas_raster.h"
#include "platform/clock.h"
#include "platform/collation.h"
#include "platform/entropy.h"
#include "platform/file.h"
#include "platform/intl_format.h"
#include "platform/trace.h"
#include "script/cache_store.h"
#include "script/idb_store.h"
#include "script/text_codec.h"
#include "crypto/web_crypto.h"
#include "script/worker_thread.h"
#include "text/segmentation.h"
#include "wasm/wasm_js.h"

#include <lexbor/dom/interfaces/character_data.h>
#include <lexbor/dom/interfaces/document_fragment.h>
#include <lexbor/dom/interfaces/document_type.h>
#include <lexbor/dom/interfaces/processing_instruction.h>
#include <lexbor/html/interfaces/element.h>
#include <lexbor/html/interfaces/template_element.h>
#include <lexbor/html/parser.h>
#include <lexbor/html/serialize.h>
#include <lexbor/ns/ns.h>
#include <spng/spng.h>
#include "image/image_encoder.h"
#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_OUTLINE_H
#include FT_STROKER_H
#if defined(__APPLE__)
#include <dlfcn.h>
#include <mach-o/loader.h>
extern "C" {
#include <mbedtls/constant_time.h>
}
#include <mbedtls/md.h>
#include <mbedtls/sha256.h>
#endif
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

namespace mh::script {

namespace {

struct BuiltinScript {
    const char* name;
    usize length;
    const char* bytecode;

    JSValue evaluate(JSContext* context) const
    {
        JSValue function = JS_ReadObject(context, reinterpret_cast<const u8*>(bytecode), length, JS_READ_OBJ_BYTECODE);
        return JS_IsException(function) ? function : JS_EvalFunction(context, function);
    }
};

constexpr BuiltinScript kBuiltins[] = {
#include "builtins.inc"
};

enum Operation : int {
    kDocument,
    kNodeType,
    kNodeName,
    kParent,
    kFirstChild,
    kLastChild,
    kNextSibling,
    kPreviousSibling,
    kGetText,
    kSetText,
    kGetAttribute,
    kSetAttribute,
    kRemoveAttribute,
    kAttributes,
    kAttributeNode,
    kAttributeLocalName,
    kAttributeNamespace,
    kAttributePrefix,
    kAttributeOwner,
    kCreateAttribute,
    kAttachAttribute,
    kCreateElement,
    kCreateText,
    kCreateComment,
    kCreateCDATA,
    kCreateProcessingInstruction,
    kCreateFragment,
    kInsert,
    kRemove,
    kClone,
    kInnerHtml,
    kSetInnerHtml,
    kParseFragment,
    kOuterHtml,
    kQuery,
    kQueryAll,
    kMatches,
    kById,
    kRect,
    kClientRects,
    kCookie,
    kSetCookie,
    kHref,
    kNavigate,
    kReload,
    kSetTimer,
    kClearTimer,
    kNow,
    kRequest,
    kAbort,
    kViewport,
    kLog,
    kRegister,
    kMatchMedia,
    kHistory,
    kBaseHref,
    kLocalName,
    kIsHtml,
    kResolve,
    kUserAgent,
    kTimeZone,
    kUrlParts,
    kPushState,
    kSupports,
    kComputedStyle,
    kScrollTo,
    kDialog,
    kScrollPosition,
    kImageState,
    kSubmit,
    kEncodeUtf8,
    kDecodeUtf8,
    kEncodeUtf8Into,
    kControlValue,
    kSetControlValue,
    kControlChecked,
    kSetControlChecked,
    kResetControl,
    kControlSelection,
    kSetControlSelection,
    kFocusControl,
    kDetachBuffer,
    kStyleSheet,
    kCssRuleTexts,
    kNavigationTiming,
    kModuleCompile,
    kModuleEvaluate,
    kModuleNamespace,
    kModuleChanged,
    kAdoptStyleSheets,
    kJavaScriptMime,
    kModuleLink,
    kRandomValues,
    kElementFromPoint,
    kElementsFromPoint,
    kElementMetric,
    kNodesEqual,
    kRequestPause,
    kControlDisabled,
    kAttachShadow,
    kShadowRoot,
    kShadowHost,
    kShadowFlags,
    kHasShadowRoots,
    kAssignedSlot,
    kAssignedNodes,
    kManualSlot,
    kAssignSlotNodes,
    kComposedRoot,
    kCreateElementNS,
    kElementNamespace,
    kElementPrefix,
    kOrigin,
    kCanvasPresent,
    kCanvasColor,
    kCanvasText,
    kFontsLoading,
    kFontCheck,
    kFontFace,
    kMediaAvailable,
    kMedia,
    kCanvasStroke,
    kCanvasPaint,
    kCanvasImage,
    kCanvasMask,
    kCanvasResample,
    kEncodeCanvas,
    kCanvasSource,
    kCanvasDecode,
    kStorage,
    kStorageRegister,
    kStorageNotify,
    kIndexedDBConnection,
    kIndexedDBLock,
    kIndexedDBUnlock,
    kIndexedDBRead,
    kIndexedDBWrite,
    kWorkerStart,
    kWorkerSend,
    kWorkerTerminate,
    kFrameId,
    kFrameWindow,
    kFrameRelations,
    kCurrentFrameId,
    kFrameNavigate,
    kOpaqueOrigin,
    kAllowsAuthorCode,
    kTouchBlocking,
    kAllowsForms,
    kFrameDocument,
    kRegisterFrame,
    kFramePostMessage,
    kClonePortData,
    kPortDocumentActive,
    kCreateBlobUrl,
    kCaptureBlobUrl,
    kRevokeBlobUrl,
    kResizeGeometry,
    kSetModal,
    kBroadcastActive,
    kBroadcastOpen,
    kBroadcastPost,
    kBroadcastClose,
    kParseHtml,
    kOwnerDocument,
    kAdoptNode,
    kDocumentMode,
    kTemplateContent,
    kDocumentTypeId,
    kRegisterPerformance,
    kRegisterFontFaces,
    kRegisterRejection,
    kInstallIntl,
    kIntlRegistryKey,
    kCollatorLocales,
    kCollator,
    kCollatorCompare,
    kIntlData,
    kNumberFormat,
    kFormatNumber,
    kDateFormat,
    kFormatDate,
    kDocumentVisible,
    kWriteMarkup,
    kParseHtmlResponse,
    kControlUserValue,
    kAttributeSnapshot,
    kElementScrollPosition,
    kElementScrollTo,
    kTextClientRects,
    kSetPageSelection,
    kCaretAtPoint,
    kDecodeResponseText,
    kRegisterFormState,
    kFormValidationChanged,
    kOpenWindow,
    kRegisterTouch,
    kOpenMarkup,
    kCloseMarkup,
    kWindowName,
    kCreateWindowProperties,
    kInstallWindowIndices,
    kWindowNamedElements,
    kWindowNamedFrame,
    kScrollPortRect,
    kFixedScrollScope,
    kDirtyControlValue,
    kDocumentReferrer,
    kDocumentLastModified,
    kNavigationServerTiming,
    kStorageEstimate,
    kInertDocumentLoading,
    kNotifyUserActivation,
    kColorInput,
    kRegisterCustomElements,
    kParseXml,
    kCreateXmlDocument,
    kCreateDocumentType,
    kDocumentContentType,
    kDocumentEncoding,
    kAnimations,
    kAnimation,
    kCreateAnimation,
    kConfigureAnimation,
    kAnimationKeyframes,
    kRenderingTick,
    kSelectionBoundary,
    kProxyNamedChild,
    kKeyframeSelectors,
    kKeyframesName,
    kParseXmlFragment,
    kWindowProxy,
    kWindowOpener,
    kWindowAction,
    kProxyPostMessage,
    kPiAttributes,
    kAnimationValue,
    kWindowClosed,
    kXmlNameValid,
    kSelectionLine,
    kAnimationOffset,
    kSheetState,
    kAnimationPseudo,
    kCommitAnimation,
    kElementsByTagName,
    kElementsByTagNameNS,
    kElementsByClassName,
    kContains,
    kStyleDeclarations,
    kModulePrepare,
    kOperationCount,
};

const char* const kOperationNames[kOperationCount] = {
    "document", "nodeType", "nodeName", "parent", "firstChild", "lastChild", "nextSibling", "previousSibling",
    "getText", "setText", "getAttribute", "setAttribute", "removeAttribute", "attributes", "attributeNode", "attributeLocalName", "attributeNamespace",
    "attributePrefix", "attributeOwner", "createAttribute", "attachAttribute",
    "createElement", "createText", "createComment", "createCDATA", "createProcessingInstruction", "createFragment", "insert", "remove", "clone",
    "innerHtml", "setInnerHtml", "parseFragment", "outerHtml", "query", "queryAll", "matches", "byId", "rect", "clientRects",
    "cookie", "setCookie", "href", "navigate", "reload", "setTimer", "clearTimer", "now",
    "request", "abort", "viewport", "log", "register", "matchMedia", "history", "baseHref",
    "localName", "isHtml", "resolve", "userAgent", "timeZone", "urlParts", "pushState", "supports", "computedStyle",
    "scrollTo", "dialog", "scrollPosition", "imageState", "submit", "encodeUtf8", "decodeUtf8", "encodeUtf8Into",
    "controlValue", "setControlValue", "controlChecked", "setControlChecked", "resetControl", "controlSelection", "setControlSelection",
    "focusControl",
    "detachBuffer",
    "styleSheet", "cssRuleTexts",
    "navigationTiming",
    "moduleCompile", "moduleEvaluate", "moduleNamespace", "moduleChanged",
    "adoptStyleSheets",
    "javaScriptMime",
    "moduleLink",
    "randomValues",
    "elementFromPoint",
    "elementsFromPoint",
    "elementMetric",
    "nodesEqual",
    "requestPause",
    "controlDisabled",
    "attachShadow",
    "shadowRoot",
    "shadowHost",
    "shadowFlags",
    "hasShadowRoots",
    "assignedSlot",
    "assignedNodes",
    "manualSlot",
    "assignSlotNodes",
    "composedRoot",
    "createElementNS",
    "elementNamespace",
    "elementPrefix",
    "origin",
    "canvasPresent",
    "canvasColor",
    "canvasText",
    "fontsLoading",
    "fontCheck",
    "fontFace",
    "mediaAvailable",
    "media",
    "canvasStroke",
    "canvasPaint",
    "canvasImage",
    "canvasMask",
    "canvasResample",
    "encodeCanvas",
    "canvasSource",
    "canvasDecode",
    "storage",
    "storageRegister",
    "storageNotify",
    "idbConnection",
    "idbLock",
    "idbUnlock",
    "idbRead",
    "idbWrite",
    "workerStart",
    "workerSend",
    "workerTerminate",
    "frameId",
    "frameWindow",
    "frameRelations",
    "currentFrameId",
    "frameNavigate",
    "opaqueOrigin",
    "allowsAuthorCode",
    "touchBlocking",
    "allowsForms",
    "frameDocument",
    "registerFrame",
    "framePostMessage",
    "clonePortData",
    "portDocumentActive",
    "createBlobUrl",
    "captureBlobUrl",
    "revokeBlobUrl",
    "resizeGeometry",
    "setModal",
    "broadcastActive",
    "broadcastOpen",
    "broadcastPost",
    "broadcastClose",
    "parseHtml", "ownerDocument", "adoptNode", "documentMode", "templateContent", "documentTypeId",
    "registerPerformance",
    "registerFontFaces",
    "registerRejection",
    "installIntl",
    "intlRegistryKey",
    "collatorLocales",
    "collator",
    "collatorCompare",
    "intlData",
    "numberFormat",
    "formatNumber",
    "dateFormat",
    "formatDate",
    "documentVisible",
    "writeMarkup",
    "parseHtmlResponse",
    "controlUserValue",
    "attributeSnapshot",
    "elementScrollPosition",
    "elementScrollTo",
    "textClientRects",
    "setPageSelection",
    "caretAtPoint",
    "decodeResponseText",
    "registerFormState",
    "formValidationChanged",
    "openWindow",
    "registerTouch",
    "openMarkup",
    "closeMarkup",
    "windowName",
    "createWindowProperties",
    "installWindowIndices",
    "windowNamedElements",
    "windowNamedFrame",
    "scrollPortRect",
    "fixedScrollScope",
    "dirtyControlValue",
    "documentReferrer",
    "documentLastModified", "navigationServerTiming", "storageEstimate",
    "inertDocumentLoading",
    "notifyUserActivation",
    "colorInput",
    "registerCustomElements",
    "parseXml", "createXmlDocument", "createDocumentType",
    "documentContentType",
    "documentEncoding",
    "animations", "animation", "createAnimation", "configureAnimation", "animationKeyframes", "renderingTick", "selectionBoundary", "proxyNamedChild", "keyframeSelectors", "keyframesName", "parseXmlFragment", "windowProxy", "windowOpener", "windowAction", "proxyPostMessage", "piAttributes", "animationValue", "windowClosed", "xmlNameValid", "selectionLine", "animationOffset", "sheetState", "animationPseudo", "commitAnimation",
    "elementsByTagName", "elementsByTagNameNS", "elementsByClassName",
    "contains", "styleDeclarations", "modulePrepare",
};

JSClassID windowPropertiesClass(JSRuntime* runtime)
{
    return static_cast<ScriptRuntime*>(JS_GetRuntimeOpaque(runtime))->classId(ScriptClass::WindowProperties);
}

struct WindowProperties {
    JSValue lookup;
};

WindowProperties* windowProperties(JSRuntime* runtime, JSValueConst object)
{
    return static_cast<WindowProperties*>(JS_GetOpaque(object, windowPropertiesClass(runtime)));
}

int windowProperty(JSContext* context, JSPropertyDescriptor* descriptor, JSValueConst object, JSAtom key)
{
    auto* properties = windowProperties(JS_GetRuntime(context), object);
    if (!properties)
        return 0;
    JSValue name = JS_AtomToValue(context, key);
    if (JS_IsException(name))
        return -1;
    if (!JS_IsString(name)) {
        JS_FreeValue(context, name);
        return 0;
    }
    JSValue value = JS_Call(context, properties->lookup, JS_UNDEFINED, 1, &name);
    JS_FreeValue(context, name);
    if (JS_IsException(value))
        return -1;
    if (JS_IsUndefined(value) || !descriptor) {
        const auto found = !JS_IsUndefined(value);
        JS_FreeValue(context, value);
        return found;
    }
    *descriptor = { JS_PROP_CONFIGURABLE | JS_PROP_WRITABLE, value, JS_UNDEFINED, JS_UNDEFINED };
    return 1;
}

bool registerWindowProperties(JSRuntime* runtime, JSClassID id)
{
    if (JS_IsRegisteredClass(runtime, id))
        return true;
    static JSClassExoticMethods methods = [] {
        JSClassExoticMethods result {};
        result.get_own_property = &windowProperty;
        result.define_own_property = [](JSContext* context, JSValueConst, JSAtom, JSValueConst, JSValueConst, JSValueConst, int flags) {
            if (flags & JS_PROP_THROW) {
                JS_ThrowTypeError(context, "Cannot define a property on WindowProperties");
                return -1;
            }
            return 0;
        };
        result.delete_property = [](JSContext*, JSValueConst, JSAtom) { return 0; };
        result.reject_own_writes = true;
        result.immutable_prototype = true;
        result.always_extensible = true;
        return result;
    }();
    JSClassDef definition {};
    definition.class_name = "WindowProperties";
    definition.exotic = &methods;
    definition.gc_mark = [](JSRuntime* rt, JSValueConst object, JS_MarkFunc* mark) {
        if (auto* properties = windowProperties(rt, object))
            JS_MarkValue(rt, properties->lookup, mark);
    };
    definition.finalizer = [](JSRuntime* rt, JSValue object) {
        if (auto* properties = windowProperties(rt, object)) {
            JS_FreeValueRT(rt, properties->lookup);
            js_free_rt(rt, properties);
        }
    };
    return JS_NewClass(runtime, id, &definition) == 0;
}

JSClassID windowIndicesClass(JSRuntime* runtime)
{
    return static_cast<ScriptRuntime*>(JS_GetRuntimeOpaque(runtime))->classId(ScriptClass::WindowIndices);
}

WindowProperties* windowIndices(JSRuntime* runtime, JSValueConst object)
{
    return static_cast<WindowProperties*>(JS_GetOpaque(object, windowIndicesClass(runtime)));
}

JSValue windowIndexValue(JSContext* context, JSValueConst object, JSValueConst index)
{
    const auto* binding = windowIndices(JS_GetRuntime(context), object);
    return binding ? JS_Call(context, binding->lookup, JS_UNDEFINED, 1, &index) : JS_UNDEFINED;
}

int windowIndexedProperty(JSContext* context, JSPropertyDescriptor* descriptor, JSValueConst object, JSAtom key)
{
    u32 index;
    if (!JS_AtomIsArrayIndex(context, &index, key))
        return 0;
    JSValue value = windowIndexValue(context, object, JS_NewUint32(context, index));
    if (JS_IsException(value))
        return -1;
    if (JS_IsUndefined(value) || !descriptor) {
        const bool defined = !JS_IsUndefined(value);
        JS_FreeValue(context, value);
        return defined;
    }
    *descriptor = { JS_PROP_CONFIGURABLE | JS_PROP_ENUMERABLE, value, JS_UNDEFINED, JS_UNDEFINED };
    return 1;
}

bool registerWindowIndices(JSRuntime* runtime, JSClassID id)
{
    if (JS_IsRegisteredClass(runtime, id))
        return true;
    static JSClassExoticMethods methods = [] {
        JSClassExoticMethods result {};
        result.get_own_property = &windowIndexedProperty;
        result.get_own_property_names = [](JSContext* context, JSPropertyEnum** keys, u32* count, JSValueConst object) {
            JSValue length = windowIndexValue(context, object, JS_UNDEFINED);
            if (JS_IsException(length))
                return -1;
            const int status = JS_ToUint32(context, count, length);
            JS_FreeValue(context, length);
            if (status < 0)
                return -1;
            *keys = nullptr;
            if (!*count)
                return 0;
            *keys = static_cast<JSPropertyEnum*>(js_malloc(context, sizeof(JSPropertyEnum) * *count));
            if (!*keys)
                return -1;
            for (u32 index = 0; index < *count; ++index) {
                const auto atom = JS_NewAtomUInt32(context, index);
                if (atom == JS_ATOM_NULL) {
                    for (u32 previous = 0; previous < index; ++previous)
                        JS_FreeAtom(context, (*keys)[previous].atom);
                    js_free(context, *keys);
                    *keys = nullptr;
                    return -1;
                }
                (*keys)[index] = { true, atom };
            }
            return 0;
        };
        result.define_own_property = [](JSContext* context, JSValueConst object, JSAtom key,
            JSValueConst value, JSValueConst getter, JSValueConst setter, int flags) {
            u32 index;
            if (!JS_AtomIsArrayIndex(context, &index, key))
                return JS_DefineProperty(context, object, key, value, getter, setter, flags | JS_PROP_NO_EXOTIC);
            if (flags & JS_PROP_THROW) {
                JS_ThrowTypeError(context, "Cannot define an indexed Window property");
                return -1;
            }
            return 0;
        };
        result.delete_property = [](JSContext* context, JSValueConst object, JSAtom key) {
            const int found = windowIndexedProperty(context, nullptr, object, key);
            return found < 0 ? found : !found;
        };
        return result;
    }();
    JSClassDef definition {};
    definition.class_name = "Window";
    definition.exotic = &methods;
    definition.gc_mark = [](JSRuntime* rt, JSValueConst object, JS_MarkFunc* mark) {
        if (auto* indices = windowIndices(rt, object))
            JS_MarkValue(rt, indices->lookup, mark);
    };
    definition.finalizer = [](JSRuntime* rt, JSValue object) {
        if (auto* indices = windowIndices(rt, object)) {
            JS_FreeValueRT(rt, indices->lookup);
            js_free_rt(rt, indices);
        }
    };
    return JS_NewClass(runtime, id, &definition) == 0;
}

bool contributesWindowName(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    const auto tag = dom::tagId(element);
    return tag == LXB_TAG_EMBED || tag == LXB_TAG_FORM || tag == LXB_TAG_IMG || tag == LXB_TAG_OBJECT;
}

constexpr u32 kMinimumInterval = 10;
constexpr usize kMaximumScriptName = 160;
constexpr usize kMaximumTimers = 4096;
#if defined(__APPLE__)
constexpr usize kMaximumCachedScript = net::HttpCache::kMaximumEntrySize;
#endif

StringView viewOf(const lxb_char_t* data, usize length)
{
    return StringView(reinterpret_cast<const char*>(data), length);
}

StringView stringView(const lexbor_str_t& text)
{
    return viewOf(text.data, text.length);
}

StringView attributeName(lxb_dom_attr_t* attribute, bool local)
{
    size_t length = 0;
    const auto* bytes = local ? lxb_dom_attr_local_name(attribute, &length) : lxb_dom_attr_qualified_name(attribute, &length);
    return viewOf(bytes, length);
}

StringView attributeValue(const lxb_dom_attr_t& attribute)
{
    return attribute.value ? stringView(*attribute.value) : StringView();
}

lxb_dom_attr_t* findAttribute(dom::Element* element, StringView name, bool namespaced, StringView namespaceUri)
{
    lxb_ns_id_t ns = LXB_NS__UNDEF;
    if (namespaced && !namespaceUri.isEmpty()) {
        const auto* data = lxb_ns_data_by_link(element->node.owner_document->ns,
            reinterpret_cast<const lxb_char_t*>(namespaceUri.data()), namespaceUri.length());
        if (!data)
            return nullptr;
        ns = data->ns_id;
    }
    for (auto* attr = element->first_attr; attr; attr = attr->next) {
        if ((!namespaced || attr->node.ns == ns) && attributeName(attr, namespaced) == name)
            return attr;
    }
    return nullptr;
}

StringView nextClassToken(StringView& tokens)
{
    usize begin = 0;
    while (begin < tokens.length() && isAsciiWhitespace(tokens[begin]))
        ++begin;
    usize end = begin;
    while (end < tokens.length() && !isAsciiWhitespace(tokens[end]))
        ++end;
    StringView token = tokens.substring(begin, end - begin);
    tokens = tokens.substring(end);
    return token;
}

bool matchesClassNames(dom::Element* element, StringView names, bool quirks)
{
    auto* attribute = findAttribute(element, "class", false, {});
    if (!attribute)
        return false;
    StringView classes = attributeValue(*attribute);
    for (StringView name = nextClassToken(names); !name.isEmpty(); name = nextClassToken(names)) {
        StringView remaining = classes;
        for (;;) {
            StringView token = nextClassToken(remaining);
            if (token.isEmpty())
                return false;
            if (quirks ? token.equalsIgnoringAsciiCase(name) : token == name)
                break;
        }
    }
    return true;
}

bool sameElementData(dom::Element* first, dom::Element* second)
{
    if (first->node.ns != second->node.ns || first->node.prefix != second->node.prefix)
        return false;

    size_t firstLength = 0;
    size_t secondLength = 0;
    const lxb_char_t* firstName = lxb_dom_element_qualified_name(first, &firstLength);
    const lxb_char_t* secondName = lxb_dom_element_qualified_name(second, &secondLength);
    if (viewOf(firstName, firstLength) != viewOf(secondName, secondLength))
        return false;

    usize firstCount = 0;
    for (auto* attribute = first->first_attr; attribute; attribute = attribute->next) {
        ++firstCount;
        auto* match = second->first_attr;
        while (match && (attribute->node.ns != match->node.ns || attribute->node.local_name != match->node.local_name))
            match = match->next;
        if (!match)
            return false;
        StringView firstValue = attribute->value ? stringView(*attribute->value) : StringView();
        StringView secondValue = match->value ? stringView(*match->value) : StringView();
        if (firstValue != secondValue)
            return false;
    }
    for (auto* attribute = second->first_attr; attribute; attribute = attribute->next) {
        if (!firstCount)
            return false;
        --firstCount;
    }
    return firstCount == 0;
}

bool sameNodeData(dom::Node* first, dom::Node* second)
{
    if (first->type != second->type)
        return false;

    switch (first->type) {
    case LXB_DOM_NODE_TYPE_ATTRIBUTE:
        return first->ns == second->ns && first->local_name == second->local_name
            && attributeValue(*lxb_dom_interface_attr(first)) == attributeValue(*lxb_dom_interface_attr(second));
    case LXB_DOM_NODE_TYPE_ELEMENT:
        return sameElementData(dom::asElement(first), dom::asElement(second));
    case LXB_DOM_NODE_TYPE_DOCUMENT_TYPE: {
        auto* firstType = lxb_dom_interface_document_type(first);
        auto* secondType = lxb_dom_interface_document_type(second);
        return firstType->name == secondType->name
            && stringView(firstType->public_id) == stringView(secondType->public_id)
            && stringView(firstType->system_id) == stringView(secondType->system_id);
    }
    case LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION: {
        auto* firstInstruction = lxb_dom_interface_processing_instruction(first);
        auto* secondInstruction = lxb_dom_interface_processing_instruction(second);
        return stringView(firstInstruction->target) == stringView(secondInstruction->target)
            && stringView(firstInstruction->char_data.data) == stringView(secondInstruction->char_data.data);
    }
    case LXB_DOM_NODE_TYPE_TEXT:
    case LXB_DOM_NODE_TYPE_COMMENT:
    case LXB_DOM_NODE_TYPE_CDATA_SECTION:
        return stringView(lxb_dom_interface_character_data(first)->data) == stringView(lxb_dom_interface_character_data(second)->data);
    default:
        return true;
    }
}

bool nodesEqual(dom::Node* first, dom::Node* second)
{
    if (first == second || !first || !second)
        return first == second;

    dom::Node* left = first;
    dom::Node* right = second;
    for (;;) {
        if (!sameNodeData(left, right) || !!left->first_child != !!right->first_child)
            return false;
        if (left->first_child) {
            left = left->first_child;
            right = right->first_child;
            continue;
        }
        while (left != first && !left->next && !right->next) {
            left = left->parent;
            right = right->parent;
        }
        if (left == first)
            return true;
        if (!left->next || !right->next)
            return false;
        left = left->next;
        right = right->next;
    }
}

const lxb_char_t* bytesOf(const Vector<char>& text)
{
    return reinterpret_cast<const lxb_char_t*>(text.data());
}

bool parseMethod(StringView name, net::HttpMethod& method)
{
    struct Entry {
        const char* name;
        net::HttpMethod method;
    };
    static const Entry kMethods[] = { { "GET", net::HttpMethod::Get }, { "HEAD", net::HttpMethod::Head }, { "POST", net::HttpMethod::Post }, { "PUT", net::HttpMethod::Put }, { "DELETE", net::HttpMethod::Delete }, { "PATCH", net::HttpMethod::Patch }, { "OPTIONS", net::HttpMethod::Options } };
    for (const Entry& entry : kMethods) {
        if (name.equalsIgnoringAsciiCase(StringView::fromCString(entry.name))) {
            method = entry.method;
            return true;
        }
    }
    return false;
}

net::CookieContext scriptCookieContext()
{
    net::CookieContext context;
    context.fromScript = true;
    context.topLevelNavigation = true;
    return context;
}

template <typename T> struct RequestOption {
    const char* name;
    T value;
};

template <typename T, usize N> bool readRequestOption(JSContext* context, JSValueConst options, const char* name, const RequestOption<T> (&values)[N], T& output)
{
    JSValue value = JS_GetPropertyStr(context, options, name);
    if (JS_IsException(value))
        return false;
    if (JS_IsUndefined(value)) {
        JS_FreeValue(context, value);
        return true;
    }
    const char* string = JS_ToCString(context, value);
    JS_FreeValue(context, value);
    if (!string)
        return false;
    bool found = false;
    for (const RequestOption<T>& entry : values) {
        if (strcmp(string, entry.name) == 0) {
            output = entry.value;
            found = true;
            break;
        }
    }
    JS_FreeCString(context, string);
    if (!found)
        JS_ThrowTypeError(context, "invalid request %s", name);
    return found;
}

}

class ScriptDocument::Request final : public net::ResourceClient {
public:
    Request(ScriptDocument& owner, u32 id, JSValue callback, net::NetworkContext& network)
        : owner(owner)
        , id(id)
        , callback(callback)
        , loader(network, *this)
    {
    }

    ~Request()
    {
        js_free_rt(owner.m_runtime.raw(), body);
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 responseStatus, const net::HeaderList& responseHeaders) override
    {
        status = responseStatus;
        finalUrl = url.clone();
        responseType = loader.responseType();
        for (usize index = 0; index < responseHeaders.size(); ++index) {
            StringView name = responseHeaders.name(index);
            StringView value = responseHeaders.value(index);
            if (responseType == net::ResponseType::Opaque || responseType == net::ResponseType::OpaqueRedirect || name.equalsIgnoringAsciiCase("set-cookie") || name.equalsIgnoringAsciiCase("set-cookie2"))
                continue;
            if (responseType == net::ResponseType::Cors && !net::corsHeaderExposed(name, responseHeaders, loader.usesCredentials()))
                continue;
            headers.append(name.data(), name.length());
            headers.append(": ", 2);
            headers.append(value.data(), value.length());
            headers.append("\r\n", 2);
        }
        if (streaming) {
            JSContext* context = owner.m_context;
            bool opaque = responseType == net::ResponseType::Opaque || responseType == net::ResponseType::OpaqueRedirect;
            JSValue arguments[] = {
                JS_NewInt32(context, 0), JS_NewInt32(context, status),
                JS_NewStringLen(context, headers.data(), headers.size()),
                opaque ? JS_NewString(context, "") : owner.string(finalUrl.href()),
                JS_UNDEFINED, JS_NewInt32(context, static_cast<int>(responseType)),
                JS_NewBool(context, loader.redirectCount() != 0),
            };
            dispatchStream(7, arguments);
        }
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (overflow || responseType == net::ResponseType::Opaque || responseType == net::ResponseType::OpaqueRedirect)
            return;
        if (streaming) {
            if (!length)
                return;
            JSContext* context = owner.m_context;
            JSValue buffer = JS_NewArrayBufferCopy(context, data, length);
            if (JS_IsException(buffer)) {
                owner.report("stream buffer");
                overflow = true;
                loader.setReadPaused(true);
                JSValue arguments[] = { JS_NewInt32(context, 2), JS_NewInt32(context, static_cast<int>(net::NetError::OutOfMemory)) };
                dispatchStream(2, arguments);
                return;
            }
            JSValue arguments[] = { JS_NewInt32(context, 1), JS_UNDEFINED, JS_UNDEFINED, JS_UNDEFINED, buffer };
            dispatchStream(5, arguments);
            return;
        }
        if (length > kMaximumResponse - bodySize) {
            overflow = true;
            return;
        }
        usize needed = bodySize + length;
        if (needed > bodyCapacity) {
            usize capacity = bodyCapacity ? bodyCapacity : 32768;
            while (capacity < needed)
                capacity = capacity > kMaximumResponse / 2 ? kMaximumResponse : capacity * 2;
            void* resized = js_realloc_rt(owner.m_runtime.raw(), body, capacity);
            if (!resized) {
                overflow = true;
                return;
            }
            body = static_cast<u8*>(resized);
            bodyCapacity = capacity;
        }
        if (length)
            memcpy(body + bodySize, data, length);
        bodySize = needed;
    }

    void onResourceTiming(const net::Url& url, const net::ResourceTiming& timing) override
    {
        if (overflow)
            return;
        if (!id) {
            timingUrl = url.clone();
            resourceTiming = timing.clone();
        } else {
            owner.resourceTiming(url, timing, initiator);
        }
    }

    void onResourceFinished(net::NetError error) override
    {
        if (finished || (id && error == net::NetError::Aborted))
            return;
        finished = true;
        resultError = overflow ? net::NetError::OutOfMemory : error;
        if (!id)
            return;
        if (streaming) {
            JSValue arguments[] = { JS_NewInt32(owner.m_context, 2), JS_NewInt32(owner.m_context, static_cast<int>(resultError)) };
            dispatchStream(2, arguments);
            reapTimer = owner.m_host->scriptNetwork().loop.scheduleIO(&Request::reap, this);
        } else {
            owner.requestFinished(*this, resultError);
        }
    }

    void dispatchStream(int count, JSValue* arguments)
    {
        owner.m_runtime.beginInterruptibleTask(owner.m_host->scriptNetwork().loop);
        JSValue result = JS_Call(owner.m_context, callback, JS_UNDEFINED, count, arguments);
        owner.m_runtime.endTask();
        if (JS_IsException(result))
            owner.report("stream request");
        JS_FreeValue(owner.m_context, result);
        for (int index = 0; index < count; ++index)
            JS_FreeValue(owner.m_context, arguments[index]);
        if (!jobsTimer.isValid())
            jobsTimer = owner.m_host->scriptNetwork().loop.scheduleIO(&Request::runJobs, this);
    }

    static void runJobs(void* opaque)
    {
        Request* request = static_cast<Request*>(opaque);
        request->jobsTimer = net::TimerId();
        if (request->overflow && !request->finished) {
            request->finished = true;
            request->loader.cancel();
            request->reapTimer = request->owner.m_host->scriptNetwork().loop.scheduleIO(&Request::reap, request);
        }
        request->owner.afterTask();
    }

    static void reap(void* opaque)
    {
        Request* request = static_cast<Request*>(opaque);
        request->reapTimer = net::TimerId();
        if (request->streaming)
            request->owner.afterTask();
        request->owner.destroyRequest(request);
    }

    ScriptDocument& owner;
    StringView initiator { "fetch" };
    u32 id;
    JSValue callback;
    net::ResourceLoader loader;
    net::Url finalUrl;
    net::Url timingUrl;
    net::ResourceTiming resourceTiming;
    net::HeaderList requestHeaders;
    Vector<u8> requestBody;
    Vector<char> headers;
    u8* body { nullptr };
    usize bodySize { 0 };
    usize bodyCapacity { 0 };
    net::TimerId reapTimer;
    net::TimerId jobsTimer;
    bool streaming { false };
    u32 peakQueued { 0 };
    u32 pauses { 0 };
    bool paused { false };
    u16 status { 0 };
    net::ResponseType responseType { net::ResponseType::Basic };
    net::NetError resultError { net::NetError::None };
    bool overflow { false };
    bool finished { false };
};

class ScriptDocument::WorkerLoad final : public net::ResourceClient, public net::IoHandler {
public:
    WorkerLoad(ScriptDocument& owner, u32 id, JSValue callback, net::Url url, Vector<char>&& name, Vector<u8, Pool::Script>&& navigator, bool module)
        : m_owner(owner)
        , m_id(id)
        , m_callback(callback)
        , m_url(move(url))
        , m_name(move(name))
        , m_navigator(move(navigator))
        , m_module(module)
        , m_loader(owner.m_host->scriptNetwork(), *this)
    {
    }

    ~WorkerLoad()
    {
        stop();
        loop().cancel(m_reap);
        JS_FreeValue(m_owner.m_context, m_callback);
    }

    u32 id() const { return m_id; }

    void start()
    {
        net::LoadOptions options;
        options.destination = net::RequestDestination::Worker;
        options.mode = net::RequestMode::SameOrigin;
        options.credentials = net::CredentialsMode::SameOrigin;
        options.initiator = &m_owner.m_host->scriptOriginUrl();
        options.siteForCookies = &m_owner.m_host->scriptTopOrigin();
        options.crossSiteCookies = m_owner.m_host->scriptCrossSiteCookies();
        options.referrer = &m_owner.m_host->scriptUrl();
        options.traceNavigation = m_owner.m_host->scriptTraceNavigation();
        if (!m_loader.start(m_url, options))
            fail();
    }

    bool post(const u8* bytes, usize length, WorkerThread::MessageKind kind)
    {
        if (m_stopped)
            return true;
        if (m_started)
            return m_thread.post(bytes, length, kind);
        if (m_pending.size() >= 64 || m_pendingBytes + length > (4u << 20))
            return false;
        WorkerThread::Message entry;
        entry.bytes.append(bytes, length);
        entry.kind = kind;
        m_pending.push(move(entry));
        m_pendingBytes += length;
        return true;
    }

    void terminate()
    {
        stop();
        if (!m_reap.isValid())
            m_reap = loop().schedule(0, &reap, this);
    }

private:
    net::EventLoop& loop() { return m_owner.m_host->scriptNetwork().loop; }

    static void reap(void* opaque)
    {
        auto& worker = *static_cast<WorkerLoad*>(opaque);
        worker.m_reap = net::TimerId();
        worker.m_owner.destroyWorker(&worker);
    }

    static void reportLoadFailure(void* opaque)
    {
        auto& worker = *static_cast<WorkerLoad*>(opaque);
        worker.m_reap = net::TimerId();
        worker.deliver(1, JS_NewString(worker.m_owner.m_context, "Worker script could not be loaded"));
        worker.terminate();
    }

    void stop()
    {
        if (m_stopped)
            return;
        m_stopped = true;
        m_loader.cancel();
        if (m_started)
            loop().unwatch(m_thread.notification());
        m_thread.stop();
        m_pending.clear();
        m_pendingBytes = 0;
    }

    void fail()
    {
        if (m_stopped || m_reap.isValid())
            return;
        m_reap = loop().schedule(0, &reportLoadFailure, this);
    }

    void deliver(int kind, JSValue value)
    {
        JSContext* context = m_owner.m_context;
        if (!m_stopped) {
            platform::trace::Scope timing("js.worker_message", m_owner.m_host->scriptTraceNavigation(), m_owner.m_host->scriptUrl().hostname());
            JSValue arguments[] = { JS_NewInt32(context, kind), value };
            m_owner.m_runtime.beginInterruptibleTask(m_owner.m_host->scriptNetwork().loop);
            JSValue result = JS_Call(context, m_callback, JS_UNDEFINED, 2, arguments);
            m_owner.m_runtime.endTask();
            if (JS_IsException(result))
                m_owner.report("worker");
            JS_FreeValue(context, result);
        }
        JS_FreeValue(context, value);
        m_owner.afterTask();
    }

    void onResourceRedirect(const net::Url& url, u16) override
    {
        if (!url.username().isEmpty() || !url.password().isEmpty()) {
            fail();
            m_loader.cancel();
        }
    }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        net::MimeType mime;
        StringView type = headers.get("content-type");
        bool allowedType = (url.scheme() == "blob" && type.isEmpty())
            || (net::MimeType::parse(type, mime) && net::isJavaScriptMimeType(mime.essence()));
        m_accepted = status >= 200 && status < 300 && allowedType
            && net::isSameOrigin(m_owner.m_host->scriptOriginUrl(), m_loader.responseOrigin());
        if (!m_accepted) {
            fail();
            m_loader.cancel();
            return;
        }
        m_url = url.clone();
    }

    void onResourceData(const u8* bytes, usize length) override
    {
        constexpr usize maximumSource = 2u << 20;
        if (m_stopped || !m_accepted)
            return;
        if (length > maximumSource - m_source.size()) {
            m_accepted = false;
            fail();
            m_loader.cancel();
            return;
        }
        m_source.append(reinterpret_cast<const char*>(bytes), length);
    }

    void onResourceFinished(net::NetError error) override
    {
        if (m_stopped || m_reap.isValid())
            return;
        if (error != net::NetError::None || !m_accepted || !m_thread.start(m_url, m_owner.m_host->scriptOriginUrl(), move(m_navigator),
                move(m_source), move(m_name), m_module)) {
            fail();
            return;
        }
        m_started = true;
        loop().watch(m_thread.notification(), net::Interest::Read, this);
        for (const auto& message : m_pending)
            m_thread.post(message.bytes.data(), message.bytes.size(), message.kind);
        m_pending.clear();
        m_pendingBytes = 0;
    }

    void onIoReady(bool, bool, bool) override
    {
        Vector<WorkerThread::Message, Pool::Script> messages;
        bool finished = false;
        m_thread.drain(messages, finished);
        JSContext* context = m_owner.m_context;
        for (const auto& message : messages) {
            if (m_stopped)
                break;
            if (message.kind == WorkerThread::MessageKind::Error) {
                deliver(1, JS_NewStringLen(context, reinterpret_cast<const char*>(message.bytes.data()), message.bytes.size()));
                continue;
            }
            JSValue value = JS_ReadObject(context, message.bytes.data(), message.bytes.size(), JS_READ_OBJ_REFERENCE);
            if (JS_IsException(value)) {
                JS_FreeValue(context, JS_GetException(context));
                if (message.kind == WorkerThread::MessageKind::Data)
                    deliver(2, JS_UNDEFINED);
            } else {
                deliver(message.kind == WorkerThread::MessageKind::Fetch ? 3 : 0, value);
            }
        }
        if (finished)
            terminate();
    }

    ScriptDocument& m_owner;
    u32 m_id;
    JSValue m_callback;
    net::Url m_url;
    Vector<char> m_name;
    Vector<u8, Pool::Script> m_navigator;
    bool m_module;
    net::ResourceLoader m_loader;
    WorkerThread m_thread;
    Vector<char> m_source;
    Vector<WorkerThread::Message, Pool::Script> m_pending;
    usize m_pendingBytes { 0 };
    net::TimerId m_reap;
    bool m_accepted { false };
    bool m_started { false };
    bool m_stopped { false };
};

void ScriptDocument::destroyWorker(WorkerLoad* worker)
{
    for (usize index = 0; index < m_workers.size(); ++index) {
        if (m_workers[index] == worker) {
            m_workers.remove(index);
            break;
        }
    }
    destroyAt(worker);
    memory::deallocate(Pool::Script, worker, sizeof(WorkerLoad));
    m_runtime.releaseWorker();
}

struct WindowMessage {
    ScriptRuntime& queue;
    u32 group;
    JSValue endpoints;
    u32 id;
    u32 sourceId;
    bool hasPorts;
    u8* bytes;
    usize size;
    Vector<char> expected;
    Vector<char, Pool::Network> origin;
    net::TimerId timer;
};

struct BroadcastRegistration {
    ScriptDocument& owner;
    u32 id;
    Vector<char, Pool::Script> name;
    JSValue callback;
};

struct BroadcastDelivery {
    BroadcastRegistration* target;
    Vector<u8, Pool::Script> bytes;
};

bool ScriptDocument::broadcastActive()
{
    return m_host->scriptBroadcastActive();
}

JSValue ScriptDocument::openBroadcast(JSValueConst name, JSValueConst callback)
{
    auto& runtime = m_runtime;
    if (m_host->scriptOpaqueOrigin() || (m_host->scriptOriginUrl().scheme() != "http" && m_host->scriptOriginUrl().scheme() != "https")
        || (m_host->scriptTopOrigin().scheme() != "http" && m_host->scriptTopOrigin().scheme() != "https"))
        return JS_NewUint32(m_context, 0);
    if (runtime.m_broadcastChannels.size() >= 256 || !runtime.m_nextBroadcastId)
        return JS_ThrowDOMException(m_context, "QuotaExceededError", "Too many broadcast channels");
    size_t size = 0;
    const char* chars = JS_ToCStringLen2(m_context, &size, name, true);
    if (!chars)
        return JS_EXCEPTION;
    if (size > 65536) {
        JS_FreeCString(m_context, chars);
        return JS_ThrowDOMException(m_context, "QuotaExceededError", "Broadcast channel name is too long");
    }
    auto* channel = constructAt<BroadcastRegistration>(memory::allocate(Pool::Script, sizeof(BroadcastRegistration)),
        BroadcastRegistration { *this, runtime.m_nextBroadcastId++, {}, JS_DupValue(m_context, callback) });
    channel->name.append(chars, size);
    JS_FreeCString(m_context, chars);
    runtime.m_broadcastChannels.push(channel);
    return JS_NewUint32(m_context, channel->id);
}

JSValue ScriptDocument::postBroadcast(u32 id, JSValueConst channelName, JSValueConst graph)
{
    size_t size = 0;
    u8* bytes = JS_WriteObject(m_context, &size, graph, JS_WRITE_OBJ_REFERENCE);
    if (!bytes) {
        JS_FreeValue(m_context, JS_GetException(m_context));
        return JS_ThrowDOMException(m_context, "DataCloneError", "The broadcast message could not be cloned");
    }
    if (!broadcastActive() || !id) {
        js_free(m_context, bytes);
        return JS_UNDEFINED;
    }
    size_t nameSize = 0;
    const char* chars = JS_ToCStringLen2(m_context, &nameSize, channelName, true);
    if (!chars) {
        js_free(m_context, bytes);
        return JS_EXCEPTION;
    }
    auto& runtime = m_runtime;
    Vector<BroadcastRegistration*, Pool::Script> targets;
    StringView name(chars, nameSize);
    for (auto* channel : runtime.m_broadcastChannels) {
        auto& other = channel->owner;
        if (channel->id != id && name == StringView(channel->name.data(), channel->name.size())
            && sharesOrigin(other) && net::isSameSite(m_host->scriptTopOrigin(), other.m_host->scriptTopOrigin())
            && m_host->scriptCrossSiteCookies() == other.m_host->scriptCrossSiteCookies() && other.broadcastActive())
            targets.push(channel);
    }
    JS_FreeCString(m_context, chars);
    constexpr usize maximumBytes = 4u << 20;
    const usize deliveryBytes = size + sizeof(BroadcastDelivery);
    if (size > (1u << 20) || (targets.size() && deliveryBytes > (maximumBytes - runtime.m_broadcastBytes) / targets.size())) {
        js_free(m_context, bytes);
        return JS_ThrowDOMException(m_context, "QuotaExceededError", "The broadcast message queue is full");
    }
    for (auto* target : targets) {
        auto* delivery = constructAt<BroadcastDelivery>(memory::allocate(Pool::Script, sizeof(BroadcastDelivery)), BroadcastDelivery { target, {} });
        delivery->bytes.append(bytes, size);
        runtime.m_broadcastQueue.push(delivery);
        runtime.m_broadcastBytes += deliveryBytes;
    }
    js_free(m_context, bytes);
    scheduleBroadcast(runtime);
    return JS_UNDEFINED;
}

void ScriptDocument::scheduleBroadcast(ScriptRuntime& runtime)
{
    if (runtime.m_broadcastTimer.isValid() || runtime.m_broadcastQueue.isEmpty())
        return;
    runtime.m_broadcastLoop = &runtime.m_broadcastQueue.first()->target->owner.m_host->scriptNetwork().loop;
    runtime.m_broadcastTimer = runtime.m_broadcastLoop->schedule(0, &deliverBroadcast, &runtime);
}

void ScriptDocument::releaseBroadcastDelivery(ScriptRuntime& runtime, BroadcastDelivery* delivery)
{
    runtime.m_broadcastBytes -= delivery->bytes.size() + sizeof(BroadcastDelivery);
    destroyAt(delivery);
    memory::deallocate(Pool::Script, delivery, sizeof(BroadcastDelivery));
}

void ScriptDocument::deliverBroadcast(void* opaque)
{
    auto& runtime = *static_cast<ScriptRuntime*>(opaque);
    runtime.m_broadcastTimer = net::TimerId();
    runtime.m_broadcastLoop = nullptr;
    if (runtime.m_broadcastQueue.isEmpty())
        return;
    auto* delivery = runtime.m_broadcastQueue.first();
    runtime.m_broadcastQueue.remove(0);
    auto* channel = delivery->target;
    auto& owner = channel->owner;
    if (owner.broadcastActive()) {
        auto* context = owner.m_context;
        JSValue callback = JS_DupValue(context, channel->callback);
        runtime.beginInterruptibleTask(owner.m_host->scriptNetwork().loop);
        JSValue value = JS_ReadObject(context, delivery->bytes.data(), delivery->bytes.size(), JS_READ_OBJ_REFERENCE);
        bool failed = JS_IsException(value);
        if (failed) {
            JS_FreeValue(context, JS_GetException(context));
            value = JS_UNDEFINED;
        }
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(owner.m_host->scriptOriginUrl(), origin);
        JSValue arguments[] = { JS_NewBool(context, failed), value, JS_NewStringLen(context, origin.data(), origin.size()) };
        releaseBroadcastDelivery(runtime, delivery);
        JSValue result = JS_Call(context, callback, JS_UNDEFINED, 3, arguments);
        runtime.endTask();
        if (JS_IsException(result))
            owner.report("broadcast message");
        JS_FreeValue(context, result);
        JS_FreeValue(context, callback);
        JS_FreeValue(context, value);
        JS_FreeValue(context, arguments[2]);
        owner.afterTask();
    } else {
        releaseBroadcastDelivery(runtime, delivery);
    }
    scheduleBroadcast(runtime);
}

void ScriptDocument::closeBroadcast(u32 id)
{
    auto& runtime = m_runtime;
    for (usize i = 0; i < runtime.m_broadcastChannels.size(); ++i) {
        auto* channel = runtime.m_broadcastChannels[i];
        if (channel->id != id || &channel->owner != this)
            continue;
        runtime.m_broadcastChannels.remove(i);
        for (usize j = runtime.m_broadcastQueue.size(); j; --j) {
            auto* delivery = runtime.m_broadcastQueue[j - 1];
            if (delivery->target == channel) {
                runtime.m_broadcastQueue.remove(j - 1);
                releaseBroadcastDelivery(runtime, delivery);
            }
        }
        JS_FreeValue(m_context, channel->callback);
        destroyAt(channel);
        memory::deallocate(Pool::Script, channel, sizeof(BroadcastRegistration));
        break;
    }
    if (runtime.m_broadcastQueue.isEmpty() && runtime.m_broadcastTimer.isValid()) {
        runtime.m_broadcastLoop->cancel(runtime.m_broadcastTimer);
        runtime.m_broadcastTimer = net::TimerId();
        runtime.m_broadcastLoop = nullptr;
    }
}

ScriptDocument::ScriptDocument(ScriptRuntime& runtime, ScriptHost& host)
    : m_runtime(runtime)
    , m_host(&host)
    , m_timeOrigin(host.scriptNavigationTiming().start)
    , m_epochTimeOrigin(host.scriptNavigationTiming().timeOrigin)
{
    m_frameId = host.scriptContextId();
    JSRuntime* raw = runtime.raw();
    if (!raw)
        return;
    JSClassID nodeClass = runtime.classId(ScriptClass::Node);
    if (!JS_IsRegisteredClass(raw, nodeClass)) {
        JSClassDef definition {};
        definition.class_name = "Node";
        definition.gc_mark = &markWrapper;
        definition.finalizer = &finalizeWrapper;
        JS_NewClass(raw, nodeClass, &definition);
    }
    JSClassID blobUrlClass = runtime.classId(ScriptClass::BlobUrl);
    if (!JS_IsRegisteredClass(raw, blobUrlClass)) {
        JSClassDef definition {};
        definition.class_name = "BlobUrlReference";
        definition.finalizer = [](JSRuntime* runtime, JSValue value) {
            auto& script = *static_cast<ScriptRuntime*>(JS_GetRuntimeOpaque(runtime));
            auto* data = static_cast<net::BlobUrlEntry*>(JS_GetOpaque(value, script.classId(ScriptClass::BlobUrl)));
            auto entry = Ref<net::BlobUrlEntry>::adopt(data);
        };
        if (JS_NewClass(raw, blobUrlClass, &definition) < 0)
            return;
    }
    if (!registerWindowProperties(raw, runtime.classId(ScriptClass::WindowProperties)))
        return;
    if (!registerWindowIndices(raw, runtime.classId(ScriptClass::WindowIndices)))
        return;
    m_context = JS_NewContext(raw);
    if (!m_context)
        return;
    JS_SetContextOpaque(m_context, this);
    {
        JSValue sample = JS_NewError(m_context);
        JSValue prototype = JS_GetPrototype(m_context, sample);
        JSAtom atom = JS_NewAtom(m_context, "stack");
        JSPropertyDescriptor descriptor;
        if (JS_IsObject(prototype) && JS_GetOwnProperty(m_context, &descriptor, prototype, atom) > 0) {
            if (descriptor.flags & JS_PROP_GETSET)
                m_errorStackGetter = JS_DupValue(m_context, descriptor.getter);
            JS_FreeValue(m_context, descriptor.getter);
            JS_FreeValue(m_context, descriptor.setter);
            JS_FreeValue(m_context, descriptor.value);
        }
        JS_FreeAtom(m_context, atom);
        JS_FreeValue(m_context, prototype);
        JS_FreeValue(m_context, sample);
    }
    runtime.m_windowDocuments.push(this);
    JS_SetModuleLoaderFunc(raw, &normalizeModule, &loadModule, nullptr);
    JS_SetHostImportModuleFunc(raw, &importModule);
    JS_AddIntrinsicDOMException(m_context);
    JSValue native = JS_NewObject(m_context);
    for (int operation = 0; operation < kOperationCount; ++operation)
        JS_SetPropertyStr(m_context, native, kOperationNames[operation], JS_NewCFunctionMagic(m_context, &nativeCall, kOperationNames[operation], 0, JS_CFUNC_generic_magic, operation));
    JSValue global = JS_GetGlobalObject(m_context);
    JS_SetPropertyStr(m_context, global, "__mh", native);
    m_window = global;
    auto* entry = m_runtime.m_proxyCaller;
    m_runtime.m_proxyCaller = this;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    JSValue result = kBuiltins[0].evaluate(m_context);
    if (!JS_IsException(result)) {
        wasm::installWebAssembly(m_context);
        net::installRealtimeApis(m_context, this, result);
        audio::installWebAudioAndMse(m_context, result);
        if (!host.scriptOpaqueOrigin() && net::isPotentiallyTrustworthy(host.scriptOriginUrl())) {
            Vector<char, Pool::Network> origin;
            net::serializeOrigin(host.scriptOriginUrl(), origin);
            installCacheStorage(m_context, m_runtime.profile(), StringView(origin.data(), origin.size()), result);
            crypto::installWebCrypto(m_context);
        }
    }
    m_runtime.endTask();
    if (JS_IsException(result))
        report("prelude");
    JS_FreeValue(m_context, result);
    {
        JSValue proxy = windowProxy(m_frameId);
        if (!JS_IsException(proxy)) {
            JS_FreeValue(m_context, m_window);
            m_window = proxy;
            JSValue arguments[] { proxy, proxy, proxy, JS_NULL };
            JSValue bound = JS_Call(m_context, m_frameBinding, JS_UNDEFINED, 4, arguments);
            JS_FreeValue(m_context, bound);
        } else {
            report("window proxy");
        }
    }
    m_runtime.m_proxyCaller = entry;
    afterTask();
}

ScriptDocument::~ScriptDocument()
{
    m_host->scriptDocument().setParserElementHook(nullptr, nullptr);
    m_host->scriptDocument().setFormStateResolver(nullptr, nullptr);
    unlockIndexedDB(m_idbLock);
    for (int descriptor : m_idbConnections)
        unlockIndexedDB(descriptor);
    if (m_canvasStrokeLibrary)
        FT_Done_FreeType(m_canvasStrokeLibrary);
    if (!m_context)
        return;
    media::destroyMseSessions(m_context);
    net::cleanupRealtimeApis(m_context);
    for (usize i = m_runtime.m_broadcastChannels.size(); i; --i) {
        auto* channel = m_runtime.m_broadcastChannels[i - 1];
        if (&channel->owner == this)
            closeBroadcast(channel->id);
    }
    for (usize index = 0; index < m_runtime.m_storageDocuments.size(); ++index) {
        if (m_runtime.m_storageDocuments[index] == this) {
            m_runtime.m_storageDocuments.remove(index);
            break;
        }
    }
    JS_FreeValue(m_context, m_storageReceiver);
    releaseWebStorage(m_localStorage);
    m_host->scriptNetwork().blobUrls.removeOwner(this);
    net::EventLoop& loop = m_host->scriptNetwork().loop;
    loop.cancel(m_rejectionTimer);
    for (const Rejection& rejection : m_rejections) {
        JS_FreeValue(m_context, rejection.promise);
        JS_FreeValue(m_context, rejection.reason);
    }
    JS_FreeValue(m_context, m_rejectionHandler);
    m_rejectionHandler = JS_UNDEFINED;
    for (Timer* timer : m_timers) {
        loop.cancel(timer->timer);
        JS_FreeValue(m_context, timer->callback);
        destroyAt(timer);
        memory::deallocate(Pool::Script, timer, sizeof(Timer));
    }
    for (usize index = 0; index < m_runtime.m_windowDocuments.size(); ++index) {
        if (m_runtime.m_windowDocuments[index] == this) {
            m_runtime.m_windowDocuments.remove(index);
            break;
        }
    }
    while (!m_workers.isEmpty())
        destroyWorker(m_workers.last());
    while (!m_requests.isEmpty())
        destroyRequest(m_requests.last());
    while (!m_modulePreparations.isEmpty())
        destroyModulePreparation(m_modulePreparations.last());
    JS_DiscardPendingJobs(m_runtime.raw(), m_context);
    Vector<JSValue, Pool::Script> released;
    m_wrappers.forEach([&](void* const&, Wrapper& wrapper) {
        JS_SetOpaque(wrapper.object, nullptr);
        released.push(wrapper.object);
        if (!JS_IsUndefined(wrapper.keeper))
            released.push(wrapper.keeper);
    });
    m_wrappers.clear();
    for (JSValue value : released)
        JS_FreeValue(m_context, value);
    if (m_inertParser)
        lxb_html_parser_unref(m_inertParser);
    for (auto* inert : m_inertDocuments) {
        if (auto* parser = inert->dom_document.parser) {
            inert->dom_document.parser = nullptr;
            lxb_html_parser_unref(static_cast<lxb_html_parser_t*>(parser));
        }
        lxb_html_document_destroy(inert);
    }
    m_inertDocuments.clear();
    m_nodeDocuments.clear();
    JS_FreeValue(m_context, m_performanceRecord);
    JS_FreeValue(m_context, m_dispatcher);
    JS_FreeValue(m_context, m_prototypeFor);
    JS_FreeValue(m_context, m_setCurrentScript);
    JS_FreeValue(m_context, m_formState);
    JS_FreeValue(m_context, m_touchDispatcher);
    JS_FreeValue(m_context, m_customElement);
    JS_FreeValue(m_context, m_geometryChanged);
    JS_FreeValue(m_context, m_fontFacesChanged);
    JS_FreeValue(m_context, m_documentBinding);
    JS_FreeValue(m_context, m_controlAction);
    JS_FreeValue(m_context, m_moduleControl);
    JS_FreeValue(m_context, m_moduleResolve);
    JS_FreeValue(m_context, m_moduleImport);
    JS_FreeValue(m_context, m_frameProxy);
    JS_FreeValue(m_context, m_frameBinding);
    JS_FreeValue(m_context, m_window);
    JS_FreeValue(m_context, m_prepareWindowMessage);
    JS_FreeValue(m_context, m_receiveWindowMessage);
    JS_FreeValue(m_context, m_windowMessageException);
    JS_FreeValue(m_context, m_errorStackGetter);
    for (CompiledModule& module : m_modules)
        JS_FreeValue(m_context, module.code);
    JS_SetContextOpaque(m_context, nullptr);
    JS_FreeContext(m_context);
    m_runtime.collectGarbage();
}

void ScriptDocument::replaceHost(ScriptHost& host)
{
    auto* previousDocument = m_host->scriptDocument().root();
    m_wrappers.forEach([&](void* const& pointer, Wrapper&) {
        auto* node = static_cast<dom::Node*>(pointer);
        if (node->type != LXB_DOM_NODE_TYPE_DOCUMENT && !m_nodeDocuments.contains(node))
            m_nodeDocuments.set(node, previousDocument);
    });
    m_host->scriptDocument().setParserElementHook(nullptr, nullptr);
    m_host->scriptDocument().setFormStateResolver(nullptr, nullptr);
    m_host = &host;
    m_host->scriptDocument().setParserElementHook(&parserElement, this);
    m_host->scriptDocument().setFormStateResolver(&resolveFormState, this);
    JSValue result = JS_Call(m_context, m_documentBinding, JS_UNDEFINED, 0, nullptr);
    if (JS_IsException(result))
        report("document binding");
    JS_FreeValue(m_context, result);
}

bool ScriptDocument::sharesOrigin(const ScriptDocument& other) const
{
    if (this == &other)
        return true;
    const auto& origin = m_host->scriptOriginUrl();
    if (m_host->scriptOpaqueOrigin() || other.m_host->scriptOpaqueOrigin())
        return m_host->scriptOpaqueOrigin() && other.m_host->scriptOpaqueOrigin()
            && m_host->scriptOpaqueOriginId() && m_host->scriptOpaqueOriginId() == other.m_host->scriptOpaqueOriginId();
    return !m_host->scriptOpaqueOrigin() && !other.m_host->scriptOpaqueOrigin()
        && (origin.scheme() == "http" || origin.scheme() == "https")
        && net::isSameOrigin(origin, other.m_host->scriptOriginUrl());
}

JSValue ScriptDocument::proxyCall(JSContext* context, JSValueConst, int count, JSValueConst* arguments, int operation)
{
    auto* runtime = static_cast<ScriptRuntime*>(JS_GetRuntimeOpaque(JS_GetRuntime(context)));
    auto* entry = JS_GetCallingScriptContextSkipping(context, runtime->m_windowProxyContext);
    auto* caller = entry ? static_cast<ScriptDocument*>(JS_GetContextOpaque(entry)) : runtime->m_proxyCaller;
    if (!caller)
        return JS_UNDEFINED;
    auto* previous = runtime->m_proxyCaller;
    runtime->m_proxyCaller = caller;
    JSValue result = caller->call(operation, count, arguments);
    runtime->m_proxyCaller = previous;
    return result;
}

JSValue ScriptDocument::windowProxy(u32 id)
{
    if (!m_runtime.m_windowProxyContext) {
        auto* context = JS_NewContext(m_runtime.raw());
        if (!context)
            return JS_ThrowOutOfMemory(m_context);
        m_runtime.m_windowProxyContext = context;
        JS_AddIntrinsicDOMException(context);
        JSValue global = JS_GetGlobalObject(context);
        JSValue native = JS_NewObject(context);
        const int operations[] { kFrameWindow, kFrameRelations, kFrameNavigate, kProxyNamedChild,
            kWindowAction, kWindowOpener, kProxyPostMessage, kWindowClosed };
        for (auto operation : operations)
            JS_SetPropertyStr(context, native, kOperationNames[operation], JS_NewCFunctionMagic(context, &proxyCall,
                kOperationNames[operation], 0, JS_CFUNC_generic_magic, operation));
        JS_SetPropertyStr(context, native, "createWindowProxy", JS_NewCFunction(context,
            [](JSContext* context, JSValueConst, int count, JSValueConst* arguments) -> JSValue {
                if (count < 2)
                    return JS_ThrowTypeError(context, "WindowProxy requires a target and handler");
                return JS_NewWindowProxy(context, arguments[0], arguments[1]);
            }, "createWindowProxy", 2));
        JS_SetPropertyStr(context, global, "mh", native);
        JS_FreeValue(context, global);
        static const char factory[] =
#include "window_proxy.inc"
        ;
        m_runtime.m_windowProxyFactory = JS_Eval(context, factory, sizeof(factory) - 1, "matterhorn:window-proxy", JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_NATIVE_CODE);
    }
    auto* previous = m_runtime.m_proxyCaller;
    m_runtime.m_proxyCaller = this;
    JSValue argument = JS_NewUint32(m_context, id);
    JSValue proxy = JS_Call(m_context, m_runtime.m_windowProxyFactory, JS_UNDEFINED, 1, &argument);
    m_runtime.m_proxyCaller = previous;
    return proxy;
}

JSValue ScriptDocument::windowView(u32 id)
{
    return windowProxy(id);
}

void ScriptDocument::configureFrame(ScriptDocument& parent, ScriptDocument& top, dom::Element* frame, u32 id)
{
    m_frameId = id;
    bool sameParent = sharesOrigin(parent);
    auto* entry = m_runtime.m_proxyCaller;
    m_runtime.m_proxyCaller = this;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    JSValue proxy = windowProxy(id);
    if (JS_IsException(proxy)) {
        report("frame window");
    } else {
        JS_FreeValue(m_context, m_window);
        m_window = proxy;
        JSValue arguments[] = { proxy,
            sameParent ? JS_DupValue(m_context, parent.m_window) : windowView(parent.m_frameId),
            &parent == &top ? JS_UNDEFINED : windowView(top.m_frameId),
            sameParent ? parent.wrap(dom::asNode(frame)) : JS_NULL };
        JSValue result = JS_Call(m_context, m_frameBinding, JS_UNDEFINED, 4, arguments);
        if (JS_IsException(result))
            report("frame binding");
        for (usize index = 1; index < 4; ++index)
            JS_FreeValue(m_context, arguments[index]);
        JS_FreeValue(m_context, result);
    }
    m_runtime.endTask();
    m_runtime.m_proxyCaller = entry;
}

JSValue ScriptDocument::callWindowMessage(JSContext* context, JSValueConst, int count, JSValueConst* args, int, JSValueConst* data)
{
    if (!count)
        return JS_ThrowTypeError(context, "Window.postMessage requires a message");
    JSValueConst parameters[] = { data[1], args[0], count > 1 ? args[1] : JS_UNDEFINED, count > 2 ? args[2] : JS_UNDEFINED };
    return JS_Call(context, data[0], JS_UNDEFINED, 4, parameters);
}

JSValue ScriptDocument::postWindowMessage(JSContext* context, JSValueConst, int, JSValueConst* args)
{
    auto* owner = static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
    JSContext* callingContext = JS_GetCallingScriptContextSkipping(context,
        static_cast<ScriptRuntime*>(JS_GetRuntimeOpaque(JS_GetRuntime(context)))->m_windowProxyContext);
    auto* sender = callingContext ? static_cast<ScriptDocument*>(JS_GetContextOpaque(callingContext)) : nullptr;
    if (!sender) {
        callingContext = JS_GetEntryScriptContext(context);
        sender = callingContext ? static_cast<ScriptDocument*>(JS_GetContextOpaque(callingContext)) : nullptr;
    }
    if (!owner)
        owner = sender;
    if (!owner || !sender)
        return JS_UNDEFINED;
    u32 id = owner->m_frameId;
    if (!JS_IsUndefined(args[0]) && JS_ToUint32(context, &id, args[0]) < 0)
        return JS_EXCEPTION;
    bool attached = false;
    ScriptDocument* destination = owner->m_host->scriptFrameWindow(id, attached);
    const bool self = sender == destination;
    bool sameOrigin = destination && sender->sharesOrigin(*destination);
    ScriptDocument* errorRealm = sameOrigin ? destination : sender;
    JSValue parameters[] = { args[1], args[2], args[3], JS_NewBool(callingContext, self), errorRealm->m_windowMessageException };
    JSValue prepared = JS_Call(callingContext, sender->m_prepareWindowMessage, JS_UNDEFINED, 5, parameters);
    if (JS_IsException(prepared) || self)
        return prepared;

    JSValue target = JS_GetPropertyUint32(callingContext, prepared, 0);
    JSValue value = JS_GetPropertyUint32(callingContext, prepared, 1);
    JSValue commit = JS_GetPropertyUint32(callingContext, prepared, 2);
    JSValue endpoints = JS_GetPropertyUint32(callingContext, prepared, 3);
    JS_FreeValue(callingContext, prepared);
    JSValue length = JS_GetPropertyStr(callingContext, endpoints, "length");
    u32 portCount = 0;
    int portStatus = JS_ToUint32(callingContext, &portCount, length);
    JS_FreeValue(callingContext, length);
    if (portStatus < 0 || (portCount && !sameOrigin)) {
        JS_FreeValue(callingContext, target);
        JS_FreeValue(callingContext, value);
        JS_FreeValue(callingContext, commit);
        JS_FreeValue(callingContext, endpoints);
        if (portStatus < 0)
            return JS_EXCEPTION;
        return JS_ThrowDOMException(callingContext, "DataCloneError", "MessagePort transfer across origins is unavailable");
    }

    Vector<char> expected;
    bool valid = sender->text(target, expected);
    JS_FreeValue(callingContext, target);
    size_t size = 0;
    u8* bytes = valid ? JS_WriteObject(callingContext, &size, value, JS_WRITE_OBJ_REFERENCE) : nullptr;
    JS_FreeValue(callingContext, value);
    if (!bytes) {
        JS_FreeValue(callingContext, commit);
        JS_FreeValue(callingContext, endpoints);
        if (!valid)
            return JS_EXCEPTION;
        JS_FreeValue(callingContext, JS_GetException(callingContext));
        return JS_ThrowDOMException(errorRealm->m_context, "DataCloneError", "The window message could not be cloned");
    }
    auto& queue = sender->m_runtime;
    if (size > (1u << 20) || size > (4u << 20) - queue.m_windowMessageBytes || queue.m_windowMessages.size() >= 64) {
        js_free(callingContext, bytes);
        JS_FreeValue(callingContext, commit);
        JS_FreeValue(callingContext, endpoints);
        return JS_ThrowDOMException(callingContext, "QuotaExceededError", "The window message queue is full");
    }
    void* storage = memory::tryAllocate(Pool::Script, sizeof(WindowMessage));
    if (!storage) {
        js_free(callingContext, bytes);
        JS_FreeValue(callingContext, commit);
        JS_FreeValue(callingContext, endpoints);
        return JS_ThrowOutOfMemory(callingContext);
    }
    JSValue committed = JS_Call(callingContext, commit, JS_UNDEFINED, 0, nullptr);
    JS_FreeValue(callingContext, commit);
    if (JS_IsException(committed)) {
        js_free(callingContext, bytes);
        JS_FreeValue(callingContext, endpoints);
        memory::deallocate(Pool::Script, storage, sizeof(WindowMessage));
        return committed;
    }
    JS_FreeValue(callingContext, committed);
    auto* message = new (storage, PlacementTag {}) WindowMessage {
        queue, sender->m_host->scriptWindowGroup(), endpoints, id, sender->m_frameId, portCount != 0, bytes, size, move(expected), {}, {}
    };
    net::serializeOrigin(sender->m_host->scriptOriginUrl(), message->origin);
    queue.m_windowMessages.push(message);
    queue.m_windowMessageBytes += size;
    queue.m_windowMessageLoop = &sender->m_host->scriptNetwork().loop;
    message->timer = queue.m_windowMessageLoop->schedule(0, &deliverWindowMessage, message);
    return JS_UNDEFINED;
}

void ScriptDocument::deliverWindowMessage(void* opaque)
{
    auto* message = static_cast<WindowMessage*>(opaque);
    auto& queue = message->queue;
    message->timer = net::TimerId();
    ScriptDocument* destination = nullptr;
    for (auto* document : queue.m_windowDocuments) {
        if (document->m_frameId == message->id && document->m_host->scriptWindowGroup() == message->group
            && document->m_host->scriptBroadcastActive()) {
            destination = document;
            break;
        }
    }
    if (destination) {
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(destination->m_host->scriptOriginUrl(), origin);
        StringView expected(message->expected.data(), message->expected.size());
        StringView sourceOrigin(message->origin.data(), message->origin.size());
        bool sameOrigin = sourceOrigin != "null" && sourceOrigin == StringView(origin.data(), origin.size());
        bool allowed = expected == "*" || (expected == "/" ? sameOrigin : expected == StringView(origin.data(), origin.size()));
        if (allowed && (!message->hasPorts || sameOrigin)) {
            platform::trace::Scope timing("js.message", destination->m_host->scriptTraceNavigation(), destination->m_host->scriptUrl().hostname());
            JSContext* context = destination->m_context;
            JSValue value = JS_ReadObject(context, message->bytes, message->size, JS_READ_OBJ_REFERENCE);
            bool failed = JS_IsException(value);
            if (failed) {
                JS_FreeValue(context, JS_GetException(context));
                value = JS_UNDEFINED;
            }
            JSValue source = destination->windowView(message->sourceId);
            if (JS_IsException(source)) {
                JS_FreeValue(context, JS_GetException(context));
                source = JS_NULL;
            }
            JSValue args[] = { JS_NewBool(context, failed), value,
                JS_NewStringLen(context, message->origin.data(), message->origin.size()), source, message->endpoints };
            destination->m_runtime.beginInterruptibleTask(destination->m_host->scriptNetwork().loop);
            JSValue result = JS_Call(context, destination->m_receiveWindowMessage, JS_UNDEFINED, 5, args);
            destination->m_runtime.endTask();
            if (JS_IsException(result))
                destination->report("message");
            JS_FreeValue(context, result);
            JS_FreeValue(context, args[1]);
            JS_FreeValue(context, args[2]);
            JS_FreeValue(context, source);
        }
    }
    releaseWindowMessage(message);
    if (queue.m_windowMessageLoop)
        queue.runMicrotasks(*queue.m_windowMessageLoop);
}

void ScriptDocument::releaseWindowMessage(WindowMessage* message)
{
    auto& runtime = message->queue;
    for (usize index = 0; index < runtime.m_windowMessages.size(); ++index) {
        if (runtime.m_windowMessages[index] == message) {
            runtime.m_windowMessages.remove(index);
            break;
        }
    }
    runtime.m_windowMessageBytes -= message->size;
    runtime.m_windowMessageLoop->cancel(message->timer);
    JS_FreeValueRT(runtime.raw(), message->endpoints);
    js_free_rt(runtime.raw(), message->bytes);
    destroyAt(message);
    memory::deallocate(Pool::Script, message, sizeof(WindowMessage));
}

void ScriptDocument::discardWindowMessages(ScriptRuntime& runtime)
{
    while (!runtime.m_windowMessages.isEmpty())
        releaseWindowMessage(runtime.m_windowMessages.last());
}

void ScriptDocument::destroyRequest(Request* request)
{
    for (usize index = 0; index < m_requests.size(); ++index) {
        if (m_requests[index] == request) {
            m_requests.remove(index);
            break;
        }
    }
    m_host->scriptNetwork().loop.cancel(request->reapTimer);
    m_host->scriptNetwork().loop.cancel(request->jobsTimer);
    if (request->streaming)
        platform::trace::event("fetch.queue", m_host->scriptTraceNavigation(), "id=%u peak_branch_bytes=%u pauses=%u finished=%u", request->id, request->peakQueued, request->pauses, request->finished ? 1u : 0u);
    JS_FreeValue(m_context, request->callback);
    destroyAt(request);
    memory::deallocate(Pool::Script, request, sizeof(Request));
}

ScriptDocument::ModulePreparation* ScriptDocument::modulePreparation(StringView name)
{
    for (ModulePreparation* preparation : m_modulePreparations) {
        if (StringView(preparation->name.data(), preparation->name.size()) == name)
            return preparation;
    }
    return nullptr;
}

void ScriptDocument::destroyModulePreparation(ModulePreparation* preparation)
{
    for (usize index = 0; index < m_modulePreparations.size(); ++index) {
        if (m_modulePreparations[index] == preparation) {
            m_modulePreparations.remove(index);
            break;
        }
    }
    JS_FreeValue(m_context, preparation->callback);
    destroyAt(preparation);
    memory::deallocate(Pool::Script, preparation, sizeof(ModulePreparation));
}

void ScriptDocument::modulePrepared(void* opaque)
{
    auto* preparation = static_cast<ModulePreparation*>(opaque);
    ScriptDocument& self = *preparation->owner;
    JSValue callback = preparation->callback;
    preparation->callback = JS_UNDEFINED;
    self.m_runtime.beginInterruptibleTask(self.m_host->scriptNetwork().loop);
    JSValue result = JS_Call(self.m_context, callback, JS_UNDEFINED, 0, nullptr);
    self.m_runtime.endTask();
    if (JS_IsException(result))
        self.report("module preparation");
    JS_FreeValue(self.m_context, result);
    JS_FreeValue(self.m_context, callback);
    self.afterTask();
}

char* ScriptDocument::normalizeModule(JSContext* context, const char* base, const char* name, void*)
{
    auto* owner = static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
    if (!owner || !JS_IsFunction(context, owner->m_moduleResolve)) {
        JS_ThrowReferenceError(context, "Module resolution is unavailable");
        return nullptr;
    }
    JSValue arguments[] = { JS_NewString(context, base), JS_NewString(context, name) };
    JSValue value = JS_Call(context, owner->m_moduleResolve, JS_UNDEFINED, 2, arguments);
    for (JSValue argument : arguments)
        JS_FreeValue(context, argument);
    if (JS_IsException(value))
        return nullptr;
    const char* resolved = JS_ToCString(context, value);
    char* result = resolved ? js_strdup(context, resolved) : nullptr;
    if (resolved)
        JS_FreeCString(context, resolved);
    JS_FreeValue(context, value);
    return result;
}

JSModuleDef* ScriptDocument::loadModule(JSContext* context, const char* name, void*)
{
    auto* owner = static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
    if (owner) {
        if (const auto* index = owner->m_moduleIndices.find(StringView::fromCString(name)))
            return static_cast<JSModuleDef*>(JS_VALUE_GET_PTR(owner->m_modules[*index].code));
    }
    JS_ThrowReferenceError(context, "Module was not fetched: %s", name);
    return nullptr;
}

JSValue ScriptDocument::importModule(JSContext* context, const char* base, const char* name, JSValueConst attributes)
{
    auto* owner = static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
    if (!owner || !JS_IsFunction(context, owner->m_moduleImport))
        return JS_ThrowReferenceError(context, "Module imports are unavailable");
    JSValue arguments[] = { JS_NewString(context, base), JS_NewString(context, name), JS_DupValue(context, attributes) };
    JSValue result = JS_Call(context, owner->m_moduleImport, JS_UNDEFINED, 3, arguments);
    for (JSValue argument : arguments)
        JS_FreeValue(context, argument);
    return result;
}

JSValue ScriptDocument::resolveImportMeta(JSContext* context, JSValueConst, int count, JSValueConst* arguments, int, JSValueConst* data)
{
    auto* owner = static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
    if (!owner)
        return JS_ThrowReferenceError(context, "Module resolution is unavailable");
    JSValue parameters[] = { JS_DupValue(context, data[0]), count ? JS_DupValue(context, arguments[0]) : JS_UNDEFINED };
    JSValue result = JS_Call(context, owner->m_moduleResolve, JS_UNDEFINED, 2, parameters);
    for (JSValue parameter : parameters)
        JS_FreeValue(context, parameter);
    return result;
}

int ScriptDocument::moduleControl(dom::Element* element, const char* action, StringView source, StringView url, StringView base, bool credentials, bool cacheable)
{
    if (!m_context || !JS_IsFunction(m_context, m_moduleControl))
        return -1;
    JSValue arguments[] = { JS_NewString(m_context, action), wrap(dom::asNode(element)), string(source), string(url), string(base), JS_NewBool(m_context, credentials), JS_NewBool(m_context, cacheable) };
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue result = JS_Call(m_context, m_moduleControl, JS_UNDEFINED, 7, arguments);
    m_runtime.endTask();
    i32 status = -1;
    if (JS_IsException(result))
        report("module");
    else
        JS_ToInt32(m_context, &status, result);
    for (JSValue argument : arguments)
        JS_FreeValue(m_context, argument);
    JS_FreeValue(m_context, result);
    if (strcmp(action, "status") != 0)
        afterTask();
    return status;
}

void ScriptDocument::report(const char* origin)
{
    JSValue exception = JS_GetException(m_context);
    Vector<char> description;
    describe(exception, description);
    usize line = 0;
    while (line < description.size() && description[line] != '\n')
        ++line;
    platform::trace::error(m_host->scriptTraceNavigation(), StringView(description.data(), line));
    fprintf(stderr, "[script] %s: %.*s\n", origin, static_cast<int>(description.size()), description.data());
    JS_FreeValue(m_context, exception);
}

void ScriptDocument::trackPromiseRejection(JSContext* context, JSValueConst promise, JSValueConst reason, bool handled, void*)
{
    auto* document = static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
    if (!document || !JS_IsFunction(context, document->m_rejectionHandler))
        return;
    if (handled) {
        for (usize index = 0; index < document->m_rejections.size(); ++index) {
            const Rejection& rejection = document->m_rejections[index];
            if (!rejection.handled && JS_VALUE_GET_PTR(rejection.promise) == JS_VALUE_GET_PTR(promise)) {
                JS_FreeValue(context, rejection.promise);
                JS_FreeValue(context, rejection.reason);
                document->m_rejections.remove(index);
                return;
            }
        }
    }
    if (document->m_rejections.size() >= 1024)
        return;
    document->m_rejections.push({ JS_DupValue(context, promise), JS_DupValue(context, reason), handled });
    if (!document->m_rejectionTimer.isValid())
        document->m_rejectionTimer = document->m_host->scriptNetwork().loop.schedule(0, reportRejections, document);
}

void ScriptDocument::reportRejections(void* opaque)
{
    auto& document = *static_cast<ScriptDocument*>(opaque);
    document.m_rejectionTimer = {};
    auto rejections = move(document.m_rejections);
    JSContext* context = document.m_context;
    for (const Rejection& rejection : rejections) {
        JSValue arguments[] { rejection.promise, rejection.reason, JS_NewBool(context, rejection.handled) };
        document.m_runtime.beginTask(ScriptRuntime::kTaskBudget);
        JSValue result = JS_Call(context, document.m_rejectionHandler, JS_UNDEFINED, 3, arguments);
        document.m_runtime.endTask();
        if (JS_IsException(result))
            document.report("promise rejection");
        JS_FreeValue(context, result);
        JS_FreeValue(context, rejection.promise);
        JS_FreeValue(context, rejection.reason);
    }
    document.afterTask();
}

void ScriptDocument::afterTask()
{
    if (m_runtime.isRunning())
        return;
    platform::trace::Scope timing("js.microtasks", m_host->scriptTraceNavigation(), m_host->scriptUrl().hostname());
    m_runtime.runMicrotasks(m_host->scriptNetwork().loop);
}

JSValue ScriptDocument::postMiniAppEvent(JSContext* context, JSValueConst, int count, JSValueConst* args)
{
    if (!count || !JS_IsString(args[0]) || (count > 1 && !JS_IsUndefined(args[1]) && !JS_IsString(args[1])))
        return JS_UNDEFINED;
    size_t nameLength = 0;
    const char* name = JS_ToCStringLen(context, &nameLength, args[0]);
    if (!name)
        return JS_EXCEPTION;
    bool valid = nameLength && nameLength <= kMaxMiniAppEventName;
    for (size_t i = 0; valid && i < nameLength; ++i) {
        const auto c = name[i];
        valid = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_';
    }
    if (valid) {
        auto& document = *static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
        if (count < 2 || JS_IsUndefined(args[1])) {
            document.m_host->scriptMiniAppEvent(StringView(name, nameLength), {});
        } else {
            size_t length = 0;
            const char* data = JS_ToCStringLen(context, &length, args[1]);
            if (!data) {
                JS_FreeCString(context, name);
                return JS_EXCEPTION;
            }
            if (length <= kMaxMiniAppEventPayload)
                document.m_host->scriptMiniAppEvent(StringView(name, nameLength), StringView(data, length));
            JS_FreeCString(context, data);
        }
    }
    JS_FreeCString(context, name);
    return JS_UNDEFINED;
}

void ScriptDocument::installMiniAppBridge()
{
    JSValue proxy = JS_NewObject(m_context);
    if (JS_IsException(proxy)) {
        report("Mini App bridge");
        return;
    }
    JSValue post = JS_NewCFunction(m_context, &postMiniAppEvent, "postEvent", 2);
    if (JS_SetPropertyStr(m_context, proxy, "postEvent", post) < 0) {
        report("Mini App bridge");
        JS_FreeValue(m_context, proxy);
        return;
    }
    JSValue global = JS_GetGlobalObject(m_context);
    if (JS_DefinePropertyValueStr(m_context, global, "TelegramWebviewProxy", proxy, 0) < 0)
        report("Mini App bridge");
    JS_FreeValue(m_context, global);
}

void ScriptDocument::receiveMiniAppEvent(StringView name, StringView json)
{
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue global = JS_GetGlobalObject(m_context);
    JSValue proxy = JS_GetPropertyStr(m_context, global, "TelegramGameProxy");
    JS_FreeValue(m_context, global);
    if (JS_IsObject(proxy)) {
        JSValue receive = JS_GetPropertyStr(m_context, proxy, "receiveEvent");
        if (JS_IsFunction(m_context, receive)) {
            Vector<char> buffer;
            buffer.append(json.data(), json.length());
            buffer.push('\0');
            JSValue args[] { string(name), json.isEmpty() ? JS_NULL : JS_ParseJSON(m_context, buffer.data(), json.length(), "Mini App event") };
            if (!JS_IsException(args[0]) && !JS_IsException(args[1])) {
                JSValue result = JS_Call(m_context, receive, proxy, 2, args);
                if (JS_IsException(result))
                    report("Mini App event");
                JS_FreeValue(m_context, result);
            } else {
                report("Mini App event");
            }
            JS_FreeValue(m_context, args[0]);
            JS_FreeValue(m_context, args[1]);
        } else if (JS_IsException(receive)) {
            report("Mini App event receiver");
        }
        JS_FreeValue(m_context, receive);
    } else if (JS_IsException(proxy)) {
        report("Mini App event receiver");
    }
    JS_FreeValue(m_context, proxy);
    m_runtime.endTask();
    afterTask();
}

#if defined(__APPLE__)
namespace {

bool loadScriptKey(const char* profile, u8 (&key)[32])
{
    static platform::Mutex keyMutex;
    platform::MutexLocker locker(keyMutex);
    char path[1024];
    int length = snprintf(path, sizeof(path), "%s/script-cache.key", profile);
    if (length <= 0 || static_cast<usize>(length) >= sizeof(path))
        return false;
    Vector<u8> bytes;
    auto status = platform::readFile(path, bytes, sizeof(key));
    if (status == platform::FileResult::NotFound)
        return platform::fillRandom(key, sizeof(key)) && platform::writeFileAtomically(path, key, sizeof(key));
    if (status != platform::FileResult::Ok || bytes.size() != sizeof(key))
        return false;
    memcpy(key, bytes.data(), sizeof(key));
    return true;
}

bool scriptDigest(ScriptHost& host, const char* source, usize length, const char* name, int flags, u8 (&digest)[32])
{
    Dl_info image {};
    if (!dladdr(reinterpret_cast<const void*>(&scriptDigest), &image) || !image.dli_fbase)
        return false;
    const auto* header = static_cast<const mach_header*>(image.dli_fbase);
    const u8* cursor = reinterpret_cast<const u8*>(header) + (header->magic == MH_MAGIC_64 ? sizeof(mach_header_64) : sizeof(mach_header));
    const u8* uuid = nullptr;
    for (u32 i = 0; i < header->ncmds; ++i) {
        const auto* command = reinterpret_cast<const load_command*>(cursor);
        if (command->cmd == LC_UUID) {
            uuid = reinterpret_cast<const uuid_command*>(command)->uuid;
            break;
        }
        cursor += command->cmdsize;
    }
    if (!uuid)
        return false;
    Vector<char, Pool::Network> origin;
    Vector<char, Pool::Network> top;
    net::serializeOrigin(host.scriptOriginUrl(), origin);
    net::serializeOrigin(host.scriptTopOrigin(), top);
    if (origin.isEmpty() || top.isEmpty())
        return false;
    mbedtls_sha256_context state;
    mbedtls_sha256_init(&state);
    auto update = [&](const void* data, usize size) {
        return mbedtls_sha256_update(&state, reinterpret_cast<const u8*>(&size), sizeof(size)) == 0
            && mbedtls_sha256_update(&state, static_cast<const u8*>(data), size) == 0;
    };
    bool ok = mbedtls_sha256_starts(&state, 0) == 0 && update(uuid, 16) && update(&flags, sizeof(flags))
        && update(top.data(), top.size()) && update(origin.data(), origin.size())
        && update(name, strlen(name)) && update(source, length) && mbedtls_sha256_finish(&state, digest) == 0;
    mbedtls_sha256_free(&state);
    return ok;
}

struct ScriptCacheName {
    explicit ScriptCacheName(const u8 (&digest)[32]) { memcpy(m_bytes + 3, digest, sizeof(digest)); }
    StringView view() const { return StringView(m_bytes, sizeof(m_bytes)); }

private:
    char m_bytes[3 + 32] { 'j', 's', ':' };
};

}
#endif

void ScriptDocument::identifyScript(ScriptSource& source, bool cacheable)
{
#if defined(__APPLE__)
    const usize length = source.length();
    auto* cache = m_host->scriptNetwork().bytecodeCache;
    if (!cacheable || length < PreparedScript::kMinimumLength || length > kMaximumCachedScript || !cache || !cache->isOpen()
        || !m_runtime.profile() || !*m_runtime.profile() || m_host->scriptOpaqueOrigin())
        return;
    const u32 navigation = m_host->scriptTraceNavigation();
    if (!scriptDigest(*m_host, source.code.data(), length, source.name.data(), source.flags, source.digest)) {
        platform::trace::event("js.cache.digest_error", navigation, "bytes=%zu", length);
        return;
    }
    if (!m_runtime.m_hasScriptCacheKey) {
        m_runtime.m_hasScriptCacheKey = loadScriptKey(m_runtime.profile(), m_runtime.m_scriptCacheKey);
        if (!m_runtime.m_hasScriptCacheKey) {
            platform::trace::event("js.cache.key_error", navigation, "bytes=%zu", length);
            return;
        }
    }
    memcpy(source.cacheKey, m_runtime.m_scriptCacheKey, sizeof(source.cacheKey));
    source.cacheable = true;
#else
    (void)source;
    (void)cacheable;
#endif
}

Ref<PreparedScript> ScriptDocument::prepareScript(ScriptSource&& source, bool cacheable)
{
    if (source.length() < PreparedScript::kMinimumLength)
        return {};
    identifyScript(source, cacheable);
    return PreparedScript::create(move(source));
}

bool ScriptDocument::compileInBackground(PreparedScript& script, net::Task completed, void* context, bool urgent)
{
#if defined(__APPLE__)
    if (script.source().cacheable && m_host->scriptNetwork().bytecodeCache->contains(ScriptCacheName(script.source().digest).view()))
        return false;
#endif
    return script.compileInBackground(m_host->scriptNetwork().loop, completed, context, urgent);
}

ScriptSource ScriptDocument::classicSource(StringView source, StringView url)
{
    if (source.length() >= 3 && static_cast<u8>(source[0]) == 0xef && static_cast<u8>(source[1]) == 0xbb && static_cast<u8>(source[2]) == 0xbf)
        source = source.substring(3);
    ScriptSource result;
    result.flags = JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_COMPILE_ONLY;
    result.name.append(url.data(), url.length() < kMaximumScriptName ? url.length() : kMaximumScriptName);
    result.name.push('\0');
    result.code.append(source.data(), source.length());
    result.code.push('\0');
    return result;
}

Ref<PreparedScript> ScriptDocument::prepareClassic(StringView source, StringView url, bool cacheable)
{
    return prepareScript(classicSource(source, url), cacheable);
}

JSValue ScriptDocument::readPreparedScript(const PreparedScript& script)
{
    const u32 navigation = m_host->scriptTraceNavigation();
    const u64 start = platform::monotonicMicroseconds();
    JSValue result = JS_ReadObject(m_context, script.bytecode(), script.bytecodeSize(),
        JS_READ_OBJ_BYTECODE | JS_READ_OBJ_DEFER_MODULE_RESOLUTION);
    if (JS_IsException(result))
        return result;
    platform::trace::event("js.compile.background", navigation, "source=%zu bytes=%zu queue_ms=%.1f compile_ms=%.1f decode_ms=%.1f",
        script.source().length(), script.bytecodeSize(), script.queueMilliseconds(), script.compileMilliseconds(),
        (platform::monotonicMicroseconds() - start) / 1000.0);
#if defined(__APPLE__)
    if (script.authenticated())
        storeCachedScript(script.source(), script.tag(), script.bytecode(), script.bytecodeSize());
#endif
    return result;
}

#if defined(__APPLE__)
void ScriptDocument::storeCachedScript(const ScriptSource& source, const u8 (&tag)[32], const u8* bytes, usize size)
{
    auto* cache = m_host->scriptNetwork().bytecodeCache;
    const bool accepted = size <= kMaximumCachedScript - sizeof(tag) && size + sizeof(tag) <= cache->maximumEntrySize()
        && cache->storeBytecode(ScriptCacheName(source.digest).view(), tag, sizeof(tag), bytes, size);
    platform::trace::event("js.cache.store", m_host->scriptTraceNavigation(), "bytes=%zu accepted=%d", size, accepted);
}

JSValue ScriptDocument::readCachedScript(const ScriptSource& source)
{
    auto* cache = m_host->scriptNetwork().bytecodeCache;
    const u32 navigation = m_host->scriptTraceNavigation();
    const ScriptCacheName name(source.digest);
    const u64 readStart = platform::monotonicMicroseconds();
    auto* reader = cache->openEntry(name.view());
    if (!reader)
        return JS_UNDEFINED;
    u8 tag[32];
    usize size = reader->bodyLength();
    bool validSize = size > sizeof(tag) && size <= kMaximumCachedScript;
    u8* bytes = validSize ? static_cast<u8*>(memory::tryAllocate(Pool::Script, size)) : nullptr;
    if (validSize && !bytes) {
        cache->closeEntry(reader);
        platform::trace::event("js.cache.memory_pressure", navigation, "bytes=%zu", size);
        return JS_UNDEFINED;
    }
    bool valid = bytes && reader->read(bytes, size) == static_cast<isize>(size)
        && authenticateScript(source.cacheKey, source.digest, bytes + sizeof(tag), size - sizeof(tag), tag)
        && mbedtls_ct_memcmp(tag, bytes, sizeof(tag)) == 0;
    cache->closeEntry(reader);
    if (valid) {
        const u64 decodeStart = platform::monotonicMicroseconds();
        JSValue result = JS_ReadObject(m_context, bytes + sizeof(tag), size - sizeof(tag),
            JS_READ_OBJ_BYTECODE | JS_READ_OBJ_DEFER_MODULE_RESOLUTION);
        memory::deallocate(Pool::Script, bytes, size);
        if (!JS_IsException(result)) {
            platform::trace::event("js.cache.hit", navigation, "bytes=%zu read_ms=%.1f decode_ms=%.1f", size,
                (decodeStart - readStart) / 1000.0, (platform::monotonicMicroseconds() - decodeStart) / 1000.0);
            return result;
        }
        report("bytecode read");
    } else if (bytes) {
        memory::deallocate(Pool::Script, bytes, size);
    }
    platform::trace::event("js.cache.rejected", navigation, "bytes=%zu", size);
    cache->removeEntry(name.view());
    return JS_UNDEFINED;
}
#endif

JSValue ScriptDocument::compileScript(const ScriptSource& source, const PreparedScript* prepared)
{
    if (prepared && prepared->bytecode()) {
        JSValue result = readPreparedScript(*prepared);
        if (!JS_IsException(result))
            return result;
        report("bytecode read");
    }
#if defined(__APPLE__)
    if (source.cacheable) {
        JSValue cached = readCachedScript(source);
        if (!JS_IsUndefined(cached))
            return cached;
    }
#endif
    JSValue result = JS_Eval(m_context, source.code.data(), source.length(), source.name.data(), source.flags);
#if defined(__APPLE__)
    if (!source.cacheable || JS_IsException(result) || (JS_IsModule(result)
            && JS_ModuleHasImportAttributes(static_cast<JSModuleDef*>(JS_VALUE_GET_PTR(result)))))
        return result;
    size_t size = 0;
    u8* bytes = JS_WriteObject(m_context, &size, result, JS_WRITE_OBJ_BYTECODE);
    if (!bytes) {
        report("bytecode write");
        return result;
    }
    u8 tag[32];
    if (authenticateScript(source.cacheKey, source.digest, bytes, size, tag))
        storeCachedScript(source, tag, bytes, size);
    js_free(m_context, bytes);
#endif
    return result;
}

void ScriptDocument::evaluate(StringView source, StringView url, dom::Element* script)
{
    evaluate(classicSource(source, url), nullptr, url, script);
}

void ScriptDocument::evaluate(const PreparedScript& prepared, StringView url, dom::Element* script)
{
    evaluate(prepared.source(), &prepared, url, script);
}

void ScriptDocument::evaluate(const ScriptSource& source, const PreparedScript* prepared, StringView url, dom::Element* script)
{
    platform::trace::Scope timing("js.eval", m_host->scriptTraceNavigation(), url, true);
    if (!m_context)
        return;
    JSValue element = script ? wrap(dom::asNode(script)) : JS_NULL;
    JSValue previous = JS_UNDEFINED;
    if (JS_IsFunction(m_context, m_setCurrentScript))
        previous = JS_Call(m_context, m_setCurrentScript, JS_UNDEFINED, 1, &element);
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue result;
    {
        platform::trace::Scope compile("js.classic.compile", m_host->scriptTraceNavigation(), url);
        result = compileScript(source, prepared);
    }
    if (!JS_IsException(result)) {
        platform::trace::Scope execute("js.classic.execute", m_host->scriptTraceNavigation(), url);
        result = JS_EvalFunction(m_context, result);
    }
    m_runtime.endTask();
    if (JS_IsException(result))
        report(source.name.data());
    JS_FreeValue(m_context, result);
    if (JS_IsFunction(m_context, m_setCurrentScript)) {
        JSValue restored = JS_IsException(previous) ? JS_NULL : previous;
        JS_FreeValue(m_context, JS_Call(m_context, m_setCurrentScript, JS_UNDEFINED, 1, &restored));
    }
    JS_FreeValue(m_context, previous);
    JS_FreeValue(m_context, element);
    afterTask();
}

bool ScriptDocument::callDispatcher(JSValueConst target, const char* type, bool bubbles, bool cancelable,
    StringView animationName, double seconds, StringView pseudo, u32 animation, u32 animationEventKind, double animationTimelineTime)
{
    if (!m_context || !JS_IsFunction(m_context, m_dispatcher))
        return true;
    platform::trace::Scope timing("js.event", m_host->scriptTraceNavigation(), StringView::fromCString(type));
    JSValue arguments[10] = { JS_DupValue(m_context, target), JS_NewString(m_context, type),
        JS_NewBool(m_context, bubbles), JS_NewBool(m_context, cancelable) };
    int count = 4;
    if (!animationName.isEmpty() || animation) {
        arguments[count++] = string(animationName);
        arguments[count++] = JS_NewFloat64(m_context, seconds);
        arguments[count++] = string(pseudo);
        arguments[count++] = JS_NewUint32(m_context, animation);
        arguments[count++] = JS_NewUint32(m_context, animationEventKind);
        arguments[count++] = JS_NewFloat64(m_context, animationTimelineTime);
    }
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue result = JS_Call(m_context, m_dispatcher, JS_UNDEFINED, count, arguments);
    m_runtime.endTask();
    bool proceed = true;
    if (JS_IsException(result))
        report(type);
    else
        proceed = JS_ToBool(m_context, result) != 0;
    JS_FreeValue(m_context, result);
    for (int index = 0; index < count; ++index)
        JS_FreeValue(m_context, arguments[index]);
    afterTask();
    return proceed;
}

bool ScriptDocument::controlAction(dom::Element* element, const char* action, StringView value)
{
    if (!m_context || !element || !JS_IsFunction(m_context, m_controlAction))
        return false;
    JSValue arguments[] = { wrap(dom::asNode(element)), JS_NewString(m_context, action), string(value) };
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue result = JS_Call(m_context, m_controlAction, JS_UNDEFINED, 3, arguments);
    m_runtime.endTask();
    bool accepted = !JS_IsException(result) && JS_ToBool(m_context, result) > 0;
    if (JS_IsException(result))
        report("form control");
    JS_FreeValue(m_context, result);
    for (JSValue& argument : arguments)
        JS_FreeValue(m_context, argument);
    afterTask();
    return accepted;
}

bool ScriptDocument::dispatchTouch(page::TouchPhase phase, const page::TouchInput* contacts, dom::Node* const* targets, usize count, bool cancelable)
{
    if (!m_context || !JS_IsFunction(m_context, m_touchDispatcher))
        return true;
    JSValue list = JS_NewArray(m_context);
    if (JS_IsException(list)) {
        report("touch contacts");
        return true;
    }
    const auto& timing = m_host->scriptNavigationTiming();
    for (usize index = 0; index < count; ++index) {
        const auto& contact = contacts[index];
        JSValue values[] { JS_NewUint32(m_context, contact.identifier), JS_NewFloat64(m_context, contact.clientX),
            JS_NewFloat64(m_context, contact.clientY), JS_NewFloat64(m_context, contact.screenX),
            JS_NewFloat64(m_context, contact.screenY), wrap(targets[index]), JS_NewBool(m_context, contact.primary),
            JS_NewBool(m_context, contact.tapAllowed),
            JS_NewFloat64(m_context, contact.timestamp > timing.start ? timing.relative(contact.timestamp) : 0) };
        if (JS_SetPropertyUint32(m_context, list, index, JS_NewArrayFrom(m_context, 9, values)) < 0) {
            report("touch contacts");
            JS_FreeValue(m_context, list);
            return true;
        }
    }
    JSValue args[] { JS_NewInt32(m_context, static_cast<i32>(phase)), list, JS_NewBool(m_context, cancelable) };
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue result = JS_Call(m_context, m_touchDispatcher, JS_UNDEFINED, 3, args);
    m_runtime.endTask();
    if (JS_IsException(result))
        report("touch");
    const bool proceed = JS_IsException(result) || JS_ToBool(m_context, result) > 0;
    JS_FreeValue(m_context, list);
    JS_FreeValue(m_context, result);
    afterTask();
    return proceed;
}

dom::Element* ScriptDocument::parserElement(void* context, dom::Element* element, StringView is, bool attributesDone, lxb_html_token_t* token)
{
    auto& self = *static_cast<ScriptDocument*>(context);
    ++self.m_dynamicMarkupDepth;
    if (!attributesDone)
        self.afterTask();
    JSValue names = attributesDone ? JS_NewArray(self.m_context) : JS_UNDEFINED;
    bool valid = !JS_IsException(names);
    u32 index = 0;
    const auto appendName = [&](const lxb_char_t* name, usize length) {
        if (!valid)
            return;
        JSValue value = self.string(viewOf(name, length));
        if (JS_IsException(value))
            valid = false;
        else if (JS_SetPropertyUint32(self.m_context, names, index++, value) < 0)
            valid = false;
    };
    if (attributesDone && token->base_element) {
        for (auto* attr = static_cast<dom::Element*>(token->base_element)->first_attr; attr; attr = attr->next) {
            size_t length = 0;
            const auto* name = lxb_dom_attr_local_name(attr, &length);
            appendName(name, length);
        }
    } else if (attributesDone) {
        for (auto* attr = token->attr_first; attr; attr = attr->next) {
            size_t length = 0;
            const auto* name = lxb_html_token_attr_name(attr, &length);
            appendName(name, length);
        }
    }
    JSValue arguments[] { valid ? self.wrap(dom::asNode(element)) : JS_UNDEFINED,
        valid ? self.string(is) : JS_UNDEFINED, JS_NewInt32(self.m_context, attributesDone ? 1 : 0), names };
    valid = valid && !JS_IsException(arguments[0]) && !JS_IsException(arguments[1]);
    JSValue result = JS_EXCEPTION;
    if (valid) {
        self.m_runtime.beginTask(ScriptRuntime::kTaskBudget);
        result = JS_Call(self.m_context, self.m_customElement, JS_UNDEFINED, 4, arguments);
        self.m_runtime.endTask();
    }
    if (JS_IsException(result))
        self.report("parser custom element");
    else if (auto* node = self.unwrap(result); node && dom::isElement(node))
        element = dom::asElement(node);
    JS_FreeValue(self.m_context, result);
    for (auto& argument : arguments)
        JS_FreeValue(self.m_context, argument);
    self.afterTask();
    --self.m_dynamicMarkupDepth;
    return element;
}

void ScriptDocument::parserInserted(dom::Element* element)
{
    JSValue arguments[] { wrap(dom::asNode(element)), JS_UNDEFINED, JS_NewInt32(m_context, 2) };
    JSValue result = JS_EXCEPTION;
    if (!JS_IsException(arguments[0])) {
        m_runtime.beginTask(ScriptRuntime::kTaskBudget);
        result = JS_Call(m_context, m_customElement, JS_UNDEFINED, 3, arguments);
        m_runtime.endTask();
    }
    if (JS_IsException(result))
        report("parser custom element insertion");
    JS_FreeValue(m_context, result);
    for (auto& argument : arguments)
        JS_FreeValue(m_context, argument);
    afterTask();
}

void ScriptDocument::documentLoaded()
{
    if (!m_context)
        return;
    JSValue document = wrap(m_host->scriptDocument().root());
    callDispatcher(document, "DOMContentLoaded", true, false);
    JS_FreeValue(m_context, document);
}

void ScriptDocument::resourceTiming(const net::Url& url, const net::ResourceTiming& timing, StringView initiator)
{
    if (!m_context || !JS_IsFunction(m_context, m_performanceRecord))
        return;
    const auto& navigation = m_host->scriptNavigationTiming();
    auto relative = [&](u64 point) { return point > navigation.start ? navigation.relative(point) : 0.0; };
    bool allowed = timing.allowed && !m_host->scriptOpaqueOrigin();
    StringView protocol = !allowed ? StringView() : timing.protocol == net::HttpProtocol::Http1 ? StringView("http/1.1") : timing.protocol == net::HttpProtocol::Http2 ? StringView("h2") : StringView();
    JSValue args[] = { string(url.withoutFragment()), string(initiator), JS_NewFloat64(m_context, relative(timing.start)),
        JS_NewFloat64(m_context, allowed ? relative(timing.requestStart) : 0), JS_NewFloat64(m_context, allowed ? relative(timing.responseStart) : 0), JS_NewFloat64(m_context, relative(timing.end)),
        JS_NewFloat64(m_context, relative(allowed ? timing.fetchStart : timing.start)),
        JS_NewFloat64(m_context, allowed && timing.redirectEnd ? relative(timing.start) : 0),
        JS_NewFloat64(m_context, allowed ? relative(timing.redirectEnd) : 0),
        JS_NewFloat64(m_context, allowed ? static_cast<double>(timing.encodedSize) : 0),
        JS_NewFloat64(m_context, allowed ? static_cast<double>(timing.decodedSize) : 0),
        JS_NewFloat64(m_context, allowed ? static_cast<double>(timing.transferSize) : 0), string(protocol),
        string(allowed ? StringView(timing.serverTiming.data(), timing.serverTiming.size()) : StringView()) };
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    JSValue result = JS_Call(m_context, m_performanceRecord, JS_UNDEFINED, sizeof(args) / sizeof(args[0]), args);
    m_runtime.endTask();
    if (JS_IsException(result))
        report("resource timing");
    JS_FreeValue(m_context, result);
    for (JSValue arg : args)
        JS_FreeValue(m_context, arg);
}

void ScriptDocument::navigationTimingReady()
{
    if (!m_context || !JS_IsFunction(m_context, m_performanceRecord))
        return;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    JSValue result = JS_Call(m_context, m_performanceRecord, JS_UNDEFINED, 0, nullptr);
    m_runtime.endTask();
    if (JS_IsException(result))
        report("navigation timing");
    JS_FreeValue(m_context, result);
}

void ScriptDocument::windowLoaded()
{
    dispatchWindowEvent("load");
}

bool ScriptDocument::dispatchEvent(dom::Node* target, const char* type, bool bubbles, bool cancelable)
{
    if (!m_context || !target)
        return true;
    JSValue wrapped = wrap(target);
    bool proceed = callDispatcher(wrapped, type, bubbles, cancelable);
    JS_FreeValue(m_context, wrapped);
    return proceed;
}

bool ScriptDocument::dispatchWindowEvent(const char* type)
{
    return !m_context || callDispatcher(JS_NULL, type, false, StringView::fromCString(type) == "beforeunload");
}

void ScriptDocument::notifyAnimationFinished(u32 animation)
{
    callDispatcher(JS_NULL, "matterhorn:animation-finished", false, false, {}, 0, {}, animation);
}

void ScriptDocument::dispatchAnimationEvent(const style::AnimationEvent& event, StringView name)
{
    if (!m_context)
        return;
    const char* animationTypes[] { "animationstart", "animationiteration", "animationend", "animationcancel", "", "cancel", "finish", "remove" };
    const char* transitionTypes[] { "transitionstart", "", "transitionend", "transitioncancel", "transitionrun", "cancel", "finish", "remove" };
    const auto* types = event.transition ? transitionTypes : animationTypes;
    const bool finish = event.type == style::AnimationEventType::PlaybackFinish;
    const bool remove = event.type == style::AnimationEventType::PlaybackRemove;
    const bool playbackEvent = finish || remove || event.type == style::AnimationEventType::PlaybackCancel;
    StringView pseudo;
    switch (event.pseudo) {
    case css::PseudoElement::Before: pseudo = "::before"; break;
    case css::PseudoElement::After: pseudo = "::after"; break;
    case css::PseudoElement::Marker: pseudo = "::marker"; break;
    case css::PseudoElement::Backdrop: pseudo = "::backdrop"; break;
    default: break;
    }
    JSValue target = event.element ? wrap(dom::asNode(event.element)) : JS_NULL;
    callDispatcher(target, types[static_cast<u32>(event.type)], !playbackEvent, false, name, event.seconds, pseudo, event.animation,
        remove ? 4 : finish ? 3 : playbackEvent ? 2 : event.transition ? 1 : 0,
        event.timelineTime ? event.timelineTime - m_timeOrigin / 1000.0 : 0);
    JS_FreeValue(m_context, target);
}

void ScriptDocument::geometryChanged()
{
    if (!m_context || !JS_IsFunction(m_context, m_geometryChanged))
        return;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    JSValue result = JS_Call(m_context, m_geometryChanged, JS_UNDEFINED, 0, nullptr);
    m_runtime.endTask();
    if (JS_IsException(result))
        report("geometry");
    JS_FreeValue(m_context, result);
    afterTask();
}

void ScriptDocument::fontFacesChanged(const u32* changes, usize count)
{
    if (!m_context || !JS_IsFunction(m_context, m_fontFacesChanged) || !count)
        return;
    JSValue list = JS_NewArray(m_context);
    for (usize index = 0; index < count; ++index)
        JS_SetPropertyUint32(m_context, list, static_cast<u32>(index), JS_NewUint32(m_context, changes[index]));
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    JSValue result = JS_Call(m_context, m_fontFacesChanged, JS_UNDEFINED, 1, &list);
    m_runtime.endTask();
    if (JS_IsException(result))
        report("font faces");
    JS_FreeValue(m_context, result);
    JS_FreeValue(m_context, list);
    afterTask();
}

JSValue ScriptDocument::nativeCall(JSContext* context, JSValueConst, int count, JSValueConst* arguments, int magic)
{
    ScriptDocument* document = static_cast<ScriptDocument*>(JS_GetContextOpaque(context));
    if (magic == kPortDocumentActive)
        return JS_NewBool(context, document != nullptr);
    if (magic == kBroadcastActive)
        return JS_NewBool(context, document && document->broadcastActive());
    if (!document && (magic == kWindowNamedElements || magic == kWindowNamedFrame || magic == kFrameRelations))
        return JS_UNDEFINED;
    if (magic == kBroadcastClose && !document)
        return JS_UNDEFINED;
    if (magic == kBroadcastOpen && !document)
        return JS_NewUint32(context, 0);
    return document ? document->call(magic, count, arguments) : JS_ThrowTypeError(context, "The document is no longer active");
}

JSValue ScriptDocument::wrap(dom::Node* node)
{
    if (!node)
        return JS_NULL;
    if (Wrapper* existing = m_wrappers.find(node))
        return JS_DupValue(m_context, existing->object);
    if (!JS_IsFunction(m_context, m_prototypeFor))
        return JS_NULL;
    JSValue arguments[3] = { JS_NewInt32(m_context, static_cast<i32>(node->type)), JS_NULL, JS_UNDEFINED };
    if (dom::isElement(node)) {
        StringView name = dom::localName(dom::asElement(node));
        arguments[1] = string(name);
        arguments[2] = JS_NewInt32(m_context, node->ns == LXB_NS_HTML ? 0 : node->ns == LXB_NS_SVG ? 1 : 2);
    } else if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT
        && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML) {
        arguments[1] = JS_NewString(m_context, "xml");
    } else if (dom::shadowHost(node)) {
        arguments[1] = JS_NewString(m_context, "#shadow-root");
    }
    JSValue prototype = JS_Call(m_context, m_prototypeFor, JS_UNDEFINED, 3, arguments);
    JS_FreeValue(m_context, arguments[1]);
    if (JS_IsException(prototype)) {
        report("prototype");
        return JS_NULL;
    }
    JSValue object = JS_NewObjectProtoClass(m_context, prototype, m_runtime.classId(ScriptClass::Node));
    JS_FreeValue(m_context, prototype);
    if (JS_IsException(object))
        return object;
    JS_SetOpaque(object, node);
    m_wrappers.add(node, Wrapper { JS_DupValue(m_context, object) });
    return object;
}

dom::Node* ScriptDocument::unwrap(JSValueConst value) const
{
    auto* node = static_cast<dom::Node*>(JS_GetOpaque(value, m_runtime.classId(ScriptClass::Node)));
    if (!node || !m_wrappers.contains(node))
        return nullptr;
    return node;
}

static bool utf16Text(JSContext* context, JSValueConst value, Vector<u16>& output)
{
    size_t length = 0;
    const uint16_t* data = JS_ToCStringLenUTF16(context, &length, value);
    if (!data)
        return false;
    output.append(data, length);
    JS_FreeCStringUTF16(context, data);
    return true;
}

static JSValue utf16String(JSContext* context, const Vector<u16>& text)
{
    return JS_NewStringUTF16(context, text.data(), text.size());
}

static JSValue formattedText(JSContext* context, const Vector<u16>& text, const Vector<platform::FormatField>* fields)
{
    JSValue string = utf16String(context, text);
    if (!fields || JS_IsException(string))
        return string;
    JSValue result = JS_NewArray(context);
    if (JS_IsException(result)) {
        JS_FreeValue(context, string);
        return result;
    }
    u32 slot = 0;
    if (JS_SetPropertyUint32(context, result, slot++, string) < 0) {
        JS_FreeValue(context, result);
        return JS_EXCEPTION;
    }
    for (const platform::FormatField& field : *fields) {
        const i32 values[] = { field.field, field.begin, field.end };
        for (i32 value : values) {
            if (JS_SetPropertyUint32(context, result, slot++, JS_NewInt32(context, value)) < 0) {
                JS_FreeValue(context, result);
                return JS_EXCEPTION;
            }
        }
    }
    return result;
}

JSValue ScriptDocument::string(StringView text)
{
    return JS_NewStringLen(m_context, text.data(), text.length());
}

bool ScriptDocument::text(JSValueConst value, Vector<char>& output)
{
    size_t length = 0;
    const char* data = JS_ToCStringLen(m_context, &length, value);
    if (!data)
        return false;
    output.append(data, length);
    JS_FreeCString(m_context, data);
    return true;
}

bool ScriptDocument::plainProperty(JSValueConst object, const char* name, JSValue& output)
{
    JSAtom atom = JS_NewAtom(m_context, name);
    JSValue current = JS_DupValue(m_context, object);
    bool found = false;
    for (u32 depth = 0; depth < 64 && JS_IsObject(current) && !JS_IsProxy(current); ++depth) {
        JSPropertyDescriptor descriptor;
        int status = JS_GetOwnProperty(m_context, &descriptor, current, atom);
        if (status < 0) {
            JS_FreeValue(m_context, JS_GetException(m_context));
            break;
        }
        if (status > 0) {
            if (!(descriptor.flags & JS_PROP_GETSET)) {
                output = JS_DupValue(m_context, descriptor.value);
                found = true;
            } else if (JS_IsObject(m_errorStackGetter) && JS_IsStrictEqual(m_context, descriptor.getter, m_errorStackGetter)) {
                JSValue value = JS_Call(m_context, m_errorStackGetter, object, 0, nullptr);
                if (JS_IsException(value))
                    JS_FreeValue(m_context, JS_GetException(m_context));
                else {
                    output = value;
                    found = true;
                }
            }
            JS_FreeValue(m_context, descriptor.getter);
            JS_FreeValue(m_context, descriptor.setter);
            JS_FreeValue(m_context, descriptor.value);
            break;
        }
        JSValue next = JS_GetPrototype(m_context, current);
        JS_FreeValue(m_context, current);
        current = next;
    }
    JS_FreeValue(m_context, current);
    JS_FreeAtom(m_context, atom);
    return found;
}

void ScriptDocument::describe(JSValueConst value, Vector<char>& output)
{
    if (JS_IsSymbol(value)) {
        output.append("Symbol", 6);
        return;
    }
    if (!JS_IsObject(value)) {
        if (!text(value, output))
            JS_FreeValue(m_context, JS_GetException(m_context));
        return;
    }
    if (JS_IsProxy(value)) {
        output.append("Proxy", 5);
        return;
    }
    if (JS_IsFunction(m_context, value)) {
        output.append("Function", 8);
        return;
    }
    if (JS_IsArray(value)) {
        output.append("Array", 5);
        return;
    }
    if (!JS_IsError(value)) {
        output.append("Object", 6);
        return;
    }
    JSValue name = JS_UNDEFINED;
    JSValue message = JS_UNDEFINED;
    JSValue stack = JS_UNDEFINED;
    plainProperty(value, "name", name);
    plainProperty(value, "message", message);
    plainProperty(value, "stack", stack);
    if (!JS_IsString(name) || !text(name, output))
        output.append("Error", 5);
    Vector<char> detail;
    if (JS_IsString(message) && text(message, detail) && !detail.isEmpty()) {
        output.append(": ", 2);
        output.append(detail.data(), detail.size());
    }
    if (JS_IsString(stack)) {
        output.append("\n", 1);
        text(stack, output);
    }
    JS_FreeValue(m_context, name);
    JS_FreeValue(m_context, message);
    JS_FreeValue(m_context, stack);
}

static dom::Node* templateContent(dom::Node* node)
{
    if (!dom::isElement(node) || node->ns != LXB_NS_HTML || node->local_name != LXB_TAG_TEMPLATE)
        return nullptr;
    auto* element = reinterpret_cast<lxb_html_template_element_t*>(node);
    return element->content ? &element->content->node : nullptr;
}

dom::Node* ScriptDocument::wrapperGroupRoot(dom::Node* node)
{
    for (;;) {
        if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            auto* owner = lxb_dom_interface_attr(node)->owner;
            if (!owner)
                return node;
            node = lxb_dom_interface_node(owner);
        }
        node = dom::shadowIncludingRoot(node);
        if (node->type != LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT)
            return node;
        auto* host = lxb_dom_interface_document_fragment(node)->host;
        if (!host || templateContent(lxb_dom_interface_node(host)) != node)
            return node;
        node = lxb_dom_interface_node(host);
    }
}

void ScriptDocument::groupWrappers(ScriptRuntime& runtime)
{
    for (ScriptDocument* document : runtime.m_windowDocuments)
        document->groupDetachedWrappers();
}

void ScriptDocument::groupDetachedWrappers()
{
    m_wrappers.forEach([&](void* const&, Wrapper& wrapper) {
        if (!JS_IsUndefined(wrapper.keeper))
            m_releasedValues.push(wrapper.keeper);
        wrapper.keeper = JS_UNDEFINED;
        wrapper.nextMember = nullptr;
        wrapper.groupRoot = false;
        wrapper.pinned = false;
    });
    m_wrappers.forEach([&](void* const& key, Wrapper& wrapper) {
        auto* node = static_cast<dom::Node*>(key);
        dom::Node* root = wrapperGroupRoot(node);
        if (root->type == LXB_DOM_NODE_TYPE_DOCUMENT)
            return;
        Wrapper* group = root == node ? &wrapper : m_wrappers.find(root);
        if (!group)
            return;
        group->groupRoot = true;
        if (dom::isElement(node) && m_host->scriptPendingActivity(dom::asElement(node)))
            group->pinned = true;
        if (group == &wrapper)
            return;
        wrapper.keeper = JS_DupValue(m_context, group->object);
        wrapper.nextMember = group->nextMember;
        group->nextMember = node;
    });
    for (JSValue value : m_releasedValues)
        JS_FreeValue(m_context, value);
    m_releasedValues.clear();
}

ScriptDocument* ScriptDocument::wrapperOwner(ScriptRuntime& runtime, dom::Node* node, JSValueConst object)
{
    for (ScriptDocument* document : runtime.m_windowDocuments) {
        Wrapper* wrapper = document->m_wrappers.find(node);
        if (wrapper && JS_VALUE_GET_PTR(wrapper->object) == JS_VALUE_GET_PTR(object))
            return document;
    }
    return nullptr;
}

void ScriptDocument::markWrapper(JSRuntime* raw, JSValueConst object, JS_MarkFunc* mark)
{
    auto& runtime = *static_cast<ScriptRuntime*>(JS_GetRuntimeOpaque(raw));
    auto* node = static_cast<dom::Node*>(JS_GetOpaque(object, runtime.classId(ScriptClass::Node)));
    ScriptDocument* document = node ? wrapperOwner(runtime, node, object) : nullptr;
    if (!document)
        return;
    Wrapper* wrapper = document->m_wrappers.find(node);
    JS_MarkValue(raw, wrapper->keeper, mark);
    if (!wrapper->groupRoot || wrapper->pinned)
        return;
    JS_MarkValue(raw, wrapper->object, mark);
    for (dom::Node* member = wrapper->nextMember; member;) {
        Wrapper* entry = document->m_wrappers.find(member);
        if (!entry)
            break;
        JS_MarkValue(raw, entry->object, mark);
        member = entry->nextMember;
    }
}

void ScriptDocument::finalizeWrapper(JSRuntime* raw, JSValue object)
{
    auto& runtime = *static_cast<ScriptRuntime*>(JS_GetRuntimeOpaque(raw));
    auto* node = static_cast<dom::Node*>(JS_GetOpaque(object, runtime.classId(ScriptClass::Node)));
    if (ScriptDocument* document = node ? wrapperOwner(runtime, node, object) : nullptr)
        document->releaseWrapper(node);
}

WebStorageArea* ScriptDocument::storageArea(bool session, StringView origin, bool load)
{
    if (session) {
        for (auto& store : m_runtime.m_sessionStorage) {
            if (origin == StringView(store.origin.data(), store.origin.size()))
                return store.area;
        }
        if (m_runtime.m_sessionStorage.size() >= 128) {
            JS_ThrowDOMException(m_context, "QuotaExceededError", "Unable to write storage.");
            return nullptr;
        }
        WebStorageArea* area = createSessionStorage();
        if (!area) {
            JS_ThrowOutOfMemory(m_context);
            return nullptr;
        }
        ScriptRuntime::SessionStorage store { {}, area };
        store.origin.append(origin.data(), origin.length());
        m_runtime.m_sessionStorage.push(move(store));
        return area;
    }
    if (m_localStorage && origin == StringView(m_localStorageOrigin.data(), m_localStorageOrigin.size()))
        return m_localStorage;
    WebStorageArea* area = acquireWebStorage(m_context, m_runtime.profile(), origin, load);
    if (!area)
        return nullptr;
    releaseWebStorage(m_localStorage);
    m_localStorage = area;
    m_localStorageOrigin.clear();
    m_localStorageOrigin.append(origin.data(), origin.length());
    return area;
}

void ScriptDocument::touchBlockers(Vector<dom::Node*>& nodes) const
{
    m_wrappers.forEach([&](void* const& node, const Wrapper& wrapper) {
        if (wrapper.blocksTouch)
            nodes.push(static_cast<dom::Node*>(node));
    });
}

void ScriptDocument::releaseWrapper(dom::Node* node)
{
    Wrapper* wrapper = m_wrappers.find(node);
    const JSValue object = wrapper->object;
    const JSValue keeper = wrapper->keeper;
    m_wrappers.remove(node);
    if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE && !lxb_dom_interface_attr(node)->owner) {
        m_nodeDocuments.remove(node);
        lxb_dom_attr_interface_destroy(lxb_dom_interface_attr(node));
    }
    JS_FreeValueRT(m_runtime.raw(), keeper);
    JS_FreeValueRT(m_runtime.raw(), object);
}

dom::Node* ScriptDocument::ownerDocument(dom::Node* node)
{
    if (node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT)
        return node;
    if (node && node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
        if (auto* owner = lxb_dom_interface_attr(node)->owner)
            return ownerDocument(&owner->node);
    }
    if (auto* owner = m_nodeDocuments.find(node))
        return *owner;
    return m_host->scriptDocument().root();
}

void ScriptDocument::assignDocument(dom::Node* node, dom::Node* owner, bool parsed)
{
    if (!node)
        return;
    auto& document = m_host->scriptDocument();
    Vector<dom::Node*, Pool::Script> roots;
    roots.push(node);
    while (!roots.isEmpty()) {
        auto* root = roots.last();
        roots.pop();
        for (auto* current = root; current; current = dom::nextInTree(root, current)) {
            if (current->type != LXB_DOM_NODE_TYPE_DOCUMENT) {
                if (owner != document.root() || m_nodeDocuments.contains(current))
                    m_nodeDocuments.set(current, owner);
            }
            if (dom::isElement(current)) {
                auto* element = dom::asElement(current);
                if (parsed) {
                    document.refreshElement(element);
                    if (current->local_name == LXB_TAG_SCRIPT)
                        document.ensureData(element)->inertScript = true;
                }
                if (auto* shadow = dom::shadowRoot(element))
                    roots.push(shadow);
                if (auto* content = templateContent(current))
                    roots.push(content);
            }
        }
    }
}

lxb_html_document_t* ScriptDocument::newInertDocument()
{
    auto* inert = lxb_html_document_interface_create(m_host->scriptDocument().raw());
    if (!inert)
        return nullptr;
    inert->dom_document.user = &m_host->scriptDocument();
    inert->dom_document.parser = nullptr;
    inert->dom_document.scripting = false;
    inert->dom_document.compat_mode = LXB_DOM_DOCUMENT_CMODE_NO_QUIRKS;
    m_inertDocuments.push(inert);
    return inert;
}

lxb_html_parser_t* ScriptDocument::inertParser()
{
    if (!m_inertParser) {
        auto* parser = lxb_html_parser_create();
        if (!parser)
            return nullptr;
        if (lxb_html_parser_init(parser) != LXB_STATUS_OK) {
            lxb_html_parser_destroy(parser);
            return nullptr;
        }
        m_inertParser = parser;
    }
    return m_inertParser;
}

lxb_html_document_t* ScriptDocument::inertDocumentFor(dom::Node* node)
{
    for (auto* inert : m_inertDocuments) {
        if (&inert->dom_document.node == node)
            return inert;
    }
    return nullptr;
}

ScriptDocument* ScriptDocument::entryDocument()
{
    if (m_runtime.m_proxyCaller)
        return m_runtime.m_proxyCaller;
    auto* context = JS_GetEntryScriptContext(m_context);
    return context ? static_cast<ScriptDocument*>(JS_GetContextOpaque(context)) : this;
}

dom::Node* ScriptDocument::cloneTree(dom::Node* node, dom::Node* owner, bool deep)
{
    auto& document = m_host->scriptDocument();
    auto shallow = [&](dom::Node* original) -> dom::Node* {
        dom::Node* copy;
        if (original->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT)
            copy = lxb_dom_interface_node(lxb_dom_document_create_document_fragment(&document.raw()->dom_document));
        else if (original->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            auto* attribute = lxb_dom_attr_interface_clone(original->owner_document, lxb_dom_interface_attr(original));
            if (attribute) {
                if (auto* name = m_attachedAttributeNames.find(original))
                    attribute->qualified_name = *name;
            }
            copy = lxb_dom_interface_node(attribute);
        }
        else
            copy = lxb_dom_node_clone(original, false);
        if (!copy)
            return nullptr;
        copy->user = nullptr;
        if (dom::isElement(copy)) {
            document.refreshElement(dom::asElement(copy));
            if (const auto* source = dom::data(dom::asElement(original))) {
                auto* target = document.ensureData(dom::asElement(copy));
                target->state |= source->state & (dom::kStateChecked | dom::kStateCheckedOverride);
                target->inertScript = source->inertScript;
                if (source->control && source->control->dirtyValue)
                    dom::setFormControlValue(document, dom::asElement(copy), StringView(source->control->value.data(), source->control->value.size()));
            }
        }
        return copy;
    };
    dom::Node* copy;
    if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT) {
        auto* inert = newInertDocument();
        if (!inert)
            return nullptr;
        inert->dom_document.compat_mode = reinterpret_cast<lxb_dom_document_t*>(node)->compat_mode;
        copy = &inert->dom_document.node;
        owner = copy;
    } else {
        copy = shallow(node);
        if (!copy)
            return nullptr;
    }
    struct Pair { dom::Node* source; dom::Node* target; bool descendants; };
    Vector<Pair, Pool::Script> work;
    work.push({node, copy, deep});
    while (!work.isEmpty()) {
        Pair pair = work.last();
        work.pop();
        if (dom::isElement(pair.source)) {
            const auto* source = dom::data(dom::asElement(pair.source));
            if (source && source->shadowRoot && (source->shadowFlags & dom::kShadowClonable)) {
                auto* shadow = shallow(source->shadowRoot);
                if (!shadow)
                    return nullptr;
                auto* host = dom::asElement(pair.target);
                shadow->user = host;
                auto* target = document.ensureData(host);
                target->shadowRoot = shadow;
                target->shadowFlags = source->shadowFlags;
                document.noteShadowRoot();
                work.push({source->shadowRoot, shadow, true});
            }
        }
        if (!pair.descendants)
            continue;
        if (auto* content = templateContent(pair.source))
            work.push({content, templateContent(pair.target), true});
        for (auto* child = pair.source->first_child; child; child = child->next) {
            auto* cloned = shallow(child);
            if (!cloned)
                return nullptr;
            lxb_dom_node_insert_child(pair.target, cloned);
            work.push({child, cloned, true});
        }
    }
    assignDocument(copy, owner);
    return copy;
}

bool ScriptDocument::isConnected(dom::Node* node)
{
    return dom::shadowIncludingRoot(node) == m_host->scriptDocument().root();
}

static bool formAssociated(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    switch (dom::tagId(element)) {
    case LXB_TAG_INPUT:
    case LXB_TAG_SELECT:
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_OPTION:
    case LXB_TAG_OPTGROUP:
    case LXB_TAG_DATALIST:
    case LXB_TAG_BUTTON:
    case LXB_TAG_OUTPUT:
    case LXB_TAG_FIELDSET:
    case LXB_TAG_LEGEND:
    case LXB_TAG_FORM:
    case LXB_TAG_LABEL:
    case LXB_TAG_OBJECT:
    case LXB_TAG_SLOT:
        return true;
    default:
        return false;
    }
}

static bool formStateAttribute(dom::Element* element, StringView name)
{
    if (!formAssociated(element))
        return false;
    static const char* const names[] = {
        "type", "name", "value", "checked", "selected", "disabled", "required", "readonly", "min", "max", "step",
        "pattern", "minlength", "maxlength", "multiple", "placeholder", "form", "list", "label",
    };
    for (const char* candidate : names) {
        if (name == StringView::fromCString(candidate))
            return true;
    }
    if (name != StringView("id") || !dom::isHtml(element))
        return false;
    const auto tag = dom::tagId(element);
    return tag == LXB_TAG_FORM || tag == LXB_TAG_DATALIST;
}

static bool independentFormControl(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    switch (dom::tagId(element)) {
    case LXB_TAG_INPUT:
        return !dom::attribute(element, "type").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("radio");
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_BUTTON:
    case LXB_TAG_OUTPUT:
        return true;
    default:
        return false;
    }
}

static Mutation formControlMutation(dom::Element* element)
{
    return independentFormControl(element) ? Mutation::FormControl : Mutation::Document;
}

static bool reloadsUnchanged(StringView name)
{
    return name == StringView("src") || name == StringView("srcset") || name == StringView("href") || name == StringView("srcdoc");
}

static Mutation attributeMutation(dom::Element* element, StringView name)
{
    if (name == StringView("style"))
        return Mutation::InlineStyle;
    if (name == StringView("class") && dom::isHtml(element))
        return Mutation::ClassAttribute;
    if (name == StringView("slot")) {
        dom::Element* parent = dom::parentElement(element);
        return parent && dom::shadowRoot(parent) ? Mutation::Document : Mutation::Attribute;
    }
    if (!formStateAttribute(element, name))
        return Mutation::Attribute;
    if (name == StringView("name"))
        return formControlMutation(element);
    if (name == StringView("type") || name == StringView("form") || name == StringView("id"))
        return Mutation::Document;
    return formControlMutation(element);
}

void ScriptDocument::attributeChanged(dom::Element* element, StringView name, bool noNamespace)
{
    auto& document = m_host->scriptDocument();
    Vector<Atom, Pool::Script> previousClasses;
    if (const auto* data = dom::data(element); data && name == StringView("class"))
        previousClasses.append(data->classes, data->classCount);
    document.refreshElement(element);
    auto* node = dom::asNode(element);
    if (noNamespace && ownerDocument(node) == document.root())
        m_host->scriptAttributeChanged(element, name);
    if (!isConnected(node))
        return;
    if (!noNamespace) {
        m_host->scriptMutated(node, Mutation::Attribute);
        return;
    }
    const AttributeChange change { name, previousClasses.data(), static_cast<u32>(previousClasses.size()) };
    m_host->scriptMutated(node, attributeMutation(element, name), &change);
}

void ScriptDocument::mutated(dom::Node* node, Mutation mutation)
{
    if (!node)
        return;
    dom::Document& document = m_host->scriptDocument();
    if (dom::isElement(node))
        document.refreshElement(dom::asElement(node));
    document.refreshSubtree(node);
    if (isConnected(node)) {
        m_host->scriptInserted(node);
        m_host->scriptMutated(node, mutation);
    }
}

u32 ScriptDocument::resolveFormState(void* context, dom::Element* element)
{
    auto& script = *static_cast<ScriptDocument*>(context);
    if (script.m_runtime.isYielding()) {
        script.m_deferredFormState = true;
        auto* data = script.m_host->scriptDocument().ensureData(element);
        data->formStateDeferred = true;
        return data->formState;
    }
    if (script.m_resolvingFormState || !JS_IsFunction(script.m_context, script.m_formState))
        return 0;
    script.m_resolvingFormState = true;
    script.m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    JSValue argument = script.wrap(dom::asNode(element));
    JSValue result = JS_IsException(argument) ? JS_EXCEPTION : JS_Call(script.m_context, script.m_formState, JS_UNDEFINED, 1, &argument);
    u32 flags = 0;
    if (JS_IsException(result) || JS_ToUint32(script.m_context, &flags, result) < 0)
        JS_FreeValue(script.m_context, JS_GetException(script.m_context));
    JS_FreeValue(script.m_context, argument);
    JS_FreeValue(script.m_context, result);
    script.m_runtime.endTask();
    script.m_resolvingFormState = false;
    script.m_host->scriptDocument().ensureData(element)->formState = static_cast<u8>(flags);
    return flags;
}

JSValue ScriptDocument::readDescendants(dom::Node* node, int operation, int count, JSValueConst* arguments)
{
    if (!node || count < 2)
        return JS_ThrowTypeError(m_context, "Invalid collection root");
    Vector<char> nameBytes, namespaceBytes;
    if (!text(arguments[1], nameBytes) || (count > 3 && !JS_IsNull(arguments[3]) && !text(arguments[3], namespaceBytes)))
        return JS_EXCEPTION;
    StringView name(nameBytes.data(), nameBytes.size());
    StringView ns(namespaceBytes.data(), namespaceBytes.size());
    const auto* owner = lxb_dom_interface_document(ownerDocument(node));
    const bool html = owner->type == LXB_DOM_DOCUMENT_DTYPE_HTML;
    const bool quirks = owner->compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS;
    const bool lengthOnly = count > 2 && JS_IsString(arguments[2]);
    const bool indexed = count > 2 && JS_IsNumber(arguments[2]);
    u32 index = 0;
    if (indexed && JS_ToUint32(m_context, &index, arguments[2]) < 0)
        return JS_EXCEPTION;
    if (operation == kElementsByClassName)
        name = name.trimmedAsciiWhitespace();
    auto matches = [&](dom::Element* element) {
        if (operation == kElementsByClassName)
            return matchesClassNames(element, name, quirks);
        size_t length = 0;
        if (operation == kElementsByTagNameNS) {
            if (name != "*" && dom::localName(element) != name)
                return false;
            if (ns == "*")
                return true;
            if (element->node.ns == LXB_NS__UNDEF)
                return ns.isEmpty();
            const auto* uri = lxb_ns_by_id(element->node.owner_document->ns, element->node.ns, &length);
            return uri && viewOf(uri, length) == ns;
        }
        if (name == "*")
            return true;
        const auto* bytes = lxb_dom_element_qualified_name(element, &length);
        if (!bytes)
            return false;
        StringView qualified = viewOf(bytes, length);
        return html && dom::isHtml(element) ? qualified.equalsIgnoringAsciiCase(name) : qualified == name;
    };
    JSValue result = lengthOnly || indexed ? JS_UNDEFINED : JS_NewArray(m_context);
    if (JS_IsException(result))
        return result;
    u32 found = 0;
    for (auto* current = name.isEmpty() ? nullptr : node->first_child; current; current = dom::nextInTree(node, current)) {
        if (!dom::isElement(current) || !matches(dom::asElement(current)))
            continue;
        if (indexed && found == index)
            return wrap(current);
        if (!indexed && !lengthOnly && JS_DefinePropertyValueUint32(m_context, result, found, wrap(current), JS_PROP_C_W_E) < 0) {
            JS_FreeValue(m_context, result);
            return JS_EXCEPTION;
        }
        ++found;
    }
    return lengthOnly ? JS_NewUint32(m_context, found) : result;
}

JSValue ScriptDocument::query(dom::Node* root, StringView selector, bool all, bool matchOnly)
{
    dom::Document& document = m_host->scriptDocument();
    Arena arena(Pool::Script, 2048);
    css::TokenList tokens;
    css::tokenize(selector, arena, tokens);
    u32 begin = 0;
    u32 end = static_cast<u32>(tokens.size());
    while (end > begin && (tokens[end - 1].type == css::TokenType::EndOfFile || tokens[end - 1].type == css::TokenType::Whitespace))
        --end;
    while (begin < end && tokens[begin].type == css::TokenType::Whitespace)
        ++begin;
    css::SelectorParseContext parse { arena, document.atoms() };
    const css::SelectorList* list = begin < end ? css::parseSelectorList(tokens, css::TokenRange { begin, end }, parse) : nullptr;
    if (!list)
        return JS_ThrowSyntaxError(m_context, "'%.*s' is not a valid selector", static_cast<int>(selector.length()), selector.data());
    css::MatchContext match { document.atoms() };
    const auto* owner = lxb_dom_interface_document(ownerDocument(root));
    match.quirks = owner->compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS;
    match.xmlDocument = owner->type == LXB_DOM_DOCUMENT_DTYPE_XML;
    if (matchOnly) {
        if (!dom::isElement(root))
            return JS_FALSE;
        document.ensureData(dom::asElement(root));
        return JS_NewBool(m_context, css::matchesSelectorList(*list, dom::asElement(root), match));
    }
    match.scope = dom::isElement(root) ? dom::asElement(root) : nullptr;
    JSValue results = all ? JS_NewArray(m_context) : JS_NULL;
    u32 found = 0;
    dom::Node* node = root->first_child;
    while (node) {
        if (dom::isElement(node)) {
            dom::Element* element = dom::asElement(node);
            document.ensureData(element);
            if (css::matchesSelectorList(*list, element, match)) {
                if (!all)
                    return wrap(node);
                JS_SetPropertyUint32(m_context, results, found++, wrap(node));
            }
        }
        if (node->first_child) {
            node = node->first_child;
            continue;
        }
        while (node && node != root && !node->next)
            node = node->parent;
        if (!node || node == root)
            break;
        node = node->next;
    }
    return results;
}

JSValue ScriptDocument::setTimer(JSValueConst callback, u32 delay, bool repeat)
{
    if (!JS_IsFunction(m_context, callback) || m_timers.size() >= kMaximumTimers)
        return JS_NewInt32(m_context, 0);
    if (repeat && delay < kMinimumInterval)
        delay = kMinimumInterval;
    Timer* timer = constructAt<Timer>(memory::allocate(Pool::Script, sizeof(Timer)));
    timer->owner = this;
    timer->id = m_nextTimer++;
    timer->callback = JS_DupValue(m_context, callback);
    timer->interval = delay;
    timer->repeat = repeat;
    timer->timer = m_host->scriptNetwork().loop.schedule(delay, &timerFired, timer);
    m_timers.push(timer);
    return JS_NewUint32(m_context, timer->id);
}

void ScriptDocument::clearTimer(u32 id)
{
    for (usize index = 0; index < m_timers.size(); ++index) {
        Timer* timer = m_timers[index];
        if (timer->id != id)
            continue;
        if (timer->running) {
            timer->cancelled = true;
            return;
        }
        m_host->scriptNetwork().loop.cancel(timer->timer);
        JS_FreeValue(m_context, timer->callback);
        m_timers.remove(index);
        destroyAt(timer);
        memory::deallocate(Pool::Script, timer, sizeof(Timer));
        return;
    }
}

void ScriptDocument::timerFired(void* opaque)
{
    Timer* timer = static_cast<Timer*>(opaque);
    timer->timer = net::TimerId();
    timer->owner->fireTimer(*timer);
}

void ScriptDocument::fireTimer(Timer& timer)
{
    platform::trace::Scope timing("js.timer", m_host->scriptTraceNavigation(), m_host->scriptUrl().hostname());
    const u64 start = platform::monotonicMicroseconds();
    const u32 reads = m_collectionReads;
    const u64 collectionTime = m_collectionMicroseconds;
    JSValue callback = JS_DupValue(m_context, timer.callback);
    timer.running = true;
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue result = JS_Call(m_context, callback, JS_UNDEFINED, 0, nullptr);
    m_runtime.endTask();
    timer.running = false;
    if (JS_IsException(result))
        report("timer");
    JS_FreeValue(m_context, result);
    JS_FreeValue(m_context, callback);
    if (timer.repeat && !timer.cancelled)
        timer.timer = m_host->scriptNetwork().loop.schedule(timer.interval, &timerFired, &timer);
    else
        clearTimer(timer.id);
    afterTask();
    if (m_collectionReads != reads) {
        u64 elapsed = platform::monotonicMicroseconds() - start;
        if (elapsed >= 100000)
            platform::trace::event("js.timer.collections", m_host->scriptTraceNavigation(), "reads=%u collection_ms=%.3f timer_ms=%.3f",
                m_collectionReads - reads, (m_collectionMicroseconds - collectionTime) / 1000.0, elapsed / 1000.0);
    }
}

JSValue ScriptDocument::startRequest(int count, JSValueConst* arguments)
{
    bool synchronous = count > 9 && JS_ToBool(m_context, arguments[9]) > 0;
    if (count < 5 || (!synchronous && !JS_IsFunction(m_context, arguments[4])))
        return JS_NewInt32(m_context, 0);
    Vector<char> method;
    Vector<char> address;
    if (!text(arguments[0], method) || !text(arguments[1], address))
        return JS_EXCEPTION;
    net::Url url;
    if (!net::Url::parse(StringView(address.data(), address.size()), &m_host->scriptBaseUrl(), url))
        return JS_ThrowTypeError(m_context, "invalid URL");
    net::HttpMethod httpMethod;
    if (!parseMethod(StringView(method.data(), method.size()), httpMethod))
        return url.scheme() == "blob" ? (synchronous ? JS_NULL : JS_NewInt32(m_context, 0)) : JS_ThrowTypeError(m_context, "unsupported method");
    net::LoadOptions options;
    options.traceNavigation = m_host->scriptTraceNavigation();
    options.mode = net::RequestMode::Cors;
    options.credentials = net::CredentialsMode::SameOrigin;
    if (count > 5 && JS_IsObject(arguments[5])) {
        static constexpr RequestOption<net::RequestMode> modes[] = { { "cors", net::RequestMode::Cors }, { "no-cors", net::RequestMode::NoCors }, { "same-origin", net::RequestMode::SameOrigin } };
        static constexpr RequestOption<net::CredentialsMode> credentials[] = { { "omit", net::CredentialsMode::Omit }, { "same-origin", net::CredentialsMode::SameOrigin }, { "include", net::CredentialsMode::Include } };
        static constexpr RequestOption<net::RedirectMode> redirects[] = { { "follow", net::RedirectMode::Follow }, { "error", net::RedirectMode::Error }, { "manual", net::RedirectMode::Manual } };
        static constexpr RequestOption<net::CacheMode> caches[] = { { "default", net::CacheMode::Default }, { "no-store", net::CacheMode::NoStore }, { "reload", net::CacheMode::Reload }, { "no-cache", net::CacheMode::NoCache }, { "force-cache", net::CacheMode::ForceCache }, { "only-if-cached", net::CacheMode::OnlyIfCached } };
        static const RequestOption<net::RequestDestination> destinations[] = { { "", net::RequestDestination::Empty }, { "script", net::RequestDestination::Script } };
        if (!readRequestOption(m_context, arguments[5], "mode", modes, options.mode) || !readRequestOption(m_context, arguments[5], "credentials", credentials, options.credentials) || !readRequestOption(m_context, arguments[5], "redirect", redirects, options.redirect) || !readRequestOption(m_context, arguments[5], "cache", caches, options.cacheMode) || !readRequestOption(m_context, arguments[5], "destination", destinations, options.destination))
            return JS_EXCEPTION;
    }
    if (options.mode == net::RequestMode::NoCors && !net::isCorsSafelistedMethod(httpMethod))
        return JS_ThrowTypeError(m_context, "method is not allowed for no-cors requests");
    if (options.cacheMode == net::CacheMode::OnlyIfCached && options.mode != net::RequestMode::SameOrigin)
        return JS_ThrowTypeError(m_context, "only-if-cached requires same-origin mode");
    options.method = httpMethod;
    Vector<char> lastEventId;
    if (count > 10 && !JS_IsUndefined(arguments[10])) {
        if (!text(arguments[10], lastEventId))
            return JS_EXCEPTION;
        for (char byte : lastEventId) {
            if (!byte || byte == '\r' || byte == '\n')
                return JS_ThrowTypeError(m_context, "invalid event stream identifier");
        }
        options.lastEventId = StringView(lastEventId.data(), lastEventId.size());
    }
    auto& network = m_host->scriptNetwork();
    if (synchronous) {
        net::EventLoop loop;
        if (!loop.initialize())
            return JS_NULL;
        net::NetworkContext isolated { loop, network.resolver, network.tls, network.pool, network.userAgent, network.acceptLanguage, network.cookies, network.hsts, network.cache };
        isolated.transport = network.transport;
        JSValue result = JS_NULL;
        {
            Request request(*this, 0, JS_UNDEFINED, isolated);
            loadRequest(request, url, options, count, arguments);
            while (!request.finished && !__atomic_load_n(&m_runtime.m_requestedInterruption, __ATOMIC_ACQUIRE))
                loop.runOnce(50);
            if (request.finished && request.resultError == net::NetError::None) {
                JSValue values[6];
                result = requestResponse(request, values, request.resultError) ? JS_NewArrayFrom(m_context, 6, values) : JS_EXCEPTION;
            }
            if (request.timingUrl.isValid())
                resourceTiming(request.timingUrl, request.resourceTiming, request.initiator);
        }
        loop.runOnce(0);
        return result;
    }
    void* requestStorage = memory::tryAllocate(Pool::Script, sizeof(Request));
    if (!requestStorage)
        return JS_ThrowOutOfMemory(m_context);
    u32 id = m_nextRequest++;
    if (!id)
        id = m_nextRequest++;
    Request* request = constructAt<Request>(requestStorage, *this, id, JS_DupValue(m_context, arguments[4]), network);
    m_requests.push(request);
    loadRequest(*request, url, options, count, arguments);
    return JS_NewUint32(m_context, id);
}

void ScriptDocument::loadRequest(Request& instance, const net::Url& url, net::LoadOptions& options, int count, JSValueConst* arguments)
{
    Request* request = &instance;
    request->streaming = request->id && count > 6 && JS_ToBool(m_context, arguments[6]) > 0;
    options.streamingResponse = request->streaming;
    if (count > 8 && JS_ToBool(m_context, arguments[8]) > 0)
        request->initiator = "xmlhttprequest";
    else if (options.destination == net::RequestDestination::Script)
        request->initiator = "script";
    if (count > 7) {
        auto* entry = static_cast<net::BlobUrlEntry*>(JS_GetOpaque(arguments[7], m_runtime.classId(ScriptClass::BlobUrl)));
        options.blobEntry = Ref<net::BlobUrlEntry>::retain(entry);
    }
    JSValueConst headers = arguments[2];
    if (JS_IsArray(headers)) {
        u32 length = 0;
        JSValue lengthValue = JS_GetPropertyStr(m_context, headers, "length");
        JS_ToUint32(m_context, &length, lengthValue);
        JS_FreeValue(m_context, lengthValue);
        for (u32 index = 0; index + 1 < length; index += 2) {
            JSValue name = JS_GetPropertyUint32(m_context, headers, index);
            JSValue value = JS_GetPropertyUint32(m_context, headers, index + 1);
            Vector<char> nameText;
            Vector<char> valueText;
            if (text(name, nameText) && text(value, valueText)) {
                StringView headerName(nameText.data(), nameText.size());
                StringView headerValue(valueText.data(), valueText.size());
                if (!net::isForbiddenRequestHeader(headerName) && (options.mode != net::RequestMode::NoCors || net::isCorsSafelistedHeader(headerName, headerValue)))
                    request->requestHeaders.add(headerName, headerValue);
            }
            JS_FreeValue(m_context, name);
            JS_FreeValue(m_context, value);
        }
    }
    if (!JS_IsNull(arguments[3]) && !JS_IsUndefined(arguments[3])) {
        size_t length = 0;
        uint8_t* bytes = JS_GetArrayBuffer(m_context, &length, arguments[3]);
        if (bytes) {
            request->requestBody.append(bytes, length);
        } else {
            JS_FreeValue(m_context, JS_GetException(m_context));
            Vector<char> body;
            if (text(arguments[3], body))
                request->requestBody.append(reinterpret_cast<const u8*>(body.data()), body.size());
        }
    }
    options.siteForCookies = &m_host->scriptTopOrigin();
    options.crossSiteCookies = m_host->scriptCrossSiteCookies();
    options.initiator = &m_host->scriptOriginUrl();
    options.referrer = &m_host->scriptUrl();
    options.headers = &request->requestHeaders;
    if (!request->requestBody.isEmpty()) {
        options.body = request->requestBody.data();
        options.bodyLength = request->requestBody.size();
    }
    if (!request->loader.start(url, options)) {
        request->finalUrl = url.clone();
        request->onResourceFinished(net::NetError::ConnectionFailed);
    }
}

bool ScriptDocument::requestResponse(Request& request, JSValue (&values)[6], net::NetError error)
{
    auto reallocate = [](JSRuntime* runtime, void*, void* pointer, size_t size) -> void* {
        if (!size) {
            js_free_rt(runtime, pointer);
            return nullptr;
        }
        return js_realloc_rt(runtime, pointer, size);
    };
    JSValue buffer = JS_NewArrayBuffer(m_context, request.body, request.bodySize, 0, reallocate, nullptr, false);
    if (JS_IsException(buffer))
        return false;
    request.body = nullptr;
    request.bodySize = request.bodyCapacity = 0;
    bool opaque = request.responseType == net::ResponseType::Opaque || request.responseType == net::ResponseType::OpaqueRedirect;
    values[0] = JS_NewInt32(m_context, error == net::NetError::None ? request.status : 0);
    values[1] = JS_NewStringLen(m_context, request.headers.data(), request.headers.size());
    values[2] = JS_UNDEFINED;
    if (request.initiator == "xmlhttprequest" && error == net::NetError::None) {
        Vector<u16, Pool::Script> reason;
        for (char byte : request.loader.statusText())
            reason.push(static_cast<u8>(byte));
        values[2] = reason.isEmpty() ? JS_NewString(m_context, "") : JS_NewStringUTF16(m_context, reason.data(), reason.size());
    }
    values[3] = opaque ? JS_NewString(m_context, "") : string(request.finalUrl.href());
    values[4] = buffer;
    values[5] = JS_NewInt32(m_context, error == net::NetError::None ? static_cast<int>(request.responseType) : 0);
    if (JS_IsException(values[1]) || JS_IsException(values[2]) || JS_IsException(values[3])) {
        for (JSValue value : values)
            JS_FreeValue(m_context, value);
        return false;
    }
    return true;
}

void ScriptDocument::requestFinished(Request& request, net::NetError error)
{
    platform::trace::Scope timing("js.network", m_host->scriptTraceNavigation(), m_host->scriptUrl().hostname());
    JSValue arguments[6];
    if (!requestResponse(request, arguments, error)) {
        report("response buffer");
        arguments[0] = JS_NewInt32(m_context, 0);
        arguments[1] = arguments[2] = arguments[3] = JS_UNDEFINED;
        arguments[4] = JS_NULL;
        arguments[5] = JS_NewInt32(m_context, 0);
    }
    JSValue callback = JS_DupValue(m_context, request.callback);
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    JSValue result = JS_Call(m_context, callback, JS_UNDEFINED, 6, arguments);
    m_runtime.endTask();
    if (JS_IsException(result))
        report("request");
    JS_FreeValue(m_context, result);
    JS_FreeValue(m_context, callback);
    for (JSValue& argument : arguments)
        JS_FreeValue(m_context, argument);
    if (!request.reapTimer.isValid())
        request.reapTimer = m_host->scriptNetwork().loop.scheduleIO(&Request::reap, &request);
    afterTask();
}

static StringView withoutImportance(StringView value, bool& important)
{
    constexpr StringView keyword("important", 9);
    important = false;
    if (value.length() <= keyword.length()
        || !value.substring(value.length() - keyword.length()).equalsIgnoringAsciiCase(keyword))
        return value;
    StringView prefix = value.substring(0, value.length() - keyword.length()).trimmedAsciiWhitespace();
    if (!prefix.endsWith(StringView("!", 1)))
        return value;
    important = true;
    return prefix.substring(0, prefix.length() - 1).trimmedAsciiWhitespace();
}

static JSValue styleDeclarations(JSContext* context, StringView text)
{
    const JSAtom nameAtom = JS_NewAtom(context, "name");
    const JSAtom valueAtom = JS_NewAtom(context, "value");
    const JSAtom priorityAtom = JS_NewAtom(context, "priority");
    JSValue list = nameAtom && valueAtom && priorityAtom ? JS_NewArray(context) : JS_EXCEPTION;
    u32 count = 0;
    auto append = [&](StringView source) {
        const usize colon = source.find(':');
        if (colon == StringView::kNotFound)
            return true;
        StringView name = source.substring(0, colon).trimmedAsciiWhitespace();
        if (name.isEmpty())
            return true;
        bool important = false;
        StringView value = withoutImportance(source.substring(colon + 1).trimmedAsciiWhitespace(), important);
        Vector<char> lowered;
        if (!name.startsWith(StringView("--", 2))) {
            for (usize index = 0; index < name.length(); ++index)
                lowered.push(asciiToLower(name.data()[index]));
            name = StringView(lowered.data(), lowered.size());
        }
        JSValue entry = JS_NewObject(context);
        if (JS_IsException(entry))
            return false;
        if (JS_DefinePropertyValue(context, entry, nameAtom, JS_NewStringLen(context, name.data(), name.length()), JS_PROP_C_W_E) < 0
            || JS_DefinePropertyValue(context, entry, valueAtom, JS_NewStringLen(context, value.data(), value.length()), JS_PROP_C_W_E) < 0
            || JS_DefinePropertyValue(context, entry, priorityAtom, JS_NewString(context, important ? "important" : ""), JS_PROP_C_W_E) < 0) {
            JS_FreeValue(context, entry);
            return false;
        }
        return JS_DefinePropertyValueUint32(context, list, count++, entry, JS_PROP_C_W_E) >= 0;
    };
    bool valid = !JS_IsException(list);
    usize start = 0;
    i32 depth = 0;
    char quote = 0;
    for (usize index = 0; valid && index < text.length(); ++index) {
        const char character = text.data()[index];
        if (quote) {
            if (character == quote)
                quote = 0;
        } else if (character == '"' || character == '\'') {
            quote = character;
        } else if (character == '(') {
            ++depth;
        } else if (character == ')') {
            --depth;
        } else if (character == ';' && depth <= 0) {
            valid = append(text.substring(start, index - start));
            start = index + 1;
        }
    }
    valid = valid && append(text.substring(start));
    JS_FreeAtom(context, nameAtom);
    JS_FreeAtom(context, valueAtom);
    JS_FreeAtom(context, priorityAtom);
    if (valid)
        return list;
    JS_FreeValue(context, list);
    return JS_EXCEPTION;
}

using CanvasNumbers = Vector<double, Pool::Script>;

static bool canvasNumbers(JSContext* context, JSValueConst value, CanvasNumbers& output)
{
    if (JS_IsNull(value))
        return true;
    size_t length = 0;
    const u8* bytes = JS_GetArrayBuffer(context, &length, value);
    if (!bytes)
        return false;
    if (length % sizeof(double)) {
        JS_ThrowTypeError(context, "Invalid canvas geometry length");
        return false;
    }
    output.resize(length / sizeof(double));
    memcpy(output.data(), bytes, length);
    return true;
}

static Span<const double> canvasSpan(const CanvasNumbers& numbers)
{
    return { numbers.data(), numbers.size() };
}

constexpr u32 kMaximumCanvasSource = 1u << 24;

static bool canvasPixels(JSContext* context, JSValueConst* arguments, u32 bytesPerPixel, u8*& pixels, u32& width, u32& height)
{
    if (JS_ToUint32(context, &width, arguments[1]) < 0 || JS_ToUint32(context, &height, arguments[2]) < 0)
        return false;
    size_t length = 0;
    pixels = JS_GetArrayBuffer(context, &length, arguments[0]);
    if (!pixels)
        return false;
    if (!width || !height || width > kMaximumCanvasSource || height > kMaximumCanvasSource || static_cast<u64>(width) * height * bytesPerPixel != length) {
        JS_ThrowTypeError(context, "Invalid canvas buffer length");
        return false;
    }
    return true;
}

class CanvasOutline {
public:
    explicit CanvasOutline(const double* matrix)
        : m_matrix(matrix)
    {
        m_values.push(0);
        m_values.push(0);
    }

    void moveTo(const FT_Vector& point)
    {
        closePolygon();
        m_start = m_values.size();
        m_values.push(0);
        push(transform(point));
        ++m_polygons;
    }

    void lineTo(const FT_Vector& point) { push(transform(point)); }

    void curveTo(const FT_Vector* controls, u32 count)
    {
        Point points[4] { m_last };
        double length = 0;
        for (u32 index = 0; index < count; ++index) {
            points[index + 1] = transform(controls[index]);
            length += hypot(points[index + 1].x - points[index].x, points[index + 1].y - points[index].y);
        }
        const u32 steps = static_cast<u32>(fmin(128, fmax(8, ceil(sqrt(length) * 2))));
        for (u32 step = 1; step <= steps; ++step) {
            const double t = static_cast<double>(step) / steps;
            Point values[4] { points[0], points[1], points[2], points[3] };
            for (u32 size = count; size; --size) {
                for (u32 index = 0; index < size; ++index)
                    values[index] = { values[index].x * (1 - t) + values[index + 1].x * t, values[index].y * (1 - t) + values[index + 1].y * t };
            }
            push(values[0]);
        }
    }

    const CanvasNumbers& finish()
    {
        closePolygon();
        m_values[1] = m_polygons;
        return m_values;
    }

private:
    struct Point {
        double x;
        double y;
    };

    Point transform(const FT_Vector& point) const
    {
        const double x = point.x / 256.0, y = point.y / 256.0;
        return { m_matrix[0] * x + m_matrix[2] * y + m_matrix[4], m_matrix[1] * x + m_matrix[3] * y + m_matrix[5] };
    }

    void push(const Point& point)
    {
        m_values.push(point.x);
        m_values.push(point.y);
        m_last = point;
    }

    void closePolygon()
    {
        if (m_start)
            m_values[m_start] = static_cast<double>((m_values.size() - m_start - 1) / 2);
    }

    const double* m_matrix;
    CanvasNumbers m_values;
    Point m_last {};
    usize m_start { 0 };
    u32 m_polygons { 0 };
};

JSValue ScriptDocument::paintCanvas(int operation, int count, JSValueConst* arguments)
{
    constexpr int shapeArguments = 10, imageArguments = 14, maskArguments = 13;
    if (count < (operation == kCanvasPaint ? shapeArguments : operation == kCanvasImage ? imageArguments : maskArguments))
        return JS_ThrowTypeError(m_context, "Invalid canvas paint arguments");
    u32 mode = 0, color = 0;
    double opacity = 0;
    CanvasNumbers clips, gradient, geometry;
    if (JS_ToUint32(m_context, &mode, arguments[5]) < 0 || JS_ToUint32(m_context, &color, arguments[6]) < 0
        || JS_ToFloat64(m_context, &opacity, arguments[7]) < 0 || !canvasNumbers(m_context, arguments[4], clips)
        || !canvasNumbers(m_context, arguments[8], gradient) || !canvasNumbers(m_context, arguments[9], geometry))
        return JS_EXCEPTION;
    if (mode >= static_cast<u32>(paint::CanvasOperation::Count))
        return JS_ThrowRangeError(m_context, "Invalid canvas operation");
    paint::CanvasSurface surface {};
    surface.opaque = JS_ToBool(m_context, arguments[3]) > 0;
    if (!canvasPixels(m_context, arguments, 4, surface.pixels, surface.width, surface.height))
        return JS_EXCEPTION;
    const paint::CanvasPaint drawing { static_cast<paint::CanvasOperation>(mode), color, static_cast<float>(opacity), canvasSpan(gradient), canvasSpan(clips) };
    if (operation == kCanvasPaint)
        return JS_NewBool(m_context, paint::paintCanvasShape(surface, drawing, canvasSpan(geometry)));
    paint::CanvasPlacement placement {};
    if (geometry.size() * sizeof(double) != sizeof(placement))
        return JS_ThrowTypeError(m_context, "Invalid canvas placement");
    memcpy(&placement, geometry.data(), sizeof(placement));
    u8* pixels = nullptr;
    u32 width = 0, height = 0;
    if (!canvasPixels(m_context, arguments + 10, operation == kCanvasImage ? 4 : 1, pixels, width, height))
        return JS_EXCEPTION;
    const paint::CanvasBitmap source { pixels, width, height };
    return JS_NewBool(m_context, operation == kCanvasImage
            ? paint::paintCanvasImage(surface, drawing, source, JS_ToBool(m_context, arguments[13]) > 0, placement)
            : paint::paintCanvasMask(surface, drawing, source, placement));
}

JSValue ScriptDocument::resampleCanvas(int count, JSValueConst* arguments)
{
    if (count < 7)
        return JS_ThrowTypeError(m_context, "Invalid canvas resampling arguments");
    u32 width = 0, height = 0;
    if (JS_ToUint32(m_context, &width, arguments[3]) < 0 || JS_ToUint32(m_context, &height, arguments[4]) < 0)
        return JS_EXCEPTION;
    if (!width || !height || width > 8192 || height > 8192 || static_cast<u64>(width) * height > (2u << 20))
        return JS_ThrowRangeError(m_context, "Canvas bitmap exceeds the limit");
    u8* pixels = nullptr;
    u32 sourceWidth = 0, sourceHeight = 0;
    if (!canvasPixels(m_context, arguments, 4, pixels, sourceWidth, sourceHeight))
        return JS_EXCEPTION;
    Vector<u8, Pool::Image> output;
    output.appendUninitialized(static_cast<usize>(width) * height * 4);
    paint::resampleCanvasBitmap({ pixels, sourceWidth, sourceHeight }, JS_ToBool(m_context, arguments[5]) > 0,
        JS_ToBool(m_context, arguments[6]) > 0, width, height, output.data());
    return JS_NewArrayBufferCopy(m_context, output.data(), output.size());
}

JSValue ScriptDocument::call(int operation, int count, JSValueConst* arguments)
{
    struct FrameScope {
        net::EventLoop*& loop;
        net::EventLoop* saved;
        ~FrameScope() { loop = saved; }
    } frameScope { m_runtime.m_frameLoop, m_runtime.m_frameLoop };
    if (operation != kModuleEvaluate)
        m_runtime.m_frameLoop = nullptr;
    if (m_resolvingFormState) {
        switch (operation) {
        case kNodeType:
        case kComposedRoot:
        case kParent:
        case kContains:
        case kLocalName:
        case kFirstChild:
        case kNextSibling:
        case kIsHtml:
        case kGetAttribute:
        case kControlValue:
        case kControlChecked:
        case kControlDisabled:
        case kControlUserValue:
        case kOwnerDocument:
        case kById:
        case kResolve:
            break;
        default:
            return JS_UNDEFINED;
        }
    }
    JSValueConst first = count > 0 ? arguments[0] : JS_UNDEFINED;
    dom::Node* node = unwrap(first);
    dom::Document& document = m_host->scriptDocument();
    lxb_dom_document_t* raw = &document.raw()->dom_document;
    switch (operation) {
    case kRegisterCustomElements:
        JS_FreeValue(m_context, m_customElement);
        m_customElement = JS_DupValue(m_context, first);
        m_host->scriptDocument().setParserElementHook(&parserElement, this);
        return JS_UNDEFINED;
    case kRegisterTouch:
        JS_FreeValue(m_context, m_touchDispatcher);
        m_touchDispatcher = JS_DupValue(m_context, first);
        return JS_UNDEFINED;
    case kRegisterFormState:
        JS_FreeValue(m_context, m_formState);
        m_formState = JS_DupValue(m_context, first);
        m_host->scriptDocument().setFormStateResolver(&resolveFormState, this);
        return JS_UNDEFINED;
    case kFormValidationChanged:
        if (dom::isElement(node) && isConnected(node))
            m_host->scriptMutated(node, Mutation::FormControl);
        return JS_UNDEFINED;
    case kWriteMarkup: {
        if (node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT
            && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The document is XML");
        if (node == document.root() && m_dynamicMarkupDepth)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The HTML parser is constructing a custom element");
        Vector<char> markup;
        if (count < 2 || !text(arguments[1], markup))
            return JS_EXCEPTION;
        if (node == document.root()) {
            auto* entry = entryDocument();
            if (!entry || !sharesOrigin(*entry))
                return JS_ThrowDOMException(m_context, "SecurityError", "The document and caller have different origins");
            return JS_NewBool(m_context, m_host->scriptWriteMarkup(StringView(markup.data(), markup.size())));
        }
        auto* inert = inertDocumentFor(node);
        if (!inert)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The document has no HTML parser");
        if (inert->ready_state != LXB_HTML_DOCUMENT_READY_STATE_LOADING)
            return JS_FALSE;
        if (lxb_html_document_parse_chunk(inert, reinterpret_cast<const lxb_char_t*>(markup.data()), markup.size()) != LXB_STATUS_OK)
            return JS_ThrowInternalError(m_context, "Unable to parse the document stream");
        assignDocument(node, node, true);
        return JS_TRUE;
    }
    case kOpenMarkup: {
        if (node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT
            && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The document is XML");
        if (node == document.root() && m_dynamicMarkupDepth)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The HTML parser is constructing a custom element");
        if (node != document.root()) {
            auto* inert = inertDocumentFor(node);
            if (!inert)
                return JS_ThrowDOMException(m_context, "InvalidStateError", "The document has no HTML parser");
            dom::resetHtmlDocumentTree(inert);
            if (lxb_html_document_parse_chunk_begin(inert) != LXB_STATUS_OK)
                return JS_ThrowInternalError(m_context, "Unable to open the document stream");
            inert->ready_state = LXB_HTML_DOCUMENT_READY_STATE_LOADING;
            return JS_TRUE;
        }
        auto* entry = entryDocument();
        if (!entry || !sharesOrigin(*entry))
            return JS_ThrowDOMException(m_context, "SecurityError", "The document and caller have different origins");
        const int result = m_host->scriptOpenMarkup(*entry->m_host);
        if (result < 0)
            return JS_ThrowInternalError(m_context, "Unable to open the document stream");
        return JS_NewBool(m_context, result > 0);
    }
    case kCloseMarkup: {
        if (node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT
            && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The document is XML");
        if (node == document.root() && m_dynamicMarkupDepth)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The HTML parser is constructing a custom element");
        if (node == document.root())
            return m_host->scriptCloseMarkup() ? JS_UNDEFINED : JS_ThrowInternalError(m_context, "Unable to close the document stream");
        auto* inert = inertDocumentFor(node);
        if (!inert)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The document has no HTML parser");
        if (inert->ready_state == LXB_HTML_DOCUMENT_READY_STATE_LOADING) {
            if (lxb_html_document_parse_chunk_end(inert) != LXB_STATUS_OK)
                return JS_ThrowInternalError(m_context, "Unable to close the document stream");
            auto* parser = static_cast<lxb_html_parser_t*>(inert->dom_document.parser);
            inert->dom_document.parser = nullptr;
            lxb_html_parser_unref(parser);
            assignDocument(node, node, true);
        }
        return JS_UNDEFINED;
    }
    case kInertDocumentLoading: {
        const auto* inert = inertDocumentFor(node);
        return JS_NewBool(m_context, inert && inert->ready_state == LXB_HTML_DOCUMENT_READY_STATE_LOADING);
    }
    case kDocumentVisible:
        return JS_NewBool(m_context, m_host->scriptVisible());
    case kBroadcastOpen:
        return count >= 2 ? openBroadcast(first, arguments[1]) : JS_ThrowTypeError(m_context, "Invalid broadcast channel");
    case kBroadcastPost:
    case kBroadcastClose: {
        u32 id = 0;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        if (operation == kBroadcastPost)
            return count >= 3 ? postBroadcast(id, arguments[1], arguments[2]) : JS_ThrowTypeError(m_context, "Missing broadcast message");
        closeBroadcast(id);
        return JS_UNDEFINED;
    }
    case kJavaScriptMime: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        net::MimeType mime;
        return JS_NewBool(m_context, net::MimeType::parse(StringView(value.data(), value.size()), mime) && net::isJavaScriptMimeType(mime.essence()));
    }
    case kAdoptStyleSheets: {
        if (!JS_IsArray(first))
            return JS_ThrowTypeError(m_context, "Stylesheet entries must be an array");
        JSValue lengthValue = JS_GetPropertyStr(m_context, first, "length");
        u32 length = 0;
        int status = JS_ToUint32(m_context, &length, lengthValue);
        JS_FreeValue(m_context, lengthValue);
        if (status < 0)
            return JS_EXCEPTION;
        Vector<u32> ids;
        Vector<dom::Node*> scopes;
        Vector<Vector<char>> texts;
        Vector<StringView> sources;
        for (u32 index = 0; index < length; ++index) {
            JSValue entry = JS_GetPropertyUint32(m_context, first, index);
            JSValue idValue = JS_GetPropertyUint32(m_context, entry, 0);
            JSValue sourceValue = JS_GetPropertyUint32(m_context, entry, 1);
            JSValue scopeValue = JS_GetPropertyUint32(m_context, entry, 2);
            dom::Node* scope = unwrap(scopeValue);
            bool validScope = JS_IsNull(scopeValue) || dom::shadowHost(scope);
            JS_FreeValue(m_context, scopeValue);
            u32 id = 0;
            Vector<char> source;
            bool valid = JS_ToUint32(m_context, &id, idValue) == 0 && text(sourceValue, source);
            JS_FreeValue(m_context, entry);
            JS_FreeValue(m_context, idValue);
            JS_FreeValue(m_context, sourceValue);
            if (!valid)
                return JS_EXCEPTION;
            if (!validScope)
                return JS_ThrowTypeError(m_context, "Invalid stylesheet tree scope");
            ids.push(id);
            scopes.push(scope);
            texts.push(move(source));
        }
        for (const Vector<char>& source : texts)
            sources.push(StringView(source.data(), source.size()));
        m_host->scriptAdoptStyleSheets(ids.data(), sources.data(), scopes.data(), ids.size());
        return JS_UNDEFINED;
    }
    case kModuleChanged:
        m_host->scriptModuleChanged();
        return JS_UNDEFINED;
    case kModulePrepare: {
        Vector<char> name;
        ScriptSource source;
        if (count < 4 || !JS_IsFunction(m_context, arguments[3]))
            return JS_ThrowTypeError(m_context, "Invalid module preparation");
        if (!text(first, name) || !text(arguments[1], source.code))
            return JS_EXCEPTION;
        source.flags = JS_EVAL_TYPE_MODULE | JS_EVAL_FLAG_COMPILE_ONLY | JS_EVAL_FLAG_DEFER_MODULE_RESOLUTION;
        source.name.append(name.data(), name.size());
        source.name.push('\0');
        source.code.push('\0');
        Ref<PreparedScript> script = prepareScript(move(source), JS_ToBool(m_context, arguments[2]) > 0);
        if (!script)
            return JS_FALSE;
        auto* preparation = constructAt<ModulePreparation>(memory::allocate(Pool::Script, sizeof(ModulePreparation)));
        preparation->owner = this;
        preparation->name = move(name);
        preparation->script = move(script);
        m_modulePreparations.push(preparation);
        if (!compileInBackground(*preparation->script, &modulePrepared, preparation, false))
            return JS_FALSE;
        preparation->callback = JS_DupValue(m_context, arguments[3]);
        return JS_TRUE;
    }
    case kModuleCompile:
    case kModuleEvaluate:
    case kModuleNamespace:
    case kModuleLink: {
        Vector<char> name;
        if (!text(first, name))
            return JS_EXCEPTION;
        platform::trace::Scope timing(operation == kModuleCompile ? "js.module.compile" : operation == kModuleLink ? "js.module.link" : operation == kModuleEvaluate ? "js.module.eval" : "js.module.namespace", m_host->scriptTraceNavigation(), StringView(name.data(), name.size()));
        const auto* index = m_moduleIndices.find(StringView(name.data(), name.size()));
        CompiledModule* found = index ? &m_modules[*index] : nullptr;
        if (!found && operation == kModuleCompile && count >= 3) {
            Vector<char> base;
            if (!text(arguments[2], base))
                return JS_EXCEPTION;
            JSValue code = JS_EXCEPTION;
            if (ModulePreparation* preparation = modulePreparation(StringView(name.data(), name.size()))) {
                code = compileScript(preparation->script->source(), preparation->script.get());
                destroyModulePreparation(preparation);
            } else {
                ScriptSource source;
                if (!text(arguments[1], source.code))
                    return JS_EXCEPTION;
                source.code.push('\0');
                source.name.append(name.data(), name.size());
                source.name.push('\0');
                source.flags = JS_EVAL_TYPE_MODULE | JS_EVAL_FLAG_COMPILE_ONLY | JS_EVAL_FLAG_DEFER_MODULE_RESOLUTION;
                code = compileScript(source, nullptr);
            }
            if (JS_IsException(code))
                return code;
            JSModuleDef* definition = static_cast<JSModuleDef*>(JS_VALUE_GET_PTR(code));
            JSValue meta = JS_GetImportMeta(m_context, definition);
            if (JS_IsException(meta) || JS_SetPropertyStr(m_context, meta, "url", string(StringView(base.data(), base.size()))) < 0) {
                JS_FreeValue(m_context, meta);
                JS_FreeValue(m_context, code);
                return JS_EXCEPTION;
            }
            JSValue identifier = string(StringView(name.data(), name.size()));
            JSValue resolve = JS_NewCFunctionData(m_context, &resolveImportMeta, 1, 0, 1, &identifier);
            JS_FreeValue(m_context, identifier);
            if (JS_IsException(resolve) || JS_SetPropertyStr(m_context, meta, "resolve", resolve) < 0) {
                JS_FreeValue(m_context, meta);
                JS_FreeValue(m_context, code);
                return JS_EXCEPTION;
            }
            JS_FreeValue(m_context, meta);
            CompiledModule module;
            module.name = move(name);
            module.code = code;
            m_modules.push(move(module));
            found = &m_modules.last();
            m_moduleIndices.set(StringView(found->name.data(), found->name.size()), m_modules.size() - 1);
        }
        if (!found)
            return JS_ThrowReferenceError(m_context, "Module is unavailable");
        JSModuleDef* definition = static_cast<JSModuleDef*>(JS_VALUE_GET_PTR(found->code));
        if (operation == kModuleCompile)
            return JS_GetModuleRequests(m_context, definition);
        if (operation == kModuleNamespace)
            return JS_GetModuleNamespace(m_context, definition);
        if (JS_LinkModule(m_context, found->code) < 0)
            return JS_EXCEPTION;
        if (operation == kModuleLink)
            return JS_UNDEFINED;
        return JS_EvalFunction(m_context, JS_DupValue(m_context, found->code));
    }
    case kNavigationTiming: {
        const net::NavigationTiming& timing = m_host->scriptNavigationTiming();
        const auto relative = [&](u64 point) { return point ? (static_cast<double>(point) - m_timeOrigin) / 1000.0 : -1; };
        double values[] = { m_epochTimeOrigin, relative(platform::monotonicMicroseconds()), relative(timing.responseStart), relative(timing.responseEnd), relative(timing.interactive), relative(timing.contentLoadedStart), relative(timing.contentLoadedEnd), relative(timing.complete), relative(timing.loadStart), relative(timing.loadEnd), static_cast<double>(timing.type), static_cast<double>(timing.redirects) };
        JSValue result = JS_NewArray(m_context);
        for (u32 index = 0; index < sizeof(values) / sizeof(values[0]); ++index)
            JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, values[index]));
        return result;
    }
    case kXmlNameValid: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        return JS_NewBool(m_context, dom::validXmlName(StringView(value.data(), value.size())));
    }
    case kAnimationOffset: {
        Vector<char> source;
        if (!text(first, source))
            return JS_EXCEPTION;
        const auto input = StringView(source.data(), source.size());
        Arena arena(Pool::Script, 256);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::ValueStream stream(tokens, input, { 0, static_cast<u32>(tokens.size()) }, arena);
        css::Value value;
        if (!css::consumeNumber(stream, value) || !stream.atEnd())
            return JS_NewFloat64(m_context, NAN);
        style::ConversionContext conversion { arena };
        return JS_NewFloat64(m_context, style::convertNumber(value, conversion));
    }
    case kAnimationValue: {
        Vector<char> property, source;
        if (count < 2 || !text(first, property) || !text(arguments[1], source))
            return JS_EXCEPTION;
        const auto id = css::lookupProperty(StringView(property.data(), property.size()));
        const auto input = StringView(source.data(), source.size());
        if (id == css::PropertyId::Invalid)
            return StringView(property.data(), property.size()).startsWith("--") ? string(input) : JS_NULL;
        Arena arena(Pool::Script, 512);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::PropertySink sink;
        if (!css::parseProperty(id, tokens, input, { 0, static_cast<u32>(tokens.size()) }, false, { arena, false }, sink)
            || !sink.count)
            return JS_NULL;
        if (css::isShorthand(id))
            return string(input.trimmedAsciiWhitespace());
        const auto* value = &sink.items[0].value;
        const bool easing = count > 2 && JS_ToBool(m_context, arguments[2]) > 0;
        if (easing) {
            if (sink.items[0].flags || css::cssWideKeyword(tokens, { 0, static_cast<u32>(tokens.size()) }) != css::Keyword::Invalid)
                return JS_NULL;
            if (value->kind == css::ValueKind::List) {
                if (value->count != 1)
                    return JS_NULL;
                value = value->items();
            }
        }
        Vector<char> output;
        if (easing && value->isKeyword(css::Keyword::StepStart))
            return JS_NewString(m_context, "steps(1, start)");
        if (easing && value->isKeyword(css::Keyword::StepEnd))
            return JS_NewString(m_context, "steps(1)");
        if (easing && value->kind == css::ValueKind::Function && value->keywordValue() == css::Keyword::Steps
            && value->count == 2 && (value->items()[1].isKeyword(css::Keyword::End) || value->items()[1].isKeyword(css::Keyword::JumpEnd))) {
            const auto start = StringView("steps(");
            output.append(start.data(), start.length());
            style::serializeCssValue(value->items()[0], output);
            output.push(')');
        } else {
            style::serializeCssValue(*value, output);
        }
        return string(StringView(output.data(), output.size()));
    }
    case kSheetState: {
        bool disabled = count > 1 && JS_ToBool(m_context, arguments[1]) > 0;
        const auto id = m_host->scriptSheetState(node, &disabled, count > 1);
        JSValue result = JS_NewArray(m_context);
        JS_SetPropertyUint32(m_context, result, 0, JS_NewUint32(m_context, id));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewBool(m_context, disabled));
        return result;
    }
    case kPiAttributes: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION)
            return JS_NULL;
        const auto& data = lxb_dom_interface_character_data(node)->data;
        Vector<dom::XmlPseudoAttribute> attributes;
        if (!dom::parseXmlPseudoAttributes(StringView(reinterpret_cast<const char*>(data.data), data.length), attributes))
            return JS_NULL;
        JSValue result = JS_NewObject(m_context);
        for (const auto& attribute : attributes) {
            const auto name = JS_NewAtomLen(m_context, attribute.name.data(), attribute.name.size());
            JS_SetProperty(m_context, result, name, string(StringView(attribute.value.data(), attribute.value.size())));
            JS_FreeAtom(m_context, name);
        }
        return result;
    }
    case kStyleSheet: {
        if (!node || ownerDocument(node) != document.root())
            return JS_NULL;
        Vector<char> source;
        bool write = count > 1;
        if (write && !text(arguments[1], source))
            return JS_EXCEPTION;
        Vector<char> output;
        int status = m_host->scriptStyleSheet(node, write, StringView(source.data(), source.size()), output);
        return status < 0 ? JS_FALSE : !status ? JS_NULL : write ? JS_TRUE : string(StringView(output.data(), output.size()));
    }
    case kKeyframesName: {
        Vector<char> source;
        if (!text(first, source))
            return JS_EXCEPTION;
        Arena arena(Pool::Style, 256);
        css::TokenList tokens;
        const StringView input(source.data(), source.size());
        css::tokenize(input, arena, tokens);
        if (tokens.isEmpty() || tokens[0].type != css::TokenType::AtKeyword)
            return JS_NULL;
        css::ValueStream stream(tokens, input, { 1, static_cast<u32>(tokens.size()) }, arena);
        const auto& name = stream.next();
        if ((name.type != css::TokenType::Ident && name.type != css::TokenType::String) || stream.peek().type != css::TokenType::LeftBrace)
            return JS_NULL;
        return string(name.value);
    }
    case kKeyframeSelectors: {
        Vector<char> source;
        if (!text(first, source))
            return JS_EXCEPTION;
        StringView input(source.data(), source.size());
        Arena arena(Pool::Style, 512);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::ValueStream stream(tokens, input, { 0, static_cast<u32>(tokens.size()) }, arena);
        Vector<float, Pool::Style> offsets;
        if (!css::parseKeyframeOffsets(stream, offsets))
            return JS_NULL;
        JSValue result = JS_NewArray(m_context);
        for (u32 index = 0; index < offsets.size(); ++index)
            JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, offsets[index] * 100));
        return result;
    }
    case kCssRuleTexts: {
        Vector<char> source;
        if (!text(first, source))
            return JS_EXCEPTION;
        StringView input(source.data(), source.size());
        Arena arena(Pool::Style, 4096);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::SyntaxParser parser(tokens);
        JSValue result = JS_NewArray(m_context);
        u32 count = 0;
        for (u32 index = 0; index < tokens.size();) {
            const css::Token& firstToken = tokens[index];
            if (firstToken.type == css::TokenType::EndOfFile)
                break;
            if (firstToken.type == css::TokenType::Whitespace || firstToken.type == css::TokenType::Cdo || firstToken.type == css::TokenType::Cdc) {
                ++index;
                continue;
            }
            u32 start = index;
            u32 end = 0;
            while (index < tokens.size() && tokens[index].type != css::TokenType::EndOfFile) {
                const css::Token& token = tokens[index];
                if (token.type == css::TokenType::LeftBrace || (firstToken.type == css::TokenType::AtKeyword && token.type == css::TokenType::Semicolon)) {
                    u32 last = token.type == css::TokenType::LeftBrace ? token.match : index;
                    if (last >= tokens.size())
                        last = static_cast<u32>(tokens.size() - 1);
                    end = tokens[last].end;
                    index = last + 1;
                    break;
                }
                index = parser.skipValue(index, static_cast<u32>(tokens.size()));
            }
            if (!end)
                break;
            css::SyntaxItems items;
            parser.parseRuleList({ start, index }, items);
            if (items.size() == 1 && (items[0].kind == css::SyntaxKind::QualifiedRule || items[0].kind == css::SyntaxKind::AtRule))
                JS_SetPropertyUint32(m_context, result, count++, string(input.substring(firstToken.start, end - firstToken.start)));
        }
        return result;
    }
    case kDetachBuffer:
        if (count > 1)
            return JS_NewBool(m_context, JS_CanTransferArrayBuffer(first));
        if (!JS_CanTransferArrayBuffer(first))
            return JS_ThrowDOMException(m_context, "DataCloneError", "The ArrayBuffer cannot be transferred");
        JS_DetachArrayBuffer(m_context, first);
        return JS_UNDEFINED;
    case kSetModal:
        if (dom::isElement(node) && count > 1 && dom::isHtml(dom::asElement(node)) && dom::tagId(dom::asElement(node)) == LXB_TAG_DIALOG) {
            document.setModal(dom::asElement(node), JS_ToBool(m_context, arguments[1]) > 0);
            m_host->scriptMutated(node, Mutation::Document);
        }
        return JS_UNDEFINED;
    case kFocusControl:
        if (dom::isElement(node) && count > 1 && ownerDocument(node) == document.root())
            m_host->scriptFocus(dom::asElement(node), JS_ToBool(m_context, arguments[1]) > 0);
        return JS_UNDEFINED;
    case kControlValue: {
        if (!dom::isElement(node))
            return JS_NULL;
        Vector<char> value;
        dom::formControlValue(dom::asElement(node), value);
        return string(StringView(value.data(), value.size()));
    }
    case kSetControlValue: {
        if (!dom::isElement(node) || count < 2)
            return JS_UNDEFINED;
        Vector<char> value;
        if (!text(arguments[1], value))
            return JS_EXCEPTION;
        dom::setFormControlValue(document, dom::asElement(node), StringView(value.data(), value.size()));
        if (isConnected(node))
            m_host->scriptMutated(node, formControlMutation(dom::asElement(node)));
        return JS_UNDEFINED;
    }
    case kControlDisabled:
        return JS_NewBool(m_context, dom::isElement(node) && dom::formControlDisabled(dom::asElement(node)));
    case kControlUserValue: {
        const auto* elementData = dom::isElement(node) ? dom::data(dom::asElement(node)) : nullptr;
        return JS_NewBool(m_context, elementData && elementData->control && elementData->control->userValue);
    }
    case kDirtyControlValue: {
        if (!dom::isElement(node))
            return JS_FALSE;
        auto* element = dom::asElement(node);
        if (count > 1 && JS_ToBool(m_context, arguments[1]) > 0) {
            dom::resetFormControlValue(element);
            if (isConnected(node))
                m_host->scriptMutated(node, Mutation::Document);
        }
        const auto* data = dom::data(element);
        return JS_NewBool(m_context, data && data->control && data->control->dirtyValue);
    }
    case kControlChecked: {
        if (!dom::isElement(node))
            return JS_FALSE;
        if (count > 1 && JS_ToBool(m_context, arguments[1]) > 0) {
            const dom::ElementData* data = dom::data(dom::asElement(node));
            return JS_NewBool(m_context, data && (data->state & dom::kStateCheckedOverride));
        }
        return JS_NewBool(m_context, dom::formControlChecked(dom::asElement(node)));
    }
    case kSetControlChecked:
        if (dom::isElement(node) && count > 1) {
            dom::setFormControlChecked(document, dom::asElement(node), JS_ToBool(m_context, arguments[1]) > 0);
            if (isConnected(node))
                m_host->scriptMutated(node, formControlMutation(dom::asElement(node)));
        }
        return JS_UNDEFINED;
    case kResetControl:
        if (dom::isElement(node)) {
            dom::resetFormControl(dom::asElement(node));
            if (isConnected(node))
                m_host->scriptMutated(node, Mutation::Document);
        }
        return JS_UNDEFINED;
    case kControlSelection: {
        if (!dom::isElement(node))
            return JS_NULL;
        u32 start = 0;
        u32 end = 0;
        auto direction = dom::formControlSelection(dom::asElement(node), start, end);
        JSValue result = JS_NewArray(m_context);
        JS_SetPropertyUint32(m_context, result, 0, JS_NewUint32(m_context, start));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewUint32(m_context, end));
        JS_SetPropertyUint32(m_context, result, 2, JS_NewUint32(m_context, static_cast<u32>(direction)));
        return result;
    }
    case kSetControlSelection: {
        if (!dom::isElement(node) || count < 3)
            return JS_UNDEFINED;
        u32 start = 0;
        u32 end = 0;
        if (JS_ToUint32(m_context, &start, arguments[1]) < 0 || JS_ToUint32(m_context, &end, arguments[2]) < 0)
            return JS_EXCEPTION;
        u32 direction = 0;
        if (count > 3 && JS_ToUint32(m_context, &direction, arguments[3]) < 0)
            return JS_EXCEPTION;
        if (direction > static_cast<u32>(dom::SelectionDirection::Backward))
            direction = 0;
        dom::setFormControlSelection(document, dom::asElement(node), start, end, static_cast<dom::SelectionDirection>(direction));
        if (ownerDocument(node) == document.root())
            m_host->scriptSelectionChanged(dom::asElement(node));
        return JS_UNDEFINED;
    }
    case kElementMetric: {
        u32 metric = 0;
        if (count > 1 && JS_ToUint32(m_context, &metric, arguments[1]) < 0)
            return JS_EXCEPTION;
        return JS_NewFloat64(m_context, dom::isElement(node) ? m_host->scriptElementMetric(dom::asElement(node), metric) : 0);
    }
    case kElementFromPoint: {
        double x = 0;
        double y = 0;
        if (count < 2 || JS_ToFloat64(m_context, &x, first) < 0 || JS_ToFloat64(m_context, &y, arguments[1]) < 0)
            return JS_EXCEPTION;
        dom::Element* element = m_host->scriptElementAt(static_cast<float>(x), static_cast<float>(y));
        return element ? wrap(dom::asNode(element)) : JS_NULL;
    }
    case kElementsFromPoint: {
        double x = 0;
        double y = 0;
        if (count < 2 || JS_ToFloat64(m_context, &x, first) < 0 || JS_ToFloat64(m_context, &y, arguments[1]) < 0)
            return JS_EXCEPTION;
        Vector<dom::Element*> elements;
        m_host->scriptElementsAt(static_cast<float>(x), static_cast<float>(y), elements);
        JSValue result = JS_NewArray(m_context);
        for (usize index = 0; index < elements.size(); ++index)
            JS_SetPropertyUint32(m_context, result, static_cast<u32>(index), wrap(dom::asNode(elements[index])));
        return result;
    }
    case kRandomValues: {
        size_t length = 0;
        u8* data = JS_GetArrayBuffer(m_context, &length, first);
        if (!data)
            return JS_EXCEPTION;
        u64 offset = 0;
        u64 size = 0;
        if (count < 3 || JS_ToIndex(m_context, &offset, arguments[1]) < 0 || JS_ToIndex(m_context, &size, arguments[2]) < 0)
            return JS_EXCEPTION;
        if (size > 65536 || offset > length || size > length - offset)
            return JS_ThrowRangeError(m_context, "invalid random buffer range");
        if (size && !platform::fillRandom(data + static_cast<usize>(offset), static_cast<usize>(size)))
            return JS_ThrowInternalError(m_context, "system entropy unavailable");
        return JS_UNDEFINED;
    }
    case kEncodeUtf8:
        return encodeUtf8Buffer(m_context, first);
    case kDecodeUtf8:
    case kEncodeUtf8Into: {
        bool encode = operation == kEncodeUtf8Into;
        JSValueConst source = encode && count > 1 ? arguments[1] : first;
        size_t length = 0;
        u8* data = JS_GetArrayBuffer(m_context, &length, source);
        if (!data)
            return JS_EXCEPTION;
        u64 offset = 0;
        u64 size = length;
        int offsetIndex = encode ? 2 : 1;
        if (count > offsetIndex && JS_ToIndex(m_context, &offset, arguments[offsetIndex]) < 0)
            return JS_EXCEPTION;
        if (count > offsetIndex + 1 && JS_ToIndex(m_context, &size, arguments[offsetIndex + 1]) < 0)
            return JS_EXCEPTION;
        if (offset > length || size > length - offset)
            return JS_ThrowRangeError(m_context, "invalid text buffer range");
        data += static_cast<usize>(offset);
        if (!encode) {
            bool keepBOM = count > 3 && JS_ToBool(m_context, arguments[3]) > 0;
            if (!keepBOM && size >= 3 && data[0] == 0xef && data[1] == 0xbb && data[2] == 0xbf) {
                data += 3;
                size -= 3;
            }
            return decodeUtf8String(m_context, data, static_cast<usize>(size), count > 4 && JS_ToBool(m_context, arguments[4]) > 0);
        }
        size_t sourceLength = 0;
        const char* text = JS_ToCStringLen(m_context, &sourceLength, first);
        if (!text)
            return JS_EXCEPTION;
        usize read = 0;
        usize written = 0;
        while (written < sourceLength) {
            u8 lead = static_cast<u8>(text[written]);
            usize bytes = lead < 0x80 ? 1 : lead < 0xe0 ? 2 : lead < 0xf0 ? 3 : 4;
            if (bytes > size - written)
                break;
            if (bytes == 3 && lead == 0xed && static_cast<u8>(text[written + 1]) >= 0xa0) {
                data[written] = 0xef;
                data[written + 1] = 0xbf;
                data[written + 2] = 0xbd;
            } else {
                memcpy(data + written, text + written, bytes);
            }
            written += bytes;
            read += bytes == 4 ? 2 : 1;
        }
        JS_FreeCString(m_context, text);
        JSValue result = JS_NewObject(m_context);
        if (JS_IsException(result))
            return result;
        JS_SetPropertyStr(m_context, result, "read", JS_NewInt64(m_context, static_cast<i64>(read)));
        JS_SetPropertyStr(m_context, result, "written", JS_NewInt64(m_context, static_cast<i64>(written)));
        return result;
    }
    case kDocument:
        return wrap(document.root());
    case kParseHtmlResponse:
    case kDecodeResponseText: {
        Vector<char> contentType;
        Vector<char> overrideType;
        if (count < 3 || !text(arguments[1], contentType) || !text(arguments[2], overrideType))
            return JS_EXCEPTION;
        net::MimeType mime;
        net::MimeType overrideMime;
        bool valid = net::MimeType::parse(StringView(contentType.data(), contentType.size()), mime);
        StringView essence = valid ? mime.essence() : StringView("text/xml");
        StringView charset = valid ? mime.parameter("charset") : StringView();
        if (!overrideType.isEmpty()) {
            bool validOverride = net::MimeType::parse(StringView(overrideType.data(), overrideType.size()), overrideMime);
            essence = validOverride ? overrideMime.essence() : StringView("application/octet-stream");
            if (validOverride && !overrideMime.parameter("charset").isEmpty())
                charset = overrideMime.parameter("charset");
        }
        const bool xml = dom::isXmlMimeType(essence);
        if (operation == kParseHtmlResponse && !xml && (essence != "text/html"
            || count < 4 || JS_ToBool(m_context, arguments[3]) <= 0))
            return JS_NULL;
        size_t length = 0;
        const u8* bytes = JS_GetArrayBuffer(m_context, &length, first);
        if (!bytes && JS_HasException(m_context))
            return JS_EXCEPTION;
        if (operation == kDecodeResponseText) {
            Vector<u8, Pool::Dom> decoded;
            if (!dom::Document::decodeText(bytes, length, charset, decoded))
                return JS_ThrowInternalError(m_context, "Unable to decode the response");
            return JS_NewStringLen(m_context, reinterpret_cast<const char*>(decoded.data()), decoded.size());
        }
        auto* inert = newInertDocument();
        if (!inert)
            return JS_ThrowOutOfMemory(m_context);
        Vector<char> encoding;
        if (xml) {
            Vector<char> error;
            const auto result = dom::parseXml(*inert, bytes, length, charset, encoding, error);
            if (result != dom::XmlParseResult::Success) {
                m_inertDocuments.pop();
                lxb_html_document_destroy(inert);
                return result == dom::XmlParseResult::Malformed ? JS_NULL : JS_ThrowOutOfMemory(m_context);
            }
        } else {
            auto* parser = inertParser();
            if (!parser)
                return JS_ThrowOutOfMemory(m_context);
            inert->dom_document.parser = parser;
            dom::Document decoded(document.atoms());
            const bool success = decoded.parseInert(*inert, bytes, length, charset);
            inert->dom_document.parser = nullptr;
            if (!success)
                return JS_ThrowInternalError(m_context, "Unable to parse the HTML response");
            const auto name = decoded.encodingName();
            encoding.append(name.data(), name.length());
        }
        auto* root = &inert->dom_document.node;
        assignDocument(root, root, true);
        JSValue values[] { wrap(root), string(xml ? StringView("UTF-8") : StringView(encoding.data(), encoding.size())), string(essence) };
        for (const auto& value : values) {
            if (!JS_IsException(value))
                continue;
            for (const auto& arg : values)
                JS_FreeValue(m_context, arg);
            return JS_EXCEPTION;
        }
        return JS_NewArrayFrom(m_context, 3, values);
    }
    case kCreateXmlDocument: {
        auto* inert = newInertDocument();
        if (!inert)
            return JS_ThrowOutOfMemory(m_context);
        inert->dom_document.type = LXB_DOM_DOCUMENT_DTYPE_XML;
        return wrap(&inert->dom_document.node);
    }
    case kCreateDocumentType: {
        if (count < 4)
            return JS_ThrowTypeError(m_context, "Invalid document type");
        Vector<char> name, publicId, systemId;
        if (!text(first, name) || !text(arguments[1], publicId) || !text(arguments[2], systemId))
            return JS_EXCEPTION;
        if (!dom::validXmlName(StringView(name.data(), name.size())))
            return JS_ThrowDOMException(m_context, "InvalidCharacterError", "Invalid document type name");
        auto* target = lxb_dom_interface_document(ownerDocument(unwrap(arguments[3])));
        auto* type = lxb_dom_document_type_create(target, bytesOf(name), name.size(), bytesOf(publicId), publicId.size(),
            bytesOf(systemId), systemId.size(), nullptr);
        if (!type)
            return JS_ThrowOutOfMemory(m_context);
        auto* created = lxb_dom_interface_node(type);
        assignDocument(created, &target->node);
        return wrap(created);
    }
    case kParseXml: {
        Vector<char> source;
        if (!text(first, source))
            return JS_EXCEPTION;
        auto* inert = newInertDocument();
        if (!inert)
            return JS_ThrowOutOfMemory(m_context);
        Vector<char> encoding, error;
        const auto result = dom::parseXml(*inert, bytesOf(source), source.size(), "UTF-8", encoding, error);
        if (result == dom::XmlParseResult::AllocationFailure || (result == dom::XmlParseResult::Malformed
            && !dom::appendXmlParseError(*inert, StringView(error.data(), error.size())))) {
            m_inertDocuments.pop();
            lxb_html_document_destroy(inert);
            return JS_ThrowOutOfMemory(m_context);
        }
        auto* root = &inert->dom_document.node;
        assignDocument(root, root, true);
        return wrap(root);
    }
    case kDocumentContentType:
        return string(m_host->scriptContentType());
    case kDocumentEncoding:
        return string(document.encodingName());
    case kParseHtml: {
        Vector<char> html;
        if (!text(first, html))
            return JS_EXCEPTION;
        auto* inert = newInertDocument();
        if (!inert)
            return JS_ThrowOutOfMemory(m_context);
        auto* parser = inertParser();
        if (!parser)
            return JS_ThrowOutOfMemory(m_context);
        inert->dom_document.parser = parser;
        auto status = lxb_html_document_parse(inert, bytesOf(html), html.size());
        inert->dom_document.parser = nullptr;
        if (status != LXB_STATUS_OK)
            return JS_ThrowInternalError(m_context, "Unable to parse HTML");
        auto* root = &inert->dom_document.node;
        assignDocument(root, root, true);
        return wrap(root);
    }
    case kOwnerDocument:
        return node && node->type != LXB_DOM_NODE_TYPE_DOCUMENT ? wrap(ownerDocument(node)) : JS_NULL;
    case kDocumentMode:
        return JS_NewBool(m_context, reinterpret_cast<lxb_dom_document_t*>(ownerDocument(node))->compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS);
    case kAdoptNode: {
        auto* child = count > 1 ? unwrap(arguments[1]) : nullptr;
        if (!node || node->type != LXB_DOM_NODE_TYPE_DOCUMENT || !child || child->type == LXB_DOM_NODE_TYPE_DOCUMENT || dom::shadowHost(child))
            return JS_ThrowDOMException(m_context, "NotSupportedError", "Cannot adopt this node");
        bool wasConnected = isConnected(child);
        if (child->parent)
            lxb_dom_node_remove(child);
        assignDocument(child, node);
        if (wasConnected)
            m_host->scriptMutated(node, Mutation::Document);
        return wrap(child);
    }
    case kTemplateContent: {
        auto* content = templateContent(node);
        if (content)
            document.refreshSubtree(content);
        return wrap(content);
    }
    case kDocumentTypeId: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_DOCUMENT_TYPE)
            return JS_NULL;
        auto* type = reinterpret_cast<lxb_dom_document_type_t*>(node);
        size_t length = 0;
        const auto* value = count > 1 && JS_ToBool(m_context, arguments[1]) > 0
            ? lxb_dom_document_type_system_id(type, &length) : lxb_dom_document_type_public_id(type, &length);
        return value ? string(viewOf(value, length)) : JS_NewString(m_context, "");
    }
    case kAttachShadow: {
        if (!dom::isElement(node) || count < 2)
            return JS_NULL;
        int32_t flags = 0;
        if (JS_ToInt32(m_context, &flags, arguments[1]) < 0)
            return JS_EXCEPTION;
        dom::Element* host = dom::asElement(node);
        dom::ElementData* entry = document.ensureData(host);
        if (entry->shadowRoot) {
            if (!(entry->shadowFlags & dom::kShadowDeclarative) || ((entry->shadowFlags ^ flags) & dom::kShadowClosed))
                return JS_NULL;
            entry->shadowFlags &= ~dom::kShadowDeclarative;
            return wrap(entry->shadowRoot);
        }
        lxb_dom_document_fragment_t* fragment = lxb_dom_document_create_document_fragment(raw);
        if (!fragment)
            return JS_ThrowOutOfMemory(m_context);
        fragment->node.user = host;
        entry->shadowRoot = &fragment->node;
        entry->shadowFlags = static_cast<u8>(flags) & (15 | dom::kShadowManual);
        document.noteShadowRoot();
        assignDocument(&fragment->node, ownerDocument(node));
        if (isConnected(node))
            m_host->scriptMutated(node, Mutation::Document);
        return wrap(&fragment->node);
    }
    case kShadowFlags: {
        dom::Element* host = dom::shadowHost(node);
        return JS_NewInt32(m_context, host ? dom::data(host)->shadowFlags : 0);
    }
    case kHasShadowRoots:
        return JS_NewBool(m_context, document.hasShadowRoots());
    case kShadowRoot:
        return wrap(dom::isElement(node) ? dom::shadowRoot(dom::asElement(node)) : nullptr);
    case kShadowHost: {
        dom::Element* host = dom::shadowHost(node);
        return wrap(host ? dom::asNode(host) : nullptr);
    }
    case kAssignedSlot: {
        dom::Element* slot = node ? dom::assignedSlot(node) : nullptr;
        return wrap(slot ? dom::asNode(slot) : nullptr);
    }
    case kManualSlot: {
        auto* slot = node ? document.manualSlot(node) : nullptr;
        return wrap(slot ? dom::asNode(slot) : nullptr);
    }
    case kAssignSlotNodes: {
        if (!dom::isElement(node) || !dom::isHtml(dom::asElement(node)) || dom::tagId(dom::asElement(node)) != LXB_TAG_SLOT)
            return JS_ThrowTypeError(m_context, "Invalid slot");
        Vector<dom::Node*, Pool::Dom> nodes;
        for (int index = 1; index < count; ++index) {
            auto* child = unwrap(arguments[index]);
            if (!child || (!dom::isElement(child) && child->type != LXB_DOM_NODE_TYPE_TEXT))
                return JS_ThrowTypeError(m_context, "An Element or Text node is required");
            nodes.push(child);
        }
        document.assignSlotNodes(dom::asElement(node), move(nodes));
        if (isConnected(node))
            m_host->scriptMutated(node, Mutation::Document);
        return JS_UNDEFINED;
    }
    case kAssignedNodes: {
        JSValue result = JS_NewArray(m_context);
        if (JS_IsException(result) || !dom::isElement(node))
            return result;
        u32 index = 0;
        for (dom::Node* child = dom::firstAssignedNode(dom::asElement(node)); child; child = dom::nextRenderedChild(node, child)) {
            if (JS_SetPropertyUint32(m_context, result, index++, wrap(child)) < 0) {
                JS_FreeValue(m_context, result);
                return JS_EXCEPTION;
            }
        }
        return result;
    }
    case kComposedRoot:
        return wrap(count > 1 && JS_ToBool(m_context, arguments[1]) == 0 ? dom::treeRoot(node) : dom::shadowIncludingRoot(node));
    case kNodeType:
        return node ? JS_NewInt32(m_context, static_cast<i32>(node->type)) : JS_NULL;
    case kNodeName: {
        if (!node)
            return JS_NULL;
        if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            const auto* name = m_attachedAttributeNames.find(node);
            if (name) {
                const auto* data = lxb_dom_attr_data_by_id(node->owner_document->attrs, *name ? *name : node->local_name);
                return string(viewOf(lexbor_hash_entry_str(&data->entry), data->entry.length));
            }
        }
        if (dom::shadowHost(node))
            return JS_NewString(m_context, "#document-fragment");
        size_t length = 0;
        const lxb_char_t* name = node->type == LXB_DOM_NODE_TYPE_ELEMENT && dom::isHtml(dom::asElement(node))
            ? (lxb_dom_interface_document(ownerDocument(node))->type == LXB_DOM_DOCUMENT_DTYPE_HTML
                ? lxb_dom_element_qualified_name_upper(dom::asElement(node), &length)
                : lxb_dom_element_qualified_name(dom::asElement(node), &length))
            : lxb_dom_node_name(node, &length);
        return name ? string(viewOf(name, length)) : JS_NULL;
    }
    case kLocalName:
        return node && dom::isElement(node) ? string(dom::localName(dom::asElement(node))) : JS_NULL;
    case kIsHtml:
        return JS_NewBool(m_context, node && dom::isElement(node) && dom::isHtml(dom::asElement(node)));
    case kParent:
        return node ? wrap(node->parent) : JS_NULL;
    case kContains: {
        if (!node || count < 2)
            return JS_FALSE;
        for (dom::Node* other = unwrap(arguments[1]); other; other = other->parent) {
            if (other == node)
                return JS_TRUE;
        }
        return JS_FALSE;
    }
    case kStyleDeclarations: {
        Vector<char> source;
        if (!text(first, source))
            return JS_EXCEPTION;
        return styleDeclarations(m_context, StringView(source.data(), source.size()));
    }
    case kFirstChild:
        return node ? wrap(node->first_child) : JS_NULL;
    case kLastChild:
        return node ? wrap(node->last_child) : JS_NULL;
    case kNextSibling:
        return node ? wrap(node->next) : JS_NULL;
    case kPreviousSibling:
        return node ? wrap(node->prev) : JS_NULL;
    case kGetText: {
        if (!node)
            return JS_NULL;
        if (node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_COMMENT
            || node->type == LXB_DOM_NODE_TYPE_CDATA_SECTION || node->type == LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION) {
            const lxb_dom_character_data_t* data = reinterpret_cast<const lxb_dom_character_data_t*>(node);
            return string(viewOf(data->data.data, data->data.length));
        }
        if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            const auto* value = lxb_dom_interface_attr(node)->value;
            return string(value ? stringView(*value) : StringView());
        }
        size_t length = 0;
        lxb_char_t* content = lxb_dom_node_text_content(node, &length);
        if (!content)
            return JS_NewString(m_context, "");
        JSValue result = string(viewOf(content, length));
        lxb_dom_document_destroy_text(node->owner_document, content);
        return result;
    }
    case kSetText: {
        if (!node || count < 2)
            return JS_UNDEFINED;
        Vector<char> value;
        if (!text(arguments[1], value))
            return JS_EXCEPTION;
        if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            auto* attribute = lxb_dom_interface_attr(node);
            if (lxb_dom_attr_set_value(attribute, bytesOf(value), value.size()) != LXB_STATUS_OK)
                return JS_ThrowOutOfMemory(m_context);
            if (attribute->owner)
                attributeChanged(attribute->owner, attributeName(attribute, true), node->ns == LXB_NS__UNDEF);
            return JS_UNDEFINED;
        }
        if (node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_COMMENT
            || node->type == LXB_DOM_NODE_TYPE_CDATA_SECTION || node->type == LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION) {
            lxb_dom_node_text_content_set(node, bytesOf(value), value.size());
        } else {
            while (node->first_child)
                lxb_dom_node_remove(node->first_child);
            if (!value.isEmpty()) {
                auto* created = lxb_dom_interface_node(lxb_dom_document_create_text_node(raw, bytesOf(value), value.size()));
                if (!created)
                    return JS_ThrowOutOfMemory(m_context);
                assignDocument(created, ownerDocument(node));
                lxb_dom_node_insert_child(node, created);
            }
        }
        mutated(dom::isElement(node) || dom::shadowHost(node) ? node : node->parent, Mutation::Children);
        return JS_UNDEFINED;
    }
    case kGetAttribute:
    case kAttributeNode:
    case kAttributeSnapshot:
    case kSetAttribute:
    case kRemoveAttribute: {
        bool set = operation == kSetAttribute;
        bool remove = operation == kRemoveAttribute;
        int namespaceIndex = set ? 3 : 2;
        if (!dom::isElement(node) || count < (set ? 3 : 2))
            return set || remove ? JS_UNDEFINED : JS_NULL;
        Vector<char> name, value, namespaceUri;
        bool namespaced = count > namespaceIndex;
        if (!text(arguments[1], name) || (set && !text(arguments[2], value))
            || (namespaced && !JS_IsNull(arguments[namespaceIndex]) && !text(arguments[namespaceIndex], namespaceUri)))
            return JS_EXCEPTION;
        auto* element = dom::asElement(node);
        StringView qualified(name.data(), name.size());
        StringView ns(namespaceUri.data(), namespaceUri.size());
        StringView local = qualified;
        if (set && namespaced) {
            const usize colon = qualified.find(':');
            if (colon != StringView::kNotFound)
                local = qualified.substring(colon + 1);
        }
        auto* attribute = findAttribute(element, local, namespaced, ns);
        if (operation == kAttributeNode)
            return wrap(attribute ? &attribute->node : nullptr);
        if (operation == kAttributeSnapshot) {
            if (!attribute)
                return JS_NULL;
            size_t length = 0;
            bool namespacedAttribute = attribute->node.ns != LXB_NS__UNDEF;
            const auto* namespaceBytes = namespacedAttribute
                ? lxb_ns_by_id(node->owner_document->ns, attribute->node.ns, &length) : nullptr;
            JSValue values[] {
                string(attributeName(attribute, true)),
                namespaceBytes ? string(viewOf(namespaceBytes, length)) : JS_NULL,
                string(attributeValue(*attribute)),
            };
            for (JSValue value : values) {
                if (!JS_IsException(value))
                    continue;
                for (JSValue other : values)
                    JS_FreeValue(m_context, other);
                return JS_EXCEPTION;
            }
            return JS_NewArrayFrom(m_context, 3, values);
        }
        if (!set && !remove)
            return !attribute ? JS_NULL : attribute->value ? string(stringView(*attribute->value)) : JS_NewString(m_context, "");
        if (remove && !attribute)
            return JS_UNDEFINED;
        if (set) {
            if (attribute) {
                if (!namespaced && attribute->node.ns == LXB_NS__UNDEF
                    && !reloadsUnchanged(attributeName(attribute, true))
                    && attributeValue(*attribute) == StringView(value.data(), value.size()))
                    return JS_UNDEFINED;
                if (lxb_dom_attr_set_value(attribute, bytesOf(value), value.size()) != LXB_STATUS_OK)
                    return JS_ThrowOutOfMemory(m_context);
            } else {
                attribute = lxb_dom_attr_interface_create(node->owner_document);
                if (!attribute)
                    return JS_ThrowOutOfMemory(m_context);
                const auto status = namespaced
                    ? lxb_dom_attr_set_name_ns(attribute, bytesOf(namespaceUri), namespaceUri.size(), bytesOf(name), name.size())
                    : lxb_dom_attr_set_name(attribute, bytesOf(name), name.size(), false);
                if (status != LXB_STATUS_OK || lxb_dom_attr_set_value(attribute, bytesOf(value), value.size()) != LXB_STATUS_OK) {
                    lxb_dom_attr_interface_destroy(attribute);
                    return JS_ThrowOutOfMemory(m_context);
                }
                lxb_dom_element_attr_append(element, attribute);
            }
        }
        const StringView changed = attributeName(attribute, true);
        bool noNamespace = attribute->node.ns == LXB_NS__UNDEF;
        if (remove) {
            assignDocument(&attribute->node, ownerDocument(node));
            lxb_dom_element_attr_remove(element, attribute);
            if (auto* name = m_attachedAttributeNames.find(&attribute->node)) {
                attribute->qualified_name = *name;
                m_attachedAttributeNames.remove(&attribute->node);
            }
            if (!m_wrappers.contains(&attribute->node)) {
                m_nodeDocuments.remove(&attribute->node);
                lxb_dom_attr_interface_destroy(attribute);
            }
        }
        attributeChanged(element, changed, noNamespace);
        return JS_UNDEFINED;
    }
    case kAttributes: {
        JSValue result = JS_NewArray(m_context);
        if (JS_IsException(result) || !dom::isElement(node))
            return result;
        u32 index = 0;
        bool namesOnly = count > 1 && JS_ToBool(m_context, arguments[1]) > 0;
        for (auto* attribute = dom::asElement(node)->first_attr; attribute; attribute = attribute->next) {
            JSValue entry = namesOnly ? string(attributeName(attribute, false)) : wrap(&attribute->node);
            if (JS_IsException(entry) || JS_SetPropertyUint32(m_context, result, index++, entry) < 0) {
                JS_FreeValue(m_context, result);
                return JS_EXCEPTION;
            }
        }
        return result;
    }
    case kAttributeLocalName:
    case kAttributeNamespace:
    case kAttributePrefix:
    case kAttributeOwner: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_ATTRIBUTE)
            return JS_ThrowTypeError(m_context, "An Attr is required");
        auto* attribute = lxb_dom_interface_attr(node);
        if (operation == kAttributeOwner)
            return wrap(attribute->owner ? &attribute->owner->node : nullptr);
        if (operation == kAttributeLocalName)
            return string(attributeName(attribute, true));
        if (operation == kAttributePrefix) {
            if (!node->prefix)
                return JS_NULL;
            const auto* prefix = lxb_ns_prefix_data_by_id(node->owner_document->prefix, node->prefix);
            return prefix ? string(viewOf(lexbor_hash_entry_str(&prefix->entry), prefix->entry.length)) : JS_NULL;
        }
        if (node->ns == LXB_NS__UNDEF)
            return JS_NULL;
        size_t length = 0;
        const auto* value = lxb_ns_by_id(node->owner_document->ns, node->ns, &length);
        return value ? string(viewOf(value, length)) : JS_NULL;
    }
    case kCreateAttribute: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_DOCUMENT || count < 2)
            return JS_ThrowTypeError(m_context, "A document and name are required");
        Vector<char> name, ns;
        if (!text(arguments[1], name) || (count > 2 && !JS_IsNull(arguments[2]) && !text(arguments[2], ns)))
            return JS_EXCEPTION;
        auto* attribute = lxb_dom_attr_interface_create(raw);
        if (!attribute)
            return JS_ThrowOutOfMemory(m_context);
        const auto status = count > 2
            ? lxb_dom_attr_set_name_ns(attribute, bytesOf(ns), ns.size(), bytesOf(name), name.size())
            : lxb_dom_attr_set_name(attribute, bytesOf(name), name.size(), false);
        if (status != LXB_STATUS_OK) {
            lxb_dom_attr_interface_destroy(attribute);
            return JS_ThrowOutOfMemory(m_context);
        }
        assignDocument(&attribute->node, node);
        return wrap(&attribute->node);
    }
    case kAttachAttribute: {
        auto* attributeNode = count > 1 ? unwrap(arguments[1]) : nullptr;
        if (!dom::isElement(node) || !attributeNode || attributeNode->type != LXB_DOM_NODE_TYPE_ATTRIBUTE)
            return JS_ThrowTypeError(m_context, "An Element and Attr are required");
        auto* element = dom::asElement(node);
        auto* attribute = lxb_dom_interface_attr(attributeNode);
        if (attribute->owner == element)
            return wrap(attributeNode);
        if (attribute->owner)
            return JS_ThrowDOMException(m_context, "InUseAttributeError", "The attribute is already attached");
        const bool noNamespace = attributeNode->ns == LXB_NS__UNDEF;
        const StringView local = attributeName(attribute, true);
        size_t nsLength = 0;
        const auto* ns = noNamespace ? nullptr : lxb_ns_by_id(attributeNode->owner_document->ns, attributeNode->ns, &nsLength);
        auto* replaced = findAttribute(element, local, true, viewOf(ns, nsLength));
        auto* next = replaced ? replaced->next : nullptr;
        auto* owner = ownerDocument(node);
        JSValue result = wrap(replaced ? &replaced->node : nullptr);
        if (JS_IsException(result))
            return result;
        if (replaced) {
            auto qualifiedName = replaced->qualified_name;
            assignDocument(&replaced->node, owner);
            lxb_dom_element_attr_remove(element, replaced);
            if (auto* name = m_attachedAttributeNames.find(&replaced->node)) {
                replaced->qualified_name = *name;
                m_attachedAttributeNames.remove(&replaced->node);
            }
            if (attribute->qualified_name != qualifiedName) {
                m_attachedAttributeNames.set(attributeNode, attribute->qualified_name);
                attribute->qualified_name = qualifiedName;
            }
        }
        assignDocument(attributeNode, owner);
        lxb_dom_element_attr_append(element, attribute);
        if (next) {
            auto* last = attribute->prev;
            last->next = nullptr;
            element->last_attr = last;
            attribute->prev = next->prev;
            attribute->next = next;
            if (next->prev)
                next->prev->next = attribute;
            else
                element->first_attr = attribute;
            next->prev = attribute;
        }
        attributeChanged(element, local, noNamespace);
        return result;
    }
    case kElementNamespace:
    case kElementPrefix: {
        if (!dom::isElement(node))
            return JS_NULL;
        size_t length = 0;
        const lxb_char_t* value = nullptr;
        if (operation == kElementPrefix)
            value = lxb_dom_element_prefix(dom::asElement(node), &length);
        else if (node->ns != LXB_NS__UNDEF)
            value = lxb_ns_by_id(raw->ns, node->ns, &length);
        return value && length ? string(viewOf(value, length)) : JS_NULL;
    }
    case kCreateElementNS: {
        if (count < 3)
            return JS_ThrowTypeError(m_context, "Invalid namespaced element");
        Vector<char> name;
        Vector<char> nameSpace;
        Vector<char> prefix;
        if (!text(first, name) || (!JS_IsNull(arguments[1]) && !text(arguments[1], nameSpace)) || (!JS_IsNull(arguments[2]) && !text(arguments[2], prefix)))
            return JS_EXCEPTION;
        dom::Element* element = lxb_dom_element_create(raw, bytesOf(name), name.size(),
            nameSpace.isEmpty() ? nullptr : bytesOf(nameSpace), nameSpace.size(),
            prefix.isEmpty() ? nullptr : bytesOf(prefix), prefix.size(), nullptr, 0, false);
        if (!element)
            return JS_ThrowOutOfMemory(m_context);
        document.refreshElement(element);
        assignDocument(dom::asNode(element), ownerDocument(count > 3 ? unwrap(arguments[3]) : nullptr));
        return wrap(dom::asNode(element));
    }
    case kCreateElement: {
        Vector<char> name;
        if (!text(first, name) || name.isEmpty())
            return JS_ThrowTypeError(m_context, "invalid element name");
        auto* owner = ownerDocument(count > 1 ? unwrap(arguments[1]) : nullptr);
        auto* target = lxb_dom_interface_document(owner);
        if (target->type == LXB_DOM_DOCUMENT_DTYPE_HTML) {
            for (char& c : name)
                c = asciiToLower(c);
        }
        lxb_dom_element_t* element = lxb_dom_document_create_element(target, bytesOf(name), name.size(), nullptr);
        if (!element)
            return JS_ThrowTypeError(m_context, "invalid element name");
        document.refreshElement(element);
        assignDocument(dom::asNode(element), ownerDocument(count > 1 ? unwrap(arguments[1]) : nullptr));
        return wrap(lxb_dom_interface_node(element));
    }
    case kCreateText:
    case kCreateComment: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        dom::Node* created = operation == kCreateText ? lxb_dom_interface_node(lxb_dom_document_create_text_node(raw, bytesOf(value), value.size())) : lxb_dom_interface_node(lxb_dom_document_create_comment(raw, bytesOf(value), value.size()));
        assignDocument(created, ownerDocument(count > 1 ? unwrap(arguments[1]) : nullptr));
        return wrap(created);
    }
    case kCreateCDATA:
    case kCreateProcessingInstruction: {
        const bool cdata = operation == kCreateCDATA;
        if (count < (cdata ? 1 : 2))
            return JS_ThrowTypeError(m_context, "Invalid XML character data");
        auto* owner = ownerDocument(count > (cdata ? 1 : 2) ? unwrap(arguments[cdata ? 1 : 2]) : nullptr);
        auto* target = lxb_dom_interface_document(owner);
        if (cdata && target->type == LXB_DOM_DOCUMENT_DTYPE_HTML)
            return JS_ThrowDOMException(m_context, "NotSupportedError", "CDATA is available in XML documents");
        Vector<char> label, value;
        if ((!cdata && !text(first, label)) || !text(cdata ? first : arguments[1], value))
            return JS_EXCEPTION;
        const auto data = StringView(value.data(), value.size());
        const auto name = StringView(label.data(), label.size());
        if ((cdata && data.find("]]>") != StringView::kNotFound) || (!cdata && (data.find("?>") != StringView::kNotFound || !dom::validXmlName(name))))
            return JS_ThrowDOMException(m_context, "InvalidCharacterError", "Invalid XML character data");
        const auto* content = value.isEmpty() ? reinterpret_cast<const lxb_char_t*>("") : bytesOf(value);
        auto* created = cdata
            ? lxb_dom_interface_node(lxb_dom_document_create_cdata_section(target, content, value.size()))
            : lxb_dom_interface_node(lxb_dom_document_create_processing_instruction(target, bytesOf(label), label.size(), content, value.size()));
        if (!created)
            return JS_ThrowOutOfMemory(m_context);
        assignDocument(created, owner);
        return wrap(created);
    }
    case kCreateFragment: {
        auto* created = lxb_dom_interface_node(lxb_dom_document_create_document_fragment(raw));
        assignDocument(created, ownerDocument(node));
        return wrap(created);
    }
    case kInsert: {
        dom::Node* child = count > 1 ? unwrap(arguments[1]) : nullptr;
        dom::Node* reference = count > 2 ? unwrap(arguments[2]) : nullptr;
        if (!node || !child)
            return JS_ThrowTypeError(m_context, "invalid insertion");
        if ((node->type != LXB_DOM_NODE_TYPE_DOCUMENT && node->type != LXB_DOM_NODE_TYPE_ELEMENT && node->type != LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT)
            || child == node || child->type == LXB_DOM_NODE_TYPE_DOCUMENT || dom::shadowHost(child)
            || (child->type == LXB_DOM_NODE_TYPE_DOCUMENT_TYPE && node->type != LXB_DOM_NODE_TYPE_DOCUMENT))
            return JS_ThrowDOMException(m_context, "HierarchyRequestError", "Invalid insertion");
        for (dom::Node* ancestor = node; ancestor; ancestor = dom::shadowIncludingParent(ancestor)) {
            if (ancestor == child)
                return JS_ThrowDOMException(m_context, "HierarchyRequestError", "Insertion would create a cycle");
        }
        if (reference && reference->parent != node)
            return JS_ThrowTypeError(m_context, "NotFoundError");
        if (reference == child)
            return JS_UNDEFINED;
        if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT) {
            bool seenElement = false;
            bool seenDoctype = false;
            auto validChild = [&](dom::Node* candidate) {
                if (candidate->type == LXB_DOM_NODE_TYPE_ELEMENT) {
                    if (seenElement) return false;
                    seenElement = true;
                } else if (candidate->type == LXB_DOM_NODE_TYPE_DOCUMENT_TYPE) {
                    if (seenElement || seenDoctype) return false;
                    seenDoctype = true;
                } else if (candidate->type != LXB_DOM_NODE_TYPE_COMMENT && candidate->type != LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION) {
                    return false;
                }
                return true;
            };
            auto validInsertion = [&]() {
                if (child->type != LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT)
                    return validChild(child);
                for (auto* item = child->first_child; item; item = item->next) {
                    if (!validChild(item)) return false;
                }
                return true;
            };
            for (auto* item = node->first_child; item; item = item->next) {
                if ((item == reference && !validInsertion()) || (item != child && !validChild(item)))
                    return JS_ThrowDOMException(m_context, "HierarchyRequestError", "Invalid document children");
            }
            if (!reference && !validInsertion())
                return JS_ThrowDOMException(m_context, "HierarchyRequestError", "Invalid document children");
        }
        auto* destination = ownerDocument(node);
        if (ownerDocument(child) != destination)
            assignDocument(child, destination);
        if (child->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT) {
            while (dom::Node* moved = child->first_child) {
                lxb_dom_node_remove(moved);
                if (reference)
                    lxb_dom_node_insert_before(reference, moved);
                else
                    lxb_dom_node_insert_child(node, moved);
                mutated(moved, Mutation::Insertion);
            }
            return JS_UNDEFINED;
        }
        bool wasConnected = isConnected(child);
        if (child->parent) {
            if (wasConnected && child->parent != node)
                m_host->scriptWillDetach(child);
            if (wasConnected)
                m_host->scriptWillRemove(child);
            lxb_dom_node_remove(child);
        }
        if (reference)
            lxb_dom_node_insert_before(reference, child);
        else
            lxb_dom_node_insert_child(node, child);
        mutated(child, Mutation::Insertion);
        if (wasConnected && !isConnected(child))
            m_host->scriptMutated(child, Mutation::Removal);
        return JS_UNDEFINED;
    }
    case kRemove:
        if (node && node->parent) {
            bool wasConnected = isConnected(node);
            if (wasConnected) {
                m_host->scriptWillDetach(node);
                m_host->scriptWillRemove(node);
            }
            lxb_dom_node_remove(node);
            if (wasConnected)
                m_host->scriptMutated(node, Mutation::Removal);
        }
        return JS_UNDEFINED;
    case kNodesEqual:
        return JS_NewBool(m_context, nodesEqual(node, count > 1 ? unwrap(arguments[1]) : nullptr));
    case kClone: {
        if (!node)
            return JS_NULL;
        auto* destination = count > 2 ? unwrap(arguments[2]) : ownerDocument(node);
        if (!destination || destination->type != LXB_DOM_NODE_TYPE_DOCUMENT)
            return JS_ThrowTypeError(m_context, "Invalid destination document");
        bool deep = count > 1 && JS_ToBool(m_context, arguments[1]) > 0;
        auto* copy = cloneTree(node, destination, deep);
        return copy ? wrap(copy) : JS_ThrowOutOfMemory(m_context);
    }
    case kInnerHtml:
    case kOuterHtml: {
        if (!node)
            return JS_NULL;
        if (operation == kInnerHtml) {
            if (auto* content = templateContent(node))
                node = content;
        }
        lexbor_str_t output {};
        lxb_status_t status = operation == kInnerHtml ? lxb_html_serialize_deep_str(node, &output) : lxb_html_serialize_tree_str(node, &output);
        JSValue result = status == LXB_STATUS_OK && output.data ? string(viewOf(output.data, output.length)) : JS_NewString(m_context, "");
        if (output.data)
            lexbor_str_destroy(&output, node->owner_document->text, false);
        return result;
    }
    case kParseXmlFragment: {
        if (!node || count < 2)
            return JS_NULL;
        Vector<char> wrapped;
        if (!text(arguments[1], wrapped))
            return JS_EXCEPTION;
        auto* owner = ownerDocument(node);
        auto* target = lxb_dom_interface_document(owner);
        auto* fragment = lxb_dom_document_create_document_fragment(target);
        if (!fragment)
            return JS_ThrowOutOfMemory(m_context);
        const auto result = dom::parseXmlFragment(*target, fragment->node, StringView(wrapped.data(), wrapped.size()));
        if (result != dom::XmlParseResult::Success) {
            lxb_dom_node_destroy_deep(&fragment->node);
            if (result == dom::XmlParseResult::AllocationFailure)
                return JS_ThrowOutOfMemory(m_context);
            return JS_ThrowDOMException(m_context, "SyntaxError", "The XML fragment is malformed");
        }
        assignDocument(&fragment->node, owner, true);
        return wrap(&fragment->node);
    }
    case kSetInnerHtml:
    case kParseFragment: {
        dom::Element* host = dom::shadowHost(node);
        if ((!dom::isElement(node) && !host) || count < 2)
            return JS_UNDEFINED;
        Vector<char> html;
        if (!text(arguments[1], html))
            return JS_EXCEPTION;
        dom::Node* parsed = nullptr;
        auto* owner = ownerDocument(node);
        bool inert = owner != document.root();
        if (!html.isEmpty()) {
            auto* context = host ? host : dom::asElement(node);
            auto* parser = inertParser();
            if (!parser)
                return JS_ThrowOutOfMemory(m_context);
            bool scripting = raw->scripting;
            raw->scripting = !inert && scripting;
            auto status = lxb_html_parse_fragment_chunk_begin(parser, document.raw(), context->node.local_name, context->node.ns);
            raw->scripting = scripting;
            if (status == LXB_STATUS_OK && lxb_html_parse_fragment_chunk_process(parser, bytesOf(html), html.size()) == LXB_STATUS_OK)
                parsed = lxb_html_parse_fragment_chunk_end(parser);
            if (!parsed)
                return JS_ThrowInternalError(m_context, "Unable to parse fragment markup");
        }
        if (operation == kParseFragment) {
            auto* fragment = lxb_dom_document_create_document_fragment(raw);
            if (!fragment) {
                if (parsed)
                    lxb_dom_node_destroy_deep(parsed);
                return JS_ThrowOutOfMemory(m_context);
            }
            assignDocument(&fragment->node, owner);
            while (parsed && parsed->first_child) {
                auto* child = parsed->first_child;
                lxb_dom_node_remove(child);
                assignDocument(child, owner, true);
                lxb_dom_node_insert_child(&fragment->node, child);
            }
            if (parsed)
                lxb_dom_node_destroy(parsed);
            return wrap(&fragment->node);
        }
        if (auto* content = templateContent(node))
            node = content;
        const bool connected = isConnected(node);
        while (node->first_child) {
            if (connected) {
                m_host->scriptWillDetach(node->first_child);
                m_host->scriptWillRemove(node->first_child);
            }
            lxb_dom_node_remove(node->first_child);
        }
        if (parsed) {
            while (parsed->first_child) {
                dom::Node* child = parsed->first_child;
                lxb_dom_node_remove(child);
                assignDocument(child, owner, true);
                lxb_dom_node_insert_child(node, child);
            }
            lxb_dom_node_destroy(parsed);
        }
        for (dom::Node* child = node->first_child; child; child = child->next)
            mutated(child, Mutation::Insertion);
        if (isConnected(node))
            m_host->scriptMutated(node, Mutation::Children);
        return JS_UNDEFINED;
    }
    case kElementsByTagName:
    case kElementsByTagNameNS:
    case kElementsByClassName: {
        u64 start = platform::monotonicMicroseconds();
        JSValue result = readDescendants(node, operation, count, arguments);
        m_collectionMicroseconds += platform::monotonicMicroseconds() - start;
        ++m_collectionReads;
        return result;
    }
    case kQuery:
    case kQueryAll:
    case kMatches: {
        if (!node || count < 2)
            return operation == kQueryAll ? JS_NewArray(m_context) : JS_NULL;
        Vector<char> selector;
        if (!text(arguments[1], selector))
            return JS_EXCEPTION;
        return query(node, StringView(selector.data(), selector.size()), operation == kQueryAll, operation == kMatches);
    }
    case kById: {
        Vector<char> id;
        if (!text(first, id))
            return JS_EXCEPTION;
        if (id.isEmpty())
            return JS_NULL;
        StringView wanted(id.data(), id.size());
        auto* root = count > 1 ? unwrap(arguments[1]) : document.root();
        for (dom::Node* walk = root ? root->first_child : nullptr; walk;) {
            if (dom::isElement(walk) && dom::attribute(dom::asElement(walk), "id") == wanted)
                return wrap(walk);
            if (walk->first_child) {
                walk = walk->first_child;
                continue;
            }
            while (walk && walk != root && !walk->next)
                walk = walk->parent;
            walk = walk && walk != root ? walk->next : nullptr;
        }
        return JS_NULL;
    }
    case kResizeGeometry: {
        double values[9] {};
        if (node && dom::isElement(node))
            m_host->scriptResizeGeometry(dom::asElement(node), values);
        JSValue result = JS_NewArray(m_context);
        for (u32 index = 0; index < 9; ++index)
            JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, values[index]));
        return result;
    }
    case kCaretAtPoint: {
        double x, y;
        if (count < 2)
            return JS_NULL;
        if (JS_ToFloat64(m_context, &x, first) < 0 || JS_ToFloat64(m_context, &y, arguments[1]) < 0)
            return JS_EXCEPTION;
        u32 offset = 0;
        auto* text = m_host->scriptCaretAt(x, y, offset);
        if (!text)
            return JS_NULL;
        JSValue pair[] { wrap(text), JS_NewUint32(m_context, offset) };
        return JS_NewArrayFrom(m_context, 2, pair);
    }
    case kSetPageSelection: {
        auto* end = count >= 4 ? unwrap(arguments[2]) : nullptr;
        u32 firstOffset = 0, lastOffset = 0;
        if (end && (JS_ToUint32(m_context, &firstOffset, arguments[1]) < 0
            || JS_ToUint32(m_context, &lastOffset, arguments[3]) < 0))
            return JS_EXCEPTION;
        m_host->scriptSelection(end ? node : nullptr, firstOffset, end, lastOffset);
        return JS_UNDEFINED;
    }
    case kClientRects:
    case kTextClientRects: {
        JSValue result = JS_NewArray(m_context);
        if (JS_IsException(result) || !node)
            return result;
        Vector<float, Pool::Script> rects;
        if (operation == kClientRects && dom::isElement(node))
            m_host->scriptElementRects(dom::asElement(node), rects);
        if (operation == kTextClientRects && node->type == LXB_DOM_NODE_TYPE_TEXT && count > 2) {
            u32 start, end;
            if (JS_ToUint32(m_context, &start, arguments[1]) < 0 || JS_ToUint32(m_context, &end, arguments[2]) < 0) {
                JS_FreeValue(m_context, result);
                return JS_EXCEPTION;
            }
            m_host->scriptTextRects(node, start, end, rects);
        }
        for (usize index = 0; index < rects.size(); ++index) {
            if (JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, rects[index])) < 0) {
                JS_FreeValue(m_context, result);
                return JS_EXCEPTION;
            }
        }
        return result;
    }
    case kRect: {
        float rect[4] = { 0, 0, 0, 0 };
        if (node && dom::isElement(node))
            m_host->scriptElementRect(dom::asElement(node), rect);
        JSValue result = JS_NewArray(m_context);
        for (u32 index = 0; index < 4; ++index)
            JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, rect[index]));
        return result;
    }
    case kCookie: {
        if (m_host->scriptOpaqueOrigin())
            return JS_ThrowDOMException(m_context, "SecurityError", "The document has an opaque origin");
        net::NetworkContext& network = m_host->scriptNetwork();
        if (!network.cookies)
            return JS_NewString(m_context, "");
        Vector<char, Pool::Network> header;
        network.cookies->buildCookieHeader(m_host->scriptOriginUrl(), scriptCookieContext(), platform::wallClockSeconds(), header);
        return JS_NewStringLen(m_context, header.data(), header.size());
    }
    case kSetCookie: {
        if (m_host->scriptOpaqueOrigin())
            return JS_ThrowDOMException(m_context, "SecurityError", "The document has an opaque origin");
        net::NetworkContext& network = m_host->scriptNetwork();
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        if (network.cookies)
            network.cookies->setFromHeader(m_host->scriptOriginUrl(), StringView(value.data(), value.size()), scriptCookieContext(), platform::wallClockSeconds());
        return JS_UNDEFINED;
    }
    case kCanvasDecode: {
        size_t length = 0;
        const u8* bytes = JS_GetArrayBuffer(m_context, &length, first);
        if (!bytes)
            return JS_EXCEPTION;
        image::ImageInfo info {};
        if (!length || length > image::kMaximumEncodedSize || !image::readImageInfo(bytes, length, info)
            || info.width > 8192 || info.height > 8192 || static_cast<u64>(info.width) * info.height > (2u << 20))
            return JS_NULL;
        image::Bitmap bitmap {};
        if (!image::decodeImage(bytes, length, info, 0, bitmap))
            return JS_NULL;
        paint::unpackCanvasPixels(bitmap.pixels, static_cast<usize>(bitmap.width) * bitmap.height);
        JSValue output = JS_NewArrayBufferCopy(m_context, reinterpret_cast<const u8*>(bitmap.pixels), static_cast<usize>(bitmap.width) * bitmap.height * 4);
        u32 width = bitmap.width, height = bitmap.height;
        image::releaseBitmap(bitmap);
        if (JS_IsException(output))
            return output;
        JSValue result = JS_NewArray(m_context);
        if (JS_IsException(result)) {
            JS_FreeValue(m_context, output);
            return result;
        }
        JS_SetPropertyUint32(m_context, result, 0, JS_NewUint32(m_context, 0));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewUint32(m_context, width));
        JS_SetPropertyUint32(m_context, result, 2, JS_NewUint32(m_context, height));
        JS_SetPropertyUint32(m_context, result, 3, JS_TRUE);
        JS_SetPropertyUint32(m_context, result, 4, output);
        return result;
    }
    case kCanvasSource: {
        if (!dom::isElement(node) || !dom::isHtml(dom::asElement(node)) || dom::tagId(dom::asElement(node)) != LXB_TAG_IMG)
            return JS_NULL;
        image::Image* image = m_host->scriptCanvasSource(dom::asElement(node));
        if (!image || !image->isDecodable())
            return JS_NULL;
        u32 existing = 0;
        if (count > 1 && JS_ToUint32(m_context, &existing, arguments[1]) < 0)
            return JS_EXCEPTION;
        if (existing && image->id() == existing)
            return JS_TRUE;
        const auto& info = image->info();
        u64 count = static_cast<u64>(info.width) * info.height;
        if (count > (2u << 20))
            return JS_NULL;
        JSValue output = JS_NULL;
        if (image->originClean()) {
            image::Bitmap bitmap {};
            if (!image::decodeImage(image->data(), image->size(), info, 0, bitmap))
                return JS_NULL;
            paint::unpackCanvasPixels(bitmap.pixels, static_cast<usize>(count));
            output = JS_NewArrayBufferCopy(m_context, reinterpret_cast<const u8*>(bitmap.pixels), static_cast<usize>(count) * 4);
            image::releaseBitmap(bitmap);
            if (JS_IsException(output))
                return output;
        }
        JSValue result = JS_NewArray(m_context);
        if (JS_IsException(result)) {
            JS_FreeValue(m_context, output);
            return result;
        }
        JS_SetPropertyUint32(m_context, result, 0, JS_NewUint32(m_context, image->id()));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewUint32(m_context, info.width));
        JS_SetPropertyUint32(m_context, result, 2, JS_NewUint32(m_context, info.height));
        JS_SetPropertyUint32(m_context, result, 3, JS_NewBool(m_context, image->originClean()));
        JS_SetPropertyUint32(m_context, result, 4, output);
        return result;
    }
    case kCanvasPaint:
    case kCanvasImage:
    case kCanvasMask:
        return paintCanvas(operation, count, arguments);
    case kCanvasResample:
        return resampleCanvas(count, arguments);
    case kCanvasStroke: {
        if (count < 6)
            return JS_NULL;
        double width = 0, miter = 0;
        i32 cap = 0, join = 0;
        if (JS_ToFloat64(m_context, &width, arguments[1]) < 0 || JS_ToInt32(m_context, &cap, arguments[2]) < 0
            || JS_ToInt32(m_context, &join, arguments[3]) < 0 || JS_ToFloat64(m_context, &miter, arguments[4]) < 0)
            return JS_EXCEPTION;
        CanvasNumbers transform;
        if (!canvasNumbers(m_context, arguments[5], transform))
            return JS_EXCEPTION;
        size_t length = 0;
        const u8* bytes = JS_GetArrayBuffer(m_context, &length, first);
        if (!bytes)
            return JS_EXCEPTION;
        if (transform.size() != 6 || length % sizeof(double) || length > (2u << 20) || !(width > 0) || !(miter > 0)
            || cap < 0 || cap > 2 || join < 0 || join > 2)
            return JS_NULL;
        constexpr double scale = 256;
        constexpr double coordinateLimit = 1e6;
        if (!m_canvasStrokeLibrary && FT_Init_FreeType(&m_canvasStrokeLibrary) != 0)
            return JS_NULL;
        FT_Stroker stroker = nullptr;
        if (FT_Stroker_New(m_canvasStrokeLibrary, &stroker) != 0)
            return JS_NULL;
        constexpr FT_Stroker_LineCap caps[] = { FT_STROKER_LINECAP_BUTT, FT_STROKER_LINECAP_ROUND, FT_STROKER_LINECAP_SQUARE };
        constexpr FT_Stroker_LineJoin joins[] = { FT_STROKER_LINEJOIN_MITER_FIXED, FT_STROKER_LINEJOIN_ROUND, FT_STROKER_LINEJOIN_BEVEL };
        if (miter < 1 && join == 0)
            join = 2;
        FT_Stroker_Set(stroker, static_cast<FT_Fixed>(fmax(1, round(fmin(width, coordinateLimit) * scale / 2))),
            caps[cap], joins[join], static_cast<FT_Fixed>(round(fmin(fmax(1, miter), 32767) * 65536)));
        usize offset = 0;
        auto read = [&]() {
            double value = 0;
            memcpy(&value, bytes + offset, sizeof(value));
            offset += sizeof(value);
            return value;
        };
        bool valid = true;
        while (length - offset >= 2 * sizeof(double)) {
            bool closed = read() != 0;
            double countValue = read();
            if (!(countValue >= 2) || countValue != floor(countValue) || countValue > (length - offset) / (2 * sizeof(double))) {
                valid = false;
                break;
            }
            FT_Vector point {};
            auto readPoint = [&] {
                double x = read(), y = read();
                if (fabs(x) <= coordinateLimit && fabs(y) <= coordinateLimit) {
                    point = { static_cast<FT_Pos>(round(x * scale)), static_cast<FT_Pos>(round(y * scale)) };
                    return true;
                }
                return false;
            };
            if (!readPoint() || FT_Stroker_BeginSubPath(stroker, &point, !closed) != 0) {
                valid = false;
                break;
            }
            for (u32 index = 1; index < static_cast<u32>(countValue); ++index) {
                if (!readPoint() || FT_Stroker_LineTo(stroker, &point) != 0) {
                    valid = false;
                    break;
                }
            }
            if (!valid || FT_Stroker_EndSubPath(stroker) != 0) {
                valid = false;
                break;
            }
        }
        FT_UInt pointCount = 0, contourCount = 0;
        if (!valid || offset != length || FT_Stroker_GetCounts(stroker, &pointCount, &contourCount) != 0
            || pointCount > 32767 || contourCount > 32767 || !pointCount) {
            FT_Stroker_Done(stroker);
            return JS_NULL;
        }
        Vector<FT_Vector, Pool::Script> points;
        Vector<FT_Byte, Pool::Script> tags;
        Vector<FT_UShort, Pool::Script> contours;
        points.resize(pointCount);
        tags.resize(pointCount);
        contours.resize(contourCount);
        FT_Outline outline {};
        outline.points = points.data();
        outline.tags = tags.data();
        outline.contours = contours.data();
        FT_Stroker_Export(stroker, &outline);
        FT_Stroker_Done(stroker);

        CanvasOutline commands(transform.data());
        FT_Outline_Funcs callbacks {};
        callbacks.move_to = [](const FT_Vector* point, void* user) {
            static_cast<CanvasOutline*>(user)->moveTo(*point);
            return 0;
        };
        callbacks.line_to = [](const FT_Vector* point, void* user) {
            static_cast<CanvasOutline*>(user)->lineTo(*point);
            return 0;
        };
        callbacks.conic_to = [](const FT_Vector* control, const FT_Vector* point, void* user) {
            const FT_Vector controls[] = { *control, *point };
            static_cast<CanvasOutline*>(user)->curveTo(controls, 2);
            return 0;
        };
        callbacks.cubic_to = [](const FT_Vector* first, const FT_Vector* second, const FT_Vector* point, void* user) {
            const FT_Vector controls[] = { *first, *second, *point };
            static_cast<CanvasOutline*>(user)->curveTo(controls, 3);
            return 0;
        };
        if (FT_Outline_Decompose(&outline, &callbacks, &commands) != 0)
            return JS_NULL;
        const CanvasNumbers& shape = commands.finish();
        return JS_NewArrayBufferCopy(m_context, reinterpret_cast<const u8*>(shape.data()), shape.size() * sizeof(double));
    }
    case kMediaAvailable:
        return JS_NewBool(m_context, m_host->scriptMediaAvailable());
    case kMedia: {
        if (!node || !dom::isElement(node) || count < 2)
            return JS_NULL;
        u32 command = 0;
        double value = 0, extra = 0;
        Vector<char> source;
        if (JS_ToUint32(m_context, &command, arguments[1]) < 0
            || (command == 1 && (count < 3 || !text(arguments[2], source)))
            || ((command == 4 || command == 5 || command == 8) && (count < 3 || JS_ToFloat64(m_context, &value, arguments[2]) < 0))
            || (command == 5 && (count < 4 || JS_ToFloat64(m_context, &extra, arguments[3]) < 0)))
            return JS_EXCEPTION;
        double state[7] {};
        StringView url = m_host->scriptMedia(dom::asElement(node), command, StringView(source.data(), source.size()), value, extra, state);
        if (url.isEmpty())
            return JS_NULL;
        if (command && command != 7 && command != 9)
            return string(url);
        JSValue result = JS_NewArray(m_context);
        if (JS_IsException(result))
            return result;
        for (u32 index = 0; index < 7; ++index) {
            if (JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, state[index])) < 0) {
                JS_FreeValue(m_context, result);
                return JS_EXCEPTION;
            }
        }
        return result;
    }
    case kFontsLoading:
        return JS_NewBool(m_context, m_host->scriptFontsLoading());
    case kFontCheck: {
        Vector<char> font, value;
        if (count < 2 || !text(first, font) || !text(arguments[1], value))
            return JS_EXCEPTION;
        if (font.size() > (16u << 10) || value.size() > (32u << 10))
            return JS_NewInt32(m_context, -1);
        return JS_NewInt32(m_context, m_host->scriptFontCheck(StringView(font.data(), font.size()), StringView(value.data(), value.size()), count > 2 && JS_ToBool(m_context, arguments[2])));
    }
    case kFontFace: {
        if (count < 2)
            return JS_EXCEPTION;
        u32 command;
        u32 id;
        if (JS_ToUint32(m_context, &command, first) < 0 || JS_ToUint32(m_context, &id, arguments[1]) < 0)
            return JS_EXCEPTION;
        if (command > static_cast<u32>(FontFaceCommand::Release))
            return JS_ThrowRangeError(m_context, "Invalid font face command");
        Vector<char> name;
        Vector<char> value;
        const u8* data = nullptr;
        size_t length = 0;
        if (count > 2 && !JS_IsUndefined(arguments[2]) && !text(arguments[2], name))
            return JS_EXCEPTION;
        if (count > 3 && !JS_IsUndefined(arguments[3])) {
            if (JS_IsArrayBuffer(arguments[3])) {
                data = JS_GetArrayBuffer(m_context, &length, arguments[3]);
                if (!data)
                    return JS_EXCEPTION;
            } else if (!text(arguments[3], value)) {
                return JS_EXCEPTION;
            }
        }
        if (name.size() > (64u << 10) || value.size() > (64u << 10))
            return JS_NewInt32(m_context, -1);
        return JS_NewInt32(m_context, m_host->scriptFontFace(static_cast<FontFaceCommand>(command), id, StringView(name.data(), name.size()),
            StringView(value.data(), value.size()), data, length));
    }
    case kCanvasText: {
        if (count < 5 || !node || !dom::isElement(node))
            return JS_NULL;
        Vector<char> font;
        Vector<char> value;
        Vector<char> direction;
        if (!text(arguments[1], font) || !text(arguments[2], value) || !text(arguments[3], direction))
            return JS_EXCEPTION;
        double strokeWidth = 0;
        if (count > 5 && JS_ToFloat64(m_context, &strokeWidth, arguments[5]) < 0)
            return JS_EXCEPTION;
        CanvasText output;
        if (!m_host->scriptCanvasText(dom::asElement(node), StringView(font.data(), font.size()), StringView(value.data(), value.size()),
                StringView(direction.data(), direction.size()), JS_ToBool(m_context, arguments[4]) > 0, static_cast<float>(strokeWidth), count == 5, output))
            return JS_NULL;
        if (count == 5)
            return string(StringView(output.font.data(), output.font.size()));
        JSValue result = JS_NewArray(m_context);
        if (JS_IsException(result))
            return result;
        const double numbers[] = { output.width, output.left, output.right, output.top, output.bottom, output.ascent, output.descent,
            output.rtl ? 1.0 : 0.0, static_cast<double>(output.maskLeft), static_cast<double>(output.maskTop),
            static_cast<double>(output.maskWidth), static_cast<double>(output.maskHeight) };
        for (u32 index = 0; index < sizeof(numbers) / sizeof(numbers[0]); ++index) {
            if (JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, numbers[index])) < 0) {
                JS_FreeValue(m_context, result);
                return JS_EXCEPTION;
            }
        }
        if (!output.mask.isEmpty() && JS_SetPropertyUint32(m_context, result, 12, JS_NewArrayBufferCopy(m_context, output.mask.data(), output.mask.size())) < 0) {
            JS_FreeValue(m_context, result);
            return JS_EXCEPTION;
        }
        return result;
    }
    case kColorInput: {
        Vector<char> input;
        if (!text(first, input))
            return JS_EXCEPTION;
        u32 color = 0x000000ff;
        css::parseColorToSrgb(StringView(input.data(), input.size()), color);
        return JS_NewUint32(m_context, color);
    }
    case kCanvasColor: {
        Vector<char> input;
        if (!text(first, input))
            return JS_EXCEPTION;
        StringView source(input.data(), input.size());
        Arena scratch(Pool::Script, 1024);
        css::TokenList tokens;
        css::tokenize(source, scratch, tokens);
        u32 end = static_cast<u32>(tokens.size());
        if (end && tokens[end - 1].type == css::TokenType::EndOfFile)
            --end;
        css::ValueStream stream(tokens, source, { 0, end }, scratch);
        css::Value color;
        stream.skipWhitespace();
        if (!css::consumeColor(stream, color))
            return JS_NULL;
        stream.skipWhitespace();
        if (!stream.atEnd())
            return JS_NULL;
        u32 current = 0x000000ff;
        if (count > 1 && JS_ToUint32(m_context, &current, arguments[1]) < 0)
            return JS_EXCEPTION;
        return JS_NewUint32(m_context, css::resolveColor(color, { current, false }, scratch));
    }
    case kCanvasPresent:
    case kEncodeCanvas: {
        bool present = operation == kCanvasPresent;
        int index = present ? 1 : 0;
        if (count < index + 3 || (present && (!dom::isElement(node) || !dom::isHtml(dom::asElement(node)) || dom::tagId(dom::asElement(node)) != LXB_TAG_CANVAS)))
            return JS_ThrowTypeError(m_context, "Invalid canvas bitmap");
        u32 width = 0;
        u32 height = 0;
        if (JS_ToUint32(m_context, &width, arguments[index]) < 0 || JS_ToUint32(m_context, &height, arguments[index + 1]) < 0)
            return JS_EXCEPTION;
        u64 pixels = static_cast<u64>(width) * height;
        if (pixels > (2u << 20) || width > 8192 || height > 8192)
            return JS_ThrowRangeError(m_context, "Canvas bitmap exceeds the limit");
        if (!pixels)
            return present ? JS_NewBool(m_context, m_host->scriptPresentCanvas(dom::asElement(node), 0, 0, nullptr)) : JS_NULL;
        size_t length = 0;
        const u8* bytes = JS_GetArrayBuffer(m_context, &length, arguments[index + 2]);
        if (!bytes)
            return JS_EXCEPTION;
        if (length != pixels * 4)
            return JS_ThrowTypeError(m_context, "Invalid canvas buffer length");
        if (present)
            return JS_NewBool(m_context, m_host->scriptPresentCanvas(dom::asElement(node), width, height, bytes));
        if (count > 4 && JS_ToBool(m_context, arguments[3]) > 0) {
            i32 quality;
            if (JS_ToInt32(m_context, &quality, arguments[4]) < 0)
                return JS_EXCEPTION;
            Vector<u8, Pool::Image> jpeg;
            return image::encodeCanvasJpeg(bytes, width, height, quality, jpeg)
                ? JS_NewArrayBufferCopy(m_context, jpeg.data(), jpeg.size()) : JS_NULL;
        }
        spng_ctx* encoder = spng_ctx_new(SPNG_CTX_ENCODER);
        if (!encoder)
            return JS_ThrowOutOfMemory(m_context);
        spng_ihdr info {};
        info.width = width;
        info.height = height;
        info.bit_depth = 8;
        info.color_type = SPNG_COLOR_TYPE_TRUECOLOR_ALPHA;
        int error = spng_set_option(encoder, SPNG_ENCODE_TO_BUFFER, 1);
        if (!error)
            error = spng_set_ihdr(encoder, &info);
        if (!error) {
            spng_phys density { 3780, 3780, 1 };
            error = spng_set_phys(encoder, &density);
        }
        if (!error)
            error = spng_encode_image(encoder, bytes, length, SPNG_FMT_PNG, SPNG_ENCODE_FINALIZE);
        size_t pngLength = 0;
        void* png = error ? nullptr : spng_get_png_buffer(encoder, &pngLength, &error);
        JSValue result = png ? JS_NewArrayBufferCopy(m_context, static_cast<const u8*>(png), pngLength) : JS_NULL;
        free(png);
        spng_ctx_free(encoder);
        return result;
    }
    case kFrameId:
        return JS_NewUint32(m_context, node && dom::isElement(node) ? m_host->scriptFrameId(dom::asElement(node)) : 0);
    case kInstallWindowIndices: {
        if (!JS_IsFunction(m_context, first))
            return JS_ThrowTypeError(m_context, "Invalid indexed Window lookup");
        auto* indices = static_cast<WindowProperties*>(js_malloc(m_context, sizeof(WindowProperties)));
        if (!indices)
            return JS_EXCEPTION;
        if (JS_SetGlobalObjectClass(m_context, m_runtime.classId(ScriptClass::WindowIndices)) < 0) {
            js_free(m_context, indices);
            return JS_ThrowTypeError(m_context, "Unable to install indexed Window properties");
        }
        indices->lookup = JS_DupValue(m_context, first);
        JSValue global = JS_GetGlobalObject(m_context);
        JS_SetOpaque(global, indices);
        JS_FreeValue(m_context, global);
        return JS_UNDEFINED;
    }
    case kCreateWindowProperties: {
        if (count != 3 || !JS_IsFunction(m_context, arguments[1]))
            return JS_ThrowTypeError(m_context, "Invalid named properties object");
        const auto id = m_runtime.classId(ScriptClass::WindowProperties);
        JSValue object = JS_NewObjectProtoClass(m_context, first, id);
        if (JS_IsException(object))
            return object;
        auto* properties = static_cast<WindowProperties*>(js_malloc(m_context, sizeof(WindowProperties)));
        if (!properties) {
            JS_FreeValue(m_context, object);
            return JS_EXCEPTION;
        }
        properties->lookup = JS_DupValue(m_context, arguments[1]);
        JS_SetOpaque(object, properties);
        const auto tag = JS_ValueToAtom(m_context, arguments[2]);
        const auto status = tag == JS_ATOM_NULL ? -1 : JS_DefinePropertyValue(m_context, object, tag,
            JS_NewString(m_context, "WindowProperties"), JS_PROP_NO_EXOTIC);
        JS_FreeAtom(m_context, tag);
        if (status < 0) {
            JS_FreeValue(m_context, object);
            return JS_EXCEPTION;
        }
        return object;
    }
    case kWindowNamedElements:
    case kWindowNamedFrame: {
        Vector<char> buffer;
        if (!text(first, buffer))
            return JS_EXCEPTION;
        const StringView name(buffer.data(), buffer.size());
        if (name.isEmpty())
            return JS_UNDEFINED;
        if (operation == kWindowNamedFrame) {
            const auto frame = m_host->scriptNamedChild(name, m_frameId);
            return frame ? windowView(frame) : JS_UNDEFINED;
        }
        JSValue list = JS_UNDEFINED;
        u32 index = 0;
        auto* root = document.root();
        for (auto* current = root; current; current = dom::nextInTree(root, current)) {
            if (!dom::isElement(current))
                continue;
            auto* element = dom::asElement(current);
            if (dom::attribute(element, "id") != name
                && (!contributesWindowName(element) || dom::attribute(element, "name") != name))
                continue;
            if (JS_IsUndefined(list)) {
                list = JS_NewArray(m_context);
                if (JS_IsException(list))
                    return list;
            }
            if (JS_SetPropertyUint32(m_context, list, index++, wrap(current)) < 0) {
                JS_FreeValue(m_context, list);
                return JS_EXCEPTION;
            }
        }
        return list;
    }
    case kWindowName: {
        Vector<char> buffer;
        if (count && !text(first, buffer)) return JS_EXCEPTION;
        StringView name(buffer.data(), buffer.size());
        name = m_host->scriptWindowName(count ? &name : nullptr);
        return JS_NewStringLen(m_context, name.data(), name.length());
    }
    case kWindowClosed: {
        u32 id;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        return JS_NewBool(m_context, m_host->scriptWindowClosed(id));
    }
    case kWindowProxy: {
        u32 id;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        return windowProxy(id);
    }
    case kWindowOpener:
    case kWindowAction: {
        u32 id, action = 0;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        if (operation == kWindowAction) {
            if (count > 1 && JS_ToUint32(m_context, &action, arguments[1]) < 0)
                return JS_EXCEPTION;
            m_host->scriptWindowAction(id, action);
            return JS_UNDEFINED;
        }
        const auto opener = m_host->scriptOpener(id, count > 1 && JS_ToBool(m_context, arguments[1]) > 0);
        return opener == ~0u ? JS_NULL : JS_NewUint32(m_context, opener);
    }
    case kProxyPostMessage: {
        JSValue values[] { first, count > 1 ? arguments[1] : JS_UNDEFINED,
            count > 2 ? arguments[2] : JS_UNDEFINED, count > 3 ? arguments[3] : JS_UNDEFINED };
        return postWindowMessage(m_context, JS_UNDEFINED, 4, values);
    }
    case kOpenWindow: {
        if (m_runtime.isTerminating())
            return JS_NULL;
        Vector<char> address, target, policy;
        if (count < 2 || !text(first, address) || !text(arguments[1], target) || (count > 3 && !text(arguments[3], policy)))
            return JS_EXCEPTION;
        auto* entry = entryDocument();
        if (!entry || !sharesOrigin(*entry))
            return JS_NULL;
        net::Url url;
        if (!address.isEmpty() && !net::Url::parse(StringView(address.data(), address.size()), &entry->m_host->scriptBaseUrl(), url))
            return JS_ThrowDOMException(m_context, "SyntaxError", "Invalid window URL");
        u32 id;
        const bool activated = (count > 2 && JS_ToBool(m_context, arguments[2]) > 0) || entry->m_host->scriptHasUserActivation();
        if (!m_host->scriptOpenWindow(StringView(target.data(), target.size()), address.isEmpty() ? nullptr : &url, id,
            activated, StringView(policy.data(), policy.size()), entry->m_host, count > 4 && JS_ToBool(m_context, arguments[4]) > 0))
            return JS_NULL;
        if (id == m_frameId)
            return JS_DupValue(m_context, m_window);
        bool attached = false;
        ScriptDocument* frame = m_host->scriptFrameWindow(id, attached);
        if (frame && sharesOrigin(*frame))
            return JS_DupValue(m_context, frame->m_window);
        return windowView(id);
    }
    case kDocumentReferrer:
        return string(m_host->scriptReferrer());
    case kStorageEstimate: {
        if (m_host->scriptOpaqueOrigin())
            return JS_NULL;
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(m_host->scriptOriginUrl(), origin);
        StringView key(origin.data(), origin.size());
        const u64 usage = indexedDBUsage(m_runtime.profile(), key) + cacheStorageUsage(m_runtime.profile(), key);
        JSValue result = JS_NewArray(m_context);
        JS_SetPropertyUint32(m_context, result, 0, JS_NewFloat64(m_context, static_cast<double>(usage)));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewFloat64(m_context, static_cast<double>(indexedDBQuota() + cacheStorageQuota())));
        return result;
    }
    case kNavigationServerTiming:
        return string(m_host->scriptServerTiming());
    case kDocumentLastModified:
        return JS_NewFloat64(m_context, m_host->scriptLastModified());
    case kNotifyUserActivation:
        m_host->scriptNotifyUserActivation();
        return JS_UNDEFINED;
    case kProxyNamedChild: {
        u32 parent;
        Vector<char> name;
        if (count < 2 || JS_ToUint32(m_context, &parent, first) < 0 || !text(arguments[1], name))
            return JS_EXCEPTION;
        auto* entry = entryDocument();
        if (!entry || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup())
            return JS_UNDEFINED;
        const auto id = m_host->scriptNamedChild(StringView(name.data(), name.size()), parent);
        return id ? windowView(id) : JS_UNDEFINED;
    }
    case kFrameWindow:
    case kFrameDocument:
    case kFrameRelations:
    case kFrameNavigate: {
        u32 id = operation == kFrameRelations && !count ? m_frameId : 0;
        if (count && JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        if (operation == kFrameRelations) {
            u32 parent = 0;
            Vector<u32, Pool::Script> children;
            if (!m_host->scriptFrameRelations(id, parent, children))
                return JS_NULL;
            JSValue array = JS_NewArray(m_context);
            JS_SetPropertyUint32(m_context, array, 0, JS_NewUint32(m_context, parent));
            for (u32 index = 0; index < children.size(); ++index)
                JS_SetPropertyUint32(m_context, array, index + 1, JS_NewUint32(m_context, children[index]));
            return array;
        }
        if (operation == kFrameNavigate) {
            if (count < 3)
                return JS_FALSE;
            Vector<char> urlText;
            if (!text(arguments[1], urlText))
                return JS_EXCEPTION;
            auto* entry = entryDocument();
            if (!entry || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup())
                return JS_FALSE;
            net::Url url;
            if (!net::Url::parse(StringView(urlText.data(), urlText.size()), &entry->m_host->scriptBaseUrl(), url))
                return JS_ThrowDOMException(m_context, "SyntaxError", "Invalid navigation URL");
            return JS_NewBool(m_context, entry->m_host->scriptNavigateFrame(id, url, JS_ToBool(m_context, arguments[2]) > 0));
        }
        bool attached = false;
        ScriptDocument* frame = m_host->scriptFrameWindow(id, attached);
        if (!attached)
            return JS_UNDEFINED;
        auto* entry = entryDocument();
        if (!entry || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup() || !frame
            || !sharesOrigin(*frame) || !entry->sharesOrigin(*frame))
            return JS_NULL;
        if (operation == kFrameDocument)
            return frame->wrap(frame->m_host->scriptDocument().root());
        return JS_GetGlobalObject(frame->m_context);
    }
    case kCurrentFrameId:
        return JS_NewUint32(m_context, m_frameId);
    case kAllowsAuthorCode:
        return JS_NewBool(m_context, m_host->scriptAllowsAuthorCode());
    case kTouchBlocking: {
        const bool blocking = count > 1 && JS_ToBool(m_context, arguments[1]) > 0;
        if (count && JS_IsNull(arguments[0]))
            m_windowBlocksTouch = blocking;
        else if (Wrapper* wrapper = count ? m_wrappers.find(unwrap(arguments[0])) : nullptr)
            wrapper->blocksTouch = blocking;
        else
            return JS_UNDEFINED;
        m_host->scriptTouchBlockingChanged();
        return JS_UNDEFINED;
    }
    case kAllowsForms:
        return JS_NewBool(m_context, m_host->scriptAllowsForms());
    case kOpaqueOrigin:
        return JS_NewBool(m_context, m_host->scriptOpaqueOrigin());
    case kRegisterFrame:
        if (count >= 5) {
            JS_FreeValue(m_context, m_frameProxy);
            JS_FreeValue(m_context, m_frameBinding);
            JS_FreeValue(m_context, m_prepareWindowMessage);
            JS_FreeValue(m_context, m_receiveWindowMessage);
            JS_FreeValue(m_context, m_windowMessageException);
            m_frameProxy = JS_DupValue(m_context, arguments[0]);
            m_frameBinding = JS_DupValue(m_context, arguments[1]);
            m_prepareWindowMessage = JS_DupValue(m_context, arguments[2]);
            m_receiveWindowMessage = JS_DupValue(m_context, arguments[3]);
            m_windowMessageException = JS_DupValue(m_context, arguments[4]);
        }
        return JS_UNDEFINED;
    case kClonePortData: {
        size_t length = 0;
        u8* bytes = JS_WriteObject(m_context, &length, first, JS_WRITE_OBJ_REFERENCE);
        if (!bytes)
            return JS_EXCEPTION;
        JSValue result = JS_ReadObject(m_context, bytes, length, JS_READ_OBJ_REFERENCE);
        js_free(m_context, bytes);
        return result;
    }
    case kFramePostMessage: {
        JSValue callback = JS_NewCFunction(m_context, &postWindowMessage, "postWindowMessage", 4);
        if (JS_IsException(callback))
            return callback;
        JSValueConst data[] = { callback, first };
        JSValue result = JS_NewCFunctionData2(m_context, &callWindowMessage, "postMessage", 1, 0, 2, data);
        JS_FreeValue(m_context, callback);
        return result;
    }
    case kCreateBlobUrl: {
        if (count < 2)
            return JS_ThrowTypeError(m_context, "Invalid Blob URL data");
        Vector<char> type;
        if (!text(first, type))
            return JS_EXCEPTION;
        size_t length = 0;
        const u8* body = JS_GetArrayBuffer(m_context, &length, arguments[1]);
        if (!body)
            return JS_EXCEPTION;
        auto entry = m_host->scriptNetwork().blobUrls.create(this, m_host->scriptOriginUrl(), StringView(type.data(), type.size()), body, length);
        if (!entry)
            return JS_ThrowDOMException(m_context, "QuotaExceededError", "Object URL storage is unavailable");
        return string(entry->key());
    }
    case kCaptureBlobUrl: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        net::Url url;
        if (!net::Url::parse(StringView(value.data(), value.size()), nullptr, url) || url.scheme() != "blob")
            return JS_UNDEFINED;
        auto entry = m_host->scriptNetwork().blobUrls.find(url);
        if (!entry || !net::isSameOrigin(m_host->scriptOriginUrl(), entry->origin()))
            return JS_UNDEFINED;
        JSValue object = JS_NewObjectClass(m_context, m_runtime.classId(ScriptClass::BlobUrl));
        if (!JS_IsException(object))
            JS_SetOpaque(object, entry.leak());
        return object;
    }
    case kRevokeBlobUrl: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        net::Url url;
        if (net::Url::parse(StringView(value.data(), value.size()), nullptr, url) && url.scheme() == "blob")
            m_host->scriptNetwork().blobUrls.revoke(url, m_host->scriptOriginUrl());
        return JS_UNDEFINED;
    }
    case kWorkerStart: {
        if (count < 5 || !JS_IsFunction(m_context, arguments[1]))
            return JS_ThrowTypeError(m_context, "Invalid worker callback");
        Vector<char> value;
        Vector<char> name;
        if (!text(first, value) || !text(arguments[2], name))
            return JS_EXCEPTION;
        net::Url url;
        if (!net::Url::parse(StringView(value.data(), value.size()), &m_host->scriptBaseUrl(), url))
            return JS_NewInt64(m_context, -1);
        if (url.scheme() == "blob") {
            auto entry = m_host->scriptNetwork().blobUrls.find(url);
            if (entry && !net::isSameOrigin(m_host->scriptOriginUrl(), entry->origin()))
                return JS_NewInt64(m_context, -2);
        } else if ((url.scheme() != "http" && url.scheme() != "https") || !url.username().isEmpty() || !url.password().isEmpty()
            || !net::isSameOrigin(m_host->scriptOriginUrl(), url)) {
            return JS_NewInt64(m_context, -2);
        }
        size_t navigatorSize = 0;
        u8* navigatorBytes = JS_WriteObject(m_context, &navigatorSize, arguments[4], 0);
        if (!navigatorBytes)
            return JS_EXCEPTION;
        Vector<u8, Pool::Script> navigator;
        navigator.append(navigatorBytes, navigatorSize);
        js_free(m_context, navigatorBytes);
        if (!m_nextWorker || !m_runtime.reserveWorker())
            return JS_NewInt64(m_context, -3);
        void* storage = memory::tryAllocate(Pool::Script, sizeof(WorkerLoad));
        if (!storage) {
            m_runtime.releaseWorker();
            return JS_ThrowOutOfMemory(m_context);
        }
        u32 id = m_nextWorker++;
        WorkerLoad* worker = constructAt<WorkerLoad>(storage, *this, id, JS_DupValue(m_context, arguments[1]), move(url), move(name), move(navigator), JS_ToBool(m_context, arguments[3]) == 1);
        m_workers.push(worker);
        worker->start();
        return JS_NewUint32(m_context, id);
    }
    case kWorkerSend:
    case kWorkerTerminate: {
        u32 id = 0;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        for (WorkerLoad* worker : m_workers) {
            if (worker->id() != id)
                continue;
            if (operation == kWorkerTerminate) {
                worker->terminate();
                return JS_UNDEFINED;
            }
            if (count < 2)
                return JS_ThrowTypeError(m_context, "Missing worker message");
            size_t size = 0;
            u8* bytes = JS_WriteObject(m_context, &size, arguments[1], JS_WRITE_OBJ_REFERENCE);
            if (!bytes) {
                JS_FreeValue(m_context, JS_GetException(m_context));
                return JS_NewInt32(m_context, 1);
            }
            const auto kind = count > 2 && JS_ToBool(m_context, arguments[2]) == 1 ? WorkerThread::MessageKind::Fetch : WorkerThread::MessageKind::Data;
            bool posted = size <= WorkerThread::maximumMessage && worker->post(bytes, size, kind);
            js_free(m_context, bytes);
            return JS_NewInt32(m_context, posted ? 0 : 2);
        }
        return JS_NewInt32(m_context, 0);
    }
    case kStorageRegister:
        if (JS_IsUndefined(m_storageReceiver) && JS_IsFunction(m_context, first)) {
            m_storageReceiver = JS_DupValue(m_context, first);
            m_runtime.m_storageDocuments.push(this);
        }
        return JS_UNDEFINED;
    case kStorageNotify: {
        if (count < 4 || m_host->scriptOpaqueOrigin())
            return JS_UNDEFINED;
        JSValue args[] = { first, arguments[1], arguments[2], arguments[3], string(m_host->scriptUrl().href()) };
        for (ScriptDocument* target : m_runtime.m_storageDocuments) {
            if (target == this || !sharesOrigin(*target))
                continue;
            JSValue result = JS_Call(target->m_context, target->m_storageReceiver, JS_UNDEFINED, 5, args);
            if (JS_IsException(result))
                JS_FreeValue(target->m_context, JS_GetException(target->m_context));
            JS_FreeValue(target->m_context, result);
        }
        JS_FreeValue(m_context, args[4]);
        return JS_UNDEFINED;
    }
    case kStorage: {
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(m_host->scriptOriginUrl(), origin);
        StringView key(origin.data(), origin.size());
        if (m_host->scriptOpaqueOrigin() || key == "null")
            return JS_ThrowDOMException(m_context, "SecurityError", "The document has an opaque origin");
        u32 command = 0;
        if (count < 2)
            return JS_ThrowTypeError(m_context, "Expected a storage command");
        if (JS_ToUint32(m_context, &command, arguments[1]) < 0)
            return JS_EXCEPTION;
        const auto storageCommand = static_cast<WebStorageCommand>(command);
        const bool session = JS_ToBool(m_context, first) > 0;
        const bool load = session || (storageCommand != WebStorageCommand::Revision && storageCommand != WebStorageCommand::Events);
        WebStorageArea* area = storageArea(session, key, load);
        if (!area)
            return load ? JS_EXCEPTION : storageCommand == WebStorageCommand::Revision ? JS_NewUint32(m_context, 0) : JS_UNDEFINED;
        return callWebStorage(m_context, *area, storageCommand, count - 2, arguments + 2, this, m_host->scriptUrl().href());
    }
    case kIndexedDBConnection: {
        if (count < 2 || m_host->scriptOpaqueOrigin())
            return JS_ThrowDOMException(m_context, "SecurityError", "IndexedDB is unavailable");
        i32 command = 0;
        if (JS_ToInt32(m_context, &command, first) < 0)
            return JS_EXCEPTION;
        if (command == 3) {
            i32 descriptor = -1;
            if (JS_ToInt32(m_context, &descriptor, arguments[1]) < 0)
                return JS_EXCEPTION;
            for (usize index = 0; index < m_idbConnections.size(); ++index) {
                if (m_idbConnections[index] == descriptor) {
                    unlockIndexedDB(descriptor);
                    m_idbConnections.removeUnordered(index);
                    break;
                }
            }
            return JS_UNDEFINED;
        }
        Vector<char> name;
        if (!text(arguments[1], name))
            return JS_EXCEPTION;
        StringView database(name.data(), name.size());
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(m_host->scriptOriginUrl(), origin);
        StringView key(origin.data(), origin.size());
        if (command == 4) {
            Vector<char> intent;
            if (count < 3 || !text(arguments[2], intent))
                return JS_EXCEPTION;
            return JS_NewBool(m_context, setIDBUpgrade(m_runtime.profile(), key, database, StringView(intent.data(), intent.size())));
        }
        if (command == 5) {
            Vector<u8> intent;
            readIDBUpgrade(m_runtime.profile(), key, database, intent);
            return intent.isEmpty() ? JS_NULL : string(StringView(reinterpret_cast<const char*>(intent.data()), intent.size()));
        }
        if (command < 0 || command > 2 || m_idbConnections.size() >= 256)
            return JS_NewInt32(m_context, -2);
        int result = tryLockIDBConnection(m_runtime.profile(), key, database, command == 0, command == 1);
        if (result >= 0)
            m_idbConnections.push(result);
        return JS_NewInt32(m_context, result);
    }
    case kIndexedDBUnlock:
        unlockIndexedDB(m_idbLock);
        m_idbLock = -1;
        return JS_UNDEFINED;
    case kIndexedDBLock:
    case kIndexedDBRead:
    case kIndexedDBWrite: {
        if (m_host->scriptOpaqueOrigin())
            return JS_ThrowDOMException(m_context, "SecurityError", "The document has an opaque origin");
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(m_host->scriptOriginUrl(), origin);
        StringView key(origin.data(), origin.size());
        if (operation == kIndexedDBLock) {
            if (m_idbLock >= 0)
                return JS_NewInt32(m_context, -2);
            int result = tryLockIndexedDB(m_runtime.profile(), key, JS_ToBool(m_context, first));
            if (result >= 0)
                m_idbLock = result;
            return JS_NewInt32(m_context, result >= 0 ? 0 : result);
        }
        u32 revision = 0;
        if (operation == kIndexedDBRead) {
            if (count && JS_ToUint32(m_context, &revision, first) < 0)
                return JS_EXCEPTION;
            return readIndexedDB(m_context, m_runtime.profile(), key, revision);
        }
        if (m_idbLock < 0)
            return JS_NewInt32(m_context, 1);
        if (count < 2 || JS_ToUint32(m_context, &revision, first) < 0)
            return JS_EXCEPTION;
        return writeIndexedDB(m_context, m_runtime.profile(), key, revision, arguments[1]);
    }
    case kOrigin: {
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(m_host->scriptOriginUrl(), origin);
        return string(StringView(origin.data(), origin.size()));
    }
    case kHref: {
        const auto* entry = entryDocument();
        if (!entry || !entry->sharesOrigin(*this))
            return JS_ThrowDOMException(m_context, "SecurityError", "Access to this Location is restricted by its origin");
        return string(m_host->scriptUrl().href());
    }
    case kBaseHref:
        return string(m_host->scriptBaseUrl().href());
    case kResolve: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        net::Url url;
        const net::Url* base = count > 1 && JS_IsNull(arguments[1]) ? nullptr : &m_host->scriptBaseUrl();
        if (!net::Url::parse(StringView(value.data(), value.size()), base, url))
            return JS_NULL;
        return string(url.href());
    }
    case kNavigate: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        net::Url url;
        if (net::Url::parse(StringView(value.data(), value.size()), &m_host->scriptBaseUrl(), url))
            m_host->scriptNavigate(url, count > 1 && JS_ToBool(m_context, arguments[1]) > 0);
        return JS_UNDEFINED;
    }
    case kReload: {
        const auto* entry = entryDocument();
        if (!entry || !entry->sharesOrigin(*this) || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup()
            || !entry->m_host->scriptCanNavigateFrame(m_frameId))
            return JS_ThrowDOMException(m_context, "SecurityError", "The document cannot reload this context");
        m_host->scriptReload();
        return JS_UNDEFINED;
    }
    case kHistory: {
        if (!count)
            return JS_NewUint32(m_context, static_cast<u32>(m_host->scriptHistoryLength()));
        i32 delta = 0;
        JS_ToInt32(m_context, &delta, first);
        m_host->scriptHistory(delta);
        return JS_UNDEFINED;
    }
    case kSetTimer: {
        u32 delay = 0;
        if (count > 1)
            JS_ToUint32(m_context, &delay, arguments[1]);
        return setTimer(first, delay, count > 2 && JS_ToBool(m_context, arguments[2]) > 0);
    }
    case kClearTimer: {
        u32 id = 0;
        JS_ToUint32(m_context, &id, first);
        clearTimer(id);
        return JS_UNDEFINED;
    }
    case kNow:
        return JS_NewFloat64(m_context, count && JS_ToBool(m_context, first) > 0
            ? m_host->scriptAnimationClock() + (static_cast<double>(m_host->scriptNavigationTiming().start) - m_timeOrigin) / 1000.0
            : (static_cast<double>(platform::monotonicMicroseconds()) - m_timeOrigin) / 1000.0);
    case kRequest:
        return startRequest(count, arguments);
    case kRequestPause: {
        u32 id = 0;
        JS_ToUint32(m_context, &id, first);
        for (Request* request : m_requests) {
            if (request->id == id && request->streaming && !request->finished) {
                u32 peak = 0;
                if (count > 2)
                    JS_ToUint32(m_context, &peak, arguments[2]);
                if (peak > request->peakQueued)
                    request->peakQueued = peak;
                bool paused = count > 1 && JS_ToBool(m_context, arguments[1]) > 0;
                if (paused && !request->paused)
                    ++request->pauses;
                request->paused = paused;
                request->loader.setReadPaused(paused);
                break;
            }
        }
        return JS_UNDEFINED;
    }
    case kAbort: {
        u32 id = 0;
        JS_ToUint32(m_context, &id, first);
        for (Request* request : m_requests) {
            if (request->id == id && !request->finished) {
                request->finished = true;
                request->loader.cancel();
                if (!request->reapTimer.isValid())
                    request->reapTimer = m_host->scriptNetwork().loop.scheduleIO(&Request::reap, request);
                break;
            }
        }
        return JS_UNDEFINED;
    }
    case kViewport: {
        ViewportMetrics metrics {};
        m_host->scriptViewport(metrics);
        JSValue result = JS_NewArray(m_context);
        float values[5] = { metrics.width, metrics.height, metrics.pixelRatio, metrics.screenWidth, metrics.screenHeight };
        for (u32 index = 0; index < 5; ++index)
            JS_SetPropertyUint32(m_context, result, index, JS_NewFloat64(m_context, values[index]));
        return result;
    }
    case kLog: {
        static const char* const kLevels[] = { "log", "warn", "error" };
        i32 level = 0;
        JS_ToInt32(m_context, &level, first);
        Vector<char> message;
        if (count > 1) {
            if (JS_IsArray(arguments[1])) {
                u32 length = 0;
                JSValue size = JS_GetPropertyStr(m_context, arguments[1], "length");
                JS_ToUint32(m_context, &length, size);
                JS_FreeValue(m_context, size);
                for (u32 index = 0; index < length; ++index) {
                    if (index)
                        message.append(" ", 1);
                    JSValue part = JS_GetPropertyUint32(m_context, arguments[1], index);
                    describe(part, message);
                    JS_FreeValue(m_context, part);
                }
            } else {
                describe(arguments[1], message);
            }
            fprintf(stderr, "[console.%s] %.*s\n", kLevels[level < 0 || level > 2 ? 0 : level], static_cast<int>(message.size()), message.data());
            if (level >= 2)
                platform::trace::error(m_host->scriptTraceNavigation(), StringView(message.data(), message.size()));
        }
        return JS_UNDEFINED;
    }
    case kInstallIntl: {
        u32 index;
        if (JS_ToUint32(m_context, &index, first) < 0)
            return JS_EXCEPTION;
        if (index >= sizeof(kBuiltins) / sizeof(kBuiltins[0]) - 1)
            return JS_ThrowRangeError(m_context, "Invalid Intl bundle");
        if (count < 2 || !JS_IsFunction(m_context, arguments[1]))
            return JS_ThrowTypeError(m_context, "Intl registry is required");
        const BuiltinScript& bundle = kBuiltins[index + 1];
        platform::trace::Scope timing("js.intl.load", m_host->scriptTraceNavigation(), StringView::fromCString(bundle.name));
        const u64 evaluateStart = platform::monotonicMicroseconds();
        JSValue install = bundle.evaluate(m_context);
        if (JS_IsException(install))
            return install;
        const u64 installStart = platform::monotonicMicroseconds();
        if (!JS_IsFunction(m_context, install)) {
            JS_FreeValue(m_context, install);
            return JS_ThrowTypeError(m_context, "Invalid Intl bundle");
        }
        JSValue result = JS_Call(m_context, install, JS_UNDEFINED, 1, &arguments[1]);
        JS_FreeValue(m_context, install);
        platform::trace::event("js.intl.phases", m_host->scriptTraceNavigation(), "bundle=%s evaluate_ms=%.1f install_ms=%.1f",
            bundle.name, (installStart - evaluateStart) / 1000.0, (platform::monotonicMicroseconds() - installStart) / 1000.0);
        return result;
    }
    case kIntlRegistryKey: {
        const char* description = JS_ToCString(m_context, first);
        if (!description)
            return JS_EXCEPTION;
        JSValue key = JS_NewPrivateSymbol(m_context, description);
        JS_FreeCString(m_context, description);
        return key;
    }
    case kCollatorLocales: {
        if (!platform::collationAvailable())
            return JS_NULL;
        JSValue result = JS_NewArray(m_context);
        const usize total = platform::collationLocaleCount();
        u32 stored = 0;
        for (usize index = 0; index < total; ++index) {
            if (const char* locale = platform::collationLocale(index))
                JS_SetPropertyUint32(m_context, result, stored++, JS_NewString(m_context, locale));
        }
        return result;
    }
    case kCollator: {
        if (count < 6)
            return JS_ThrowTypeError(m_context, "Invalid collator options");
        Vector<char> key;
        if (!text(first, key))
            return JS_EXCEPTION;
        u32 settings[5];
        for (u32 index = 0; index < 5; ++index) {
            if (JS_ToUint32(m_context, &settings[index], arguments[index + 1]) < 0)
                return JS_EXCEPTION;
        }
        if (settings[0] > 2 || settings[4] > 2)
            return JS_ThrowRangeError(m_context, "Invalid collator options");
        const usize localeLength = key.size();
        key.push('\0');
        for (u32 setting : settings)
            key.push(static_cast<char>('0' + setting));
        auto& cache = m_runtime.m_collators;
        for (usize index = 0; index < cache.size(); ++index) {
            if (cache[index].key.size() == key.size() && !memcmp(cache[index].key.data(), key.data(), key.size()))
                return JS_NewUint32(m_context, static_cast<u32>(index));
        }
        platform::CollationOptions options;
        options.locale = key.data();
        options.strength = static_cast<platform::CollationStrength>(settings[0]);
        options.caseLevel = settings[1] != 0;
        options.ignorePunctuation = settings[2] != 0;
        options.numeric = settings[3] != 0;
        options.caseFirst = static_cast<platform::CollationCaseFirst>(settings[4]);
        if (strlen(key.data()) != localeLength)
            return JS_ThrowRangeError(m_context, "Invalid collator locale");
        platform::Collator* collator = platform::openCollator(options);
        if (!collator)
            return JS_NULL;
        cache.push(ScriptRuntime::CachedCollator { move(key), collator });
        return JS_NewUint32(m_context, static_cast<u32>(cache.size() - 1));
    }
    case kCollatorCompare: {
        u32 index;
        if (count < 3 || JS_ToUint32(m_context, &index, first) < 0)
            return JS_EXCEPTION;
        if (index >= m_runtime.m_collators.size())
            return JS_ThrowRangeError(m_context, "Invalid collator");
        size_t firstLength = 0;
        size_t secondLength = 0;
        const uint16_t* firstText = JS_ToCStringLenUTF16(m_context, &firstLength, arguments[1]);
        if (!firstText)
            return JS_EXCEPTION;
        const uint16_t* secondText = JS_ToCStringLenUTF16(m_context, &secondLength, arguments[2]);
        if (!secondText) {
            JS_FreeCStringUTF16(m_context, firstText);
            return JS_EXCEPTION;
        }
        const int order = platform::compareCollated(m_runtime.m_collators[index].collator, firstText, firstLength, secondText, secondLength);
        JS_FreeCStringUTF16(m_context, firstText);
        JS_FreeCStringUTF16(m_context, secondText);
        return JS_NewInt32(m_context, order < 0 ? -1 : order > 0 ? 1 : 0);
    }
    case kIntlData: {
        u32 command = 0;
        if (JS_ToUint32(m_context, &command, first) < 0)
            return JS_EXCEPTION;
        if (command == 0 || command == 1) {
            const bool numbers = command == 0;
            if (numbers ? !platform::numberFormattingAvailable() : !platform::dateFormattingAvailable())
                return JS_NULL;
            JSValue result = JS_NewArray(m_context);
            if (JS_IsException(result))
                return result;
            const usize total = numbers ? platform::numberLocaleCount() : platform::dateLocaleCount();
            u32 stored = 0;
            for (usize index = 0; index < total; ++index) {
                const char* locale = numbers ? platform::numberLocale(index) : platform::dateLocale(index);
                if (locale && JS_SetPropertyUint32(m_context, result, stored++, JS_NewString(m_context, locale)) < 0) {
                    JS_FreeValue(m_context, result);
                    return JS_EXCEPTION;
                }
            }
            return result;
        }
        if (command == 7)
            return JS_NewUint32(m_context, platform::intlVersion());
        if (count < 2)
            return JS_ThrowTypeError(m_context, "Missing Intl data argument");
        if (command == 3) {
            Vector<u16> currency;
            if (!utf16Text(m_context, arguments[1], currency))
                return JS_EXCEPTION;
            currency.push(0);
            return JS_NewInt32(m_context, currency.size() == 4 ? platform::currencyDigits(currency.data()) : -1);
        }
        if (command == 6) {
            Vector<u16> name;
            Vector<u16> identifier;
            if (!utf16Text(m_context, arguments[1], name))
                return JS_EXCEPTION;
            return platform::timeZoneIdentifier(name.data(), name.size(), identifier) ? utf16String(m_context, identifier) : JS_NULL;
        }
        Vector<char> locale;
        if (!text(arguments[1], locale))
            return JS_EXCEPTION;
        locale.push('\0');
        if (command == 2) {
            char name[16];
            return platform::defaultNumberingSystem(locale.data(), name) ? JS_NewString(m_context, name) : JS_NULL;
        }
        if (command == 8) {
            char name[32];
            return platform::defaultCalendar(locale.data(), name) ? JS_NewString(m_context, name) : JS_NULL;
        }
        Vector<u16> pattern;
        if (command == 4) {
            Vector<u16> skeleton;
            if (count < 3)
                return JS_ThrowTypeError(m_context, "Missing date skeleton");
            if (!utf16Text(m_context, arguments[2], skeleton))
                return JS_EXCEPTION;
            return platform::bestDatePattern(locale.data(), skeleton.data(), skeleton.size(), pattern) ? utf16String(m_context, pattern) : JS_NULL;
        }
        if (command == 5) {
            i32 dateStyle = -1;
            i32 timeStyle = -1;
            if (count < 4 || JS_ToInt32(m_context, &dateStyle, arguments[2]) < 0 || JS_ToInt32(m_context, &timeStyle, arguments[3]) < 0)
                return JS_EXCEPTION;
            if (dateStyle < -1 || dateStyle > 3 || timeStyle < -1 || timeStyle > 3)
                return JS_ThrowRangeError(m_context, "Invalid date style");
            return platform::styleDatePattern(locale.data(), dateStyle, timeStyle, pattern) ? utf16String(m_context, pattern) : JS_NULL;
        }
        return JS_ThrowRangeError(m_context, "Invalid Intl data request");
    }
    case kNumberFormat: {
        if (count < 10)
            return JS_ThrowTypeError(m_context, "Invalid number format options");
        Vector<char> key;
        if (!text(first, key))
            return JS_EXCEPTION;
        const usize localeLength = key.size();
        Vector<u16> currency;
        if (!JS_IsUndefined(arguments[2]) && !utf16Text(m_context, arguments[2], currency))
            return JS_EXCEPTION;
        const int settingArguments[] = { 1, 3, 4, 5, 6, 7, 8, 9 };
        const u32 limits[] = { 5, 21, 100, 100, 21, 21, 3, 8 };
        u32 settings[8];
        for (usize index = 0; index < 8; ++index) {
            if (JS_ToUint32(m_context, &settings[index], arguments[settingArguments[index]]) < 0)
                return JS_EXCEPTION;
            if (settings[index] > limits[index])
                return JS_ThrowRangeError(m_context, "Invalid number format options");
        }
        if (!currency.isEmpty() && currency.size() != 3)
            return JS_ThrowRangeError(m_context, "Invalid currency code");
        key.push('\0');
        if (strlen(key.data()) != localeLength)
            return JS_ThrowRangeError(m_context, "Invalid number format locale");
        for (u16 character : currency) {
            if (character < 'A' || character > 'Z')
                return JS_ThrowRangeError(m_context, "Invalid currency code");
            key.push(static_cast<char>(character));
        }
        key.push('\0');
        for (u32 setting : settings)
            key.push(static_cast<char>(setting));
        auto& cache = m_runtime.m_numberFormatters;
        for (usize index = 0; index < cache.size(); ++index) {
            if (cache[index].key.size() == key.size() && !memcmp(cache[index].key.data(), key.data(), key.size()))
                return JS_NewUint32(m_context, static_cast<u32>(index));
        }
        currency.push(0);
        platform::NumberFormatOptions options;
        options.locale = key.data();
        options.currency = currency.size() == 4 ? currency.data() : nullptr;
        options.style = static_cast<platform::NumberFormatStyle>(settings[0]);
        options.minimumIntegerDigits = static_cast<u8>(settings[1]);
        options.minimumFractionDigits = static_cast<u8>(settings[2]);
        options.maximumFractionDigits = static_cast<u8>(settings[3]);
        options.minimumSignificantDigits = static_cast<u8>(settings[4]);
        options.maximumSignificantDigits = static_cast<u8>(settings[5]);
        options.grouping = static_cast<platform::NumberGrouping>(settings[6]);
        options.rounding = static_cast<platform::NumberRounding>(settings[7]);
        platform::NumberFormatter* formatter = platform::openNumberFormatter(options);
        if (!formatter)
            return JS_NULL;
        cache.push(ScriptRuntime::CachedNumberFormatter { move(key), formatter });
        return JS_NewUint32(m_context, static_cast<u32>(cache.size() - 1));
    }
    case kFormatNumber: {
        u32 index;
        if (count < 2)
            return JS_ThrowTypeError(m_context, "Missing number");
        if (JS_ToUint32(m_context, &index, first) < 0)
            return JS_EXCEPTION;
        if (index >= m_runtime.m_numberFormatters.size())
            return JS_ThrowRangeError(m_context, "Invalid number formatter");
        const platform::NumberFormatter* formatter = m_runtime.m_numberFormatters[index].formatter;
        const bool parts = count > 2 && JS_ToBool(m_context, arguments[2]) > 0;
        Vector<u16> output;
        Vector<platform::FormatField> fields;
        bool formatted;
        if (JS_IsString(arguments[1])) {
            Vector<char> digits;
            if (!text(arguments[1], digits))
                return JS_EXCEPTION;
            formatted = platform::formatDecimal(formatter, digits.data(), digits.size(), output, parts ? &fields : nullptr);
        } else {
            double value = 0;
            if (JS_ToFloat64(m_context, &value, arguments[1]) < 0)
                return JS_EXCEPTION;
            formatted = platform::formatNumber(formatter, value, output, parts ? &fields : nullptr);
        }
        if (!formatted)
            return JS_ThrowRangeError(m_context, "Unable to format the number");
        return formattedText(m_context, output, parts ? &fields : nullptr);
    }
    case kDateFormat: {
        if (count < 3)
            return JS_ThrowTypeError(m_context, "Invalid date format options");
        Vector<char> key;
        Vector<u16> pattern;
        Vector<u16> zone;
        if (!text(first, key) || !utf16Text(m_context, arguments[1], pattern) || !utf16Text(m_context, arguments[2], zone))
            return JS_EXCEPTION;
        const usize localeLength = key.size();
        key.push('\0');
        if (strlen(key.data()) != localeLength)
            return JS_ThrowRangeError(m_context, "Invalid date format locale");
        const Vector<u16>* parts[] = { &pattern, &zone };
        for (const Vector<u16>* part : parts) {
            const u32 length = static_cast<u32>(part->size());
            key.append(reinterpret_cast<const char*>(&length), sizeof(length));
            key.append(reinterpret_cast<const char*>(part->data()), part->size() * sizeof(u16));
        }
        auto& cache = m_runtime.m_dateFormatters;
        for (usize index = 0; index < cache.size(); ++index) {
            if (cache[index].key.size() == key.size() && !memcmp(cache[index].key.data(), key.data(), key.size()))
                return JS_NewUint32(m_context, static_cast<u32>(index));
        }
        platform::DateFormatter* formatter = platform::openDateFormatter(key.data(), pattern.data(), pattern.size(), zone.data(), zone.size());
        if (!formatter)
            return JS_NULL;
        cache.push(ScriptRuntime::CachedDateFormatter { move(key), formatter });
        return JS_NewUint32(m_context, static_cast<u32>(cache.size() - 1));
    }
    case kFormatDate: {
        u32 index;
        double time = 0;
        if (count < 2)
            return JS_ThrowTypeError(m_context, "Missing date");
        if (JS_ToUint32(m_context, &index, first) < 0 || JS_ToFloat64(m_context, &time, arguments[1]) < 0)
            return JS_EXCEPTION;
        if (index >= m_runtime.m_dateFormatters.size())
            return JS_ThrowRangeError(m_context, "Invalid date formatter");
        Vector<i32> requested;
        const bool parts = count > 2 && !JS_IsUndefined(arguments[2]);
        if (parts) {
            int64_t length = 0;
            if (JS_GetLength(m_context, arguments[2], &length) < 0)
                return JS_EXCEPTION;
            for (int64_t position = 0; position < length && position < 64; ++position) {
                JSValue value = JS_GetPropertyUint32(m_context, arguments[2], static_cast<u32>(position));
                i32 field = 0;
                const int converted = JS_ToInt32(m_context, &field, value);
                JS_FreeValue(m_context, value);
                if (converted < 0)
                    return JS_EXCEPTION;
                requested.push(field);
            }
        }
        Vector<u16> output;
        Vector<platform::FormatField> fields;
        if (!platform::formatDate(m_runtime.m_dateFormatters[index].formatter, time, output, requested.data(), requested.size(), parts ? &fields : nullptr))
            return JS_ThrowRangeError(m_context, "Unable to format the date");
        return formattedText(m_context, output, parts ? &fields : nullptr);
    }
    case kRegisterRejection:
        JS_FreeValue(m_context, m_rejectionHandler);
        m_rejectionHandler = JS_DupValue(m_context, first);
        return JS_UNDEFINED;
    case kRegisterPerformance:
        JS_FreeValue(m_context, m_performanceRecord);
        m_performanceRecord = JS_DupValue(m_context, first);
        return JS_UNDEFINED;
    case kRegisterFontFaces:
        JS_FreeValue(m_context, m_fontFacesChanged);
        m_fontFacesChanged = JS_DupValue(m_context, first);
        return JS_UNDEFINED;
    case kRegister:
        if (count >= 4) {
            JS_FreeValue(m_context, m_dispatcher);
            JS_FreeValue(m_context, m_prototypeFor);
            JS_FreeValue(m_context, m_setCurrentScript);
            JS_FreeValue(m_context, m_geometryChanged);
            m_dispatcher = JS_DupValue(m_context, arguments[0]);
            m_prototypeFor = JS_DupValue(m_context, arguments[1]);
            m_setCurrentScript = JS_DupValue(m_context, arguments[2]);
            m_geometryChanged = JS_DupValue(m_context, arguments[3]);
            if (count > 4) {
                JS_FreeValue(m_context, m_controlAction);
                m_controlAction = JS_DupValue(m_context, arguments[4]);
            }
            if (count > 8) {
                JS_FreeValue(m_context, m_documentBinding);
                m_documentBinding = JS_DupValue(m_context, arguments[8]);
            }
            if (count > 7) {
                JS_FreeValue(m_context, m_moduleControl);
                JS_FreeValue(m_context, m_moduleResolve);
                JS_FreeValue(m_context, m_moduleImport);
                m_moduleControl = JS_DupValue(m_context, arguments[5]);
                m_moduleResolve = JS_DupValue(m_context, arguments[6]);
                m_moduleImport = JS_DupValue(m_context, arguments[7]);
            }
        }
        return JS_UNDEFINED;
    case kMatchMedia: {
        Vector<char> media;
        if (!text(first, media))
            return JS_EXCEPTION;
        return JS_NewBool(m_context, m_host->scriptMatchMedia(StringView(media.data(), media.size())));
    }
    case kUserAgent:
        return string(m_host->scriptUserAgent());
    case kTimeZone: {
        char zone[128];
        return platform::systemTimeZone(zone, sizeof(zone)) ? JS_NewString(m_context, zone) : JS_NULL;
    }
    case kUrlParts: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        net::Url base;
        const net::Url* baseUrl = nullptr;
        if (count > 1 && !JS_IsUndefined(arguments[1]) && !JS_IsNull(arguments[1])) {
            Vector<char> baseText;
            if (!text(arguments[1], baseText) || !net::Url::parse(StringView(baseText.data(), baseText.size()), nullptr, base))
                return JS_NULL;
            baseUrl = &base;
        }
        net::Url url;
        if (!net::Url::parse(StringView(value.data(), value.size()), baseUrl, url))
            return JS_NULL;
        StringView parts[9] = { url.href(), url.scheme(), url.username(), url.password(), url.hostname(), url.pathname(), url.search(), url.hash(), url.host() };
        JSValue result = JS_NewArray(m_context);
        for (u32 index = 0; index < 9; ++index)
            JS_SetPropertyUint32(m_context, result, index, string(parts[index]));
        JS_SetPropertyUint32(m_context, result, 9, url.hasPort() ? JS_NewInt32(m_context, url.port()) : JS_NewString(m_context, ""));
        if (url.scheme() == "blob") {
            net::Url inner;
            Vector<char, Pool::Network> origin;
            net::Url::parse(url.pathname(), nullptr, inner);
            net::serializeOrigin(inner, origin);
            JS_SetPropertyUint32(m_context, result, 10, string(StringView(origin.data(), origin.size())));
        }
        return result;
    }
    case kPushState: {
        Vector<char> value;
        if (!text(first, value))
            return JS_EXCEPTION;
        net::Url url;
        if (!net::Url::parse(StringView(value.data(), value.size()), &m_host->scriptBaseUrl(), url))
            return JS_ThrowDOMException(m_context, "SecurityError", "The history URL is invalid");
        if (!m_host->scriptPushState(url, count > 1 && JS_ToBool(m_context, arguments[1]) > 0))
            return JS_ThrowDOMException(m_context, "SecurityError", "The URL cannot be used in a document with a different origin");
        return JS_TRUE;
    }
    case kSupports: {
        Vector<char> condition;
        if (!text(first, condition))
            return JS_EXCEPTION;
        css::StyleSheetParseOptions options { document.atoms() };
        return JS_NewBool(m_context, css::evaluateSupportsCondition(StringView(condition.data(), condition.size()), options));
    }
    case kSelectionLine: {
        u32 offset;
        if (count < 4 || JS_ToUint32(m_context, &offset, arguments[1]) < 0)
            return JS_EXCEPTION;
        u32 movement;
        if (JS_ToUint32(m_context, &movement, arguments[3]) < 0)
            return JS_EXCEPTION;
        auto* target = m_host->scriptSelectionLine(node, offset, JS_ToBool(m_context, arguments[2]) > 0, movement);
        if (!target)
            return JS_NULL;
        JSValue result = JS_NewArray(m_context);
        JS_SetPropertyUint32(m_context, result, 0, wrap(target));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewUint32(m_context, offset));
        return result;
    }
    case kSelectionBoundary: {
        if (count < 4 || !node || node->type != LXB_DOM_NODE_TYPE_TEXT)
            return JS_UNDEFINED;
        u32 offset;
        if (JS_ToUint32(m_context, &offset, arguments[1]) < 0)
            return JS_EXCEPTION;
        const auto* textNode = lxb_dom_interface_character_data(node);
        Vector<u16, Pool::Script> characters;
        Utf16Sink<Pool::Script> sink(characters);
        Utf8Decoder decoder;
        const auto& data = textNode->data;
        if (data.length)
            decoder.decode(data.data, data.length, sink);
        decoder.finish(sink);
        const bool forward = JS_ToBool(m_context, arguments[2]) > 0;
        const bool word = JS_ToBool(m_context, arguments[3]) > 0;
        const auto boundary = word ? forward ? &text::nextWordBoundary : &text::previousWordBoundary
                                   : forward ? &text::nextGraphemeBoundary : &text::previousGraphemeBoundary;
        return JS_NewUint32(m_context, boundary(characters.data(), characters.size(), offset));
    }
    case kRenderingTick:
        m_host->scriptRenderingTick();
        return JS_UNDEFINED;
    case kAnimationPseudo: {
        Vector<char> textValue;
        if (!text(first, textValue))
            return JS_EXCEPTION;
        auto value = StringView(textValue.data(), textValue.size());
        const bool legacy = !value.startsWith("::") && (value.equalsIgnoringAsciiCase(":before")
            || value.equalsIgnoringAsciiCase(":after") || value.equalsIgnoringAsciiCase(":first-line") || value.equalsIgnoringAsciiCase(":first-letter"));
        if (!legacy && !value.startsWith("::"))
            return JS_NULL;
        value = value.substring(legacy ? 1 : 2);
        const auto type = css::pseudoElementForName(value);
        if (type == css::PseudoElement::None)
            return JS_NULL;
        const auto name = css::pseudoElementName(type);
        Vector<char> result;
        result.append("::", 2);
        result.append(name.data(), name.length());
        return string(StringView(result.data(), result.size()));
    }
    case kCommitAnimation: {
        u32 id;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        Arena arena(Pool::Script, 512);
        Vector<style::AnimationStyleValue, Pool::Script> properties;
        const auto result = m_host->scriptCommitAnimation(id, properties, arena);
        if (result == 1)
            return JS_ThrowDOMException(m_context, "NoModificationAllowedError", "The animation target cannot have an inline style");
        if (result == 2)
            return JS_ThrowDOMException(m_context, "InvalidStateError", "The animation target is not rendered");
        JSValue output = JS_NewArray(m_context);
        for (u32 index = 0; index < properties.size(); ++index) {
            JSValue pair = JS_NewArray(m_context);
            JS_SetPropertyUint32(m_context, pair, 0, string(properties[index].name));
            JS_SetPropertyUint32(m_context, pair, 1, string(properties[index].value));
            JS_SetPropertyUint32(m_context, output, index, pair);
        }
        return output;
    }
    case kCreateAnimation:
        return JS_NewUint32(m_context, m_host->scriptCreateAnimation());
    case kAnimationKeyframes: {
        u32 id;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        Arena arena(Pool::Script, 512);
        Vector<style::AnimationFrameInput, Pool::Script> frames;
        m_host->scriptAnimationKeyframes(id, frames, arena);
        JSValue result = JS_NewArray(m_context);
        for (u32 index = 0; index < frames.size(); ++index) {
            JSValue frame = JS_NewArray(m_context);
            JS_SetPropertyUint32(m_context, frame, 0, JS_NewFloat64(m_context, frames[index].offset));
            JS_SetPropertyUint32(m_context, frame, 1, string(frames[index].declarations));
            JS_SetPropertyUint32(m_context, result, index, frame);
        }
        return result;
    }
    case kConfigureAnimation: {
        if (count < 12)
            return JS_FALSE;
        u32 id;
        if (JS_ToUint32(m_context, &id, first) < 0)
            return JS_EXCEPTION;
        auto* target = unwrap(arguments[1]);
        double values[5];
        for (u32 index = 0; index < 5; ++index) {
            if (JS_ToFloat64(m_context, &values[index], arguments[index + 2]) < 0)
                return JS_EXCEPTION;
        }
        Vector<char> direction, fill, easing, composition, pseudo;
        if (!text(arguments[7], direction) || !text(arguments[8], fill) || !text(arguments[9], easing)
            || !text(arguments[10], composition) || !text(arguments[11], pseudo))
            return JS_EXCEPTION;
        auto view = [](const Vector<char>& value) { return StringView(value.data(), value.size()); };
        style::AnimationTiming timing {
            values[0], values[1], values[3], css::lookupKeyword(view(direction)), css::lookupKeyword(view(fill)),
            false, values[2], values[4]
        };
        Arena arena(Pool::Script, 512);
        Vector<style::AnimationFrameInput, Pool::Script> frames;
        const bool replace = count > 12 && !JS_IsNull(arguments[12]);
        if (replace) {
            JSValue array = arguments[12];
            JSValue length = JS_GetPropertyStr(m_context, array, "length");
            u32 number;
            const int valid = JS_ToUint32(m_context, &number, length);
            JS_FreeValue(m_context, length);
            if (valid < 0)
                return JS_EXCEPTION;
            for (u32 index = 0; index < number; ++index) {
                JSValue frame = JS_GetPropertyUint32(m_context, array, index);
                JSValue start = JS_GetPropertyUint32(m_context, frame, 0);
                JSValue declarations = JS_GetPropertyUint32(m_context, frame, 1);
                JSValue composite = JS_GetPropertyUint32(m_context, frame, 2);
                Vector<char> composition;
                const bool validComposition = text(composite, composition);
                JS_FreeValue(m_context, composite);
                double offset;
                Vector<char> data;
                const bool read = JS_ToFloat64(m_context, &offset, start) == 0 && text(declarations, data);
                JS_FreeValue(m_context, declarations);
                JS_FreeValue(m_context, start);
                JS_FreeValue(m_context, frame);
                if (!read || !validComposition)
                    return JS_EXCEPTION;
                frames.push({ offset, StringView(arena.copyString(data.data(), data.size()), data.size()),
                    css::lookupKeyword(StringView(composition.data(), composition.size())) });
            }
        }
        return JS_NewBool(m_context, m_host->scriptConfigureAnimation(id, dom::isElement(target) ? dom::asElement(target) : nullptr,
            timing, view(easing), view(composition), view(pseudo), frames.data(), static_cast<u32>(frames.size()), replace, count > 13 && JS_ToBool(m_context, arguments[13]) > 0));
    }
    case kAnimations: {
        Vector<u32, Pool::Script> ids;
        m_host->scriptAnimations(node, count > 1 && JS_ToBool(m_context, arguments[1]) > 0, ids);
        JSValue result = JS_NewArray(m_context);
        for (u32 index = 0; index < ids.size(); ++index)
            JS_SetPropertyUint32(m_context, result, index, JS_NewUint32(m_context, ids[index]));
        return result;
    }
    case kAnimation: {
        u32 id = 0, code = 0;
        if (JS_ToUint32(m_context, &id, first) < 0 || (count > 1 && JS_ToUint32(m_context, &code, arguments[1]) < 0))
            return JS_EXCEPTION;
        if (code > static_cast<u32>(style::AnimationAction::Persist))
            return JS_FALSE;
        const auto action = static_cast<style::AnimationAction>(code);
        if (action != style::AnimationAction::Read) {
            double number = __builtin_nan("");
            if (count > 2 && !JS_IsNull(arguments[2]) && JS_ToFloat64(m_context, &number, arguments[2]) < 0)
                return JS_EXCEPTION;
            auto* target = count > 3 ? unwrap(arguments[3]) : nullptr;
            if (action == style::AnimationAction::StartTime && !isnan(number))
                number += (static_cast<double>(m_timeOrigin) - m_host->scriptNavigationTiming().start) / 1000.0;
            return JS_NewBool(m_context, m_host->scriptAnimationAction(id, action, number, dom::isElement(target) ? dom::asElement(target) : nullptr));
        }
        const auto time = [&](double n) { return __builtin_isnan(n) ? JS_NULL : JS_NewFloat64(m_context, n); };
        style::AnimationInfo info;
        if (!m_host->scriptAnimationInfo(id, info))
            return JS_NULL;
        const double start = info.start - m_timeOrigin / 1000.0;
        StringView pseudo;
        switch (info.pseudo) {
        case css::PseudoElement::Before: pseudo = "::before"; break;
        case css::PseudoElement::After: pseudo = "::after"; break;
        case css::PseudoElement::Marker: pseudo = "::marker"; break;
        case css::PseudoElement::Backdrop: pseudo = "::backdrop"; break;
        default: break;
        }
        JSValue result = JS_NewArray(m_context);
        JSValue values[] {
            string(info.name), info.target ? wrap(dom::asNode(info.target)) : JS_NULL, time(info.time), time(start),
            time(info.rate), JS_NewUint32(m_context, static_cast<u32>(info.state)), JS_NewBool(m_context, info.hasTimeline),
            JS_NewBool(m_context, info.hasEffect), time(info.timing.duration), time(info.timing.delay), time(info.timing.endDelay),
            time(info.timing.iterations), time(info.timing.iterationStart), string(css::keywordName(info.timing.direction)),
            string(css::keywordName(info.timing.fill)), string(pseudo), JS_NewBool(m_context, info.transition), time(info.progress), time(info.iteration), JS_NewUint32(m_context, info.replaceState),
            JS_NewUint32(m_context, info.pendingEvents), JS_NewBool(m_context, info.reportedFinished)
        };
        for (u32 index = 0; index < sizeof(values) / sizeof(*values); ++index)
            JS_SetPropertyUint32(m_context, result, index, values[index]);
        return result;
    }
    case kComputedStyle: {
        if (!node || !dom::isElement(node) || count < 2)
            return JS_NewString(m_context, "");
        Vector<char> property;
        if (!text(arguments[1], property))
            return JS_EXCEPTION;
        Vector<char> value, pseudo;
        if (count > 2 && !text(arguments[2], pseudo))
            return JS_EXCEPTION;
        m_host->scriptComputedStyle(dom::asElement(node), StringView(property.data(), property.size()), StringView(pseudo.data(), pseudo.size()), value);
        return JS_NewStringLen(m_context, value.data(), value.size());
    }
    case kScrollTo: {
        double x = 0;
        double y = 0;
        u32 behavior = 0;
        if (JS_ToFloat64(m_context, &x, first) < 0 || (count > 1 && JS_ToFloat64(m_context, &y, arguments[1]) < 0)
            || (count > 2 && JS_ToUint32(m_context, &behavior, arguments[2]) < 0))
            return JS_EXCEPTION;
        m_host->scriptScrollTo(static_cast<float>(x), static_cast<float>(y), static_cast<ScrollBehavior>(behavior));
        return JS_UNDEFINED;
    }
    case kDialog: {
        i32 kind = 0;
        JS_ToInt32(m_context, &kind, first);
        if (kind < 0 || kind > static_cast<i32>(DialogKind::OfferCopy))
            return JS_UNDEFINED;
        Vector<char> message;
        Vector<char> fallback;
        if ((count > 1 && !text(arguments[1], message)) || (count > 2 && !text(arguments[2], fallback)))
            return JS_EXCEPTION;
        Vector<char> answer;
        u64 started = platform::monotonicMilliseconds();
        bool accepted = m_host->scriptDialog(static_cast<DialogKind>(kind), StringView(message.data(), message.size()), StringView(fallback.data(), fallback.size()), answer);
        m_runtime.extendDeadline(platform::monotonicMilliseconds() - started);
        if (static_cast<DialogKind>(kind) == DialogKind::Prompt || static_cast<DialogKind>(kind) == DialogKind::Paste)
            return accepted ? JS_NewStringLen(m_context, answer.data(), answer.size()) : JS_NULL;
        return JS_NewBool(m_context, accepted);
    }
    case kScrollPosition: {
        float x = 0;
        float y = 0;
        m_host->scriptScrollPosition(x, y);
        JSValue result = JS_NewArray(m_context);
        JS_SetPropertyUint32(m_context, result, 0, JS_NewFloat64(m_context, x));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewFloat64(m_context, y));
        return result;
    }
    case kElementScrollPosition: {
        float x = 0, y = 0;
        if (dom::isElement(node) && ownerDocument(node) == document.root())
            m_host->scriptElementScrollPosition(dom::asElement(node), x, y);
        JSValue values[] { JS_NewFloat64(m_context, x), JS_NewFloat64(m_context, y) };
        return JS_NewArrayFrom(m_context, 2, values);
    }
    case kElementScrollTo: {
        double x, y;
        u32 behavior = 0;
        if (!dom::isElement(node) || count < 3 || ownerDocument(node) != document.root())
            return JS_UNDEFINED;
        if (JS_ToFloat64(m_context, &x, arguments[1]) < 0 || JS_ToFloat64(m_context, &y, arguments[2]) < 0
            || (count > 3 && JS_ToUint32(m_context, &behavior, arguments[3]) < 0))
            return JS_EXCEPTION;
        const auto position = m_host->scriptElementScrollTo(dom::asElement(node), static_cast<float>(x), static_cast<float>(y), static_cast<ScrollBehavior>(behavior));
        if (count > 4 && JS_ToBool(m_context, arguments[4]) > 0) {
            JSValue values[] { JS_NewFloat64(m_context, position.x), JS_NewFloat64(m_context, position.y) };
            return JS_NewArrayFrom(m_context, 2, values);
        }
        return JS_UNDEFINED;
    }
    case kScrollPortRect: {
        if (!dom::isElement(node) || count < 6 || ownerDocument(node) != document.root())
            return JS_NULL;
        double values[4];
        for (int index = 0; index < 4; ++index) {
            if (JS_ToFloat64(m_context, &values[index], arguments[index + 1]) < 0)
                return JS_EXCEPTION;
        }
        PlaneRect rect { static_cast<float>(values[0]), static_cast<float>(values[1]), static_cast<float>(values[2]), static_cast<float>(values[3]) };
        if (!m_host->scriptScrollPortRect(dom::asElement(node), rect, JS_ToBool(m_context, arguments[5]) > 0))
            return JS_NULL;
        JSValue result[] { JS_NewFloat64(m_context, rect.x), JS_NewFloat64(m_context, rect.y),
            JS_NewFloat64(m_context, rect.width), JS_NewFloat64(m_context, rect.height) };
        return JS_NewArrayFrom(m_context, 4, result);
    }
    case kFixedScrollScope: {
        auto* fixed = dom::isElement(node) && ownerDocument(node) == document.root() ?
            m_host->scriptFixedScrollScope(dom::asElement(node)) : nullptr;
        return fixed ? wrap(dom::asNode(fixed)) : JS_NULL;
    }
    case kImageState: {
        ImageMetrics metrics { 0, 0, ImageState::Broken, StringView() };
        if (node && dom::isElement(node) && !m_host->scriptImage(dom::asElement(node), metrics))
            metrics = ImageMetrics { 0, 0, ImageState::Broken, StringView() };
        JSValue result = JS_NewArray(m_context);
        JS_SetPropertyUint32(m_context, result, 0, JS_NewUint32(m_context, metrics.width));
        JS_SetPropertyUint32(m_context, result, 1, JS_NewUint32(m_context, metrics.height));
        JS_SetPropertyUint32(m_context, result, 2, JS_NewInt32(m_context, static_cast<i32>(metrics.state)));
        JS_SetPropertyUint32(m_context, result, 3, string(metrics.source));
        return result;
    }
    case kSubmit: {
        Vector<char> address;
        Vector<char> body;
        Vector<char> type;
        if (count < 3 || !text(first, address) || !text(arguments[2], type))
            return JS_EXCEPTION;
        size_t length = 0;
        const u8* bytes = JS_GetArrayBuffer(m_context, &length, arguments[1]);
        if (!bytes) {
            JS_FreeValue(m_context, JS_GetException(m_context));
            if (!text(arguments[1], body))
                return JS_EXCEPTION;
            bytes = reinterpret_cast<const u8*>(body.data());
            length = body.size();
        }
        net::Url url;
        if (net::Url::parse(StringView(address.data(), address.size()), &m_host->scriptBaseUrl(), url))
            m_host->scriptSubmit(url, StringView(reinterpret_cast<const char*>(bytes), length), StringView(type.data(), type.size()));
        return JS_UNDEFINED;
    }
    default:
        return JS_UNDEFINED;
    }
}

}
