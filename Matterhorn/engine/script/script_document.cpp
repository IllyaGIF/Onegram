#include "script/script_document.h"

#include "dom/fragment_parser.h"
#include "dom/node_release.h"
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
#include "net/public_suffix.h"
#include "net/integrity.h"
#include "net/text_encoder.h"
#include "net/websocket.h"
#include "paint/canvas_raster.h"
#include "platform/clock.h"
#include "platform/entropy.h"
#include "platform/file.h"
#include "platform/trace.h"
#include "script/cache_store.h"
#include "script/node_collection.h"
#include "script/prelude.h"
#include "script/style_declarations.h"
#include "script/compression.h"
#include "script/text_codec.h"
#include "script/web_data.h"
#include "crypto/web_crypto.h"
#include "script/worker_thread.h"
#include "text/segmentation.h"
#include "text/utf16.h"
#include "wasm/wasm_js.h"
#include "webgl/webgl.h"

#include <lexbor/dom/interfaces/character_data.h>
#include <lexbor/dom/interfaces/document_fragment.h>
#include <lexbor/dom/interfaces/document_type.h>
#include <lexbor/dom/interfaces/processing_instruction.h>
#include <lexbor/html/interfaces/element.h>
#include <lexbor/html/tree/active_formatting.h>
#include <lexbor/html/interfaces/template_element.h>
#include <lexbor/html/parser.h>
#include <lexbor/html/serialize.h>
#include <lexbor/ns/ns.h>
#include <spng/spng.h>
#include "image/image_encoder.h"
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
    kRenderedText,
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
    kElementTag,
    kCreateTagged,
    kCreateText,
    kCreateComment,
    kCreateCDATA,
    kCreateProcessingInstruction,
    kCreateFragment,
    kInsert,
    kInsertPlainly,
    kRemove,
    kRemovePlainly,
    kReplaceChildrenPlainly,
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
    kBoundingRect,
    kCookie,
    kSetCookie,
    kSecureContext,
    kHref,
    kNavigate,
    kReload,
    kSetTimer,
    kClearTimer,
    kNow,
    kRequest,
    kAbort,
    kViewport,
    kVisualViewport,
    kLog,
    kRegister,
    kMatchMedia,
    kHistory,
    kBaseHref,
    kLocalName,
    kIsHtml,
    kResolve,
    kUserAgent,
    kAcceptLanguage,
    kTimeZone,
    kUrlParts,
    kSetUrlPart,
    kParseForm,
    kFormOwner,
    kFormControls,
    kRegisterFormHooks,
    kControlIndeterminate,
    kPushState,
    kHistoryState,
    kAncestorOrigins,
    kScrollRestoration,
    kStopLoading,
    kSupports,
    kRegisterProperty,
    kComputedStyle,
    kScrollTo,
    kDialog,
    kScrollPosition,
    kImageState,
    kSubmit,
    kOutputEncoding,
    kSelectedOption,
    kSelectOptions,
    kChildText,
    kEncodeText,
    kLoadStreams,
    kDefineLazy,
    kRunMicrotasks,
    kCompressor,
    kCompress,
    kEncodeUtf8,
    kDecodeUtf8,
    kEncodeUtf8Into,
    kControlValue,
    kSetControlValue,
    kSetChosenFiles,
    kControlChecked,
    kSetControlChecked,
    kResetControl,
    kControlSelection,
    kSelectionPoint,
    kSetControlSelection,
    kFocusControl,
    kOpenChoices,
    kChooseFiles,
    kDetachBuffer,
    kIsBuffer,
    kStyleSheet,
    kCssRuleTexts,
    kNavigationTiming,
    kModuleCompile,
    kModuleValue,
    kRequestUploaded,
    kMatchesIntegrity,
    kMimeType,
    kExtractMimeType,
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
    kHasSlots,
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
    kGraphicsLibrary,
    kCanvasColor,
    kCanvasText,
    kCanvasTextState,
    kFontsLoading,
    kFontCheck,
    kFontFace,
    kMediaAvailable,
    kMediaPlays,
    kWatchMediaElements,
    kMedia,
    kCanvasPath,
    kCanvasShape,
    kCanvasAddPath,
    kCanvasPathData,
    kCanvasPaint,
    kCanvasImage,
    kCanvasMask,
    kCanvasQueue,
    kCanvasExecute,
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
    kSendPortPacket,
    kDocumentSerial,
    kPortDocumentActive,
    kLockRequest,
    kLockRelease,
    kLockQuery,
    kRegisterLocks,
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
    kRegisterParserMoves,
    kRegisterRejection,
    kRegisterErrorReporter,
    kErrorSite,
    kInstallIntl,
    kPrivateKey,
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
    kPlaceFieldCaret,
    kCaretPosition,
    kSvgTransform,
    kSvgBounds,
    kDecodeResponseText,
    kRegisterFormState,
    kFormValidationChanged,
    kOpenWindow,
    kDownload,
    kRegisterTouch,
    kOpenMarkup,
    kCloseMarkup,
    kWindowName,
    kCreateWindowProperties,
    kInstallWindowIndices,
    kWindowNamedElements,
    kWindowNamedFrame,
    kScrollPortRect,
    kReveal,
    kOffsetParent,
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
    kFirstElementChild,
    kLastElementChild,
    kNextElement,
    kPreviousElement,
    kChildElementCount,
    kTreeVersion,
    kContains,
    kStyleDeclarations,
    kStyleValue,
    kStyleCustomValue,
    kStyleProperty,
    kStyleShorthand,
    kEditStyle,
    kReadStyle,
    kWriteSerializedStyle,
    kStyleNames,
    kModulePrepare,
    kReadAttribute,
    kWritePlainAttribute,
    kTraceMeasure,
    kQueryCollection,
    kClosest,
    kNeedsReactions,
    kCustomElements,
    kSlotRoots,
    kNoteCustomElement,
    kSetCustomElement,
    kDefineReactions,
    kConnectionChanged,
    kUntouchedElement,
    kSetCustomStates,
    kNoteListeners,
    kEventPath,
    kEventTargets,
    kNextListener,
    kEventRoute,
    kListenerActive,
    kApplyAdoptedSheets,
    kDefineTrusted,
    kCopyEvent,
    kInputTypes,
    kInputType,
    kMutationFlag,
    kNodesFragment,
    kMember,
    kHasToken,
    kEditTokens,
    kEditToken,
    kClickTraits,
    kClickSubject,
    kClosestControl,
    kNextShown,
    kCheckInsertion,
    kInsertionKind,
    kRunInsertedElements,
    kRefuseAccess,
    kWindowTarget,
    kKeepsWindows,
    kFixPrototype,
    kWindowOrigin,
    kReadsFormerWindow,
    kIsPopup,
    kDomainSettable,
    kRegisterRealm,
    kForeignRealm,
    kTransferNode,
    kImportForeign,
    kSetPopover,
    kTextEncoding,
    kParsedDetails,
    kTextDecoder,
    kDecodeLegacyText,
    kDeviceLibrary,
    kUserActivated,
    kTextTrackLibrary,
    kFullscreen,
    kSetFullscreen,
    kOperationCount,
};

const char* const kOperationNames[kOperationCount] = {
    "document", "nodeType", "nodeName", "parent", "firstChild", "lastChild", "nextSibling", "previousSibling",
    "getText", "renderedText", "setText", "getAttribute", "setAttribute", "removeAttribute", "attributes", "attributeNode", "attributeLocalName", "attributeNamespace",
    "attributePrefix", "attributeOwner", "createAttribute", "attachAttribute",
    "createElement", "elementTag", "createTagged", "createText", "createComment", "createCDATA", "createProcessingInstruction", "createFragment", "insert", "insertPlainly", "remove", "removePlainly", "replaceChildrenPlainly", "clone",
    "innerHtml", "setInnerHtml", "parseFragment", "outerHtml", "query", "queryAll", "matches", "byId", "rect", "clientRects", "boundingRect",
    "cookie", "setCookie", "secureContext", "href", "navigate", "reload", "setTimer", "clearTimer", "now",
    "request", "abort", "viewport", "visualViewport", "log", "register", "matchMedia", "history", "baseHref",
    "localName", "isHtml", "resolve", "userAgent", "acceptLanguage", "timeZone", "urlParts", "setUrlPart", "parseForm", "formOwner", "formControls", "registerFormHooks", "controlIndeterminate", "pushState", "historyState", "ancestorOrigins", "scrollRestoration", "stopLoading", "supports", "registerProperty", "computedStyle",
    "scrollTo", "dialog", "scrollPosition", "imageState", "submit", "outputEncoding", "selectedOption", "selectOptions", "childText", "encodeText", "streamLibrary", "defineLazy", "runMicrotasks", "compressor", "compress", "encodeUtf8", "decodeUtf8", "encodeUtf8Into",
    "controlValue", "setControlValue", "setChosenFiles", "controlChecked", "setControlChecked", "resetControl", "controlSelection", "selectionPoint", "setControlSelection",
    "focusControl",
    "openChoices",
    "chooseFiles",
    "detachBuffer",
    "isBuffer",
    "styleSheet", "cssRuleTexts",
    "navigationTiming",
    "moduleCompile", "moduleValue", "requestUploaded", "matchesIntegrity", "mimeType", "extractMimeType", "moduleEvaluate", "moduleNamespace", "moduleChanged",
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
    "hasSlots",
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
    "graphicsLibrary",
    "canvasColor",
    "canvasText", "canvasTextState",
    "fontsLoading",
    "fontCheck",
    "fontFace",
    "mediaAvailable",
    "mediaPlays",
    "watchMediaElements",
    "media",
    "canvasPath",
    "canvasShape",
    "canvasAddPath",
    "canvasPathData",
    "canvasPaint",
    "canvasImage",
    "canvasMask",
    "canvasQueue",
    "canvasExecute",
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
    "sendPortPacket",
    "documentSerial",
    "portDocumentActive",
    "lockRequest",
    "lockRelease",
    "lockQuery",
    "registerLocks",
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
    "registerParserMoves",
    "registerRejection",
    "registerErrorReporter",
    "errorSite",
    "installIntl",
    "privateKey",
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
    "caretAtPoint", "placeFieldCaret",
    "caretPosition",
    "svgTransform",
    "svgBounds",
    "decodeResponseText",
    "registerFormState",
    "formValidationChanged",
    "openWindow", "download",
    "registerTouch",
    "openMarkup",
    "closeMarkup",
    "windowName",
    "createWindowProperties",
    "installWindowIndices",
    "windowNamedElements",
    "windowNamedFrame",
    "scrollPortRect",
    "reveal",
    "offsetParent",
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
    "firstElementChild", "lastElementChild", "nextElementSibling", "previousElementSibling", "childElementCount", "treeVersion",
    "contains", "styleDeclarations", "styleValue", "styleCustomValue", "styleProperty", "styleShorthand", "editStyle", "readStyle", "writeSerializedStyle", "styleNames", "modulePrepare",
    "readAttribute", "writePlainAttribute", "traceMeasure", "queryCollection", "closest", "needsReactions", "customElements", "slotRoots", "noteCustomElement", "setCustomElement", "defineReactions", "connectionChanged", "untouchedElement", "setCustomStates",
    "noteListeners", "eventPath", "eventTargets", "nextListener", "eventRoute", "listenerActive", "applyAdoptedSheets", "defineTrusted", "copyEvent", "inputTypes", "inputType", "mutationFlag", "nodesFragment", "member", "hasToken", "editTokens", "editToken", "clickTraits", "clickSubject", "closestControl", "nextShown", "checkInsertion", "insertionKind", "runInsertedElements",
    "refuseAccess", "windowTarget", "keepsWindows", "fixPrototype", "windowOrigin", "readsFormerWindow", "isPopup", "domainSettable", "registerRealm", "foreignRealm", "transferNode", "importForeign",
    "setPopover", "textEncoding", "parsedDetails", "textDecoder", "decodeLegacyText",
    "deviceLibrary", "userActivated", "textTrackLibrary", "fullscreen", "setFullscreen",
};

int windowProperty(js::Context* context, js::Value object, js::Key key, js::Property* property)
{
    js::Value name = js::keyToValue(context, key);
    if (!js::isString(name))
        return js::isException(name) ? -1 : 0;
    js::Value value = js::call(context, js::slot(object, 0), js::kUndefined, 1, &name);
    if (js::isException(value))
        return -1;
    *property = { js::kConfigurable | js::kWritable, value, js::kUndefined, js::kUndefined };
    return !js::isUndefined(value);
}

constexpr js::Exotic kWindowProperties {
    .find = &windowProperty,
    .reserves = [](js::Context*, js::Value, js::Key) { return 1; },
    .refusal = "Cannot define a property on WindowProperties",
    .permanent = true,
    .immutablePrototype = true,
};

bool contributesWindowName(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    const auto tag = dom::tagId(element);
    return tag == LXB_TAG_EMBED || tag == LXB_TAG_FORM || tag == LXB_TAG_IMG || tag == LXB_TAG_OBJECT;
}

constexpr StringView kInputTypeNames[] = {
    "text", "hidden", "search", "tel", "url", "email", "password", "date", "month", "week", "time", "datetime-local",
    "number", "range", "color", "checkbox", "radio", "file", "submit", "image", "reset", "button",
};

u32 inputTypeIndex(StringView type)
{
    if (type.isEmpty())
        return 0;
    for (u32 index = 0; index < sizeof(kInputTypeNames) / sizeof(kInputTypeNames[0]); ++index) {
        if (type.length() == kInputTypeNames[index].length() && type.equalsIgnoringAsciiCase(kInputTypeNames[index]))
            return index;
    }
    return 0;
}

constexpr u32 kMinimumInterval = 10;
constexpr u32 kDeferredTimerPeriod = 1000;
constexpr usize kMaximumScriptName = 160;
constexpr usize kMaximumHistoryState = 16 * 1024 * 1024;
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
    if (!element->first_attr)
        return nullptr;
    const auto* owner = element->node.owner_document;
    const auto* known = lxb_dom_attr_data_by_qualified_name(owner->attrs, reinterpret_cast<const lxb_char_t*>(name.data()), name.length());
    for (auto* attr = element->first_attr; attr; attr = attr->next) {
        if (namespaced && attr->node.ns != ns)
            continue;
        if (attr->node.owner_document->attrs != owner->attrs) {
            if (attributeName(attr, namespaced) == name)
                return attr;
            continue;
        }
        const auto attributeId = namespaced || !attr->qualified_name ? attr->node.local_name : attr->qualified_name;
        if (known && attributeId == known->attr_id)
            return attr;
    }
    return nullptr;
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
        if (name == StringView::fromCString(entry.name)) {
            method = entry.method;
            return true;
        }
    }
    method = net::HttpMethod::Other;
    return !name.isEmpty();
}

void encodeIsomorphic(Vector<char>& text)
{
    usize length = 0;
    for (usize index = 0; index < text.size(); ++index) {
        const u8 lead = static_cast<u8>(text[index]);
        if ((lead == 0xc2 || lead == 0xc3) && index + 1 < text.size())
            text[length++] = static_cast<char>((lead & 3) << 6 | (static_cast<u8>(text[++index]) & 0x3f));
        else
            text[length++] = static_cast<char>(lead);
    }
    text.resize(length);
}

js::Value isomorphicString(js::Context* context, StringView bytes)
{
    Vector<char> text;
    for (char c : bytes) {
        const u8 byte = static_cast<u8>(c);
        if (byte < 0x80) {
            text.push(c);
            continue;
        }
        text.push(static_cast<char>(0xc0 | byte >> 6));
        text.push(static_cast<char>(0x80 | (byte & 0x3f)));
    }
    return js::newStringLen(context, text.data(), text.size());
}

net::CookieContext scriptCookieContext(ScriptHost& host)
{
    net::CookieContext context = net::cookieContextFor(host.scriptOriginUrl(), host.scriptTopOrigin(), host.scriptCrossSiteCookies());
    context.fromScript = true;
    return context;
}

template <typename T> struct RequestOption {
    const char* name;
    T value;
};

template <typename T, usize N> bool readRequestOption(js::Context* context, js::Value options, const char* name, const RequestOption<T> (&values)[N], T& output)
{
    js::Value value = js::property(context, options, name);
    if (js::isException(value))
        return false;
    if (js::isUndefined(value))
        return true;
    const char* string = js::toCString(context, value);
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
    js::freeCString(context, string);
    if (!found)
        js::throwTypeError(context, "invalid request %s", name);
    return found;
}

}

class ScriptDocument::Request final : public net::ResourceClient {
public:
    Request(ScriptDocument& owner, u32 id, js::Value callback, net::NetworkContext& network)
        : owner(owner)
        , id(id)
        , callback(callback)
        , network(network)
        , loader(constructAt<net::ResourceLoader>(memory::allocate(Pool::Network, sizeof(net::ResourceLoader)), network, *this))
    {
    }

    ~Request()
    {
        js::release(body);
        if (keepalive && !finished && loader->isActive()) {
            network.detached.adopt(network, loader);
            return;
        }
        destroyAt(loader);
        memory::deallocate(Pool::Network, loader, sizeof(net::ResourceLoader));
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 responseStatus, const net::HeaderList& responseHeaders) override
    {
        js::Scope scope(owner.m_context);
        status = responseStatus;
        finalUrl = url.clone();
        responseType = loader->responseType();
        for (usize index = 0; index < responseHeaders.size(); ++index) {
            StringView name = responseHeaders.name(index);
            StringView value = responseHeaders.value(index);
            if (responseType == net::ResponseType::Opaque || responseType == net::ResponseType::OpaqueRedirect || name.equalsIgnoringAsciiCase("set-cookie") || name.equalsIgnoringAsciiCase("set-cookie2"))
                continue;
            if (responseType == net::ResponseType::Cors && !net::corsHeaderExposed(name, responseHeaders, loader->usesCredentials()))
                continue;
            headers.append(name.data(), name.length());
            headers.append(": ", 2);
            headers.append(value.data(), value.length());
            headers.append("\r\n", 2);
        }
        if (streaming) {
            js::Context* context = owner.m_context;
            bool opaque = responseType == net::ResponseType::Opaque || responseType == net::ResponseType::OpaqueRedirect;
            js::Value arguments[] = {
                js::newInt32(context, 0), js::newInt32(context, status),
                isomorphicString(context, StringView(headers.data(), headers.size())),
                opaque ? js::newString(context, "") : owner.string(finalUrl.href()),
                js::kUndefined, js::newInt32(context, static_cast<int>(responseType)),
                js::newBool(context, loader->redirectCount() != 0),
                owner.statusText(*loader),
            };
            dispatchStream(8, arguments);
        }
    }

    void onResourceData(const u8* data, usize length) override
    {
        js::Scope scope(owner.m_context);
        if (overflow || responseType == net::ResponseType::Opaque || responseType == net::ResponseType::OpaqueRedirect)
            return;
        if (streaming) {
            if (!length)
                return;
            js::Context* context = owner.m_context;
            js::Value buffer = js::newArrayBufferCopy(context, data, length);
            if (js::isException(buffer)) {
                owner.report("stream buffer");
                overflow = true;
                loader->setReadPaused(true);
                js::Value arguments[] = { js::newInt32(context, 2), js::newInt32(context, static_cast<int>(net::NetError::OutOfMemory)) };
                dispatchStream(2, arguments);
                return;
            }
            js::Value arguments[] = { js::newInt32(context, 1), js::kUndefined, js::kUndefined, js::kUndefined, buffer };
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
            void* resized = js::reallocate(body, capacity);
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
        js::Scope scope(owner.m_context);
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
        js::Scope scope(owner.m_context);
        if (finished || (id && error == net::NetError::Aborted))
            return;
        finished = true;
        resultError = overflow ? net::NetError::OutOfMemory : error;
        if (!id)
            return;
        if (streaming) {
            js::Value arguments[] = { js::newInt32(owner.m_context, 2), js::newInt32(owner.m_context, static_cast<int>(resultError)) };
            dispatchStream(2, arguments);
            reapTimer = owner.m_host->scriptNetwork().loop.scheduleIO(&Request::reap, this);
        } else {
            owner.requestFinished(*this, resultError);
        }
    }

    void dispatchStream(int count, js::Value* arguments)
    {
        owner.m_runtime.beginInterruptibleTask(owner.m_host->scriptNetwork().loop);
        js::Value result = js::call(owner.m_context, callback, js::kUndefined, count, arguments);
        owner.m_runtime.endTask();
        if (js::isException(result))
            owner.report("stream request");
        if (!jobsTimer.isValid())
            jobsTimer = owner.m_host->scriptNetwork().loop.scheduleIO(&Request::runJobs, this);
    }

    static void runJobs(void* opaque)
    {
        Request* request = static_cast<Request*>(opaque);
        request->jobsTimer = net::TimerId();
        if (request->overflow && !request->finished) {
            request->finished = true;
            request->loader->cancel();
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
    js::Global callback;
    net::NetworkContext& network;
    net::ResourceLoader* loader;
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
    bool keepalive { false };
};

constexpr usize kMaximumWorkerSource = 8u << 20;

class ScriptDocument::WorkerLoad final : public net::ResourceClient, public net::IoHandler {
public:
    WorkerLoad(ScriptDocument& owner, u32 id, js::Value callback, net::Url url, Vector<char>&& name, Vector<u8, Pool::Script>&& navigator, bool module, net::CredentialsMode credentials)
        : m_owner(owner)
        , m_id(id)
        , m_callback(callback)
        , m_url(move(url))
        , m_name(move(name))
        , m_navigator(move(navigator))
        , m_module(module)
        , m_credentials(credentials)
        , m_loader(owner.m_host->scriptNetwork(), *this)
    {
        if (m_url.scheme() == "data")
            net::Url::parse("about:blank", nullptr, m_origin);
        else
            m_origin = owner.m_host->scriptOriginUrl().clone();
    }

    ~WorkerLoad()
    {
        stop();
        loop().cancel(m_reap);
        m_callback.reset();
    }

    u32 id() const { return m_id; }
    const net::Url& origin() const { return m_origin; }

    void start()
    {
        auto options = loadOptions();
        options.destination = net::RequestDestination::Worker;
        options.mode = net::RequestMode::SameOrigin;
        options.initiator = &m_owner.m_host->scriptOriginUrl();
        options.credentials = m_credentials;
        options.referrer = &m_owner.m_host->scriptUrl();
        options.referrerPolicy = m_owner.m_host->scriptReferrerPolicy();
        if (!m_loader.start(m_url, options))
            fail();
    }

    bool post(const u8* bytes, usize length, WorkerThread::MessageKind kind)
    {
        if (m_stopped)
            return true;
        if (m_started)
            return m_thread.post(bytes, length, kind);
        if (m_pending.size() >= WorkerThread::maximumMessages || length > WorkerThread::maximumMessage || m_pendingBytes + length > WorkerThread::maximumQueued)
            return false;
        WorkerThread::Message entry;
        entry.bytes.append(bytes, length);
        entry.kind = kind;
        m_pending.push(move(entry));
        m_pendingBytes += length;
        return true;
    }

    void setPaused(bool paused)
    {
        if (m_stopped || !m_started)
            return;
        m_thread.setPaused(paused);
        if (paused)
            loop().unwatch(m_thread.notification());
        else
            loop().watch(m_thread.notification(), net::Interest::Read, this);
    }

    void terminate()
    {
        stop();
        if (!m_reap.isValid())
            m_reap = loop().schedule(0, &reap, this);
    }

private:
    class SourceLoad final : public net::ResourceClient {
    public:
        SourceLoad(WorkerLoad& worker, WorkerThread::MessageKind kind)
            : m_worker(worker)
            , m_loader(worker.m_owner.m_host->scriptNetwork(), *this)
            , m_kind(kind)
        {
        }

        void start(StringView address)
        {
            source.address.append(address.data(), address.length());
            net::Url url;
            auto options = m_worker.loadOptions();
            const bool module = m_kind != WorkerThread::MessageKind::ImportScripts;
            options.destination = m_kind == WorkerThread::MessageKind::ImportJson ? net::RequestDestination::Empty : net::RequestDestination::Script;
            options.mode = module ? net::RequestMode::Cors : net::RequestMode::NoCors;
            options.credentials = module ? m_worker.m_credentials : net::CredentialsMode::Include;
            options.referrer = &m_worker.m_url;
            m_finished = !net::Url::parse(address, nullptr, url) || !m_loader.start(url, options);
        }

        void cancel() { m_loader.cancel(); }
        bool isFinished() const { return m_finished; }

        WorkerThread::Source source;

    private:
        void onResourceRedirect(const net::Url&, u16) override { }

        void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
        {
            net::MimeType mime;
            const StringView type = headers.get("content-type");
            m_accepted = status >= 200 && status < 300 && ((url.scheme() == "blob" && type.isEmpty())
                || (net::MimeType::extract(headers, mime) && (m_kind == WorkerThread::MessageKind::ImportJson ? isJsonMimeType(mime.essence()) : net::isJavaScriptMimeType(mime.essence()))));
        }

        void onResourceData(const u8* bytes, usize length) override
        {
            if (m_accepted && length <= kMaximumWorkerSource - source.text.size())
                source.text.append(reinterpret_cast<const char*>(bytes), length);
            else
                m_accepted = false;
        }

        void onResourceFinished(net::NetError error) override
        {
            source.loaded = m_accepted && error == net::NetError::None;
            m_finished = true;
            m_worker.sourceFinished();
        }

        WorkerLoad& m_worker;
        static bool isJsonMimeType(StringView essence)
        {
            return essence == "application/json" || essence == "text/json" || essence.endsWith("+json");
        }

        net::ResourceLoader m_loader;
        WorkerThread::MessageKind m_kind;
        bool m_accepted { false };
        bool m_finished { false };
    };

    net::EventLoop& loop() { return m_owner.m_host->scriptNetwork().loop; }

    net::LoadOptions loadOptions() const
    {
        net::LoadOptions options;
        options.initiator = &m_origin;
        options.siteForCookies = &m_owner.m_host->scriptTopOrigin();
        options.crossSiteCookies = m_owner.m_host->scriptCrossSiteCookies();
        options.upgradeInsecure = m_owner.m_host->scriptUpgradesInsecure();
        options.traceNavigation = m_owner.m_host->scriptTraceNavigation();
        options.group = m_owner.m_host->scriptLoadGroup();
        return options;
    }

    void loadSources(StringView addresses, WorkerThread::MessageKind kind)
    {
        discardSources();
        for (usize begin = 0; begin < addresses.length();) {
            usize end = begin;
            while (addresses[end] != '\n')
                ++end;
            auto* load = constructAt<SourceLoad>(memory::allocate(Pool::Script, sizeof(SourceLoad)), *this, kind);
            m_sources.push(load);
            load->start(addresses.substring(begin, end - begin));
            begin = end + 1;
        }
        sourceFinished();
    }

    void sourceFinished()
    {
        for (const auto* load : m_sources) {
            if (!load->isFinished())
                return;
        }
        if (!m_delivery.isValid())
            m_delivery = loop().schedule(0, [](void* opaque) { static_cast<WorkerLoad*>(opaque)->provideSources(); }, this);
    }

    void provideSources()
    {
        m_delivery = {};
        Vector<WorkerThread::Source, Pool::Script> sources;
        for (auto* load : m_sources)
            sources.push(move(load->source));
        discardSources();
        m_thread.provide(move(sources));
    }

    void discardSources()
    {
        loop().cancel(m_delivery);
        m_delivery = {};
        for (auto* load : m_sources) {
            load->cancel();
            destroyAt(load);
            memory::deallocate(Pool::Script, load, sizeof(SourceLoad));
        }
        m_sources.clear();
    }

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
        js::Scope scope(worker.m_owner.m_context);
        worker.deliver(4, js::kUndefined);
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
        discardSources();
        m_pending.clear();
        m_pendingBytes = 0;
    }

    void fail()
    {
        js::Scope scope(m_owner.m_context);
        if (m_stopped || m_reap.isValid())
            return;
        m_reap = loop().schedule(0, &reportLoadFailure, this);
    }

    void deliver(int kind, js::Value value)
    {
        js::Context* context = m_owner.m_context;
        if (!m_stopped) {
            platform::trace::Scope timing("js.worker_message", m_owner.m_host->scriptTraceNavigation(), m_owner.m_host->scriptUrl().hostname());
            js::Value arguments[] = { js::newInt32(context, kind), value };
            m_owner.m_runtime.beginInterruptibleTask(m_owner.m_host->scriptNetwork().loop);
            js::Value result = js::call(context, m_callback, js::kUndefined, 2, arguments);
            m_owner.m_runtime.endTask();
            if (js::isException(result))
                m_owner.report("worker");
        }
        m_owner.afterTask();
    }

    void onResourceRedirect(const net::Url& url, u16) override
    {
        js::Scope scope(m_owner.m_context);
        if (!url.username().isEmpty() || !url.password().isEmpty()) {
            fail();
            m_loader.cancel();
        }
    }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        js::Scope scope(m_owner.m_context);
        net::MimeType mime;
        bool allowedType = url.scheme() == "blob" || url.scheme() == "data"
            || (net::MimeType::extract(headers, mime) && net::isJavaScriptMimeType(mime.essence()));
        m_accepted = status >= 200 && status < 300 && allowedType
            && (url.scheme() == "data" || net::isSameOrigin(m_origin, m_loader.responseOrigin()));
        if (!m_accepted) {
            fail();
            m_loader.cancel();
            return;
        }
        m_url = url.clone();
    }

    void onResourceData(const u8* bytes, usize length) override
    {
        js::Scope scope(m_owner.m_context);
        if (m_stopped || !m_accepted)
            return;
        if (length > kMaximumWorkerSource - m_source.size()) {
            m_accepted = false;
            fail();
            m_loader.cancel();
            return;
        }
        m_source.append(reinterpret_cast<const char*>(bytes), length);
    }

    void onResourceFinished(net::NetError error) override
    {
        js::Scope scope(m_owner.m_context);
        if (m_stopped || m_reap.isValid())
            return;
        Vector<char, Pool::Network> storage;
        m_owner.storageKey(storage);
        if (error != net::NetError::None || !m_accepted || !m_thread.start(m_url, m_origin, move(m_navigator),
                move(m_source), move(m_name), m_owner.storageProfile(), move(storage), m_module, m_owner.m_host->scriptSecureContext())) {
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
        js::Scope scope(m_owner.m_context);
        Vector<WorkerThread::Message, Pool::Script> messages;
        bool finished = false;
        m_thread.drain(messages, finished);
        js::Context* context = m_owner.m_context;
        for (const auto& message : messages) {
            if (m_stopped)
                break;
            if (message.kind == WorkerThread::MessageKind::Error) {
                deliver(1, js::newStringLen(context, reinterpret_cast<const char*>(message.bytes.data()), message.bytes.size()));
                continue;
            }
            if (message.kind == WorkerThread::MessageKind::Failure) {
                deliver(4, js::kUndefined);
                continue;
            }
            if (message.kind == WorkerThread::MessageKind::ImportScripts || message.kind == WorkerThread::MessageKind::ImportModule
                || message.kind == WorkerThread::MessageKind::ImportJson) {
                loadSources(StringView(reinterpret_cast<const char*>(message.bytes.data()), message.bytes.size()), message.kind);
                continue;
            }
            js::Value value = js::deserialize(context, message.bytes.data(), message.bytes.size());
            if (js::isException(value)) {
                js::takeException(context);
                if (message.kind == WorkerThread::MessageKind::Data)
                    deliver(2, js::kUndefined);
            } else {
                deliver(message.kind == WorkerThread::MessageKind::Network ? 3 : 0, value);
            }
        }
        if (finished)
            terminate();
    }

    ScriptDocument& m_owner;
    u32 m_id;
    js::Global m_callback;
    net::Url m_url;
    net::Url m_origin;
    Vector<char> m_name;
    Vector<u8, Pool::Script> m_navigator;
    bool m_module;
    net::CredentialsMode m_credentials;
    net::ResourceLoader m_loader;
    WorkerThread m_thread;
    Vector<char> m_source;
    Vector<WorkerThread::Message, Pool::Script> m_pending;
    usize m_pendingBytes { 0 };
    Vector<SourceLoad*, Pool::Script> m_sources;
    net::TimerId m_delivery;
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
    releaseWorkerLocks(worker->id());
    destroyAt(worker);
    memory::deallocate(Pool::Script, worker, sizeof(WorkerLoad));
    m_runtime.releaseWorker();
}

struct WindowMessage {
    ScriptRuntime& queue;
    u64 group;
    js::Global endpoints;
    u32 id;
    u32 sourceId;
    u32 senderSerial;
    u8* bytes;
    usize size;
    bool portPacket;
    bool hasPorts { false };
    bool linksPorts { false };
    u32 targetSerial { 0 };
    Vector<u32, Pool::Script> linkedPorts {};
    Vector<char> expected {};
    Vector<char, Pool::Network> origin {};
    net::TimerId timer {};
};

enum class LockNotice : u8 {
    Unavailable,
    Granted,
    Stolen,
    None,
};

struct LockRequest {
    ScriptDocument& owner;
    u32 worker;
    u32 id;
    bool exclusive;
    bool held;
    LockNotice notice;
    u64 turn;
    Vector<char, Pool::Script> name;
    Vector<char, Pool::Script> client;

    bool waits() const { return !held && notice == LockNotice::None; }
};

struct BroadcastRegistration {
    ScriptDocument& owner;
    u32 id;
    Vector<char, Pool::Script> name;
    js::Global callback;
};

struct BroadcastDelivery {
    BroadcastRegistration* target;
    Vector<u8, Pool::Script> bytes;
};

void ScriptDocument::storageKey(Vector<char, Pool::Network>& key) const
{
    net::serializeOrigin(m_host->scriptOriginUrl(), key);
    if (!m_host->scriptCrossSiteCookies())
        return;
    const auto& top = m_host->scriptTopOrigin();
    StringView site = net::registrableDomain(top.hostname());
    if (site.isEmpty())
        site = top.hostname();
    const StringView parts[] = { "^", top.scheme(), "://", site };
    for (StringView part : parts)
        key.append(part.data(), part.length());
}

const char* ScriptDocument::storageProfile() const
{
    const char* profile = m_host->scriptPrivateProfile();
    return profile ? profile : m_runtime.profile();
}

bool ScriptDocument::sharesStorage(const ScriptDocument& other) const
{
    return sharesOrigin(other) && storageProfile() == other.storageProfile() && net::isSameSite(m_host->scriptTopOrigin(), other.m_host->scriptTopOrigin())
        && m_host->scriptCrossSiteCookies() == other.m_host->scriptCrossSiteCookies();
}

u32 ScriptDocument::runningSession(ScriptRuntime& runtime)
{
    for (const ScriptDocument* document : runtime.m_windowDocuments) {
        if (!document->m_context)
            continue;
        auto* context = js::entryContext(document->m_context);
        auto* running = context ? static_cast<ScriptDocument*>(js::contextOpaque(context)) : nullptr;
        return running ? running->m_host->scriptSession() : 0;
    }
    return 0;
}

bool ScriptDocument::broadcastActive()
{
    return m_host->scriptBroadcastActive();
}

js::Value ScriptDocument::requestLock(int count, js::Value* arguments)
{
    enum : u32 { Exclusive = 1, IfAvailable = 2, Steal = 4 };
    u32 worker = 0, id = 0, flags = 0;
    if (count < 5 || js::toUint32(m_context, &worker, arguments[0]) < 0 || js::toUint32(m_context, &id, arguments[1]) < 0
        || js::toUint32(m_context, &flags, arguments[3]) < 0)
        return js::kException;
    size_t nameLength = 0, clientLength = 0;
    const char* name = js::toCStringLen2(m_context, &nameLength, arguments[2], true);
    if (!name)
        return js::kException;
    const char* client = js::toCStringLen(m_context, &clientLength, arguments[4]);
    if (!client) {
        js::freeCString(m_context, name);
        return js::kException;
    }
    auto& requests = m_runtime.m_lockRequests;
    auto* request = constructAt<LockRequest>(memory::allocate(Pool::Script, sizeof(LockRequest)),
        LockRequest { *this, worker, id, (flags & Exclusive) != 0, false, LockNotice::None, 0, {}, {} });
    request->name.append(name, nameLength);
    request->client.append(client, clientLength);
    js::freeCString(m_context, name);
    js::freeCString(m_context, client);
    Vector<LockRequest*, Pool::Script> related;
    if (flags & Steal)
        requests.insert(0, request);
    else
        requests.push(request);
    for (LockRequest* other : requests) {
        if (StringView(other->name.data(), other->name.size()) != StringView(request->name.data(), request->name.size()) || !sharesStorage(other->owner))
            continue;
        if ((flags & Steal) && other->held) {
            other->held = false;
            notifyLock(*other, LockNotice::Stolen);
        }
        related.push(other);
    }
    settleLocks(related.data(), related.size());
    if ((flags & IfAvailable) && !request->held)
        notifyLock(*request, LockNotice::Unavailable);
    scheduleLockNotice(m_runtime);
    return js::kUndefined;
}

js::Value ScriptDocument::queryLocks()
{
    js::Value result = js::newArray(m_context);
    u32 index = 0;
    for (const LockRequest* request : m_runtime.m_lockRequests) {
        if ((!request->held && !request->waits()) || !sharesStorage(request->owner))
            continue;
        const js::Value values[] {
            js::newStringLen(m_context, request->name.data(), request->name.size()),
            js::newBool(m_context, request->exclusive),
            js::newStringLen(m_context, request->client.data(), request->client.size()),
            js::newBool(m_context, request->held),
        };
        js::Value entry = js::newArrayFrom(m_context, 4, values);
        if (js::isException(entry) || js::setElement(m_context, result, index++, entry) < 0)
            return js::kException;
    }
    return result;
}

void ScriptDocument::notifyLock(LockRequest& request, LockNotice notice)
{
    request.notice = notice;
    request.turn = ++request.owner.m_runtime.m_lockNotices;
}

void ScriptDocument::settleLocks(LockRequest* const* requests, usize count)
{
    bool shared = false, exclusive = false;
    for (usize index = 0; index < count; ++index) {
        shared = shared || (requests[index]->held && !requests[index]->exclusive);
        exclusive = exclusive || (requests[index]->held && requests[index]->exclusive);
    }
    for (usize index = 0; index < count && !exclusive; ++index) {
        LockRequest& request = *requests[index];
        if (!request.waits())
            continue;
        if (request.exclusive && shared)
            return;
        request.held = true;
        notifyLock(request, LockNotice::Granted);
        shared = !request.exclusive;
        exclusive = request.exclusive;
    }
}

void ScriptDocument::removeLock(ScriptRuntime& runtime, usize index)
{
    LockRequest* request = runtime.m_lockRequests[index];
    runtime.m_lockRequests.remove(index);
    Vector<LockRequest*, Pool::Script> related;
    for (LockRequest* other : runtime.m_lockRequests) {
        if (StringView(other->name.data(), other->name.size()) == StringView(request->name.data(), request->name.size()) && request->owner.sharesStorage(other->owner))
            related.push(other);
    }
    settleLocks(related.data(), related.size());
    destroyAt(request);
    memory::deallocate(Pool::Script, request, sizeof(LockRequest));
}

void ScriptDocument::releaseLock(u32 worker, u32 id)
{
    auto& requests = m_runtime.m_lockRequests;
    for (usize index = 0; index < requests.size(); ++index) {
        if (&requests[index]->owner == this && requests[index]->worker == worker && requests[index]->id == id) {
            removeLock(m_runtime, index);
            break;
        }
    }
    scheduleLockNotice(m_runtime);
}

void ScriptDocument::releaseWorkerLocks(u32 worker)
{
    auto& requests = m_runtime.m_lockRequests;
    for (usize index = requests.size(); index-- > 0;) {
        if (&requests[index]->owner == this && requests[index]->worker == worker)
            removeLock(m_runtime, index);
    }
    scheduleLockNotice(m_runtime);
}

void ScriptDocument::releaseLocks()
{
    auto& requests = m_runtime.m_lockRequests;
    for (usize index = requests.size(); index-- > 0;) {
        if (&requests[index]->owner == this)
            removeLock(m_runtime, index);
    }
    scheduleLockNotice(m_runtime);
}

void ScriptDocument::scheduleLockNotice(ScriptRuntime& runtime)
{
    LockRequest* waiting = nullptr;
    for (LockRequest* request : runtime.m_lockRequests) {
        if (request->notice != LockNotice::None) {
            waiting = request;
            break;
        }
    }
    if (waiting && !runtime.m_lockTimer.isValid()) {
        runtime.m_lockLoop = &waiting->owner.m_host->scriptNetwork().loop;
        runtime.m_lockTimer = runtime.m_lockLoop->schedule(0, &deliverLockNotice, &runtime);
    } else if (!waiting && runtime.m_lockTimer.isValid()) {
        runtime.m_lockLoop->cancel(runtime.m_lockTimer);
        runtime.m_lockTimer = net::TimerId();
    }
}

void ScriptDocument::deliverLockNotice(void* opaque)
{
    auto& runtime = *static_cast<ScriptRuntime*>(opaque);
    runtime.m_lockTimer = net::TimerId();
    js::Scope scope(runtime.raw());
    const auto& requests = runtime.m_lockRequests;
    usize position = requests.size();
    for (usize index = 0; index < requests.size(); ++index) {
        if (requests[index]->notice != LockNotice::None && (position == requests.size() || requests[index]->turn < requests[position]->turn))
            position = index;
    }
    if (position == requests.size())
        return;
    LockRequest* request = requests[position];
    ScriptDocument& owner = request->owner;
    js::Context* context = owner.m_context;
    js::Value arguments[] { js::newUint32(context, request->worker), js::newUint32(context, request->id),
        js::newUint32(context, static_cast<u32>(request->notice)) };
    request->notice = LockNotice::None;
    if (!request->held)
        removeLock(runtime, position);
    scheduleLockNotice(runtime);
    runtime.beginInterruptibleTask(owner.m_host->scriptNetwork().loop);
    js::Value result = js::call(context, owner.m_receiveLock, js::kUndefined, 3, arguments);
    runtime.endTask();
    if (js::isException(result))
        owner.report("lock");
    owner.afterTask();
}

js::Value ScriptDocument::openBroadcast(js::Value name, js::Value callback)
{
    auto& runtime = m_runtime;
    if (m_host->scriptOpaqueOrigin() || (m_host->scriptOriginUrl().scheme() != "http" && m_host->scriptOriginUrl().scheme() != "https")
        || (m_host->scriptTopOrigin().scheme() != "http" && m_host->scriptTopOrigin().scheme() != "https"))
        return js::newUint32(m_context, 0);
    if (runtime.m_broadcastChannels.size() >= 256 || !runtime.m_nextBroadcastId)
        return js::throwDOMException(m_context, "QuotaExceededError", "Too many broadcast channels");
    size_t size = 0;
    const char* chars = js::toCStringLen2(m_context, &size, name, true);
    if (!chars)
        return js::kException;
    if (size > 65536) {
        js::freeCString(m_context, chars);
        return js::throwDOMException(m_context, "QuotaExceededError", "Broadcast channel name is too long");
    }
    auto* channel = constructAt<BroadcastRegistration>(memory::allocate(Pool::Script, sizeof(BroadcastRegistration)),
        BroadcastRegistration { *this, runtime.m_nextBroadcastId++, {}, callback });
    channel->name.append(chars, size);
    js::freeCString(m_context, chars);
    runtime.m_broadcastChannels.push(channel);
    return js::newUint32(m_context, channel->id);
}

js::Value ScriptDocument::postBroadcast(u32 id, js::Value channelName, js::Value graph)
{
    size_t size = 0;
    u8* bytes = js::serialize(m_context, &size, graph);
    if (!bytes) {
        js::takeException(m_context);
        return js::throwDOMException(m_context, "DataCloneError", "The broadcast message could not be cloned");
    }
    if (!broadcastActive() || !id) {
        js::release(bytes);
        return js::kUndefined;
    }
    size_t nameSize = 0;
    const char* chars = js::toCStringLen2(m_context, &nameSize, channelName, true);
    if (!chars) {
        js::release(bytes);
        return js::kException;
    }
    auto& runtime = m_runtime;
    Vector<BroadcastRegistration*, Pool::Script> targets;
    StringView name(chars, nameSize);
    for (auto* channel : runtime.m_broadcastChannels) {
        auto& other = channel->owner;
        if (channel->id != id && name == StringView(channel->name.data(), channel->name.size())
            && sharesStorage(other) && other.broadcastActive())
            targets.push(channel);
    }
    js::freeCString(m_context, chars);
    const usize deliveryBytes = size + sizeof(BroadcastDelivery);
    if (size > WorkerThread::maximumMessage || (targets.size() && deliveryBytes > (WorkerThread::maximumQueued - runtime.m_broadcastBytes) / targets.size())) {
        js::release(bytes);
        return js::throwDOMException(m_context, "QuotaExceededError", "The broadcast message queue is full");
    }
    for (auto* target : targets) {
        auto* delivery = constructAt<BroadcastDelivery>(memory::allocate(Pool::Script, sizeof(BroadcastDelivery)), BroadcastDelivery { target, {} });
        delivery->bytes.append(bytes, size);
        runtime.m_broadcastQueue.push(delivery);
        runtime.m_broadcastBytes += deliveryBytes;
    }
    js::release(bytes);
    scheduleBroadcast(runtime);
    return js::kUndefined;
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
    js::Scope scope(runtime.raw());
    runtime.m_broadcastLoop = nullptr;
    if (runtime.m_broadcastQueue.isEmpty())
        return;
    auto* delivery = runtime.m_broadcastQueue.first();
    runtime.m_broadcastQueue.remove(0);
    auto* channel = delivery->target;
    auto& owner = channel->owner;
    if (owner.broadcastActive()) {
        auto* context = owner.m_context;
        js::Value callback = channel->callback;
        runtime.beginInterruptibleTask(owner.m_host->scriptNetwork().loop);
        js::Value value = js::deserialize(context, delivery->bytes.data(), delivery->bytes.size());
        bool failed = js::isException(value);
        if (failed) {
            js::takeException(context);
            value = js::kUndefined;
        }
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(owner.m_host->scriptOriginUrl(), origin);
        js::Value arguments[] = { js::newBool(context, failed), value, js::newStringLen(context, origin.data(), origin.size()) };
        releaseBroadcastDelivery(runtime, delivery);
        js::Value result = js::call(context, callback, js::kUndefined, 3, arguments);
        runtime.endTask();
        if (js::isException(result))
            owner.report("broadcast message");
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
        channel->callback.reset();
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

ScriptDocument* ScriptDocument::elementOwner(js::Context* context, js::Value object, dom::Element*& element)
{
    auto& runtime = *static_cast<ScriptRuntime*>(js::runtimeOpaque(js::runtimeOf(context)));
    const auto* wrapper = static_cast<Wrapper*>(js::opaque(object, runtime.classId(ScriptClass::Node)));
    if (!wrapper || !wrapper->owner || !dom::isElement(wrapper->node))
        return nullptr;
    element = dom::asElement(wrapper->node);
    return wrapper->owner;
}

const Vector<dom::Element*, Pool::Script>& ScriptDocument::formControls(dom::Element* form)
{
    const u32 version = lxb_dom_mutation_version(true);
    if (m_listedForm == form && m_listedVersion == version)
        return m_formControls;
    m_listedForm = form;
    m_listedVersion = version;
    m_formControls.clear();
    m_formImages.clear();
    const dom::Document& document = m_host->scriptDocument();
    dom::Node* root = dom::treeRoot(dom::asNode(form));
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        auto* element = dom::asElement(node);
        const bool image = dom::isHtml(element) && dom::tagId(element) == LXB_TAG_IMG;
        if ((image || dom::isListedControl(element)) && dom::formOwner(document, element) == form)
            (image ? m_formImages : m_formControls).push(element);
    }
    return m_formControls;
}

static bool isImageButton(dom::Element* element)
{
    return dom::tagId(element) == LXB_TAG_INPUT && dom::attribute(element, "type").equalsIgnoringAsciiCase("image");
}

int ScriptDocument::findFormProperty(js::Context* context, js::Value object, js::Key key, js::Property* property)
{
    dom::Element* form = nullptr;
    auto* owner = elementOwner(context, object, form);
    if (!owner)
        return 0;
    const auto& controls = owner->formControls(form);
    u32 index = 0;
    js::Value value = js::kUndefined;
    int flags = js::kConfigurable;
    if (js::isArrayIndex(context, &index, key)) {
        dom::Element* found = nullptr;
        for (dom::Element* control : controls) {
            if (!isImageButton(control) && !index--) {
                found = control;
                break;
            }
        }
        if (!found)
            return 0;
        value = owner->wrap(dom::asNode(found));
        flags |= js::kEnumerable;
    } else {
        if (controls.isEmpty() && owner->m_formImages.isEmpty())
            return 0;
        js::Value name = js::keyToValue(context, key);
        if (js::isException(name))
            return -1;
        size_t length = 0;
        const char* text = js::isString(name) ? js::toCStringLen(context, &length, name) : nullptr;
        if (!text)
            return 0;
        dom::Element* found = nullptr;
        u32 matches = 0;
        const Vector<dom::Element*, Pool::Script>* const lists[] = { &controls, &owner->m_formImages };
        for (const auto* candidates : lists) {
            for (dom::Element* control : *candidates) {
                const StringView wanted(text, length);
                if (length && (dom::attribute(control, "id") == wanted || dom::attribute(control, "name") == wanted)
                    && (candidates != &controls || !isImageButton(control))) {
                    found = found ? found : control;
                    ++matches;
                }
            }
            if (found)
                break;
        }
        js::freeCString(context, text);
        if (!found)
            return 0;
        if (matches == 1 || !js::isFunction(context, owner->m_namedControls)) {
            value = owner->wrap(dom::asNode(found));
        } else {
            js::Value arguments[] = { object, name };
            value = js::call(context, owner->m_namedControls, js::kUndefined, 2, arguments);
        }
    }
    if (js::isException(value))
        return -1;
    if (property)
        *property = { flags, value, js::kUndefined, js::kUndefined };
    return 1;
}

int ScriptDocument::listFormProperties(js::Context* context, js::Value object, Vector<js::PropertyName>& names)
{
    dom::Element* form = nullptr;
    auto* owner = elementOwner(context, object, form);
    u32 index = 0;
    if (owner) {
        for (dom::Element* control : owner->formControls(form)) {
            if (!isImageButton(control))
                names.push({ true, js::newKeyUint32(context, index++) });
        }
    }
    return 0;
}

int ScriptDocument::reservesFormProperty(js::Context* context, js::Value object, js::Key key)
{
    u32 index;
    return js::isArrayIndex(context, &index, key) ? 1 : findFormProperty(context, object, key, nullptr);
}

int ScriptDocument::findOption(js::Context* context, js::Value object, js::Key key, js::Property* property)
{
    u32 index = 0;
    dom::Element* select = nullptr;
    auto* owner = js::isArrayIndex(context, &index, key) ? elementOwner(context, object, select) : nullptr;
    if (!owner)
        return 0;
    dom::Element* option = dom::nextOption(select, nullptr);
    while (option && index--)
        option = dom::nextOption(select, option);
    if (!option)
        return 0;
    js::Value value = owner->wrap(dom::asNode(option));
    if (js::isException(value))
        return -1;
    if (property)
        *property = { js::kConfigurable | js::kEnumerable | js::kWritable, value, js::kUndefined, js::kUndefined };
    return 1;
}

int ScriptDocument::listOptions(js::Context* context, js::Value object, Vector<js::PropertyName>& names)
{
    dom::Element* select = nullptr;
    if (!elementOwner(context, object, select))
        return 0;
    u32 index = 0;
    for (dom::Element* option = dom::nextOption(select, nullptr); option; option = dom::nextOption(select, option))
        names.push({ true, js::newKeyUint32(context, index++) });
    return 0;
}

int ScriptDocument::reservesOption(js::Context* context, js::Value, js::Key key)
{
    u32 index;
    return js::isArrayIndex(context, &index, key);
}

int ScriptDocument::assignOption(js::Context* context, js::Value object, js::Key key, js::Value value)
{
    u32 index;
    dom::Element* select = nullptr;
    auto* owner = js::isArrayIndex(context, &index, key) ? elementOwner(context, object, select) : nullptr;
    if (!owner || !js::isFunction(context, owner->m_assignOption))
        return 0;
    js::Value arguments[] = { object, js::newUint32(context, index), value };
    return js::isException(js::call(context, owner->m_assignOption, js::kUndefined, 3, arguments)) ? -1 : 1;
}

bool ScriptDocument::registerClasses(ScriptRuntime& runtime)
{
    static constexpr js::Exotic formProperties {
        .find = &findFormProperty,
        .names = &listFormProperties,
        .reserves = &reservesFormProperty,
        .refusal = "Cannot define a form element",
        .indexed = true,
    };
    static constexpr js::Exotic options {
        .find = &findOption,
        .names = &listOptions,
        .reserves = &reservesOption,
        .assign = &assignOption,
        .refusal = "Cannot define an option",
        .indexed = true,
        .named = false,
    };
    js::Runtime* raw = runtime.raw();
    const auto assign = [&](ScriptClass kind, js::ClassId id) { runtime.m_classes[static_cast<u32>(kind)] = id; };
    assign(ScriptClass::Node, js::newClass(raw, { "Node", nullptr, nullptr, 1 }));
    const js::ClassId node = runtime.classId(ScriptClass::Node);
    assign(ScriptClass::FormNode, js::newClass(raw, { "Node", nullptr, &formProperties, 1, node }));
    assign(ScriptClass::SelectNode, js::newClass(raw, { "Node", nullptr, &options, 1, node }));
    assign(ScriptClass::BlobUrl, js::newClass(raw, { "BlobUrlReference", [](js::Runtime*, void* opaque) {
        auto entry = Ref<net::BlobUrlEntry>::adopt(static_cast<net::BlobUrlEntry*>(opaque));
    } }));
    assign(ScriptClass::WindowProperties, js::newClass(raw, { "WindowProperties", nullptr, &kWindowProperties, 1 }));
    assign(ScriptClass::NodeCollection, NodeCollection::registerClass(raw, true));
    assign(ScriptClass::NodeList, NodeCollection::registerClass(raw, false));
    assign(ScriptClass::CanvasPath, CanvasPath::registerClass(raw));
    assign(ScriptClass::CanvasQueue, CanvasQueue::registerClass(raw));
    assign(ScriptClass::TextDecoder, TextDecoderState::registerClass(raw));
    assign(ScriptClass::Compression, CompressionState::registerClass(raw));
    assign(ScriptClass::GraphicsContext, webgl::registerClass(raw));
    js::ModuleLoader loader;
    loader.normalize = &normalizeModule;
    loader.load = &loadModule;
    loader.import = &importModule;
    loader.meta = &prepareMeta;
    js::setModuleLoader(raw, loader);
    return true;
}

js::Context* ScriptDocument::newWindowContext()
{
    Vector<char, Pool::Network> origin;
    describeOrigin(origin);
    if (!origin.isEmpty()) {
        char group[24];
        origin.append(group, static_cast<usize>(snprintf(group, sizeof(group), " %llu", static_cast<unsigned long long>(m_host->scriptWindowGroup()))));
    }
    js::Scope scope(m_runtime.raw());
    return js::newWindowContext(m_runtime.raw(), this, m_runtime.keptWindow(m_frameId), StringView(origin.data(), origin.size()));
}

ScriptDocument::ScriptDocument(ScriptRuntime& runtime, ScriptHost& host)
    : m_runtime(runtime)
    , m_host(&host)
    , m_timeOrigin(host.scriptNavigationTiming().start)
    , m_epochTimeOrigin(host.scriptNavigationTiming().timeOrigin)
{
    m_frameId = host.scriptContextId();
    js::Runtime* raw = runtime.raw();
    if (!raw)
        return;
    m_context = newWindowContext();
    if (!m_context)
        return;
    js::Scope scope(m_context);
    {
        js::Value sample = js::newError(m_context);
        js::Value prototype = js::prototypeOf(m_context, sample);
        js::Key atom = js::newKey(m_context, "stack");
        js::Property descriptor;
        if (js::isObject(prototype) && js::ownProperty(m_context, &descriptor, prototype, atom) > 0) {
            if (descriptor.flags & js::kAccessor)
                m_errorStackGetter = descriptor.getter;
        }
    }
    runtime.m_windowDocuments.push(this);
    m_serial = ++runtime.m_documentSerial;
    subscribeToNodeRelease();
    js::Value native = js::newObject(m_context);
    for (int operation = 0; operation < kOperationCount; ++operation)
        js::setProperty(m_context, native, kOperationNames[operation], js::newFunctionMagic(m_context, &nativeCall, kOperationNames[operation], 0, operation));
    runtime.installSharedKeys(m_context, native);
    js::setProperty(m_context, native, "nodeAccessors", createNodeAccessors(m_context));
    js::setProperty(m_context, native, "collections", NodeCollection::createBindings(m_context));
    js::Value global = js::globalObject(m_context);
    js::setProperty(m_context, global, "__mh", native);
    m_window = global;
    auto* entry = m_runtime.m_proxyCaller;
    m_runtime.m_proxyCaller = this;
    const bool starting = m_runtime.m_startingDocument;
    m_runtime.m_startingDocument = true;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    js::Value result = js::evaluate(m_context, kPrelude, strlen(kPrelude), "matterhorn:prelude", true);
    if (!js::isException(result)) {
        wasm::installWebAssembly(m_context);
        net::installRealtimeApis(m_context, this, result);
        audio::installWebAudioAndMse(m_context, result);
        if (!host.scriptOpaqueOrigin() && net::isPotentiallyTrustworthy(host.scriptOriginUrl())) {
            Vector<char, Pool::Network> origin;
            storageKey(origin);
            installCacheStorage(m_context, storageProfile(), StringView(origin.data(), origin.size()), result);
        }
        crypto::installWebCrypto(m_context, result, host.scriptSecureContext());
    }
    m_runtime.endTask();
    if (js::isException(result))
        report("prelude");
    {
        js::Value proxy = windowProxy(m_frameId);
        if (!js::isException(proxy)) {
            m_window = proxy;
            js::Value arguments[] { proxy, proxy, proxy, js::kNull };
            js::call(m_context, m_frameBinding, js::kUndefined, 4, arguments);
        } else {
            report("window proxy");
        }
    }
    m_runtime.m_proxyCaller = entry;
    m_runtime.m_startingDocument = starting;
    afterTask();
}

ScriptDocument::~ScriptDocument()
{
    m_host->scriptDocument().setParserElementHook(nullptr, nullptr);
    m_host->scriptDocument().setFormStateResolver(nullptr, nullptr);
    m_indexedDB.release();
    if (!m_context)
        return;
    destroyContext();
    m_runtime.scheduleClosedPages(m_host->scriptNetwork().loop);
}

void ScriptDocument::destroyContext()
{
    leaveWindow();
    js::Scope scope(m_runtime.raw());
    if (device::Binding* devices = m_devices) {
        m_devices = nullptr;
        device::Binding::destroy(devices);
    }
    media::destroyMseSessions(m_context);
    webgl::destroyContexts(m_context);
    net::cleanupRealtimeApis(m_context);
    releaseLocks();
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
    m_storageReceiver.reset();
    releaseWebStorage(m_localStorage);
    m_host->scriptNetwork().blobUrls.removeOwner(this);
    net::EventLoop& loop = m_host->scriptNetwork().loop;
    loop.cancel(m_rejectionTimer);
    loop.cancel(m_releaseTimer);
    reportNodeMemory(0);
    loop.cancel(m_deferredTick);
    m_host->scriptDocument().setNodeReleaseHooks(dom::NodeReleaseOwner::Script, {});
    m_rejections.clear();
    m_rejectionHandler = js::kUndefined;
    m_errorReporter = js::kUndefined;
    for (Timer* timer : m_timers) {
        loop.cancel(timer->timer);
        timer->callback.reset();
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
    while (Wrapper* wrapper = m_firstWrapper) {
        js::setOpaque(wrapper->object, nullptr);
        unlinkWrapper(wrapper);
        destroyWrapper(wrapper);
    }
    NodeCollection::forgetDocument(m_runtime, *this);
    for (js::ObjectKind& kind : m_typeKinds)
        kind.reset();
    m_memberFallbacks.clear();
    m_htmlKinds.clear();
    m_dashedKind.reset();
    m_shadowKind.reset();
    if (m_inertParser)
        lxb_html_parser_unref(m_inertParser);
    m_inertDocuments.forEach([](dom::Node* node, bool) {
        auto* inert = lxb_html_interface_document(node);
        if (auto* parser = inert->dom_document.parser) {
            inert->dom_document.parser = nullptr;
            lxb_html_parser_unref(static_cast<lxb_html_parser_t*>(parser));
        }
        lxb_html_document_destroy(inert);
    });
    m_inertDocuments.clear();
    m_nodeDocuments.clear();
    m_performanceRecord.reset();
    m_dispatcher.reset();
    m_prototypeFor.reset();
    m_setCurrentScript.reset();
    m_formState.reset();
    m_touchDispatcher.reset();
    m_realm.reset();
    m_windowActivity.reset();
    m_host->scriptDocument().setMediaElementHook(nullptr, nullptr);
    m_mediaElementsCallback.reset();
    m_host->scriptDocument().setDetailsHook(nullptr, nullptr);
    m_parsedDetailsCallback.reset();
    m_parsedDetails.clear();
    m_customElement.reset();
    m_hrefValue.reset();
    m_customAttributeChanged.reset();
    m_reactionFailed.reset();
    m_elementReactions.clear();
    m_namedControls.reset();
    m_assignOption.reset();
    m_geometryChanged.reset();
    m_fontFacesChanged.reset();
    m_parserMoved.reset();
    m_documentBinding.reset();
    m_controlAction.reset();
    m_moduleControl.reset();
    m_moduleResolve.reset();
    m_moduleImport.reset();
    m_frameProxy.reset();
    m_frameBinding.reset();
    m_window.reset();
    m_prepareWindowMessage.reset();
    m_receiveWindowMessage.reset();
    m_windowMessageException.reset();
    m_departPorts.reset();
    m_receiveLock.reset();
    m_receivePortPacket.reset();
    m_errorStackGetter.reset();
    for (CompiledModule& module : m_modules)
        module.code.reset();
    js::freeContext(m_context);
    m_context = nullptr;
}

void ScriptDocument::watchDocument()
{
    auto& document = m_host->scriptDocument();
    document.setParserElementHook(&parserElement, this);
    document.setFormStateResolver(&resolveFormState, this);
    if (js::isFunction(m_context, m_parsedDetailsCallback))
        document.setDetailsHook(&noteParsedDetails, this);
    if (js::isFunction(m_context, m_mediaElementsCallback))
        document.setMediaElementHook(&queueMediaElementsCallback, this);
    subscribeToNodeRelease();
}

void ScriptDocument::ignoreDocument()
{
    auto& document = m_host->scriptDocument();
    document.setParserElementHook(nullptr, nullptr);
    document.setFormStateResolver(nullptr, nullptr);
    document.setDetailsHook(nullptr, nullptr);
    document.setMediaElementHook(nullptr, nullptr);
    document.setNodeReleaseHooks(dom::NodeReleaseOwner::Script, {});
}

void ScriptDocument::replaceHost(ScriptHost& host)
{
    js::Scope scope(m_context);
    auto* previousDocument = m_host->scriptDocument().root();
    for (Wrapper* wrapper = m_firstWrapper; wrapper; wrapper = wrapper->next) {
        auto* node = wrapper->node;
        if (node->type != LXB_DOM_NODE_TYPE_DOCUMENT && !m_nodeDocuments.contains(node))
            setOwner(node, previousDocument);
    }
    ignoreDocument();
    m_host->scriptNetwork().loop.cancel(m_releaseTimer);
    m_releaseTimer = {};
    m_releasingNodes = false;
    m_releaseIsUrgent = false;
    m_memoryAfterRelease = 0;
    m_keepsFormerNodes = true;
    m_host = &host;
    watchDocument();
    js::Value result = js::call(m_context, m_documentBinding, js::kUndefined, 0, nullptr);
    if (js::isException(result))
        report("document binding");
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

void ScriptDocument::describeOrigin(Vector<char, Pool::Network>& origin) const
{
    if (m_host->scriptOpaqueOrigin()) {
        if (const u64 id = m_host->scriptOpaqueOriginId()) {
            char text[32];
            origin.append(text, static_cast<usize>(snprintf(text, sizeof(text), "opaque %llu", static_cast<unsigned long long>(id))));
        }
        return;
    }
    const auto& url = m_host->scriptOriginUrl();
    if (url.scheme() == "http" || url.scheme() == "https")
        net::serializeOrigin(url, origin);
}

js::Value ScriptDocument::proxyCall(js::Context* context, js::Value, int count, js::Value* arguments, int operation)
{
    auto* runtime = static_cast<ScriptRuntime*>(js::runtimeOpaque(js::runtimeOf(context)));
    auto* entry = js::callingContext(context, runtime->m_windowProxyContext);
    auto* caller = entry ? static_cast<ScriptDocument*>(js::contextOpaque(entry)) : runtime->m_proxyCaller;
    if (operation == kReadsFormerWindow) {
        auto* reader = entry ? entry : caller ? caller->m_context : nullptr;
        if (!reader || count < 2)
            return js::kFalse;
        if (js::isStrictEqual(context, js::globalObject(reader), arguments[0]))
            return js::kTrue;
        Vector<char, Pool::Network> origin;
        if (caller)
            caller->describeOrigin(origin);
        return js::newBool(context, !origin.isEmpty() && js::isStrictEqual(context, js::newStringLen(context, origin.data(), origin.size()), arguments[1]));
    }
    if (!caller && operation == kRefuseAccess)
        return js::throwDOMException(context, "SecurityError", "Access to this window is restricted by its origin");
    if (!caller)
        return js::kUndefined;
    auto* previous = runtime->m_proxyCaller;
    runtime->m_proxyCaller = caller;
    js::Value result = caller->call(operation, count, arguments);
    runtime->m_proxyCaller = previous;
    return result;
}

js::Value ScriptDocument::windowProxy(u32 id, bool foreign)
{
    if (!m_runtime.m_windowProxyContext) {
        auto* context = js::newContext(m_runtime.raw(), nullptr);
        if (!context)
            return js::throwOutOfMemory(m_context);
        m_runtime.m_windowProxyContext = context;
        js::Value global = js::globalObject(context);
        js::Value native = js::newObject(context);
        const int operations[] { kFrameWindow, kFrameRelations, kFrameNavigate, kProxyNamedChild,
            kWindowAction, kWindowOpener, kProxyPostMessage, kWindowClosed, kRefuseAccess, kWindowOrigin, kReadsFormerWindow, kKeepsWindows, kWindowProxy };
        for (auto operation : operations)
            js::setProperty(context, native, kOperationNames[operation], js::newFunctionMagic(context, &proxyCall,
                kOperationNames[operation], 0, operation));
        js::setProperty(context, native, "createWindowProxy", js::newFunction(context,
            [](js::Context* context, js::Value, int count, js::Value* arguments) -> js::Value {
                if (count < 2)
                    return js::throwTypeError(context, "WindowProxy requires a target and handler");
                return js::newWindowProxy(context, arguments[0], arguments[1]);
            }, "createWindowProxy", 2));
        js::setProperty(context, global, "mh", native);
        static const char factory[] =
#include "window_proxy.inc"
        ;
        m_runtime.m_windowProxyFactory = js::evaluate(context, factory, sizeof(factory) - 1, "matterhorn:window-proxy", true);
        if (js::keepsWindows())
            js::setWindowGuard(m_runtime.raw(), js::property(context, m_runtime.m_windowProxyFactory, "guard"));
    }
    if (js::keepsWindows())
        return keptWindow(id, foreign);
    auto* previous = m_runtime.m_proxyCaller;
    m_runtime.m_proxyCaller = this;
    js::Value argument = js::newUint32(m_context, id);
    js::Value proxy = js::call(m_context, m_runtime.m_windowProxyFactory, js::kUndefined, 1, &argument);
    m_runtime.m_proxyCaller = previous;
    return proxy;
}

js::Value ScriptDocument::keptWindow(u32 id, bool foreign)
{
    if (id != m_frameId && !foreign) {
        bool attached = false;
        m_host->scriptFrameWindow(id, attached);
    }
    js::Value window = m_runtime.keptWindow(id);
    if (js::isObject(window))
        return window;
    window = id == m_frameId ? js::globalObject(m_context) : js::newWindow(m_runtime.raw());
    if (!js::isObject(window))
        return js::throwOutOfMemory(m_context);
    m_runtime.keepWindow(id, window);
    js::Value arguments[] { window, js::newUint32(m_context, id) };
    js::Value adopted = js::call(m_context, js::property(m_context, m_runtime.m_windowProxyFactory, "adopt"), js::kUndefined, 2, arguments);
    return js::isException(adopted) ? adopted : window;
}

js::Value ScriptDocument::windowView(u32 id)
{
    return windowProxy(id);
}

void ScriptDocument::configureFrame(ScriptDocument& parent, ScriptDocument& top, dom::Element* frame, u32 id)
{
    js::Scope scope(m_context);
    m_frameId = id;
    bool sameParent = sharesOrigin(parent);
    auto* entry = m_runtime.m_proxyCaller;
    m_runtime.m_proxyCaller = this;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    js::Value proxy = windowProxy(id);
    if (js::isException(proxy)) {
        report("frame window");
    } else {
        m_window = proxy;
        js::Value arguments[] = { proxy,
            sameParent ? parent.m_window.get() : windowView(parent.m_frameId),
            &parent == &top ? js::kUndefined : windowView(top.m_frameId),
            sameParent ? parent.wrap(dom::asNode(frame)) : js::kNull };
        js::Value result = js::call(m_context, m_frameBinding, js::kUndefined, 4, arguments);
        if (js::isException(result))
            report("frame binding");
    }
    m_runtime.endTask();
    m_runtime.m_proxyCaller = entry;
}

js::Value ScriptDocument::callWindowMessage(js::Context* context, js::Value, int count, js::Value* args, int, js::Value* data)
{
    if (!count)
        return js::throwTypeError(context, "Window.postMessage requires a message");
    js::Value parameters[] = { data[1], args[0], count > 1 ? args[1] : js::kUndefined, count > 2 ? args[2] : js::kUndefined };
    return js::call(context, data[0], js::kUndefined, 4, parameters);
}

js::Value ScriptDocument::postWindowMessage(js::Context* context, js::Value, int, js::Value* args)
{
    auto* owner = static_cast<ScriptDocument*>(js::contextOpaque(context));
    js::Context* callingContext = js::callingContext(context,
        static_cast<ScriptRuntime*>(js::runtimeOpaque(js::runtimeOf(context)))->m_windowProxyContext);
    auto* sender = callingContext ? static_cast<ScriptDocument*>(js::contextOpaque(callingContext)) : nullptr;
    if (!sender) {
        callingContext = js::entryContext(context);
        sender = callingContext ? static_cast<ScriptDocument*>(js::contextOpaque(callingContext)) : nullptr;
    }
    if (!owner)
        owner = sender;
    if (!owner || !sender)
        return js::kUndefined;
    u32 id = owner->m_frameId;
    if (!js::isUndefined(args[0]) && js::toUint32(context, &id, args[0]) < 0)
        return js::kException;
    bool attached = false;
    ScriptDocument* destination = owner->m_host->scriptFrameWindow(id, attached);
    const bool self = sender == destination;
    bool sameOrigin = destination && sender->sharesOrigin(*destination);
    ScriptDocument* errorRealm = sameOrigin ? destination : sender;
    js::Value parameters[] = { args[1], args[2], args[3], js::newBool(callingContext, self), errorRealm->m_windowMessageException };
    js::Value prepared = js::call(callingContext, sender->m_prepareWindowMessage, js::kUndefined, 5, parameters);
    if (js::isException(prepared) || self)
        return prepared;

    js::Value target = js::element(callingContext, prepared, 0);
    js::Value value = js::element(callingContext, prepared, 1);
    js::Value commit = js::element(callingContext, prepared, 2);
    js::Value endpoints = js::element(callingContext, prepared, 3);
    js::Value length = js::property(callingContext, endpoints, "length");
    u32 portCount = 0;
    int portStatus = js::toUint32(callingContext, &portCount, length);
    if (portStatus < 0)
        return js::kException;
    const bool linksPorts = portCount && !sameOrigin;

    Vector<char> expected;
    bool valid = sender->text(target, expected);
    size_t size = 0;
    u8* bytes = valid ? js::serialize(callingContext, &size, value) : nullptr;
    if (!bytes) {
        if (!valid)
            return js::kException;
        js::takeException(callingContext);
        return js::throwDOMException(errorRealm->m_context, "DataCloneError", "The window message could not be cloned");
    }
    auto& queue = sender->m_runtime;
    if (size > WorkerThread::maximumMessage || queue.m_windowMessageBytes + size > WorkerThread::maximumQueued
        || queue.m_windowMessages.size() - queue.m_portPackets >= WorkerThread::maximumMessages) {
        js::release(bytes);
        return js::throwDOMException(callingContext, "QuotaExceededError", "The window message queue is full");
    }
    auto* message = createWindowMessage(*sender, bytes, size, false);
    if (!message) {
        js::release(bytes);
        return js::throwOutOfMemory(callingContext);
    }
    message->id = id;
    message->hasPorts = portCount != 0;
    message->linksPorts = linksPorts;
    message->targetSerial = destination ? destination->m_serial : 0;
    message->expected = move(expected);
    js::Value result = js::call(callingContext, commit, js::kUndefined, 0, nullptr);
    if (!js::isException(result) && linksPorts) {
        js::Value values[] = { js::newUint32(callingContext, message->targetSerial), endpoints };
        js::Value ports = js::call(callingContext, sender->m_departPorts, js::kUndefined, 2, values);
        for (u32 index = 0; index < portCount && !js::isException(ports); ++index) {
            u32 port = 0;
            if (js::toUint32(callingContext, &port, js::element(callingContext, ports, index)) < 0)
                ports = js::kException;
            message->linkedPorts.push(port);
        }
        result = ports;
    } else if (portCount) {
        message->endpoints = endpoints;
    }
    if (js::isException(result)) {
        releaseWindowMessage(message);
        return js::kException;
    }
    return js::kUndefined;
}

WindowMessage* ScriptDocument::createWindowMessage(ScriptDocument& sender, u8* bytes, usize size, bool portPacket)
{
    void* storage = memory::tryAllocate(Pool::Script, sizeof(WindowMessage));
    if (!storage)
        return nullptr;
    auto& queue = sender.m_runtime;
    auto* message = new (storage, PlacementTag {}) WindowMessage {
        queue, sender.m_host->scriptWindowGroup(), {}, 0, sender.m_frameId, sender.m_serial, bytes, size, portPacket
    };
    net::serializeOrigin(sender.m_host->scriptOriginUrl(), message->origin);
    queue.m_windowMessages.push(message);
    if (portPacket)
        ++queue.m_portPackets;
    else
        queue.m_windowMessageBytes += size;
    queue.m_windowMessageLoop = &sender.m_host->scriptNetwork().loop;
    message->timer = queue.m_windowMessageLoop->schedule(0, &deliverWindowMessage, message);
    return message;
}

js::Value ScriptDocument::sendPortPacket(int count, js::Value* arguments)
{
    u32 target = 0;
    if (count < 2 || js::toUint32(m_context, &target, arguments[0]) < 0)
        return js::kException;
    size_t size = 0;
    u8* bytes = js::serialize(m_context, &size, arguments[1]);
    if (!bytes)
        return js::kException;
    auto* message = createWindowMessage(*this, bytes, size, true);
    if (!message) {
        js::release(bytes);
        return js::throwOutOfMemory(m_context);
    }
    message->targetSerial = target;
    return js::kUndefined;
}

void ScriptDocument::deliverWindowMessage(void* opaque)
{
    auto* message = static_cast<WindowMessage*>(opaque);
    auto& queue = message->queue;
    message->timer = net::TimerId();
    js::Scope scope(queue.raw());
    ScriptDocument* destination = nullptr;
    for (auto* document : queue.m_windowDocuments) {
        if ((message->portPacket ? document->m_serial == message->targetSerial : document->m_frameId == message->id) && document->m_host->scriptWindowGroup() == message->group
            && document->m_host->scriptBroadcastActive()) {
            destination = document;
            break;
        }
    }
    if (destination && message->portPacket) {
        js::Context* context = destination->m_context;
        js::Value args[] = { js::newUint32(context, message->senderSerial), js::deserialize(context, message->bytes, message->size) };
        js::Value result = js::kException;
        if (!js::isException(args[1])) {
            destination->m_runtime.beginInterruptibleTask(destination->m_host->scriptNetwork().loop);
            result = js::call(context, destination->m_receivePortPacket, js::kUndefined, 2, args);
            destination->m_runtime.endTask();
        }
        if (js::isException(result))
            destination->report("port message");
    } else if (destination && (!message->linksPorts || destination->m_serial == message->targetSerial)) {
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(destination->m_host->scriptOriginUrl(), origin);
        StringView expected(message->expected.data(), message->expected.size());
        StringView sourceOrigin(message->origin.data(), message->origin.size());
        bool sameOrigin = sourceOrigin != "null" && sourceOrigin == StringView(origin.data(), origin.size());
        bool allowed = expected == "*" || (expected == "/" ? sameOrigin : expected == StringView(origin.data(), origin.size()));
        if (allowed && (!message->hasPorts || message->linksPorts || sameOrigin)) {
            platform::trace::Scope timing("js.message", destination->m_host->scriptTraceNavigation(), destination->m_host->scriptUrl().hostname());
            js::Context* context = destination->m_context;
            js::Value value = js::deserialize(context, message->bytes, message->size);
            bool failed = js::isException(value);
            if (failed) {
                js::takeException(context);
                value = js::kUndefined;
            }
            js::Value source = destination->windowView(message->sourceId);
            if (js::isException(source)) {
                js::takeException(context);
                source = js::kNull;
            }
            js::Value endpoints = message->endpoints;
            if (!message->hasPorts || message->linksPorts) {
                endpoints = js::newArray(context);
                for (u32 index = 0; index < message->linkedPorts.size(); ++index)
                    js::setElement(context, endpoints, index, js::newUint32(context, message->linkedPorts[index]));
            }
            js::Value args[] = { js::newBool(context, failed), value,
                js::newStringLen(context, message->origin.data(), message->origin.size()), source, endpoints,
                message->linksPorts ? js::newUint32(context, message->senderSerial) : js::kUndefined };
            destination->m_runtime.beginInterruptibleTask(destination->m_host->scriptNetwork().loop);
            js::Value result = js::call(context, destination->m_receiveWindowMessage, js::kUndefined, 6, args);
            destination->m_runtime.endTask();
            if (js::isException(result))
                destination->report("message");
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
    if (message->portPacket)
        --runtime.m_portPackets;
    else
        runtime.m_windowMessageBytes -= message->size;
    runtime.m_windowMessageLoop->cancel(message->timer);
    message->endpoints.reset();
    js::release(message->bytes);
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
    request->callback.reset();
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
    preparation->callback.reset();
    destroyAt(preparation);
    memory::deallocate(Pool::Script, preparation, sizeof(ModulePreparation));
}

void ScriptDocument::modulePrepared(void* opaque)
{
    auto* preparation = static_cast<ModulePreparation*>(opaque);
    ScriptDocument& self = *preparation->owner;
    js::Scope scope(self.m_context);
    js::Value callback = preparation->callback;
    preparation->callback = js::kUndefined;
    self.m_runtime.beginInterruptibleTask(self.m_host->scriptNetwork().loop);
    js::Value result = js::call(self.m_context, callback, js::kUndefined, 0, nullptr);
    self.m_runtime.endTask();
    if (js::isException(result))
        self.report("module preparation");
    self.afterTask();
}

char* ScriptDocument::normalizeModule(js::Context* context, const char* base, const char* name, js::Value attributes)
{
    auto* owner = static_cast<ScriptDocument*>(js::contextOpaque(context));
    if (!owner || !js::isFunction(context, owner->m_moduleResolve)) {
        js::throwReferenceError(context, "Module resolution is unavailable");
        return nullptr;
    }
    js::Value arguments[] = { js::newString(context, base), js::newString(context, name), attributes };
    js::Value value = js::call(context, owner->m_moduleResolve, js::kUndefined, 3, arguments);
    if (js::isException(value))
        return nullptr;
    const char* resolved = js::toCString(context, value);
    char* result = resolved ? strdup(resolved) : nullptr;
    if (resolved)
        js::freeCString(context, resolved);
    return result;
}

js::Value ScriptDocument::loadModule(js::Context* context, const char* name)
{
    auto* owner = static_cast<ScriptDocument*>(js::contextOpaque(context));
    if (owner) {
        if (const auto* index = owner->m_moduleIndices.find(StringView::fromCString(name)))
            return owner->m_modules[*index].code;
    }
    return js::throwReferenceError(context, "Module was not fetched: %s", name);
}

void ScriptDocument::prepareMeta(js::Context* context, const char* name, js::Value meta)
{
    auto* owner = static_cast<ScriptDocument*>(js::contextOpaque(context));
    const auto* index = owner ? owner->m_moduleIndices.find(StringView::fromCString(name)) : nullptr;
    if (!index)
        return;
    const auto& base = owner->m_modules[*index].base;
    js::Value identifier = js::newString(context, name);
    js::setProperty(context, meta, "url", owner->string(StringView(base.data(), base.size())));
    js::setProperty(context, meta, "resolve", js::newFunctionData(context, &resolveImportMeta, "resolve", 1, 0, 1, &identifier));
}

js::Value ScriptDocument::importModule(js::Context* context, const char* base, const char* name, js::Value attributes)
{
    auto* owner = static_cast<ScriptDocument*>(js::contextOpaque(context));
    if (!owner || !js::isFunction(context, owner->m_moduleImport))
        return js::throwReferenceError(context, "Module imports are unavailable");
    js::Value arguments[] = { js::newString(context, base), js::newString(context, name), attributes };
    js::Value result = js::call(context, owner->m_moduleImport, js::kUndefined, 3, arguments);
    return result;
}

js::Value ScriptDocument::resolveImportMeta(js::Context* context, js::Value, int count, js::Value* arguments, int, js::Value* data)
{
    auto* owner = static_cast<ScriptDocument*>(js::contextOpaque(context));
    if (!owner)
        return js::throwReferenceError(context, "Module resolution is unavailable");
    js::Value parameters[] = { data[0], count ? arguments[0] : js::kUndefined };
    js::Value result = js::call(context, owner->m_moduleResolve, js::kUndefined, 2, parameters);
    return result;
}

int ScriptDocument::moduleControl(dom::Element* element, const char* action, StringView source, StringView url, StringView base, bool credentials, bool cacheable)
{
    js::Scope scope(m_context);
    if (!m_context || !js::isFunction(m_context, m_moduleControl))
        return -1;
    js::Value arguments[] = { js::newString(m_context, action), wrap(dom::asNode(element)), string(source), string(url), string(base), js::newBool(m_context, credentials), js::newBool(m_context, cacheable) };
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result = js::call(m_context, m_moduleControl, js::kUndefined, 7, arguments);
    m_runtime.endTask();
    i32 status = -1;
    if (js::isException(result))
        report("module");
    else
        js::toInt32(m_context, &status, result);
    if (strcmp(action, "status") != 0)
        afterTask();
    return status;
}

void ScriptDocument::report(const char* origin, bool notifyPage)
{
    js::Value exception = js::takeException(m_context);
    if (js::isFunction(m_context, m_errorReporter) && notifyPage && !m_runtime.interruptionRequested(m_host->scriptSession())) {
        m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
        const js::Value reported = js::call(m_context, m_errorReporter, js::kUndefined, 1, &exception);
        m_runtime.endTask();
        if (!js::isException(reported))
            return;
        exception = js::takeException(m_context);
    }
    Vector<char> description;
    describe(exception, description);
    platform::trace::error(m_host->scriptTraceNavigation(), StringView(description.data(), description.size()));
    fprintf(stderr, "[script] %s: %.*s\n", origin, static_cast<int>(description.size()), description.data());
}

void ScriptDocument::trackPromiseRejection(js::Context* context, js::Value promise, js::Value reason, bool handled)
{
    auto* document = static_cast<ScriptDocument*>(js::contextOpaque(context));
    if (!document || !js::isFunction(context, document->m_rejectionHandler))
        return;
    if (handled) {
        for (usize index = 0; index < document->m_rejections.size(); ++index) {
            const Rejection& rejection = document->m_rejections[index];
            if (!rejection.handled && js::isSame(rejection.promise, promise)) {
                document->m_rejections.remove(index);
                return;
            }
        }
    }
    if (document->m_rejections.size() >= 1024)
        return;
    document->m_rejections.push({ promise, reason, handled });
    if (!document->m_rejectionTimer.isValid())
        document->m_rejectionTimer = document->m_host->scriptNetwork().loop.schedule(0, reportRejections, document);
}

void ScriptDocument::reportRejections(void* opaque)
{
    auto& document = *static_cast<ScriptDocument*>(opaque);
    document.m_rejectionTimer = {};
    js::Scope scope(document.m_context);
    auto rejections = move(document.m_rejections);
    js::Context* context = document.m_context;
    for (const Rejection& rejection : rejections) {
        js::Value arguments[] { rejection.promise, rejection.reason, js::newBool(context, rejection.handled) };
        document.m_runtime.beginTask(ScriptRuntime::kTaskBudget);
        js::Value result = js::call(context, document.m_rejectionHandler, js::kUndefined, 3, arguments);
        document.m_runtime.endTask();
        if (js::isException(result))
            document.report("promise rejection");
    }
    document.afterTask();
}

js::Value ScriptDocument::createDeviceLibrary(js::Value platform)
{
    if (!m_devices) {
        m_devices = device::Binding::create(m_context, *this, [](js::Context* context) -> device::Binding* {
            auto* document = static_cast<ScriptDocument*>(js::contextOpaque(context));
            return document ? document->m_devices : nullptr;
        });
    }
    return m_devices->createLibrary(platform);
}

void ScriptDocument::deviceActivityChanged()
{
    if (m_devices)
        m_devices->activityChanged();
}

void ScriptDocument::leaveWindow()
{
    if (m_discarded)
        return;
    m_discarded = true;
    m_runtime.m_windowsLeft = true;
    js::Scope scope(m_runtime.raw());
    for (ScriptDocument* document : m_runtime.m_windowDocuments) {
        if (js::isObject(document->m_windowActivity))
            js::setProperty(document->m_context, document->m_windowActivity, document == this ? "left" : "othersLeft", js::kTrue);
    }
}

void ScriptDocument::releaseWindow()
{
    if (!m_context || !js::keepsWindows())
        return;
    leaveWindow();
    js::releaseWindow(m_context);
}

void ScriptDocument::discard()
{
    leaveWindow();
    deviceActivityChanged();
}

net::EventLoop& ScriptDocument::deviceLoop()
{
    return m_host->scriptNetwork().loop;
}

device::FeatureMask ScriptDocument::deviceFeatures() const
{
    return m_host->scriptDeviceFeatures();
}

void ScriptDocument::deviceOrigin(Vector<char>& output) const
{
    const net::Url& top = m_host->scriptTopOrigin();
    if (top.scheme() == "file") {
        const StringView local = "file://";
        output.append(local.data(), local.length());
        return;
    }
    Vector<char, Pool::Network> origin;
    net::serializeOrigin(top, origin);
    output.append(origin.data(), origin.size());
}

StringView ScriptDocument::deviceAddress() const
{
    return m_host->scriptUrl().href();
}

bool ScriptDocument::deviceActive() const
{
    return !m_discarded && m_host->scriptVisible() && !m_host->scriptFrozen() && m_host->scriptBroadcastActive();
}

void ScriptDocument::deviceCall(js::Value function, int count, js::Value* arguments)
{
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result = js::call(m_context, function, js::kUndefined, count, arguments);
    m_runtime.endTask();
    if (js::isException(result))
        report("device");
    afterTask();
}

void ScriptDocument::afterTask()
{
    if (m_runtime.isRunning())
        return;
    platform::trace::Scope timing("js.microtasks", m_host->scriptTraceNavigation(), m_host->scriptUrl().hostname());
    m_runtime.runMicrotasks(m_host->scriptNetwork().loop);
}

js::Value ScriptDocument::postMiniAppEvent(js::Context* context, js::Value, int count, js::Value* args)
{
    if (!count || !js::isString(args[0]) || (count > 1 && !js::isUndefined(args[1]) && !js::isString(args[1])))
        return js::kUndefined;
    size_t nameLength = 0;
    const char* name = js::toCStringLen(context, &nameLength, args[0]);
    if (!name)
        return js::kException;
    bool valid = nameLength && nameLength <= kMaxMiniAppEventName;
    for (size_t i = 0; valid && i < nameLength; ++i) {
        const auto c = name[i];
        valid = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_';
    }
    if (valid) {
        auto& document = *static_cast<ScriptDocument*>(js::contextOpaque(context));
        if (count < 2 || js::isUndefined(args[1])) {
            document.m_host->scriptMiniAppEvent(StringView(name, nameLength), {});
        } else {
            size_t length = 0;
            const char* data = js::toCStringLen(context, &length, args[1]);
            if (!data) {
                js::freeCString(context, name);
                return js::kException;
            }
            if (length <= kMaxMiniAppEventPayload)
                document.m_host->scriptMiniAppEvent(StringView(name, nameLength), StringView(data, length));
            js::freeCString(context, data);
        }
    }
    js::freeCString(context, name);
    return js::kUndefined;
}

void ScriptDocument::installMiniAppBridge()
{
    js::Scope scope(m_context);
    js::Value proxy = js::newObject(m_context);
    if (js::isException(proxy)) {
        report("Mini App bridge");
        return;
    }
    js::Value post = js::newFunction(m_context, &postMiniAppEvent, "postEvent", 2);
    if (js::setProperty(m_context, proxy, "postEvent", post) < 0) {
        report("Mini App bridge");
        return;
    }
    js::Value global = js::globalObject(m_context);
    if (js::defineValue(m_context, global, "TelegramWebviewProxy", proxy, 0) < 0)
        report("Mini App bridge");
}

void ScriptDocument::receiveMiniAppEvent(StringView name, StringView json)
{
    js::Scope scope(m_context);
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value global = js::globalObject(m_context);
    js::Value proxy = js::property(m_context, global, "TelegramGameProxy");
    if (js::isObject(proxy)) {
        js::Value receive = js::property(m_context, proxy, "receiveEvent");
        if (js::isFunction(m_context, receive)) {
            Vector<char> buffer;
            buffer.append(json.data(), json.length());
            buffer.push('\0');
            js::Value args[] { string(name), json.isEmpty() ? js::kNull : js::parseJson(m_context, buffer.data(), json.length(), "Mini App event") };
            if (!js::isException(args[0]) && !js::isException(args[1])) {
                js::Value result = js::call(m_context, receive, proxy, 2, args);
                if (js::isException(result))
                    report("Mini App event");
            } else {
                report("Mini App event");
            }
        } else if (js::isException(receive)) {
            report("Mini App event receiver");
        }
    } else if (js::isException(proxy)) {
        report("Mini App event receiver");
    }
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
        || !m_runtime.profile() || !*m_runtime.profile() || m_host->scriptPrivateProfile() || m_host->scriptOpaqueOrigin())
        return;
    const u32 navigation = m_host->scriptTraceNavigation();
    if (!scriptDigest(*m_host, source.code.data(), length, source.name.data(), static_cast<int>(source.kind), source.digest)) {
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
    result.kind = js::CompileKind::Classic;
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

js::Value ScriptDocument::readPreparedScript(const PreparedScript& script)
{
    const u32 navigation = m_host->scriptTraceNavigation();
    const u64 start = platform::monotonicMicroseconds();
    const ScriptSource& source = script.source();
    js::CodeCache code { script.bytecode(), script.bytecodeSize() };
    js::Value result = js::compile(m_context, source.code.data(), source.length(), source.name.data(), source.kind, false, &code);
    if (js::isException(result))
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

js::Value ScriptDocument::readCachedScript(const ScriptSource& source)
{
    auto* cache = m_host->scriptNetwork().bytecodeCache;
    const u32 navigation = m_host->scriptTraceNavigation();
    const ScriptCacheName name(source.digest);
    const u64 readStart = platform::monotonicMicroseconds();
    auto* reader = cache->openEntry(name.view());
    if (!reader)
        return js::kUndefined;
    u8 tag[32];
    usize size = reader->bodyLength();
    bool validSize = size > sizeof(tag) && size <= kMaximumCachedScript;
    u8* bytes = validSize ? static_cast<u8*>(memory::tryAllocate(Pool::Script, size)) : nullptr;
    if (validSize && !bytes) {
        cache->closeEntry(reader);
        platform::trace::event("js.cache.memory_pressure", navigation, "bytes=%zu", size);
        return js::kUndefined;
    }
    bool valid = bytes && reader->read(bytes, size) == static_cast<isize>(size)
        && authenticateScript(source.cacheKey, source.digest, bytes + sizeof(tag), size - sizeof(tag), tag)
        && mbedtls_ct_memcmp(tag, bytes, sizeof(tag)) == 0;
    cache->closeEntry(reader);
    if (valid) {
        const u64 decodeStart = platform::monotonicMicroseconds();
        js::CodeCache code { bytes + sizeof(tag), size - sizeof(tag) };
        js::Value result = js::compile(m_context, source.code.data(), source.length(), source.name.data(), source.kind, false, &code);
        memory::deallocate(Pool::Script, bytes, size);
        if (!js::isException(result) && !code.rejected) {
            platform::trace::event("js.cache.hit", navigation, "bytes=%zu read_ms=%.1f decode_ms=%.1f", size,
                (decodeStart - readStart) / 1000.0, (platform::monotonicMicroseconds() - decodeStart) / 1000.0);
            return result;
        }
        if (js::isException(result))
            report("bytecode read", false);
    } else if (bytes) {
        memory::deallocate(Pool::Script, bytes, size);
    }
    platform::trace::event("js.cache.rejected", navigation, "bytes=%zu", size);
    cache->removeEntry(name.view());
    return js::kUndefined;
}
#endif

js::Value ScriptDocument::compileScript(const ScriptSource& source, const PreparedScript* prepared)
{
    if (prepared && prepared->bytecode()) {
        js::Value result = readPreparedScript(*prepared);
        if (!js::isException(result))
            return result;
        report("bytecode read", false);
    }
#if defined(__APPLE__)
    if (source.cacheable) {
        js::Value cached = readCachedScript(source);
        if (!js::isUndefined(cached))
            return cached;
    }
#endif
    js::Value result = js::compile(m_context, source.code.data(), source.length(), source.name.data(), source.kind);
#if defined(__APPLE__)
    if (!source.cacheable || js::isException(result))
        return result;
    size_t size = 0;
    u8* bytes = js::createCodeCache(m_context, &size, result);
    if (!bytes) {
        report("bytecode write", false);
        return result;
    }
    u8 tag[32];
    if (authenticateScript(source.cacheKey, source.digest, bytes, size, tag))
        storeCachedScript(source, tag, bytes, size);
    js::release(bytes);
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

bool ScriptDocument::evaluateUrl(StringView source, StringView url, Vector<char>& markup)
{
    markup.clear();
    evaluate(classicSource(source, url), nullptr, url, nullptr, &markup);
    if (markup.isEmpty())
        return false;
    markup.pop();
    return true;
}

void ScriptDocument::evaluate(const ScriptSource& source, const PreparedScript* prepared, StringView url, dom::Element* script, Vector<char>* markup)
{
    js::Scope scope(m_context);
    platform::trace::Scope timing("js.eval", m_host->scriptTraceNavigation(), url, true);
    if (!m_context)
        return;
    js::Value element = script ? wrap(dom::asNode(script)) : js::kNull;
    js::Value previous = js::kUndefined;
    if (js::isFunction(m_context, m_setCurrentScript))
        previous = js::call(m_context, m_setCurrentScript, js::kUndefined, 1, &element);
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result;
    {
        platform::trace::Scope compile("js.classic.compile", m_host->scriptTraceNavigation(), url);
        result = compileScript(source, prepared);
    }
    if (!js::isException(result)) {
        platform::trace::Scope execute("js.classic.execute", m_host->scriptTraceNavigation(), url);
        result = js::evaluateCompiled(m_context, result);
    }
    m_runtime.endTask();
    if (js::isException(result)) {
        report(source.name.data());
    } else if (markup && js::isString(result)) {
        if (text(result, *markup)) {
            for (usize index = 0; index + 2 < markup->size(); ++index) {
                if (static_cast<u8>((*markup)[index]) != 0xed || static_cast<u8>((*markup)[index + 1]) < 0xa0)
                    continue;
                memcpy(markup->data() + index, "\xef\xbf\xbd", 3);
                index += 2;
            }
            markup->push('\0');
        } else {
            report(source.name.data());
        }
    }
    if (js::isFunction(m_context, m_setCurrentScript)) {
        js::Value restored = js::isException(previous) ? js::kNull : previous;
        js::call(m_context, m_setCurrentScript, js::kUndefined, 1, &restored);
    }
    afterTask();
}

class EntryScope {
public:
    EntryScope(ScriptDocument*& entry, ScriptDocument* document)
        : m_entry(entry)
        , m_previous(entry)
    {
        entry = document;
    }
    ~EntryScope() { m_entry = m_previous; }

    EntryScope(const EntryScope&) = delete;
    EntryScope& operator=(const EntryScope&) = delete;

private:
    ScriptDocument*& m_entry;
    ScriptDocument* m_previous;
};

bool ScriptDocument::callDispatcher(js::Value target, const char* type, bool bubbles, bool cancelable,
    StringView animationName, double seconds, StringView pseudo, u32 animation, u32 animationEventKind, double animationTimelineTime)
{
    if (!m_context || !js::isFunction(m_context, m_dispatcher))
        return true;
    platform::trace::Scope timing("js.event", m_host->scriptTraceNavigation(), StringView::fromCString(type));
    js::Value arguments[10] = { target, js::newString(m_context, type),
        js::newBool(m_context, bubbles), js::newBool(m_context, cancelable) };
    int count = 4;
    if (!animationName.isEmpty() || animation) {
        arguments[count++] = string(animationName);
        arguments[count++] = js::newFloat64(m_context, seconds);
        arguments[count++] = string(pseudo);
        arguments[count++] = js::newUint32(m_context, animation);
        arguments[count++] = js::newUint32(m_context, animationEventKind);
        arguments[count++] = js::newFloat64(m_context, animationTimelineTime);
    }
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result;
    {
        EntryScope entry(m_runtime.m_proxyCaller, this);
        result = js::call(m_context, m_dispatcher, js::kUndefined, count, arguments);
    }
    m_runtime.endTask();
    bool proceed = true;
    if (js::isException(result))
        report(type);
    else
        proceed = js::toBool(m_context, result) != 0;
    afterTask();
    return proceed;
}

bool ScriptDocument::controlAction(dom::Element* element, const char* action, StringView value)
{
    js::Scope scope(m_context);
    if (!m_context || !element || !js::isFunction(m_context, m_controlAction))
        return false;
    js::Value arguments[] = { wrap(dom::asNode(element)), js::newString(m_context, action), string(value) };
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result;
    {
        EntryScope entry(m_runtime.m_proxyCaller, this);
        result = js::call(m_context, m_controlAction, js::kUndefined, 3, arguments);
    }
    m_runtime.endTask();
    bool accepted = !js::isException(result) && js::toBool(m_context, result) > 0;
    if (js::isException(result))
        report("form control");
    afterTask();
    return accepted;
}

void ScriptDocument::filesChosen(dom::Element* element, const Vector<page::ChosenFile>& files)
{
    js::Scope scope(m_context);
    if (!m_context || !js::isFunction(m_context, m_controlAction))
        return;
    js::Value list = js::newArray(m_context);
    bool valid = !js::isException(list);
    u32 index = 0;
    for (const page::ChosenFile& file : files) {
        Vector<char> path;
        path.append(file.path.data(), file.path.size());
        path.push('\0');
        Vector<u8> contents;
        const bool read = platform::readFile(path.data(), contents, page::kLargestChosenFile) == platform::FileResult::Ok;
        if (file.temporary)
            platform::removeFile(path.data());
        if (!read)
            continue;
        const js::Value values[] { js::newArrayBufferCopy(m_context, contents.data(), contents.size()),
            string(StringView(file.name.data(), file.name.size())), string(StringView(file.type.data(), file.type.size())), js::newFloat64(m_context, file.modified) };
        for (js::Value value : values)
            valid = valid && !js::isException(value) && js::setElement(m_context, list, index++, value) >= 0;
    }
    js::Value arguments[] = { wrap(dom::asNode(element)), js::newString(m_context, "files"), list };
    js::Value result = js::kException;
    if (valid) {
        m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
        result = js::call(m_context, m_controlAction, js::kUndefined, 3, arguments);
        m_runtime.endTask();
    }
    if (js::isException(result))
        report("file input");
    afterTask();
}

bool ScriptDocument::dispatchTouch(page::TouchPhase phase, const page::TouchInput* contacts, dom::Node* const* targets, usize count, bool cancelable)
{
    js::Scope scope(m_context);
    if (!m_context || !js::isFunction(m_context, m_touchDispatcher))
        return true;
    js::Value list = js::newArray(m_context);
    if (js::isException(list)) {
        report("touch contacts");
        return true;
    }
    const auto& timing = m_host->scriptNavigationTiming();
    for (usize index = 0; index < count; ++index) {
        const auto& contact = contacts[index];
        js::Value values[] { js::newUint32(m_context, contact.identifier), js::newFloat64(m_context, contact.clientX),
            js::newFloat64(m_context, contact.clientY), js::newFloat64(m_context, contact.screenX),
            js::newFloat64(m_context, contact.screenY), wrap(targets[index]), js::newBool(m_context, contact.primary),
            js::newBool(m_context, contact.tapAllowed),
            js::newFloat64(m_context, contact.timestamp > timing.start ? timing.relative(contact.timestamp) : 0) };
        if (js::setElement(m_context, list, index, js::newArrayFrom(m_context, 9, values)) < 0) {
            report("touch contacts");
            return true;
        }
    }
    js::Value args[] { js::newInt32(m_context, static_cast<i32>(phase)), list, js::newBool(m_context, cancelable) };
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result = js::call(m_context, m_touchDispatcher, js::kUndefined, 3, args);
    m_runtime.endTask();
    if (js::isException(result))
        report("touch");
    const bool proceed = js::isException(result) || js::toBool(m_context, result) > 0;
    afterTask();
    return proceed;
}

dom::Element* ScriptDocument::parserElement(void* context, dom::Element* element, StringView is, bool attributesDone, lxb_html_token_t* token)
{
    auto& self = *static_cast<ScriptDocument*>(context);
    js::Scope scope(self.m_context);
    ++self.m_dynamicMarkupDepth;
    if (!attributesDone) {
        self.deliverParserMoves();
        self.afterTask();
    }
    js::Value names = attributesDone ? js::newArray(self.m_context) : js::kUndefined;
    bool valid = !js::isException(names);
    u32 index = 0;
    const auto appendName = [&](const lxb_char_t* name, usize length) {
        if (!valid)
            return;
        js::Value value = self.string(viewOf(name, length));
        if (js::isException(value))
            valid = false;
        else if (js::setElement(self.m_context, names, index++, value) < 0)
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
    js::Value arguments[] { valid ? self.wrap(dom::asNode(element)) : js::kUndefined,
        valid ? self.string(is) : js::kUndefined, js::newInt32(self.m_context, attributesDone ? 1 : 0), names };
    valid = valid && !js::isException(arguments[0]) && !js::isException(arguments[1]);
    js::Value result = js::kException;
    if (valid) {
        self.m_runtime.beginTask(ScriptRuntime::kTaskBudget);
        result = js::call(self.m_context, self.m_customElement, js::kUndefined, 4, arguments);
        self.m_runtime.endTask();
    }
    if (js::isException(result))
        self.report("parser custom element");
    else if (auto* node = self.unwrap(result); node && dom::isElement(node))
        element = dom::asElement(node);
    self.afterTask();
    --self.m_dynamicMarkupDepth;
    return element;
}

bool ScriptDocument::deliverParserMoves()
{
    const auto moves = m_host->scriptDocument().takeParserMoves();
    if (moves.isEmpty() || !m_context)
        return false;
    js::Scope scope(m_context);
    if (!js::isFunction(m_context, m_parserMoved))
        return false;
    js::Value list = js::newArray(m_context);
    bool valid = !js::isException(list);
    u32 index = 0;
    for (usize position = 0; position < moves.size() && valid; ++position) {
        const dom::ParserMove& move = moves[position];
        if (!move.target || (!(m_mutationFlags & kSubtreesObserved) && !hasWrapper(move.target)))
            continue;
        const js::Value values[] { wrap(move.target), wrap(move.node), wrap(move.previous), wrap(move.next), js::newBool(m_context, move.inserted) };
        for (js::Value value : values)
            valid = valid && !js::isException(value) && js::setElement(m_context, list, index++, value) >= 0;
    }
    js::Value result = js::kException;
    if (valid && !index)
        return false;
    if (valid) {
        m_runtime.beginTask(ScriptRuntime::kTaskBudget);
        result = js::call(m_context, m_parserMoved, js::kUndefined, 1, &list);
        m_runtime.endTask();
    }
    if (js::isException(result))
        report("parser mutation records");
    return true;
}

void ScriptDocument::parserInserted(dom::Element* element)
{
    js::Scope scope(m_context);
    js::Value arguments[] { wrap(dom::asNode(element)), js::kUndefined, js::newInt32(m_context, 2) };
    js::Value result = js::kException;
    if (!js::isException(arguments[0])) {
        m_runtime.beginTask(ScriptRuntime::kTaskBudget);
        result = js::call(m_context, m_customElement, js::kUndefined, 3, arguments);
        m_runtime.endTask();
    }
    if (js::isException(result))
        report("parser custom element insertion");
    afterTask();
}

void ScriptDocument::documentLoaded()
{
    js::Scope scope(m_context);
    if (!m_context)
        return;
    js::Value document = wrap(m_host->scriptDocument().root());
    callDispatcher(document, "DOMContentLoaded", true, false);
}

void ScriptDocument::resourceTiming(const net::Url& url, const net::ResourceTiming& timing, StringView initiator)
{
    js::Scope scope(m_context);
    if (!m_context || !js::isFunction(m_context, m_performanceRecord))
        return;
    const auto& navigation = m_host->scriptNavigationTiming();
    auto relative = [&](u64 point) { return point > navigation.start ? navigation.relative(point) : 0.0; };
    bool allowed = timing.allowed && !m_host->scriptOpaqueOrigin();
    StringView protocol = !allowed ? StringView() : timing.protocol == net::HttpProtocol::Http1 ? StringView("http/1.1") : timing.protocol == net::HttpProtocol::Http2 ? StringView("h2") : StringView();
    js::Value args[] = { string(url.withoutFragment()), string(initiator), js::newFloat64(m_context, relative(timing.start)),
        js::newFloat64(m_context, allowed ? relative(timing.requestStart) : 0), js::newFloat64(m_context, allowed ? relative(timing.responseStart) : 0), js::newFloat64(m_context, relative(timing.end)),
        js::newFloat64(m_context, relative(allowed ? timing.fetchStart : timing.start)),
        js::newFloat64(m_context, allowed && timing.redirectEnd ? relative(timing.start) : 0),
        js::newFloat64(m_context, allowed ? relative(timing.redirectEnd) : 0),
        js::newFloat64(m_context, allowed ? static_cast<double>(timing.encodedSize) : 0),
        js::newFloat64(m_context, allowed ? static_cast<double>(timing.decodedSize) : 0),
        js::newFloat64(m_context, allowed ? static_cast<double>(timing.transferSize) : 0), string(protocol),
        string(allowed ? StringView(timing.serverTiming.data(), timing.serverTiming.size()) : StringView()) };
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    js::Value result = js::call(m_context, m_performanceRecord, js::kUndefined, sizeof(args) / sizeof(args[0]), args);
    m_runtime.endTask();
    if (js::isException(result))
        report("resource timing");
}

void ScriptDocument::navigationTimingReady()
{
    js::Scope scope(m_context);
    if (!m_context || !js::isFunction(m_context, m_performanceRecord))
        return;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    js::Value result = js::call(m_context, m_performanceRecord, js::kUndefined, 0, nullptr);
    m_runtime.endTask();
    if (js::isException(result))
        report("navigation timing");
}

void ScriptDocument::windowLoaded()
{
    dispatchWindowEvent("load");
}

bool ScriptDocument::dispatchEvent(dom::Node* target, const char* type, bool bubbles, bool cancelable)
{
    if (!m_context || !target || !notificationIsHeard(target, type, bubbles))
        return true;
    js::Scope scope(m_context);
    js::Value wrapped = wrap(target);
    bool proceed = callDispatcher(wrapped, type, bubbles, cancelable);
    return proceed;
}

void ScriptDocument::dispatchHashChange(StringView from, StringView to)
{
    js::Scope scope(m_context);
    if (m_context)
        callDispatcher(js::kNull, "hashchange", false, false, from, 0, to);
}

void ScriptDocument::focusElement(dom::Element* element)
{
    js::Scope scope(m_context);
    if (m_context && element && isConnected(dom::asNode(element)))
        controlAction(element, "focusFragment", {});
}

bool ScriptDocument::dispatchWindowEvent(const char* type)
{
    js::Scope scope(m_context);
    return !m_context || callDispatcher(js::kNull, type, false, StringView::fromCString(type) == "beforeunload");
}

void ScriptDocument::notifyAnimationFinished(u32 animation)
{
    js::Scope scope(m_context);
    callDispatcher(js::kNull, "matterhorn:animation-finished", false, false, {}, 0, {}, animation);
}

void ScriptDocument::dispatchAnimationEvent(const style::AnimationEvent& event, StringView name)
{
    js::Scope scope(m_context);
    if (!m_context)
        return;
    const char* animationTypes[] { "animationstart", "animationiteration", "animationend", "animationcancel", "", "cancel", "finish", "remove" };
    const char* transitionTypes[] { "transitionstart", "", "transitionend", "transitioncancel", "transitionrun", "cancel", "finish", "remove" };
    const auto* types = event.transition ? transitionTypes : animationTypes;
    const bool finish = event.type == style::AnimationEventType::PlaybackFinish;
    const bool remove = event.type == style::AnimationEventType::PlaybackRemove;
    const bool playbackEvent = finish || remove || event.type == style::AnimationEventType::PlaybackCancel;
    const char* type = types[static_cast<u32>(event.type)];
    style::AnimationInfo playback;
    if (playbackEvent ? !m_host->scriptAnimationInfo(event.animation, playback) || !playback.retained
                      : event.element && !notificationIsHeard(dom::asNode(event.element), type, true))
        return;
    StringView pseudo;
    switch (event.pseudo) {
    case css::PseudoElement::Before: pseudo = "::before"; break;
    case css::PseudoElement::After: pseudo = "::after"; break;
    case css::PseudoElement::Marker: pseudo = "::marker"; break;
    case css::PseudoElement::Backdrop: pseudo = "::backdrop"; break;
    default: break;
    }
    js::Value target = event.element ? wrap(dom::asNode(event.element)) : js::kNull;
    callDispatcher(target, type, !playbackEvent, false, name, event.seconds, pseudo, event.animation,
        remove ? 4 : finish ? 3 : playbackEvent ? 2 : event.transition ? 1 : 0,
        event.timelineTime ? event.timelineTime - m_timeOrigin / 1000.0 : 0);
}

void ScriptDocument::geometryChanged()
{
    js::Scope scope(m_context);
    if (!m_context || !js::isFunction(m_context, m_geometryChanged))
        return;
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    js::Value result = js::call(m_context, m_geometryChanged, js::kUndefined, 0, nullptr);
    m_runtime.endTask();
    if (js::isException(result))
        report("geometry");
    afterTask();
}

void ScriptDocument::fontFacesChanged(const u32* changes, usize count)
{
    js::Scope scope(m_context);
    if (!m_context || !js::isFunction(m_context, m_fontFacesChanged) || !count)
        return;
    js::Value list = js::newArray(m_context);
    for (usize index = 0; index < count; ++index)
        js::setElement(m_context, list, static_cast<u32>(index), js::newUint32(m_context, changes[index]));
    m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    js::Value result = js::call(m_context, m_fontFacesChanged, js::kUndefined, 1, &list);
    m_runtime.endTask();
    if (js::isException(result))
        report("font faces");
    afterTask();
}

js::Value ScriptDocument::nativeCall(js::Context* context, js::Value, int count, js::Value* arguments, int magic)
{
    ScriptDocument* document = static_cast<ScriptDocument*>(js::contextOpaque(context));
    if (magic == kPortDocumentActive)
        return js::newBool(context, document != nullptr);
    if (magic == kBroadcastActive)
        return js::newBool(context, document && document->broadcastActive());
    if (!document && (magic == kWindowNamedElements || magic == kWindowNamedFrame || magic == kFrameRelations))
        return js::kUndefined;
    if (!document || document->m_discarded) {
        switch (magic) {
        case kHref:
            return js::newString(context, "about:blank");
        case kAncestorOrigins:
            return js::newArray(context);
        case kFrameNavigate:
        case kWindowClosed:
            return js::kTrue;
        case kReload:
        case kCurrentFrameId:
        case kWindowAction:
            return js::kUndefined;
        case kWindowOpener:
        case kFrameRelations:
            return js::kNull;
        case kPushState:
        case kHistoryState:
        case kScrollRestoration:
        case kHistory:
            return js::throwDOMException(context, "SecurityError", "The document is not fully active");
        default:
            break;
        }
    }
    if (magic == kBroadcastClose && !document)
        return js::kUndefined;
    if (magic == kEventRoute && !document)
        return js::kNull;
    if (magic == kNoteListeners && !document)
        return js::kFalse;
    if (magic == kBroadcastOpen && !document)
        return js::newUint32(context, 0);
    return document ? document->call(magic, count, arguments) : js::throwTypeError(context, "The document is no longer active");
}

struct NativeCallScope {
    u32& calls;
    explicit NativeCallScope(u32& count)
        : calls(count)
    {
        ++calls;
    }
    ~NativeCallScope() { --calls; }
};

struct FrameLoopScope {
    net::EventLoop*& loop;
    net::EventLoop* saved;
    ~FrameLoopScope() { loop = saved; }
};

static bool isTreeNode(const dom::Node* node)
{
    return node && node->type != LXB_DOM_NODE_TYPE_ATTRIBUTE;
}

static bool isCharacterData(const dom::Node* node)
{
    return node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_COMMENT
        || node->type == LXB_DOM_NODE_TYPE_CDATA_SECTION || node->type == LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION;
}

static bool shadowIncludes(dom::Node* node, const dom::Node* root)
{
    while (node) {
        dom::Node* tree = dom::treeRoot(node);
        if (tree == root)
            return true;
        auto* host = dom::shadowHost(tree);
        node = host ? dom::asNode(host) : nullptr;
    }
    return false;
}

static dom::Node* retargetNode(dom::Node* target, dom::Node* against)
{
    for (;;) {
        dom::Node* root = dom::treeRoot(target);
        auto* host = dom::shadowHost(root);
        if (!host || shadowIncludes(against, root))
            return target;
        target = dom::asNode(host);
    }
}

static dom::Node* nextInEventPath(dom::Node* current, const dom::Node* origin, bool composed, bool& crossesTree)
{
    auto* host = dom::shadowHost(current);
    if (host) {
        crossesTree = true;
        return composed || current != origin ? dom::asNode(host) : nullptr;
    }
    auto* slot = dom::assignedSlot(current);
    crossesTree = slot != nullptr;
    return slot ? dom::asNode(slot) : current->parent;
}

js::Value ScriptDocument::eventPath(dom::Node* target, bool composed, bool reachesWindow)
{
    Vector<js::Value, Pool::Script> path;
    const auto* origin = dom::treeRoot(target);
    dom::Node* outermost = target;
    bool crossesTree = false;
    for (dom::Node* current = target; current; current = nextInEventPath(current, origin, composed, crossesTree)) {
        path.push(wrap(current));
        outermost = current;
    }
    if (reachesWindow && outermost == m_host->scriptDocument().root())
        path.push(js::globalObject(m_context));
    return js::newArrayFrom(m_context, static_cast<int>(path.size()), path.data());
}

js::Value ScriptDocument::eventTargets(dom::Node* target, js::Value path)
{
    i64 length = 0;
    if (js::length(m_context, path, &length) < 0)
        return js::kException;
    Vector<dom::Node*, Pool::Script> nodes;
    bool includesShadow = false;
    for (i64 index = 0; index < length; ++index) {
        js::Value value = js::element(m_context, path, static_cast<u32>(index));
        auto* node = unwrap(value);
        nodes.push(node);
        includesShadow |= node && dom::shadowHost(node);
    }
    if (!includesShadow)
        return js::kNull;
    Vector<js::Value, Pool::Script> targets;
    for (auto* node : nodes)
        targets.push(wrap(retargetNode(target, node)));
    return js::newArrayFrom(m_context, static_cast<int>(targets.size()), targets.data());
}

static Mutation formControlMutation(dom::Element* element);

bool ScriptDocument::findClickSubject(dom::Node* target, bool bubbles, dom::Node*& subject)
{
    subject = nullptr;
    if (!target || ownerDocument(target) != m_host->scriptDocument().root())
        return false;
    const auto selects = [&](dom::Node* node) {
        subject = node;
        return true;
    };
    bool interactive = false;
    for (dom::Node* node = target; dom::isElement(node); node = node->parent) {
        if (node != target && !bubbles)
            return false;
        auto* element = dom::asElement(node);
        const u32 tag = dom::tagId(element);
        interactive |= tag == LXB_TAG_SELECT || tag == LXB_TAG_TEXTAREA || tag == LXB_TAG_IFRAME || tag == LXB_TAG_EMBED
            || ((tag == LXB_TAG_AUDIO || tag == LXB_TAG_VIDEO) && findAttribute(element, "controls", true, {}))
            || ((tag == LXB_TAG_IMG || tag == LXB_TAG_OBJECT) && findAttribute(element, "usemap", true, {}));
        if (!interactive && (dom::isDetailsSummary(element) || (node == target && dom::hasImplicitSummary(element) && !dom::hasAttribute(element, "open"))))
            return selects(node);
        if ((tag == LXB_TAG_A || tag == LXB_TAG_AREA) && (findAttribute(element, "href", true, {})
                || (!dom::isHtml(element) && findAttribute(element, "href", true, "http://www.w3.org/1999/xlink"))))
            return selects(node);
        if (!dom::isHtml(element))
            continue;
        if (tag == LXB_TAG_LABEL)
            return selects(node);
        if (tag != LXB_TAG_BUTTON && tag != LXB_TAG_INPUT)
            continue;
        const StringView type = dom::attribute(element, "type");
        bool form = false;
        bool popover = false;
        if (tag == LXB_TAG_BUTTON) {
            form = !type.equalsIgnoringAsciiCase("button");
            popover = findAttribute(element, "popovertarget", true, {});
        } else {
            if (type.equalsIgnoringAsciiCase("checkbox") || type.equalsIgnoringAsciiCase("radio") || type.equalsIgnoringAsciiCase("file")
                || type.equalsIgnoringAsciiCase("color"))
                return selects(node);
            form = type.equalsIgnoringAsciiCase("submit") || type.equalsIgnoringAsciiCase("image") || type.equalsIgnoringAsciiCase("reset");
            popover = (form || type.equalsIgnoringAsciiCase("button")) && findAttribute(element, "popovertarget", true, {});
        }
        if ((form || popover) && !dom::formControlDisabled(element) && (popover || dom::formOwner(m_host->scriptDocument(), element)))
            return selects(node);
    }
    return true;
}

u32 ScriptDocument::clickTraits(dom::Node* target, bool togglesCheckbox)
{
    enum : u32 { Disabled = 1, Idle = 2, Checkbox = 4, Checked = 8, Indeterminate = 16, Connected = 32 };
    auto* element = dom::asElement(target);
    if (togglesCheckbox && dom::formControlDisabled(element))
        return Disabled;
    dom::Document& document = m_host->scriptDocument();
    u32 traits = isConnected(target) ? Connected : 0;
    if (dom::isHtml(element) && dom::tagId(element) == LXB_TAG_INPUT) {
        const StringView type = dom::attribute(element, "type");
        if (type.equalsIgnoringAsciiCase("image") || type.equalsIgnoringAsciiCase("file"))
            return traits;
        if (type.equalsIgnoringAsciiCase("checkbox") && ownerDocument(target) == document.root()) {
            const auto* data = dom::data(element);
            traits |= Checkbox | (dom::formControlChecked(element) ? Checked : 0)
                | (data && (data->state & dom::kStateIndeterminate) ? Indeterminate : 0);
            if (togglesCheckbox) {
                dom::setFormControlChecked(document, element, !(traits & Checked));
                document.ensureData(element)->state &= ~dom::kStateIndeterminate;
                if (traits & Connected)
                    m_host->scriptMutated(target, formControlMutation(element));
            }
            return traits;
        }
    }
    dom::Node* subject = nullptr;
    if (findClickSubject(target, true, subject)) {
        if (subject)
            return traits;
        for (dom::Node* node = target; dom::isElement(node); node = node->parent) {
            const u32 tag = dom::tagId(dom::asElement(node));
            if (tag == LXB_TAG_AUDIO || tag == LXB_TAG_VIDEO)
                return traits;
        }
    }
    return traits | Idle;
}

constexpr u32 kCaptureTypeShift = 16;

js::Value ScriptDocument::nextListener(int count, js::Value* arguments)
{
    i64 length = 0;
    i32 index = 0, step = 0;
    u32 types = 0;
    Vector<char> attribute;
    if (count < 5 || js::toUint32(m_context, &types, arguments[4]) < 0 || js::length(m_context, arguments[0], &length) < 0 || js::toInt32(m_context, &index, arguments[1]) < 0
        || js::toInt32(m_context, &step, arguments[2]) < 0)
        return js::kException;
    if (step < 0)
        types <<= kCaptureTypeShift;
    for (index += step; index >= 0 && index < length; index += step) {
        js::Value value = js::element(m_context, arguments[0], static_cast<u32>(index));
        const auto* wrapper = static_cast<Wrapper*>(js::opaque(value, m_runtime.classId(ScriptClass::Node)));
        if (!wrapper || (wrapper->listenerTypes & types))
            return js::newInt32(m_context, index);
        if (step < 0 || !dom::isElement(wrapper->node) || !dom::asElement(wrapper->node)->first_attr)
            continue;
        if (attribute.isEmpty()) {
            Vector<char> type;
            if (!text(arguments[3], type))
                return js::kException;
            attribute.append("on", 2);
            attribute.append(type.data(), type.size());
        }
        if (dom::hasAttribute(dom::asElement(wrapper->node), StringView(attribute.data(), attribute.size())))
            return js::newInt32(m_context, index);
    }
    return js::newInt32(m_context, -1);
}

const char* const ScriptDocument::kNotifications[] = { "load", "error", "scrollend", "animationstart", "animationiteration", "animationend",
    "animationcancel", "transitionrun", "transitionstart", "transitionend", "transitioncancel" };

u32 ScriptDocument::notificationIndex(StringView type)
{
    u32 index = 0;
    while (index < kNotificationCount && type != StringView::fromCString(kNotifications[index]))
        ++index;
    return index;
}

bool ScriptDocument::listensForEvent(dom::Node* node, u32 listenerTypes, u32 types, StringView handler)
{
    return (listenerTypes & types) || (dom::isElement(node) && dom::asElement(node)->first_attr && dom::hasAttribute(dom::asElement(node), handler));
}

bool ScriptDocument::notificationIsHeard(dom::Node* target, const char* type, bool bubbles) const
{
    const StringView name = StringView::fromCString(type);
    const u32 notification = notificationIndex(name);
    if (notification == kNotificationCount)
        return true;
    const u32 bubbleTypes = m_notificationListeners[notification];
    const u32 captureTypes = bubbleTypes << kCaptureTypeShift;
    char handler[2 + 32] = "on";
    MH_CHECK(name.length() + 2 <= sizeof(handler));
    memcpy(handler + 2, name.data(), name.length());
    const StringView handlerName(handler, name.length() + 2);
    const auto* origin = dom::treeRoot(target);
    dom::Node* outermost = target;
    bool atTarget = true;
    for (dom::Node* current = target; current;) {
        const auto* wrapper = wrapperFor(current);
        const u32 heard = captureTypes | (bubbles || atTarget ? bubbleTypes : 0);
        if (bubbles || atTarget ? listensForEvent(current, wrapper ? wrapper->listenerTypes : 0, heard, handlerName) : wrapper && (wrapper->listenerTypes & heard))
            return true;
        outermost = current;
        current = nextInEventPath(current, origin, false, atTarget);
    }
    return name != "load" && outermost == m_host->scriptDocument().root() && (m_windowListenerTypes & (captureTypes | (bubbles ? bubbleTypes : 0)));
}

static constexpr usize kRouteMaskSteps = 30;

enum EventRouteOptions : u32 { kRouteComposed = 1, kRouteReachesWindow = 2, kRouteBubbles = 4, kRouteTypeShift = 3 };

Vector<char>& ScriptDocument::eventHandlerName(u32 typeNumber, Vector<char>& unnumbered)
{
    while (m_eventHandlerNames.size() < typeNumber)
        m_eventHandlerNames.push(Vector<char>());
    return typeNumber ? m_eventHandlerNames[typeNumber - 1] : unnumbered;
}

js::Value ScriptDocument::eventRoute(int count, js::Value* arguments)
{
    dom::Node* target = count > 2 ? unwrap(arguments[0]) : nullptr;
    if (!target)
        return js::kUndefined;
    u32 options = 0;
    if (js::toUint32(m_context, &options, arguments[2]) < 0)
        return js::kException;
    const bool composed = options & kRouteComposed;
    const bool bubbles = options & kRouteBubbles;
    const u32 typeNumber = options >> kRouteTypeShift;
    const u32 bubbleTypes = typeNumber ? 1u << ((typeNumber - 1) & (kCaptureTypeShift - 1)) : (1u << kCaptureTypeShift) - 1;
    const u32 captureTypes = bubbleTypes << kCaptureTypeShift;
    Vector<char> unnumberedHandler;
    StringView handler;
    const auto* origin = dom::treeRoot(target);
    dom::Node* adjusted = target;
    dom::Node* previousTarget = nullptr;
    dom::Node* outermost = target;
    bool includesShadow = false;
    bool listened = false;
    u32 captures = 0;
    u32 bubblings = 0;
    usize length = 0;
    for (dom::Node* current = target; current; ++length) {
        const u32 position = length < kRouteMaskSteps ? 1u << length : 0;
        const bool atTarget = previousTarget != adjusted;
        previousTarget = adjusted;
        outermost = current;
        const auto* wrapper = wrapperFor(current);
        const u32 types = wrapper ? wrapper->listenerTypes : 0;
        if (types & captureTypes) {
            listened = true;
            captures |= position;
        }
        if (bubbles || atTarget) {
            bool listens = types & bubbleTypes;
            if (!listens && dom::isElement(current) && dom::asElement(current)->first_attr) {
                if (handler.isEmpty()) {
                    auto& name = eventHandlerName(typeNumber, unnumberedHandler);
                    if (name.isEmpty()) {
                        Vector<char> type;
                        if (!text(arguments[1], type))
                            return js::kException;
                        name.append("on", 2);
                        name.append(type.data(), type.size());
                    }
                    handler = StringView(name.data(), name.size());
                }
                listens = dom::hasAttribute(dom::asElement(current), handler);
            }
            if (listens) {
                listened = true;
                bubblings |= position;
            }
        }
        includesShadow |= dom::shadowHost(current) != nullptr;
        bool crossesTree = false;
        current = nextInEventPath(current, origin, composed, crossesTree);
        if (current && crossesTree)
            adjusted = retargetNode(target, current);
    }
    const bool window = (options & kRouteReachesWindow) && outermost == m_host->scriptDocument().root();
    if (window) {
        const u32 position = length < kRouteMaskSteps ? 1u << length : 0;
        ++length;
        if (m_windowListenerTypes & captureTypes) {
            listened = true;
            captures |= position;
        }
        if (bubbles && (m_windowListenerTypes & bubbleTypes)) {
            listened = true;
            bubblings |= position;
        }
    }
    if (!listened || m_discarded) {
        if (!includesShadow)
            return js::kNull;
        js::Value visible = dom::shadowHost(dom::treeRoot(adjusted)) ? js::kNull : wrap(adjusted);
        return js::newArrayFrom(m_context, 1, &visible);
    }
    Vector<js::Value, Pool::Script> path;
    Vector<js::Value, Pool::Script> targets;
    path.reserve(length);
    if (includesShadow)
        targets.reserve(length);
    adjusted = target;
    for (dom::Node* current = target; current;) {
        path.push(wrap(current));
        if (includesShadow)
            targets.push(wrap(adjusted));
        bool crossesTree = false;
        current = nextInEventPath(current, origin, composed, crossesTree);
        if (current && crossesTree)
            adjusted = retargetNode(target, current);
    }
    if (window) {
        path.push(js::globalObject(m_context));
        if (includesShadow)
            targets.push(wrap(retargetNode(target, nullptr)));
    }
    js::Value route[] {
        js::newArrayFrom(m_context, static_cast<int>(path.size()), path.data()),
        includesShadow ? js::newArrayFrom(m_context, static_cast<int>(targets.size()), targets.data()) : js::kNull,
        js::newInt32(m_context, path.size() > kRouteMaskSteps ? -1 : static_cast<i32>(captures)),
        js::newInt32(m_context, static_cast<i32>(bubblings)),
    };
    return js::newArrayFrom(m_context, 4, route);
}

static dom::Node* nextWithin(const dom::Node* root, dom::Node* node)
{
    if (node && node->first_child)
        return node->first_child;
    for (; node && node != root; node = node->parent) {
        if (node->next)
            return node->next;
    }
    return nullptr;
}

js::Value ScriptDocument::adoptStyleSheets(int count, js::Value* arguments)
{
    i64 length = 0;
    if (count < 2 || !js::isArray(arguments[1]))
        return js::throwTypeError(m_context, "Stylesheet entries must be an array");
    dom::Node* scope = unwrap(arguments[0]);
    if (!js::isNull(arguments[0]) && !dom::shadowHost(scope))
        return js::throwTypeError(m_context, "Invalid stylesheet tree scope");
    if (js::length(m_context, arguments[1], &length) < 0)
        return js::kException;
    Vector<u32> ids;
    for (u32 index = 0; index < length; ++index) {
        u32 id = 0;
        if (js::toUint32(m_context, &id, js::element(m_context, arguments[1], index)) < 0)
            return js::kException;
        usize position = 0;
        while (position < m_adoptedSources.size() && m_adoptedSources[position].id != id)
            ++position;
        if (count > 2) {
            Vector<char> source;
            if (!text(js::element(m_context, arguments[2], index), source))
                return js::kException;
            if (position == m_adoptedSources.size()) {
                m_adoptedSources.push({ id, move(source) });
            } else {
                Vector<char>& known = m_adoptedSources[position].text;
                m_adoptedSheetsChanged |= StringView(known.data(), known.size()) != StringView(source.data(), source.size());
                known = move(source);
            }
        } else if (position == m_adoptedSources.size()) {
            return js::kFalse;
        }
        ids.push(id);
    }
    usize begin = 0;
    while (begin < m_adoptedScopes.size() && m_adoptedScopes[begin] != scope)
        ++begin;
    usize end = begin;
    while (end < m_adoptedScopes.size() && m_adoptedScopes[end] == scope)
        ++end;
    bool replaced = end - begin != ids.size();
    for (usize index = 0; index < ids.size() && !replaced; ++index)
        replaced = m_adoptedIds[begin + index] != ids[index];
    if (!replaced)
        return js::kTrue;
    m_adoptedSheetsChanged = true;
    Vector<u32> trailingIds;
    Vector<dom::Node*> trailingScopes;
    for (usize index = end; index < m_adoptedIds.size(); ++index) {
        trailingIds.push(m_adoptedIds[index]);
        trailingScopes.push(m_adoptedScopes[index]);
    }
    while (m_adoptedIds.size() > begin) {
        m_adoptedIds.pop();
        m_adoptedScopes.pop();
    }
    for (u32 id : ids) {
        m_adoptedIds.push(id);
        m_adoptedScopes.push(scope);
    }
    for (usize index = 0; index < trailingIds.size(); ++index) {
        m_adoptedIds.push(trailingIds[index]);
        m_adoptedScopes.push(trailingScopes[index]);
    }
    return js::kTrue;
}

void ScriptDocument::deliverAdoptedSheets()
{
    Vector<StringView> sources;
    Vector<bool> used;
    for (usize position = 0; position < m_adoptedSources.size(); ++position)
        used.push(false);
    for (u32 id : m_adoptedIds) {
        usize position = 0;
        while (m_adoptedSources[position].id != id)
            ++position;
        used[position] = true;
        sources.push(StringView(m_adoptedSources[position].text.data(), m_adoptedSources[position].text.size()));
    }
    m_host->scriptAdoptStyleSheets(m_adoptedIds.data(), sources.data(), m_adoptedScopes.data(), m_adoptedIds.size());
    for (usize position = m_adoptedSources.size(); position-- > 0;) {
        if (!used[position])
            m_adoptedSources.remove(position);
    }
}

js::Value ScriptDocument::readNodeProperty(js::Context* context, js::Value self, int operation)
{
    if (operation == kNodeType) {
        const auto* document = static_cast<ScriptDocument*>(js::contextOpaque(context));
        const dom::Node* node = document && !document->m_discarded ? document->unwrap(self) : nullptr;
        if (node)
            return js::newInt32(context, static_cast<i32>(node->type));
    }
    return nativeCall(context, js::kUndefined, 1, &self, operation);
}

js::Value ScriptDocument::createNodeAccessors(js::Context* context)
{
    struct NodeAccessor {
        const char* property;
        const char* functionName;
        int operation;
    };
    static constexpr NodeAccessor kAccessors[] = {
        { "nodeType", "get nodeType", kNodeType },
        { "nodeName", "get nodeName", kNodeName },
        { "parentNode", "get parentNode", kParent },
        { "firstChild", "get firstChild", kFirstChild },
        { "lastChild", "get lastChild", kLastChild },
        { "nextSibling", "get nextSibling", kNextSibling },
        { "previousSibling", "get previousSibling", kPreviousSibling },
        { "ownerDocument", "get ownerDocument", kOwnerDocument },
        { "firstElementChild", "get firstElementChild", kFirstElementChild },
        { "lastElementChild", "get lastElementChild", kLastElementChild },
        { "nextElementSibling", "get nextElementSibling", kNextElement },
        { "previousElementSibling", "get previousElementSibling", kPreviousElement },
        { "childElementCount", "get childElementCount", kChildElementCount },
    };
    js::Value accessors = js::newObject(context);
    for (const auto& accessor : kAccessors)
        js::setProperty(context, accessors, accessor.property, js::newGetterMagic(context, &readNodeProperty, accessor.functionName, accessor.operation));
    return accessors;
}

static bool lowercasesAttributeNames(dom::Element* element, dom::Node* owner)
{
    return dom::isHtml(element) && lxb_dom_interface_document(owner)->type != LXB_DOM_DOCUMENT_DTYPE_XML;
}

static void lowercaseAscii(Vector<char>& name)
{
    for (char& c : name) {
        if (c >= 'A' && c <= 'Z')
            c = static_cast<char>(c + ('a' - 'A'));
    }
}

static bool isAttributeName(StringView name)
{
    for (usize index = 0; index < name.length(); ++index) {
        const char c = name[index];
        if (isAsciiWhitespace(c) || c == '>' || c == '/' || c == '=' || !c)
            return false;
    }
    return name.length() > 0;
}

static bool isPresentationalName(StringView name)
{
    return name == StringView("class") || name == StringView("id") || name == StringView("style") || name == StringView("placeholder")
        || (name.length() > 5 && (name.substring(0, 5) == StringView("data-") || name.substring(0, 5) == StringView("aria-")));
}

static bool isCustomElementName(dom::Element* element)
{
    return dom::isHtml(element) && dom::asNode(element)->local_name >= LXB_TAG__LAST_ENTRY && dom::localName(element).find('-') != StringView::kNotFound;
}

static bool attributeNameHasSideEffects(StringView name)
{
    if (name.length() > 2 && name[0] == 'o' && name[1] == 'n')
        return true;
    switch (name.length()) {
    case 2:
        return name == StringView("is");
    case 3:
        return name == StringView("src");
    case 4:
        return name == StringView("slot") || name == StringView("open");
    case 7:
        return name == StringView("popover");
    case 13:
        return name == StringView("popovertarget");
    default:
        return false;
    }
}

static bool hasInitialInputType(dom::Element* element)
{
    const auto* data = dom::data(element);
    return !dom::asNode(element)->parent && !(data && data->control) && !findAttribute(element, "type", false, {});
}

static StringView inputTypeName(dom::Element* element)
{
    return kInputTypeNames[inputTypeIndex(dom::attribute(element, "type"))];
}

static bool supportsTextSelection(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    if (dom::tagId(element) == LXB_TAG_TEXTAREA)
        return true;
    if (dom::tagId(element) != LXB_TAG_INPUT)
        return false;
    const StringView type = inputTypeName(element);
    return type == StringView("text") || type == StringView("search") || type == StringView("tel") || type == StringView("url")
        || type == StringView("password");
}

static bool inputWriteHasSideEffects(dom::Element* element, StringView name)
{
    if (name == StringView("type"))
        return !hasInitialInputType(element);
    if (name == StringView("value") || name == StringView("min") || name == StringView("max") || name == StringView("step"))
        return inputTypeName(element) == StringView("range");
    return name == StringView("multiple");
}

static bool attributeWriteHasSideEffects(dom::Element* element, StringView name)
{
    if (attributeNameHasSideEffects(name))
        return true;
    if (!dom::isHtml(element))
        return false;
    switch (dom::tagId(element)) {
    case LXB_TAG_DETAILS:
        return name == StringView("name");
    case LXB_TAG_FIELDSET:
        return name == StringView("disabled");
    case LXB_TAG_INPUT:
        return inputWriteHasSideEffects(element, name);
    case LXB_TAG_CANVAS:
    case LXB_TAG_SLOT:
        return !isPresentationalName(name);
    default:
        return dom::tagId(element) >= LXB_TAG__LAST_ENTRY && dom::localName(element).find('-') != StringView::kNotFound;
    }
}

js::Value ScriptDocument::createWrapper(dom::Node* node, js::Value given)
{
    js::ObjectKind single;
    js::ObjectKind* kind = js::isUndefined(given) ? nodeKind(node) : nullptr;
    if (!kind)
        kind = &single;
    if (kind->isEmpty()) {
        const js::Value prototype = js::isUndefined(given) ? nodePrototype(node) : given;
        if (js::isNull(prototype))
            return js::kNull;
        if (js::isException(prototype)) {
            report("prototype");
            return js::kNull;
        }
        ScriptClass type = ScriptClass::Node;
        if (dom::isElement(node) && dom::isHtml(dom::asElement(node))) {
            const u32 tag = dom::tagId(dom::asElement(node));
            type = tag == LXB_TAG_FORM ? ScriptClass::FormNode : tag == LXB_TAG_SELECT ? ScriptClass::SelectNode : type;
        }
        if (!kind->set(m_context, prototype, m_runtime.classId(type)))
            return js::kException;
    }
    auto* wrapper = newWrapper();
    const js::Value object = kind->create(m_context, wrapper, wrapper->object);
    if (js::isException(object)) {
        destroyWrapper(wrapper);
        return object;
    }
    linkWrapper(wrapper, node);
    return object;
}

ScriptDocument* ScriptDocument::wrapperDocument(ScriptRuntime& runtime, js::Value object)
{
    const auto* wrapper = static_cast<Wrapper*>(js::opaque(object, runtime.classId(ScriptClass::Node)));
    return wrapper ? wrapper->owner : nullptr;
}

void ScriptDocument::addWrapper(Wrapper* wrapper, dom::Node* node, js::Value object)
{
    wrapper->object = object;
    linkWrapper(wrapper, node);
}

void ScriptDocument::linkWrapper(Wrapper* wrapper, dom::Node* node)
{
    wrapper->owner = this;
    wrapper->node = node;
    wrapper->nextForNode = static_cast<Wrapper*>(node->script);
    node->script = wrapper;
    wrapper->next = m_firstWrapper;
    if (m_firstWrapper)
        m_firstWrapper->previous = wrapper;
    m_firstWrapper = wrapper;
}

void ScriptDocument::unlinkWrapper(Wrapper* wrapper)
{
    if (wrapper->previous)
        wrapper->previous->next = wrapper->next;
    else
        m_firstWrapper = wrapper->next;
    if (wrapper->next)
        wrapper->next->previous = wrapper->previous;
    if (wrapper->node->script == wrapper) {
        wrapper->node->script = wrapper->nextForNode;
        return;
    }
    for (auto* other = static_cast<Wrapper*>(wrapper->node->script); other; other = other->nextForNode) {
        if (other->nextForNode == wrapper) {
            other->nextForNode = wrapper->nextForNode;
            return;
        }
    }
}

void ScriptDocument::destroyWrapper(Wrapper* wrapper)
{
    destroyAt(wrapper);
    wrapper->next = m_spareWrappers;
    m_spareWrappers = wrapper;
}

ScriptDocument::Wrapper* ScriptDocument::newWrapper()
{
    Wrapper* spare = m_spareWrappers;
    if (!spare)
        return constructAt<Wrapper>(m_wrapperMemory.allocate(sizeof(Wrapper), alignof(Wrapper)));
    m_spareWrappers = spare->next;
    return constructAt<Wrapper>(spare);
}

js::ObjectKind* ScriptDocument::nodeKind(dom::Node* node)
{
    if (node->type == LXB_DOM_NODE_TYPE_ELEMENT) {
        if (node->ns == LXB_NS_HTML && node->local_name < LXB_TAG__LAST_ENTRY) {
            while (m_htmlKinds.size() < LXB_TAG__LAST_ENTRY)
                m_htmlKinds.push({});
            return &m_htmlKinds[node->local_name];
        }
        return isCustomElementName(dom::asElement(node)) ? &m_dashedKind : nullptr;
    }
    if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT || static_cast<usize>(node->type) >= kNodeTypes)
        return nullptr;
    return dom::shadowHost(node) ? &m_shadowKind : &m_typeKinds[node->type];
}

js::Value ScriptDocument::nodePrototype(dom::Node* node)
{
    if (!js::isFunction(m_context, m_prototypeFor))
        return js::kNull;
    js::Value arguments[3] = { js::newInt32(m_context, static_cast<i32>(node->type)), js::kNull, js::kUndefined };
    if (dom::isElement(node)) {
        StringView name = dom::localName(dom::asElement(node));
        arguments[1] = string(name);
        arguments[2] = js::newInt32(m_context, node->ns == LXB_NS_HTML ? 0 : node->ns == LXB_NS_SVG ? 1 : 2);
    } else if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT
        && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML) {
        arguments[1] = js::newString(m_context, "xml");
    } else if (dom::shadowHost(node)) {
        arguments[1] = js::newString(m_context, "#shadow-root");
    }
    return js::call(m_context, m_prototypeFor, js::kUndefined, 3, arguments);
}

dom::Node* ScriptDocument::unwrap(js::Value value) const
{
    const auto* wrapper = static_cast<Wrapper*>(js::opaque(value, m_runtime.classId(ScriptClass::Node)));
    return wrapper && wrapper->owner == this ? wrapper->node : nullptr;
}

js::Value ScriptDocument::string(StringView text)
{
    return js::newStringLen(m_context, text.data(), text.length());
}

bool ScriptDocument::text(js::Value value, Vector<char>& output)
{
    return js::appendText(m_context, value, output);
}

bool ScriptDocument::plainProperty(js::Value object, const char* name, js::Value& output)
{
    js::Key atom = js::newKey(m_context, name);
    js::Value current = object;
    bool found = false;
    for (u32 depth = 0; depth < 64 && js::isObject(current) && !js::isProxy(current); ++depth) {
        js::Property descriptor;
        int status = js::ownProperty(m_context, &descriptor, current, atom);
        if (status < 0) {
            js::takeException(m_context);
            break;
        }
        if (status > 0) {
            if (!(descriptor.flags & js::kAccessor)) {
                output = descriptor.value;
                found = true;
            } else if (js::isObject(m_errorStackGetter) && js::isStrictEqual(m_context, descriptor.getter, m_errorStackGetter)) {
                js::Value value = js::call(m_context, m_errorStackGetter, object, 0, nullptr);
                if (js::isException(value))
                    js::takeException(m_context);
                else {
                    output = value;
                    found = true;
                }
            }
            break;
        }
        js::Value next = js::prototypeOf(m_context, current);
        current = next;
    }
    return found;
}

void ScriptDocument::describe(js::Value value, Vector<char>& output)
{
    if (js::isSymbol(value)) {
        output.append("Symbol", 6);
        return;
    }
    if (!js::isObject(value)) {
        if (!text(value, output))
            js::takeException(m_context);
        return;
    }
    if (js::isProxy(value)) {
        output.append("Proxy", 5);
        return;
    }
    if (js::isFunction(m_context, value)) {
        output.append("Function", 8);
        return;
    }
    if (js::isArray(value)) {
        output.append("Array", 5);
        return;
    }
    if (!js::isError(value)) {
        output.append("Object", 6);
        return;
    }
    js::Value name = js::kUndefined;
    js::Value message = js::kUndefined;
    js::Value stack = js::kUndefined;
    plainProperty(value, "name", name);
    plainProperty(value, "message", message);
    plainProperty(value, "stack", stack);
    if (!js::isString(name) || !text(name, output))
        output.append("Error", 5);
    Vector<char> detail;
    if (js::isString(message) && text(message, detail) && !detail.isEmpty()) {
        output.append(": ", 2);
        output.append(detail.data(), detail.size());
    }
    if (js::isString(stack)) {
        output.append("\n", 1);
        text(stack, output);
    }
}

constexpr usize kRetainedMarkup = 256u << 10;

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

constexpr u8 kYoungWrapperCollections = 2;
constexpr u32 kReleaseRetryDelay = 8;
constexpr u32 kReleaseIdleDelay = 1000;
constexpr u64 kReleaseSlice = 4000;
constexpr u64 kLongestReleaseSlice = 500000;
constexpr u64 kReleaseShare = 2;
constexpr u32 kReleasePause = 1;
constexpr u32 kDetachmentsPerCheck = 256;
constexpr u64 kCanvasSourcePixels = 2u << 20;

static bool copySvgPixels(ScriptHost& host, const image::Image& picture, u32 width, u32 height, image::Bitmap& bitmap)
{
    const auto drawn = host.scriptSvgPixels(picture, width, height);
    image::ImageCache unused(0);
    const auto* source = drawn ? drawn->decoded(0, unused) : nullptr;
    if (!source)
        return false;
    const usize bytes = static_cast<usize>(source->width) * source->height * sizeof(u32);
    auto* const pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, bytes));
    if (!pixels)
        return false;
    memcpy(pixels, source->pixels, bytes);
    bitmap = { pixels, source->width, source->height };
    return true;
}
constexpr u32 kDocumentsPerReport = 256;
constexpr usize kManyInertDocuments = 256;

static bool isSmallDevice()
{
    constexpr u64 kSmallDevice = 192u << 20;
    static const bool small = ScriptRuntime::deviceMemory() < kSmallDevice;
    return small;
}

static usize detachedMemoryLimit()
{
    static const usize limit = [] {
        constexpr u64 kShare = 6;
        constexpr u64 kSmallest = 24u << 20;
        constexpr u64 kLargest = 128u << 20;
        constexpr u64 kSmallDeviceShare = 24;
        const u64 memory = ScriptRuntime::deviceMemory();
        if (isSmallDevice())
            return static_cast<usize>(memory / kSmallDeviceShare);
        const u64 share = memory / kShare;
        return static_cast<usize>(share < kSmallest ? kSmallest : share > kLargest ? kLargest : share);
    }();
    return limit;
}

void ScriptDocument::subscribeToNodeRelease()
{
    dom::NodeReleaseHooks hooks;
    hooks.context = this;
    hooks.isBusy = [](void* context, const dom::DetachedTree& tree) { return static_cast<ScriptDocument*>(context)->holdsDetachedTree(tree); };
    hooks.forget = [](void* context, const dom::DetachedTree& tree) { static_cast<ScriptDocument*>(context)->forgetDetachedTree(tree); };
    m_host->scriptDocument().setNodeReleaseHooks(dom::NodeReleaseOwner::Script, hooks);
}

void ScriptDocument::scheduleNodeRelease(dom::Node* node)
{
    dom::Document& document = m_host->scriptDocument();
    if (document.nodeReleaseMode() == dom::NodeReleaseMode::Off || !node || node == document.root()
        || node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE || node->owner_document->user != document.raw()->dom_document.user)
        return;
    document.noteDetached(node);
    m_detachedLately = true;
    const bool urgent = document.nodeReleaseMode() == dom::NodeReleaseMode::Immediate
        || (node->type == LXB_DOM_NODE_TYPE_DOCUMENT && m_inertDocuments.size() >= kManyInertDocuments)
        || (!(++m_detachments % kDetachmentsPerCheck) && document.liveMemory() >= m_memoryAfterRelease + detachedMemoryLimit());
    if (urgent && !m_releasingNodes && !m_releaseIsUrgent) {
        m_host->scriptNetwork().loop.cancel(m_releaseTimer);
        m_releaseTimer = {};
        m_releaseIsUrgent = true;
    }
    if (!m_releaseTimer.isValid())
        m_releaseTimer = m_host->scriptNetwork().loop.schedule(urgent ? 0 : kReleaseIdleDelay, &releaseTimerFired, this);
}

void ScriptDocument::nodeRemoved(dom::Node* node)
{
    m_host->scriptDocument().dropFormLinks(node);
    scheduleNodeRelease(node);
}

bool ScriptDocument::holdsDetachedTree(const dom::DetachedTree& tree)
{
    if (m_keepsFormerNodes) {
        const void* owner = m_host->scriptDocument().raw()->dom_document.user;
        for (const dom::Node* node : tree.nodes()) {
            if (node->owner_document->user != owner)
                return true;
        }
    }
    if (m_runtime.m_heldRoots.contains(tree.root()))
        return true;
    if (tree.root()->type == LXB_DOM_NODE_TYPE_DOCUMENT && reinterpret_cast<uptr>(tree.root()->user) + 1 != tree.nodes().size())
        return true;
    for (const dom::Node* scope : m_adoptedScopes) {
        if (tree.contains(scope))
            return true;
    }
    for (dom::Node* streamed : m_streamedDocuments) {
        const auto* parser = static_cast<const lxb_html_parser_t*>(lxb_dom_interface_document(streamed)->parser);
        if (!parser || tree.root() == streamed)
            continue;
        const lexbor_array_t* const lists[] { parser->tree->open_elements, parser->tree->active_formatting };
        for (const lexbor_array_t* list : lists) {
            for (usize index = 0; index < list->length; ++index) {
                auto* node = static_cast<const dom::Node*>(list->list[index]);
                if (node && node != lxb_dom_interface_node(lxb_html_tree_active_formatting_marker()) && tree.contains(node))
                    return true;
            }
        }
        if (parser->tree->form && tree.contains(lxb_dom_interface_node(parser->tree->form)))
            return true;
    }
    return false;
}

void ScriptDocument::forgetStreamed(dom::Node* document)
{
    for (usize index = 0; index < m_streamedDocuments.size(); ++index) {
        if (m_streamedDocuments[index] == document) {
            m_streamedDocuments.remove(index);
            return;
        }
    }
}

void ScriptDocument::forgetDetachedTree(const dom::DetachedTree& tree)
{
    m_inertDocuments.remove(tree.root());
    forgetStreamed(tree.root());
    if (m_nodeDocuments.isEmpty() && m_attachedAttributeNames.isEmpty())
        return;
    const auto* page = &m_host->scriptDocument().raw()->dom_document;
    for (dom::Node* node : tree.nodes()) {
        forgetOwner(node);
        if (!dom::isElement(node))
            continue;
        auto* element = dom::asElement(node);
        for (auto* attribute = element->first_attr; attribute; attribute = attribute->next) {
            forgetOwner(&attribute->node);
            m_attachedAttributeNames.remove(&attribute->node);
        }
        if (node->owner_document == page)
            continue;
        auto* creator = lxb_html_interface_document(node->owner_document);
        if (creator->head && lxb_dom_interface_node(creator->head) == node)
            creator->head = nullptr;
        if (creator->body && lxb_dom_interface_node(creator->body) == node)
            creator->body = nullptr;
    }
}

void ScriptDocument::reportNodeMemory(usize size)
{
    js::adjustNodeMemory(m_runtime.raw(), static_cast<i64>(size) - static_cast<i64>(m_reportedNodeMemory));
    m_reportedNodeMemory = size;
}

void ScriptDocument::countOwner(dom::Node* node, dom::Node* owner, isize change)
{
    const dom::Node* page = m_host->scriptDocument().root();
    dom::Node* const creator = &node->owner_document->node;
    const auto count = [&](dom::Node* document) {
        if (document != page && m_inertDocuments.contains(document))
            document->user = reinterpret_cast<void*>(reinterpret_cast<isize>(document->user) + change);
    };
    count(owner);
    if (creator != owner)
        count(creator);
}

void ScriptDocument::setOwner(dom::Node* node, dom::Node* owner)
{
    if (dom::Node* const* known = m_nodeDocuments.find(node))
        countOwner(node, *known, -1);
    m_nodeDocuments.set(node, owner);
    countOwner(node, owner, 1);
}

void ScriptDocument::forgetOwner(dom::Node* node)
{
    dom::Node* const* known = m_nodeDocuments.isEmpty() ? nullptr : m_nodeDocuments.find(node);
    if (!known)
        return;
    dom::Node* const owner = *known;
    countOwner(node, owner, -1);
    m_nodeDocuments.remove(node);
    dom::Node* const documents[] { owner, &node->owner_document->node };
    for (dom::Node* document : documents) {
        if (m_inertDocuments.contains(document) && !document->script)
            m_host->scriptDocument().noteDetachedRoot(document);
    }
}

void ScriptDocument::releaseTimerFired(void* opaque)
{
    ScriptDocument& document = *static_cast<ScriptDocument*>(opaque);
    document.m_releaseTimer = {};
    document.m_releaseIsUrgent = false;
    if (document.m_runtime.isRunning()) {
        document.m_releaseTimer = document.m_host->scriptNetwork().loop.schedule(kReleaseRetryDelay, &releaseTimerFired, opaque);
        return;
    }
    dom::Document& nodes = document.m_host->scriptDocument();
    net::EventLoop& loop = document.m_host->scriptNetwork().loop;
    const bool immediate = nodes.nodeReleaseMode() == dom::NodeReleaseMode::Immediate;
    const usize limit = document.m_memoryAfterRelease + detachedMemoryLimit();
    const usize live = nodes.liveMemory();
    const bool crowded = live >= limit;
    const u32 collections = js::collectionCount(document.m_runtime.raw());
    const bool collectedDocuments = collections != document.m_releaseCollections && document.m_inertDocuments.size() >= kManyInertDocuments;
    if (!document.m_releasingNodes && !immediate && document.m_detachedLately && !crowded && !collectedDocuments) {
        document.m_detachedLately = false;
        document.m_releaseTimer = loop.schedule(kReleaseIdleDelay, &releaseTimerFired, opaque);
        return;
    }
    document.m_detachedLately = false;
    if (!document.m_releasingNodes) {
        document.m_releaseFollowsCollection = collections != document.m_releaseCollections;
        document.m_releaseCollections = collections;
    }
    NodeCollection::collectHeldRoots(document.m_runtime);
    const u64 start = platform::monotonicMicroseconds();
    const u64 elapsed = document.m_releasingNodes ? start - document.m_lastRelease : 0;
    const u64 excess = crowded ? elapsed * (live - limit) / detachedMemoryLimit() : 0;
    const u64 share = elapsed / kReleaseShare + (excess < elapsed ? excess : elapsed);
    const u64 slice = share < kReleaseSlice ? kReleaseSlice : share > kLongestReleaseSlice ? kLongestReleaseSlice : share;
    document.m_releasingNodes = nodes.releaseDetached(start + slice);
    document.m_lastRelease = platform::monotonicMicroseconds();
    document.m_runtime.m_heldRoots.clear();
    if (document.m_releasingNodes) {
        document.m_releaseTimer = loop.schedule(kReleasePause, &releaseTimerFired, opaque);
        return;
    }
    const usize remaining = nodes.liveMemory();
    if ((document.m_releaseFollowsCollection && !nodes.awaitsRelease()) || remaining < document.m_memoryAfterRelease)
        document.m_memoryAfterRelease = remaining;
    document.reportNodeMemory(remaining);
}

void ScriptDocument::releaseNodesDuringScript(ScriptRuntime& runtime)
{
    for (ScriptDocument* document : runtime.m_windowDocuments) {
        if (document->m_releaseIsUrgent)
            document->releaseNodesDuringScript();
    }
}

void ScriptDocument::releaseNodesDuringScript()
{
    dom::Document& nodes = m_host->scriptDocument();
    m_releaseIsUrgent = false;
    const auto release = [&] {
        NodeCollection::collectHeldRoots(m_runtime);
        while (nodes.releaseDetached(platform::monotonicMicroseconds() + kLongestReleaseSlice))
            continue;
        m_runtime.m_heldRoots.clear();
        return nodes.liveMemory();
    };
    usize remaining = release();
    if (remaining >= m_memoryAfterRelease + detachedMemoryLimit() / 2) {
        js::runGarbageCollector(m_runtime.raw());
        remaining = release();
        m_memoryAfterRelease = remaining;
    }
    reportNodeMemory(remaining);
}

void ScriptDocument::groupWrappers(ScriptRuntime& runtime)
{
    for (ScriptDocument* document : runtime.m_windowDocuments)
        document->groupDetachedWrappers();
}

void ScriptDocument::collectYoungWrappers(ScriptRuntime& runtime, js::CollectionStage stage)
{
    for (ScriptDocument* document : runtime.m_windowDocuments) {
        if (stage == js::CollectionStage::YoungBegins)
            document->loosenYoungWrappers();
        else
            document->sweepYoungWrappers();
    }
}

void ScriptDocument::loosenYoungWrappers()
{
    uptr untouchedShape = 0;
    m_youngWrappers = 0;
    for (Wrapper* wrapper = m_firstWrapper; wrapper && wrapper->youngCollections < kYoungWrapperCollections; wrapper = wrapper->next) {
        ++wrapper->youngCollections;
        ++m_youngWrappers;
        const bool hasState = wrapper->listenerTypes || wrapper->customElement || wrapper->blocksTouch || wrapper->pinned;
        if (!hasState && wrapper->object.isUntouched(untouchedShape))
            wrapper->object.allowExpiry();
        else
            wrapper->object.hold();
    }
}

void ScriptDocument::sweepYoungWrappers()
{
    Wrapper* wrapper = m_firstWrapper;
    for (; m_youngWrappers; --m_youngWrappers) {
        Wrapper* next = wrapper->next;
        if (wrapper->object.hasExpired())
            releaseWrapper(wrapper);
        wrapper = next;
    }
}

dom::Node* ScriptDocument::groupOwner(dom::Node* root) const
{
    dom::Node* const* owner = m_nodeDocuments.isEmpty() ? nullptr : m_nodeDocuments.find(root);
    return owner && *owner != m_host->scriptDocument().root() ? *owner : root;
}

void ScriptDocument::groupDetachedWrappers()
{
    for (Wrapper* wrapper = m_firstWrapper; wrapper; wrapper = wrapper->next) {
        wrapper->nextMember = nullptr;
        wrapper->pinned = false;
    }
    Vector<Wrapper*, Pool::Script> groups;
    HashMap<dom::Node*, Wrapper*, DefaultHash<dom::Node*>, Pool::Script> representatives;
    const dom::Node* visitedParent = nullptr;
    dom::Node* visitedRoot = nullptr;
    const dom::Node* const page = m_host->scriptDocument().root();
    for (Wrapper* wrapper = m_firstWrapper; wrapper; wrapper = wrapper->next) {
        dom::Node* node = wrapper->node;
        const bool sharesParent = node->parent && node->parent == visitedParent;
        dom::Node* root = sharesParent ? visitedRoot : wrapperGroupRoot(node);
        if (!sharesParent && root != page && root->type != LXB_DOM_NODE_TYPE_DOCUMENT)
            root = groupOwner(root);
        visitedParent = node->parent;
        visitedRoot = root;
        Wrapper* group = root == page ? nullptr : root == node ? wrapper : wrapperFor(root);
        if (!group && root != page) {
            if (Wrapper** representative = representatives.find(root)) {
                group = *representative;
            } else {
                representatives.set(root, wrapper);
                group = wrapper;
            }
        }
        if (!group) {
            wrapper->object.hold();
            if (wrapper->linked)
                js::setSlot(wrapper->object, 0, js::kUndefined);
            wrapper->linked = false;
            continue;
        }
        if (dom::isElement(node) && m_host->scriptPendingActivity(dom::asElement(node)))
            group->pinned = true;
        if (group == wrapper) {
            groups.push(group);
            continue;
        }
        wrapper->nextMember = group->nextMember;
        group->nextMember = wrapper;
    }
    for (Wrapper* group : groups) {
        for (Wrapper* member = group; member; member = member->nextMember) {
            const js::Value next = (member->nextMember ? member->nextMember : group)->object;
            if (!js::isSame(js::slot(member->object, 0), next))
                js::setSlot(member->object, 0, next);
            member->linked = true;
            if (group->pinned)
                member->object.hold();
            else
                member->object.allowCollection(member, &finalizeWrapper);
        }
    }
}

void ScriptDocument::finalizeWrapper(js::Runtime*, void* opaque)
{
    auto* wrapper = static_cast<Wrapper*>(opaque);
    wrapper->owner->releaseWrapper(wrapper);
}

WebStorageArea* ScriptDocument::storageArea(bool session, StringView origin)
{
    if (session) {
        const u32 sessionId = m_host->scriptSession();
        usize count = 0;
        for (auto& store : m_runtime.m_sessionStorage) {
            if (store.session != sessionId)
                continue;
            if (origin == StringView(store.origin.data(), store.origin.size()))
                return store.area;
            ++count;
        }
        if (count >= 128) {
            js::throwDOMException(m_context, "QuotaExceededError", "Unable to write storage.");
            return nullptr;
        }
        WebStorageArea* area = createSessionStorage();
        if (!area) {
            js::throwOutOfMemory(m_context);
            return nullptr;
        }
        ScriptRuntime::SessionStorage store { sessionId, {}, area };
        store.origin.append(origin.data(), origin.length());
        m_runtime.m_sessionStorage.push(move(store));
        return area;
    }
    if (m_localStorage && origin == StringView(m_localStorageOrigin.data(), m_localStorageOrigin.size()))
        return m_localStorage;
    WebStorageArea* area = acquireWebStorage(m_context, storageProfile(), origin);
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
    for (Wrapper* wrapper = m_firstWrapper; wrapper; wrapper = wrapper->next) {
        if (wrapper->blocksTouch)
            nodes.push(wrapper->node);
    }
}

void ScriptDocument::releaseWrapper(Wrapper* wrapper)
{
    dom::Node* node = wrapper->node;
    unlinkWrapper(wrapper);
    destroyWrapper(wrapper);
    if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE && !lxb_dom_interface_attr(node)->owner) {
        forgetOwner(node);
        lxb_dom_attr_interface_destroy(lxb_dom_interface_attr(node));
        return;
    }
    if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE)
        node = lxb_dom_interface_node(lxb_dom_interface_attr(node)->owner);
    if (!node->parent || m_host->scriptDocument().hasTreesHeldByScript())
        scheduleNodeRelease(node);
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
    const bool movesToMain = owner == document.root();
    if (movesToMain && !parsed && m_nodeDocuments.isEmpty())
        return;
    const bool recordsOwner = !movesToMain || !m_nodeDocuments.isEmpty();
    Vector<dom::Node*, Pool::Script> roots;
    roots.push(node);
    while (!roots.isEmpty()) {
        auto* root = roots.last();
        roots.pop();
        for (auto* current = root; current; current = dom::nextInTree(root, current)) {
            if (recordsOwner && current->type != LXB_DOM_NODE_TYPE_DOCUMENT) {
                if (!movesToMain || m_nodeDocuments.contains(current))
                    setOwner(current, owner);
            }
            if (dom::isElement(current)) {
                auto* element = dom::asElement(current);
                if (parsed) {
                    document.refreshElement(element);
                    if (current->local_name == LXB_TAG_SCRIPT)
                        document.ensureData(element)->inertScript = true;
                }
                const auto* data = dom::data(element);
                if (auto* shadow = data ? data->shadowRoot : nullptr)
                    roots.push(shadow);
                if (auto* content = templateContent(current))
                    roots.push(content);
            }
        }
    }
}

void ScriptDocument::collectMovedPositions(lxb_html_document_t* inert, Vector<ParserPosition, Pool::Script>& positions) const
{
    const auto* parser = static_cast<const lxb_html_parser_t*>(inert->dom_document.parser);
    if (!parser)
        return;
    const auto add = [&](dom::Node* parent) {
        for (const ParserPosition& position : positions) {
            if (position.parent == parent)
                return;
        }
        dom::Node* last = parent->last_child;
        ParserPosition position { parent, last, last ? last->prev : nullptr, 0, {} };
        if (last && last->type == LXB_DOM_NODE_TYPE_TEXT) {
            const auto& data = lxb_dom_interface_character_data(last)->data;
            position.textLength = data.length;
            if (m_mutationFlags & kObserversPresent)
                position.text.append(reinterpret_cast<const char*>(data.data), data.length);
        }
        positions.push(move(position));
    };
    const lexbor_array_t& open = *parser->tree->open_elements;
    for (usize index = 0; index < open.length; ++index) {
        auto* node = static_cast<dom::Node*>(open.list[index]);
        if (dom::treeRoot(node) == &inert->dom_document.node)
            continue;
        if (node->local_name == LXB_TAG_TABLE && node->ns == LXB_NS_HTML && node->parent)
            add(node->parent);
        dom::Node* content = templateContent(node);
        add(content ? content : node);
    }
}

js::Value ScriptDocument::announceParsed(dom::Node* document, Vector<ParserPosition, Pool::Script>& positions)
{
    assignDocument(document, document, true);
    if (positions.isEmpty())
        return js::kTrue;
    js::Value changes = js::newArray(m_context);
    if (js::isException(changes))
        return changes;
    u32 count = 0;
    const auto record = [&](dom::Node* node, js::Value previousText) {
        const js::Value values[] { wrap(node), previousText };
        for (js::Value value : values) {
            if (js::isException(value) || js::setElement(m_context, changes, count++, value) < 0)
                return false;
        }
        return true;
    };
    Vector<dom::Node*, Pool::Script> inserted;
    for (usize index = positions.size(); index > 0; --index) {
        const ParserPosition& position = positions[index - 1];
        dom::Node* parent = position.parent;
        dom::Node* owner = ownerDocument(parent);
        if (position.last && (position.last->parent != parent || position.last->prev != position.beforeLast)) {
            assignDocument(parent, owner, true);
            if (!dom::isElement(parent))
                continue;
            mutated(parent, Mutation::Children);
            for (dom::Node* child = parent->first_child; child; child = child->next) {
                if (!hasWrapper(child))
                    inserted.push(child);
            }
            continue;
        }
        if (position.last && position.last->type == LXB_DOM_NODE_TYPE_TEXT
            && lxb_dom_interface_character_data(position.last)->data.length != position.textLength) {
            mutated(dom::isElement(parent) || dom::shadowHost(parent) ? parent : parent->parent, Mutation::Children);
            if (!record(position.last, string(StringView(position.text.data(), position.text.size()))))
                return js::kException;
        }
        for (dom::Node* child = position.last ? position.last->next : parent->first_child; child; child = child->next)
            inserted.push(child);
    }
    for (dom::Node* node : inserted) {
        assignDocument(node, ownerDocument(node->parent), true);
        mutated(node, Mutation::Insertion);
        if (!record(node, js::kNull))
            return js::kException;
    }
    return changes;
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
    inert->dom_document.node.user = nullptr;
    m_inertDocuments.set(&inert->dom_document.node, true);
    if (!(++m_createdDocuments % kDocumentsPerReport))
        reportNodeMemory(m_host->scriptDocument().liveMemory());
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
    return m_inertDocuments.contains(node) ? lxb_html_interface_document(lxb_dom_interface_document(node)) : nullptr;
}

bool ScriptDocument::sharesOriginWithAllWindows() const
{
    for (const ScriptDocument* document : m_runtime.m_windowDocuments) {
        if (!sharesOrigin(*document))
            return false;
    }
    return true;
}

ScriptDocument* ScriptDocument::entryDocument()
{
    if (m_runtime.m_proxyCaller)
        return m_runtime.m_proxyCaller;
    auto* context = js::entryContext(m_context);
    return context ? static_cast<ScriptDocument*>(js::contextOpaque(context)) : this;
}

ScriptDocument::Wrapper* ScriptDocument::foreignWrapper(js::Value value) const
{
    if (!js::isObject(value))
        return nullptr;
    auto* wrapper = static_cast<Wrapper*>(js::opaque(value, m_runtime.classId(ScriptClass::Node)));
    return wrapper && wrapper->owner != this && wrapper->owner->m_context && sharesOrigin(*wrapper->owner) ? wrapper : nullptr;
}

js::Value ScriptDocument::transferNode(dom::Node* owner, Wrapper* source)
{
    ScriptDocument& former = *source->owner;
    dom::Node* root = source->node;
    if (!owner || owner->type != LXB_DOM_NODE_TYPE_DOCUMENT || root->parent || root->type == LXB_DOM_NODE_TYPE_DOCUMENT || dom::shadowHost(root))
        return js::throwDOMException(m_context, "HierarchyRequestError", "The node cannot be moved to this document");
    Vector<ClonedNode, Pool::Script> nodes;
    dom::Node* copy = cloneTree(root, owner, true, &former, &nodes);
    if (!copy)
        return js::throwOutOfMemory(m_context);
    NodeCollection::releaseMoved(former, root);
    js::Value moved = js::newArray(m_context);
    u32 count = 0;
    const auto move = [&](dom::Node* from, dom::Node* to) {
        while (auto* wrapper = static_cast<Wrapper*>(from->script)) {
            const js::Value object = wrapper->object;
            auto* replacement = newWrapper();
            replacement->customElement = wrapper->customElement;
            js::setOpaque(object, replacement);
            former.unlinkWrapper(wrapper);
            former.destroyWrapper(wrapper);
            addWrapper(replacement, to, object);
            js::setElement(m_context, moved, count++, object);
        }
    };
    for (const ClonedNode& pair : nodes) {
        move(pair.source, pair.target);
        if (!dom::isElement(pair.source))
            continue;
        auto* copy = dom::asElement(pair.target)->first_attr;
        for (auto* attribute = dom::asElement(pair.source)->first_attr; attribute && copy; attribute = attribute->next, copy = copy->next)
            move(&attribute->node, &copy->node);
    }
    NodeCollection::followMoved(former);
    if (root->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
        former.forgetOwner(root);
        lxb_dom_attr_interface_destroy(lxb_dom_interface_attr(root));
    } else {
        former.nodeRemoved(root);
    }
    return moved;
}

dom::Node* ScriptDocument::cloneTree(dom::Node* node, dom::Node* owner, bool deep, ScriptDocument* former, Vector<ClonedNode, Pool::Script>* clones)
{
    auto& document = m_host->scriptDocument();
    auto* target = &document.raw()->dom_document;
    auto shallow = [&](dom::Node* original) -> dom::Node* {
        dom::Node* copy;
        if (original->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT)
            copy = lxb_dom_interface_node(lxb_dom_document_create_document_fragment(&document.raw()->dom_document));
        else if (original->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            auto* attribute = lxb_dom_attr_interface_clone(former ? target : original->owner_document, lxb_dom_interface_attr(original));
            if (attribute && !former) {
                if (auto* name = m_attachedAttributeNames.find(original))
                    attribute->qualified_name = *name;
            }
            copy = lxb_dom_interface_node(attribute);
        }
        else
            copy = former ? lxb_dom_document_import_node(target, original, false) : lxb_dom_node_clone(original, false);
        if (!copy)
            return nullptr;
        copy->user = nullptr;
        if (clones)
            clones->push({ original, copy });
        if (dom::isElement(copy)) {
            document.refreshElement(dom::asElement(copy));
            if (const auto* source = dom::data(dom::asElement(original))) {
                auto* target = document.ensureData(dom::asElement(copy));
                target->state |= source->state & (dom::kStateChecked | dom::kStateCheckedOverride | dom::kStateOptionDirty | dom::kStateIndeterminate);
                target->inertScript = source->inertScript || (clones && former->m_host->scriptStarted(dom::asElement(original)));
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
    const auto visit = [&](const Pair& pair) {
        const auto* data = dom::isElement(pair.source) ? dom::data(dom::asElement(pair.source)) : nullptr;
        if ((data && data->shadowRoot) || (pair.descendants && (pair.source->first_child || templateContent(pair.source))))
            work.push(pair);
    };
    visit({node, copy, deep});
    while (!work.isEmpty()) {
        Pair pair = work.last();
        work.pop();
        if (dom::isElement(pair.source)) {
            const auto* source = dom::data(dom::asElement(pair.source));
            if (source && source->shadowRoot && (clones || (source->shadowFlags & dom::kShadowClonable))) {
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
        if (auto* content = templateContent(pair.source)) {
            work.push({content, templateContent(pair.target), true});
            if (clones)
                clones->push({ content, templateContent(pair.target) });
        }
        for (auto* child = pair.source->first_child; child; child = child->next) {
            auto* cloned = shallow(child);
            if (!cloned)
                return nullptr;
            lxb_dom_node_insert_child(pair.target, cloned);
            visit({child, cloned, true});
        }
    }
    assignDocument(copy, owner);
    return copy;
}

static u16 reactionIndex(u32 reactions)
{
    return reactions <= 0xffff ? static_cast<u16>(reactions) : 0;
}

static bool inDocument(dom::Node* node)
{
    return dom::shadowIncludingRoot(node)->type == LXB_DOM_NODE_TYPE_DOCUMENT;
}

bool ScriptDocument::isConnected(dom::Node* node)
{
    return dom::shadowIncludingRoot(node) == m_host->scriptDocument().root();
}

static bool formAssociated(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    if (dom::isFormAssociatedCustomElement(element))
        return true;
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
    if (dom::isFormAssociatedCustomElement(element))
        return true;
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
    if (noNamespace && name == "selected" && dom::isHtml(element) && dom::tagId(element) == LXB_TAG_OPTION)
        dom::selectedAttributeChanged(m_host->scriptDocument(), element);
    if (name == "style")
        noteSerializedStyle(dom::asNode(element), false);
    auto& document = m_host->scriptDocument();
    Vector<Atom, Pool::Script> previousClasses;
    if (const auto* data = dom::data(element); data && name == StringView("class"))
        previousClasses.append(data->classes, data->classCount);
    const auto* known = dom::data(element);
    if (!noNamespace || !known || known->tag == Atom() || name.equalsIgnoringAsciiCase("class") || name.equalsIgnoringAsciiCase("id"))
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
    document.prepareSubtree(node);
    if (mutation == Mutation::Insertion && dom::isElement(node)) {
        if (dom::Element* select = dom::optionListOwner(node->parent))
            dom::optionsInserted(document, select, node);
    }
    if (isConnected(node)) {
        m_host->scriptInserted(node);
        m_host->scriptMutated(node, mutation);
    }
}

void ScriptDocument::runInsertedElements()
{
    Vector<dom::Node*, Pool::Script> scripts;
    m_host->takeInsertedElements(scripts);
    if (scripts.isEmpty())
        return;
    js::Value kept = wrapAll(scripts);
    if (js::isException(kept))
        return;
    for (dom::Node* node : scripts)
        m_host->runInsertedElement(dom::asElement(node));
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
    if (script.m_resolvingFormState || !script.m_context)
        return 0;
    js::Scope scope(script.m_context);
    if (!js::isFunction(script.m_context, script.m_formState))
        return 0;
    script.m_resolvingFormState = true;
    script.m_runtime.beginTask(ScriptRuntime::kTaskBudget);
    js::Value argument = script.wrap(dom::asNode(element));
    js::Value result = js::isException(argument) ? js::kException : js::call(script.m_context, script.m_formState, js::kUndefined, 1, &argument);
    u32 flags = 0;
    if (js::isException(result) || js::toUint32(script.m_context, &flags, result) < 0)
        js::takeException(script.m_context);
    script.m_runtime.endTask();
    script.m_resolvingFormState = false;
    script.m_host->scriptDocument().ensureData(element)->formState = static_cast<u8>(flags);
    return flags;
}

void ScriptDocument::queueMediaElementsCallback(void* opaque)
{
    auto& script = *static_cast<ScriptDocument*>(opaque);
    script.m_host->scriptDocument().setMediaElementHook(nullptr, nullptr);
    js::Scope scope(script.m_context);
    js::Value callback = script.m_mediaElementsCallback;
    script.m_mediaElementsCallback = js::kUndefined;
    js::enqueueMicrotask(script.m_context, callback);
}

void ScriptDocument::noteParsedDetails(void* opaque, dom::Element* element)
{
    auto& script = *static_cast<ScriptDocument*>(opaque);
    js::Scope scope(script.m_context);
    if (script.m_parsedDetails.isEmpty())
        js::enqueueMicrotask(script.m_context, script.m_parsedDetailsCallback);
    script.m_parsedDetails.push(js::Global(script.wrap(dom::asNode(element))));
}

js::Value ScriptDocument::parsedDetails(js::Value callback)
{
    if (js::isFunction(m_context, callback)) {
        m_parsedDetailsCallback = callback;
        m_host->scriptDocument().setDetailsHook(&noteParsedDetails, this);
        return js::kUndefined;
    }
    js::Value result = js::newArray(m_context);
    for (usize index = 0; index < m_parsedDetails.size(); ++index)
        js::setElement(m_context, result, static_cast<u32>(index), js::Value(m_parsedDetails[index]));
    m_parsedDetails.clear();
    return result;
}

const SelectorQuery* ScriptDocument::parsedSelector(StringView selector)
{
    const auto* parsed = m_selectors.find(selector, m_host->scriptDocument().atoms());
    if (!parsed)
        js::throwDOMException(m_context, "SyntaxError", "'%.*s' is not a valid selector", static_cast<int>(selector.length()), selector.data());
    return parsed;
}

js::Value ScriptDocument::query(dom::Node* root, js::Value selector, QueryMode mode, js::Value prototype)
{
    Vector<char> source;
    if (!text(selector, source))
        return js::kException;
    const auto* parsed = parsedSelector(StringView(source.data(), source.size()));
    if (!parsed)
        return js::kException;
    const bool descendants = mode == QueryMode::First || mode == QueryMode::All || mode == QueryMode::Collection;
    const SelectorQuery::Target target { m_host->scriptDocument(), lxb_dom_interface_document(ownerDocument(root)),
        descendants && dom::isElement(root) ? dom::asElement(root) : nullptr };
    if (mode == QueryMode::Matches)
        return js::newBool(m_context, dom::isElement(root) && parsed->matches(dom::asElement(root), target));
    if (mode == QueryMode::Closest) {
        for (dom::Node* node = root; dom::isElement(node); node = node->parent) {
            if (parsed->matches(dom::asElement(node), target))
                return wrap(node);
        }
        return js::kNull;
    }
    if (mode == QueryMode::First) {
        dom::Element* found = nullptr;
        if (const Atom id = parsed->wantedId(target); !id.isNull() && root->type == LXB_DOM_NODE_TYPE_DOCUMENT) {
            found = m_identifiedElements.find(root, m_host->scriptDocument().atoms().string(id));
            return found ? wrap(dom::asNode(found)) : js::kNull;
        }
        parsed->walk(root, target, [&](dom::Element* element) {
            found = element;
            return false;
        });
        return found ? wrap(dom::asNode(found)) : js::kNull;
    }
    Vector<dom::Node*, Pool::Script> found;
    parsed->walk(root, target, [&](dom::Element* element) {
        found.push(dom::asNode(element));
        return true;
    });
    if (mode == QueryMode::Collection) {
        js::Value rootObject = wrap(root);
        js::Value collection = NodeCollection::createStatic(m_context, prototype, rootObject, found);
        return collection;
    }
    return wrapAll(found);
}

js::Value ScriptDocument::wrapAll(const Vector<dom::Node*, Pool::Script>& nodes)
{
    js::Value results = js::newArray(m_context);
    for (usize index = 0; index < nodes.size() && !js::isException(results); ++index) {
        if (js::defineElement(m_context, results, static_cast<u32>(index), wrap(nodes[index]), js::kOpenProperty) < 0)
            return js::kException;
    }
    return results;
}

bool ScriptDocument::collectCustomElements(dom::Node* root, bool childrenOnly, bool builtIns, Vector<dom::Node*, Pool::Script>* found)
{
    for (dom::Node* node = childrenOnly ? root->first_child : root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        auto* element = dom::asElement(node);
        bool custom = node->local_name >= LXB_TAG__LAST_ENTRY && dom::localName(element).find('-') != StringView::kNotFound;
        if (!custom && builtIns) {
            const auto* wrapper = wrapperFor(node);
            custom = (wrapper && wrapper->customElement) || dom::hasAttribute(element, "is");
        }
        if (custom) {
            if (!found)
                return true;
            found->push(node);
        }
        dom::Node* shadow = dom::shadowRoot(element);
        if (shadow && collectCustomElements(shadow, true, builtIns, found) && !found)
            return true;
    }
    return false;
}

bool ScriptDocument::hasCustomElements(dom::Node* root, bool childrenOnly, bool builtIns)
{
    return collectCustomElements(root, childrenOnly, builtIns, nullptr);
}

static bool containsSlot(dom::Node* root)
{
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (dom::isElement(node) && node->local_name == LXB_TAG_SLOT)
            return true;
    }
    return false;
}

static bool affectsSlots(dom::Node* parent, dom::Node* added)
{
    if (!parent)
        return false;
    dom::Node* own = dom::isElement(parent) ? dom::shadowRoot(dom::asElement(parent)) : nullptr;
    if (own && containsSlot(own))
        return true;
    dom::Node* root = dom::treeRoot(parent);
    return dom::shadowHost(root) && (containsSlot(root) || (added && containsSlot(added)));
}

static bool containsToken(const Vector<StringView>& tokens, StringView wanted)
{
    for (StringView token : tokens) {
        if (token == wanted)
            return true;
    }
    return false;
}

static void appendToken(Vector<StringView>& tokens, StringView token)
{
    if (!containsToken(tokens, token))
        tokens.push(token);
}

static Vector<StringView> tokenSet(dom::Element* element, StringView name)
{
    Vector<StringView> tokens;
    const auto* attribute = findAttribute(element, name, true, {});
    const StringView value = attribute ? attributeValue(*attribute) : StringView();
    for (usize end = 0; end < value.length();) {
        usize begin = end;
        while (begin < value.length() && isAsciiWhitespace(value[begin]))
            ++begin;
        end = begin;
        while (end < value.length() && !isAsciiWhitespace(value[end]))
            ++end;
        if (end > begin)
            appendToken(tokens, value.substring(begin, end - begin));
    }
    return tokens;
}

template <typename Visitor> static void visitTokens(StringView value, Visitor&& visit)
{
    for (usize end = 0; end < value.length();) {
        usize begin = end;
        while (begin < value.length() && isAsciiWhitespace(value[begin]))
            ++begin;
        end = begin;
        while (end < value.length() && !isAsciiWhitespace(value[end]))
            ++end;
        if (end > begin)
            visit(value.substring(begin, end - begin));
    }
}

static bool holdsToken(StringView value, StringView wanted)
{
    bool found = false;
    visitTokens(value, [&](StringView token) { found |= token == wanted; });
    return found;
}

js::Value ScriptDocument::editToken(dom::Element* element, int count, js::Value* arguments)
{
    enum Edit : u32 { Toggle, Add, Remove };
    Vector<char> nameText, tokenText;
    u32 edit = Toggle;
    if (js::toUint32(m_context, &edit, arguments[2]) < 0 || !text(arguments[1], nameText) || !text(arguments[3], tokenText))
        return js::kException;
    const StringView name(nameText.data(), nameText.size());
    const StringView token(tokenText.data(), tokenText.size());
    if (token.isEmpty() || !writesPlainAttributes() || attributeWriteHasSideEffects(element, name))
        return js::kNull;
    for (usize index = 0; index < token.length(); ++index) {
        if (isAsciiWhitespace(token[index]))
            return js::kNull;
    }
    const auto* attribute = findAttribute(element, name, true, {});
    const StringView value = attribute ? attributeValue(*attribute) : StringView();
    const bool present = holdsToken(value, token);
    if (edit == Toggle) {
        const bool wanted = count > 4 && !js::isUndefined(arguments[4]) ? js::toBool(m_context, arguments[4]) > 0 : !present;
        if (wanted == present)
            return js::newBool(m_context, present);
        edit = wanted ? Add : Remove;
    }
    if (!attribute && edit == Remove)
        return js::kFalse;
    Vector<char> joined;
    const auto append = [&](StringView part) {
        if (holdsToken(StringView(joined.data(), joined.size()), part))
            return;
        if (!joined.isEmpty())
            joined.push(' ');
        joined.append(part.data(), part.length());
    };
    visitTokens(value, [&](StringView part) {
        if (edit != Remove || part != token)
            append(part);
    });
    if (edit == Add)
        append(token);
    js::Value written = writePlainText(element, name, StringView(joined.data(), joined.size()));
    return js::isException(written) ? written : js::newBool(m_context, edit == Add);
}

js::Value ScriptDocument::editTokens(dom::Element* element, int count, js::Value* arguments)
{
    enum Edit : u32 { List, Add, Remove, Replace, Validate };
    constexpr u32 kEmptyToken = 1;
    constexpr u32 kTokenWithWhitespace = 2;
    Vector<char> name;
    u32 edit = List;
    if (!text(arguments[1], name) || js::toUint32(m_context, &edit, arguments[2]) < 0)
        return js::kException;
    Vector<Vector<char>> given;
    i64 length = 0;
    if (count > 3 && js::length(m_context, arguments[3], &length) < 0)
        return js::kException;
    for (i64 index = 0; index < length; ++index) {
        js::Value value = js::element(m_context, arguments[3], static_cast<u32>(index));
        Vector<char> token;
        const bool converted = !js::isException(value) && text(value, token);
        if (!converted)
            return js::kException;
        given.push(move(token));
    }
    for (const Vector<char>& token : given) {
        if (token.isEmpty())
            return js::newUint32(m_context, kEmptyToken);
        for (char c : token) {
            if (isAsciiWhitespace(c))
                return js::newUint32(m_context, kTokenWithWhitespace);
        }
    }
    if (edit == Validate)
        return js::kUndefined;
    const StringView attribute(name.data(), name.size());
    const Vector<StringView> current = tokenSet(element, attribute);
    if (edit == List) {
        js::Value list = js::newArray(m_context);
        for (usize index = 0; index < current.size() && !js::isException(list); ++index) {
            if (js::defineElement(m_context, list, static_cast<u32>(index), string(current[index]), js::kOpenProperty) < 0)
                return js::kException;
        }
        return list;
    }
    Vector<StringView> wanted;
    for (const Vector<char>& token : given)
        wanted.push(StringView(token.data(), token.size()));
    if (edit == Replace && (wanted.size() < 2 || !containsToken(current, wanted[0])))
        return js::kUndefined;
    Vector<StringView> next;
    for (StringView token : current) {
        if (edit == Replace && (token == wanted[0] || token == wanted[1]))
            appendToken(next, wanted[1]);
        else if (edit != Remove || !containsToken(wanted, token))
            next.push(token);
    }
    if (edit == Add) {
        for (StringView token : wanted)
            appendToken(next, token);
    }
    if (next.isEmpty() && !findAttribute(element, attribute, true, {}))
        return js::kUndefined;
    Vector<char> joined;
    for (StringView token : next) {
        if (!joined.isEmpty())
            joined.push(' ');
        joined.append(token.data(), token.length());
    }
    return string(StringView(joined.data(), joined.size()));
}

js::Value ScriptDocument::attributeText(const lxb_dom_attr_t* attribute)
{
    if (!attribute)
        return js::kNull;
    return attribute->value ? string(stringView(*attribute->value)) : js::newString(m_context, "");
}

js::Value ScriptDocument::writePlainValue(dom::Element* element, StringView name, js::Value value)
{
    Vector<char> data;
    if (!text(value, data))
        return js::kException;
    return writePlainText(element, name, StringView(data.data(), data.size()));
}

js::Value ScriptDocument::writePlainText(dom::Element* element, StringView name, StringView data)
{
    auto* attribute = findAttribute(element, name, false, {});
    if (attribute) {
        if (attribute->node.ns == LXB_NS__UNDEF && !reloadsUnchanged(attributeName(attribute, true))
            && attributeValue(*attribute) == data)
            return js::kUndefined;
        if (lxb_dom_attr_set_value(attribute, reinterpret_cast<const lxb_char_t*>(data.data()), data.length()) != LXB_STATUS_OK)
            return js::throwOutOfMemory(m_context);
    } else {
        attribute = lxb_dom_attr_interface_create(element->node.owner_document);
        if (!attribute)
            return js::throwOutOfMemory(m_context);
        if (lxb_dom_attr_set_name(attribute, reinterpret_cast<const lxb_char_t*>(name.data()), name.length(), false) != LXB_STATUS_OK
            || lxb_dom_attr_set_value(attribute, reinterpret_cast<const lxb_char_t*>(data.data()), data.length()) != LXB_STATUS_OK) {
            lxb_dom_attr_interface_destroy(attribute);
            return js::throwOutOfMemory(m_context);
        }
        lxb_dom_element_attr_append(element, attribute);
    }
    attributeChanged(element, attributeName(attribute, true), attribute->node.ns == LXB_NS__UNDEF);
    return js::kUndefined;
}

bool ScriptDocument::writesStylePlainly(dom::Element* element) const
{
    static constexpr StringView kStyle("style", 5);
    return writesPlainAttributes()
        && (isCustomElementName(element) ? !(m_mutationFlags & kStyleAttributeObserved) : !attributeWriteHasSideEffects(element, kStyle));
}

void ScriptDocument::noteSerializedStyle(dom::Node* node, bool serialized)
{
    for (auto* wrapper = static_cast<Wrapper*>(node->script); wrapper; wrapper = wrapper->nextForNode)
        wrapper->serializedStyle = serialized && wrapper->owner == this;
}

js::Value ScriptDocument::styleOperation(int operation, dom::Element* element, int count, js::Value* arguments)
{
    static constexpr StringView kStyle("style", 5);
    dom::Node* const node = dom::asNode(element);
    const js::Value declined = operation == kReadStyle ? js::kUndefined : js::kFalse;
    if (operation == kWriteSerializedStyle) {
        if (!js::isString(arguments[1]) || !writesStylePlainly(element))
            return declined;
        if (js::isException(writePlainValue(element, kStyle, arguments[1])))
            return js::kException;
        noteSerializedStyle(node, true);
        return js::kTrue;
    }
    i32 id = -1;
    if (js::toInt32(m_context, &id, arguments[1]) < 0)
        return js::kException;
    if (id < 0 || id >= static_cast<i32>(css::kLonghandCount))
        return declined;
    const auto property = static_cast<css::PropertyId>(id);
    const StringView current = dom::attribute(element, "style");
    const auto* wrapper = wrapperFor(node);
    if (!current.isEmpty() && !(wrapper && wrapper->serializedStyle))
        return declined;
    if (operation == kReadStyle) {
        StringView value;
        return readSerializedStyle(current, property, value) ? js::newStringLen(m_context, value.data(), value.length()) : declined;
    }
    Vector<char> written;
    if (count < 3 || !js::isString(arguments[2]) || !writesStylePlainly(element))
        return declined;
    if (!text(arguments[2], written))
        return js::kException;
    StringView value;
    if (!written.isEmpty()) {
        const bool quirks = m_host->scriptDocument().raw()->dom_document.compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS;
        switch (m_runtime.styleValues().find(property, StringView(written.data(), written.size()), quirks, value)) {
        case StyleValueCache::Outcome::Unknown:
            return declined;
        case StyleValueCache::Outcome::Rejected:
            return js::kTrue;
        case StyleValueCache::Outcome::Written:
            break;
        }
    }
    Vector<char> output;
    switch (editSerializedStyle(current, property, value, output)) {
    case StyleEdit::Declined:
        return declined;
    case StyleEdit::Unchanged:
        return js::kTrue;
    case StyleEdit::Changed:
        break;
    }
    if (js::isException(writePlainText(element, kStyle, StringView(output.data(), output.size()))))
        return js::kException;
    noteSerializedStyle(node, true);
    return js::kTrue;
}

bool ScriptDocument::observesAttribute(u32 reactions, StringView name) const
{
    for (const Vector<char>& observed : m_elementReactions[reactions - 1].observed) {
        if (StringView(observed.data(), observed.size()) == name)
            return true;
    }
    return false;
}

js::Value ScriptDocument::defineReactions(int count, js::Value* arguments)
{
    i64 length = 0;
    if (count < 4 || js::length(m_context, arguments[0], &length) < 0)
        return js::kException;
    ElementReactions reactions;
    for (u32 index = 0; index < length; ++index) {
        Vector<char> name;
        if (!text(js::element(m_context, arguments[0], index), name))
            return js::kException;
        reactions.observed.push(move(name));
    }
    reactions.attributeChanged = arguments[1];
    reactions.connected = arguments[2];
    reactions.disconnected = arguments[3];
    m_elementReactions.push(move(reactions));
    return js::newUint32(m_context, static_cast<u32>(m_elementReactions.size()));
}

js::Value ScriptDocument::writeCustomElementValue(js::Value self, dom::Element* element, const lxb_dom_attr_t* attribute, StringView name, js::Value value)
{
    if (!(m_mutationFlags & kCustomElementsDefined) || !js::isFunction(m_context, m_customAttributeChanged))
        return writePlainValue(element, name, value);
    const Wrapper* wrapper = wrapperFor(dom::asNode(element));
    const bool direct = wrapper && wrapper->elementReactions && !(m_mutationFlags & (kReactionsDeferred | kFormAssociatedDefined));
    if (direct && !observesAttribute(wrapper->elementReactions, name))
        return writePlainValue(element, name, value);
    const u32 reactions = direct ? wrapper->elementReactions : 0;
    js::Value key = string(name);
    js::Value previous = attributeText(attribute);
    if (js::isException(key) || js::isException(previous))
        return js::kException;
    js::Value written = writePlainValue(element, name, value);
    if (js::isException(written))
        return written;
    if (reactions) {
        js::Value change[] { key, previous, value, js::kNull };
        return runReaction(m_elementReactions[reactions - 1].attributeChanged, self, 4, change);
    }
    js::Value arguments[] { self, key, previous, value };
    js::Value result = js::call(m_context, m_customAttributeChanged, js::kUndefined, 4, arguments);
    return js::isException(result) ? result : js::kUndefined;
}

bool ScriptDocument::needsReactions(dom::Node* parent, dom::Node* target, bool childrenOnly, bool customElements, bool builtInElements)
{
    if (customElements && hasCustomElements(target, childrenOnly, builtInElements))
        return true;
    return changesSlots(parent, target, childrenOnly);
}

bool ScriptDocument::changesSlots(dom::Node* parent, dom::Node* target, bool childrenOnly)
{
    return m_host->scriptDocument().hasShadowRoots() && m_host->scriptDocument().hasSlots()
        && (affectsSlots(parent, childrenOnly ? nullptr : target) || (!childrenOnly && affectsSlots(target->parent, nullptr)));
}

static bool findSoleCustomElement(dom::Node* root, bool childrenOnly, dom::Node*& found)
{
    for (dom::Node* node = childrenOnly ? root->first_child : root; node; node = dom::nextInTree(root, node)) {
        if (!dom::isElement(node))
            continue;
        if (node->local_name == LXB_TAG_SCRIPT || node->local_name == LXB_TAG_IFRAME)
            return false;
        auto* element = dom::asElement(node);
        if (isCustomElementName(element)) {
            if (found)
                return false;
            found = node;
        }
        dom::Node* shadow = dom::shadowRoot(element);
        if (shadow && !findSoleCustomElement(shadow, true, found))
            return false;
    }
    return true;
}

ScriptDocument::Wrapper* ScriptDocument::soleReactingElement(dom::Node* parent, dom::Node* target)
{
    constexpr u32 excluded = kMutationObserved | kReactionsDeferred | kFormAssociatedDefined | kBuiltInElementsExtended;
    if ((m_mutationFlags & excluded) || !(m_mutationFlags & kCustomElementsDefined) || !dom::isElement(target) || changesSlots(parent, target, false))
        return nullptr;
    dom::Node* found = nullptr;
    if (!findSoleCustomElement(target, false, found) || !found)
        return nullptr;
    Wrapper* wrapper = wrapperFor(found);
    return wrapper && wrapper->elementReactions ? wrapper : nullptr;
}

js::Value ScriptDocument::runReaction(js::Value callback, js::Value self, int count, js::Value* arguments)
{
    if (!js::isFunction(m_context, callback) || !js::isException(js::call(m_context, callback, self, count, arguments)))
        return js::kUndefined;
    js::Value failure = js::takeException(m_context);
    return js::isException(js::call(m_context, m_reactionFailed, js::kUndefined, 1, &failure)) ? js::kException : js::kUndefined;
}

js::Value ScriptDocument::insertReacting(dom::Node* parent, dom::Node* child, dom::Node* reference, bool& handled)
{
    Wrapper* reacting = !child->parent && ownerDocument(child) == ownerDocument(parent) ? soleReactingElement(parent, child) : nullptr;
    if (!reacting) {
        handled = false;
        return js::kUndefined;
    }
    const js::Value self = reacting->object;
    dom::Node* element = reacting->node;
    if (js::isException(insertChild(parent, child, reference, false)))
        return js::kException;
    if (reacting->connectionReported || !inDocument(element))
        return js::kUndefined;
    reacting->connectionReported = true;
    return runReaction(m_elementReactions[reacting->elementReactions - 1].connected, self, 0, nullptr);
}

js::Value ScriptDocument::removeReacting(dom::Node* node, bool& handled)
{
    Wrapper* reacting = soleReactingElement(node->parent, node);
    if (!reacting) {
        handled = false;
        return js::kUndefined;
    }
    const js::Value self = reacting->object;
    removeChild(node);
    if (!reacting->connectionReported)
        return js::kUndefined;
    reacting->connectionReported = false;
    return runReaction(m_elementReactions[reacting->elementReactions - 1].disconnected, self, 0, nullptr);
}

bool ScriptDocument::mutatesPlainly(dom::Node* parent, dom::Node* target, bool childrenOnly)
{
    return !(m_mutationFlags & kMutationObserved)
        && !needsReactions(parent, target, childrenOnly, m_mutationFlags & kCustomElementsDefined, m_mutationFlags & kBuiltInElementsExtended);
}

enum class ScriptDocument::Member : int {
    AppendChild, InsertBefore, RemoveChild, Contains, Remove,
    GetAttribute, SetAttribute, HasAttribute, RemoveAttribute, Matches, Closest, QuerySelector, CreateElementNS,
    FirstAccessor,
    GetTextContent = FirstAccessor, SetTextContent, GetNodeValue, SetNodeValue, GetData, SetData,
    GetIsConnected, GetParentElement, GetId, SetId, GetClassName, SetClassName, GetTagName, GetLocalName,
    GetValue, SetValue, GetChecked, SetChecked,
    Count
};

static constexpr const char* kMemberNames[] = {
    "appendChild", "insertBefore", "removeChild", "contains", "remove",
    "getAttribute", "setAttribute", "hasAttribute", "removeAttribute", "matches", "closest", "querySelector", "createElementNS",
    "get textContent", "set textContent", "get nodeValue", "set nodeValue", "get data", "set data",
    "get isConnected", "get parentElement", "get id", "set id", "get className", "set className", "get tagName", "get localName",
    "get value", "set value", "get checked", "set checked",
};

js::Value ScriptDocument::createMember(js::Value name, js::Value fallback)
{
    static_assert(sizeof(kMemberNames) / sizeof(kMemberNames[0]) == static_cast<usize>(Member::Count));
    Vector<char> wanted;
    if (!text(name, wanted))
        return js::kException;
    while (m_memberFallbacks.size() < static_cast<usize>(Member::Count))
        m_memberFallbacks.push(js::kUndefined);
    for (int index = 0; index < static_cast<int>(Member::Count); ++index) {
        const StringView candidate(kMemberNames[index], strlen(kMemberNames[index]));
        if (candidate != StringView(wanted.data(), wanted.size()))
            continue;
        m_memberFallbacks[index] = fallback;
        i64 length = 0;
        if (js::length(m_context, fallback, &length) < 0)
            return js::kException;
        if (index < static_cast<int>(Member::FirstAccessor))
            return js::newFunctionMagic(m_context, &callMember, kMemberNames[index], static_cast<int>(length), index);
        if (candidate[0] == 'g')
            return js::newGetterMagic(m_context, &readMember, kMemberNames[index], index);
        return js::newSetterMagic(m_context, &writeMember, kMemberNames[index], index);
    }
    return js::throwInternalError(m_context, "Unknown DOM member");
}

js::Value ScriptDocument::callMember(js::Context* context, js::Value self, int count, js::Value* arguments, int member)
{
    auto* document = static_cast<ScriptDocument*>(js::contextOpaque(context));
    if (!document)
        return js::throwTypeError(context, "The document is no longer active");
    bool handled = true;
    js::Value result;
    {
        const NativeCallScope nativeScope(document->m_runtime.m_nativeCalls);
        result = document->performMember(static_cast<Member>(member), self, count, arguments, handled);
    }
    return handled ? result : js::call(context, document->m_memberFallbacks[member], self, count, arguments);
}

js::Value ScriptDocument::readMember(js::Context* context, js::Value self, int member)
{
    return callMember(context, self, 0, nullptr, member);
}

js::Value ScriptDocument::writeMember(js::Context* context, js::Value self, js::Value value, int member)
{
    return callMember(context, self, 1, &value, member);
}

js::Value ScriptDocument::checkInsertion(dom::Node* parent, dom::Node* node, dom::Node* reference, bool replacing)
{
    auto invalid = [&](const char* reason) { return js::throwDOMException(m_context, "HierarchyRequestError", "%s", reason); };
    if (!parent || (parent->type != LXB_DOM_NODE_TYPE_DOCUMENT && parent->type != LXB_DOM_NODE_TYPE_ELEMENT
        && parent->type != LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT))
        return invalid("This node type does not support children.");
    if (node && (node->first_child || node == parent || dom::isElement(node))) {
        for (dom::Node* ancestor = parent; ancestor;) {
            if (ancestor == node)
                return invalid("The new child contains the parent.");
            dom::Node* container = dom::shadowIncludingParent(ancestor);
            if (!container && ancestor->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT) {
                auto* host = lxb_dom_interface_document_fragment(ancestor)->host;
                if (host && templateContent(lxb_dom_interface_node(host)) == ancestor)
                    container = lxb_dom_interface_node(host);
            }
            ancestor = container;
        }
    }
    if (reference && reference->parent != parent)
        return js::throwDOMException(m_context, "NotFoundError", "The reference node is not a child of this node.");
    if (!node || node->type == LXB_DOM_NODE_TYPE_DOCUMENT || node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE || dom::shadowHost(node))
        return invalid("Nodes of this type may not be inserted.");
    const bool intoDocument = parent->type == LXB_DOM_NODE_TYPE_DOCUMENT;
    if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT_TYPE && !intoDocument)
        return invalid("A doctype may only be inserted into a document.");
    if (!intoDocument)
        return js::kUndefined;
    size_t elements = 0;
    auto count = [&](dom::Node* item) {
        elements += dom::isElement(item);
        return item->type != LXB_DOM_NODE_TYPE_TEXT && item->type != LXB_DOM_NODE_TYPE_CDATA_SECTION;
    };
    if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT) {
        for (auto* item = node->first_child; item; item = item->next) {
            if (!count(item))
                return invalid("Text may not be inserted into a document.");
        }
    } else if (!count(node))
        return invalid("Text may not be inserted into a document.");
    if (elements > 1)
        return invalid("Only one element is allowed in a document.");
    const bool doctype = node->type == LXB_DOM_NODE_TYPE_DOCUMENT_TYPE;
    if (!elements && !doctype)
        return js::kUndefined;
    bool passed = false;
    for (auto* item = parent->first_child; item; item = item->next) {
        const bool replaced = replacing && item == reference;
        passed = passed || item == reference;
        if (replaced)
            continue;
        const bool isElement = dom::isElement(item);
        const bool isDoctype = item->type == LXB_DOM_NODE_TYPE_DOCUMENT_TYPE;
        if (elements && isElement)
            return invalid("Only one element is allowed in a document.");
        if (elements && isDoctype && passed)
            return invalid("An element may not precede the doctype.");
        if (doctype && isDoctype)
            return invalid("Only one doctype is allowed in a document.");
        if (doctype && isElement && !passed)
            return invalid("A doctype may not follow the document element.");
    }
    return js::kUndefined;
}

js::Value ScriptDocument::insertChild(dom::Node* parent, dom::Node* child, dom::Node* reference, bool followUpDeferred)
{
    const NativeCallScope nativeScope(m_runtime.m_nativeCalls);
    const FrameLoopScope frameScope { m_runtime.m_frameLoop, m_runtime.m_frameLoop };
    m_runtime.m_frameLoop = nullptr;
    js::Value checked = checkInsertion(parent, child, reference, false);
    if (js::isException(checked) || reference == child)
        return checked;
    dom::Document& document = m_host->scriptDocument();
    auto* destination = ownerDocument(parent);
    if (ownerDocument(child) != destination)
        assignDocument(child, destination);
    const auto place = [parent, reference](dom::Node* node) {
        if (reference)
            lxb_dom_node_insert_before(reference, node);
        else
            lxb_dom_node_insert_child(parent, node);
    };
    if (child->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT) {
        while (dom::Node* moved = child->first_child) {
            lxb_dom_node_remove(moved);
            place(moved);
            mutated(moved, Mutation::Insertion);
        }
    } else {
        const bool wasConnected = child->parent && isConnected(child);
        if (child->parent) {
            if (wasConnected && child->parent != parent)
                m_host->scriptWillDetach(child);
            if (wasConnected)
                m_host->scriptWillRemove(child);
            document.dropFormLinks(child);
            dom::Element* select = dom::isElement(child) ? dom::optionListOwner(child->parent) : nullptr;
            lxb_dom_node_remove(child);
            if (select)
                dom::optionsRemoved(document, select);
        }
        place(child);
        mutated(child, Mutation::Insertion);
        if (wasConnected && !isConnected(child))
            m_host->scriptMutated(child, Mutation::Removal);
    }
    if (!followUpDeferred)
        runInsertedElements();
    return js::kUndefined;
}

void ScriptDocument::removeChild(dom::Node* node)
{
    const bool wasConnected = isConnected(node);
    if (wasConnected) {
        m_host->scriptWillDetach(node);
        m_host->scriptWillRemove(node);
    }
    dom::Element* select = dom::isElement(node) ? dom::optionListOwner(node->parent) : nullptr;
    lxb_dom_node_remove(node);
    nodeRemoved(node);
    if (select)
        dom::optionsRemoved(m_host->scriptDocument(), select);
    if (wasConnected)
        m_host->scriptMutated(node, Mutation::Removal);
}

js::Value ScriptDocument::insertPlainly(dom::Node* parent, js::Value child, dom::Node* reference, bool& handled)
{
    dom::Node* target = unwrap(child);
    if (!isTreeNode(target)) {
        handled = false;
        return js::kUndefined;
    }
    const js::Value inserted = mutatesPlainly(parent, target, false) ? insertChild(parent, target, reference, false)
        : insertReacting(parent, target, reference, handled);
    return js::isException(inserted) ? js::kException : child;
}

js::Value ScriptDocument::writeTextPlainly(dom::Node* node, js::Value self, js::Value value, bool nullIsEmpty, bool& handled)
{
    const bool character = isCharacterData(node);
    const bool empty = nullIsEmpty && (js::isNull(value) || js::isUndefined(value));
    if ((!empty && !js::isString(value) && !js::isNumber(value)) || (m_mutationFlags & kMutationObserved)
        || (!character && ((node->type != LXB_DOM_NODE_TYPE_ELEMENT && node->type != LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT)
            || !mutatesPlainly(node, node, true)))) {
        handled = false;
        return js::kUndefined;
    }
    js::Value content = empty ? js::newString(m_context, "") : js::toString(m_context, value);
    if (js::isException(content))
        return content;
    js::Value change[] { self, content };
    js::Value result = call(kSetText, 2, change);
    return result;
}

static bool isInput(dom::Element* element)
{
    return dom::isHtml(element) && dom::tagId(element) == LXB_TAG_INPUT;
}

static bool isSingleLine(StringView type, StringView value, dom::Element* element)
{
    if (value.find('\n') != StringView::kNotFound || value.find('\r') != StringView::kNotFound)
        return false;
    const bool trimmed = type == StringView("url") || type == StringView("email");
    return !trimmed || (value.trimmedAsciiWhitespace().length() == value.length() && !dom::hasAttribute(element, "multiple"));
}

static bool holdsLine(StringView type)
{
    return type == StringView("text") || type == StringView("search") || type == StringView("tel") || type == StringView("password")
        || type == StringView("url") || type == StringView("email");
}

static bool plainInputValue(dom::Element* element, StringView& value)
{
    if (!isInput(element))
        return false;
    const StringView type = kInputTypeNames[inputTypeIndex(dom::attribute(element, "type"))];
    const bool singleLine = holdsLine(type);
    if (!singleLine && type != StringView("hidden") && type != StringView("checkbox") && type != StringView("radio") && type != StringView("submit")
        && type != StringView("reset") && type != StringView("button") && type != StringView("image"))
        return false;
    value = dom::inputValue(element);
    return !singleLine || isSingleLine(type, value, element);
}

static bool isUnprefixedName(StringView name)
{
    if (name.isEmpty() || !isAsciiAlpha(name[0]))
        return false;
    for (usize index = 1; index < name.length(); ++index) {
        if (!isAsciiAlpha(name[index]) && !isAsciiDigit(name[index]) && name[index] != '-')
            return false;
    }
    return true;
}

js::Value ScriptDocument::createNamespacedElement(StringView name, StringView nameSpace, StringView prefix, dom::Node* owner)
{
    dom::Document& document = m_host->scriptDocument();
    const auto bytes = [](StringView value) { return value.isEmpty() ? nullptr : reinterpret_cast<const lxb_char_t*>(value.data()); };
    dom::Element* element = lxb_dom_element_create(&document.raw()->dom_document, bytes(name), name.length(),
        bytes(nameSpace), nameSpace.length(), bytes(prefix), prefix.length(), nullptr, 0, false);
    if (!element)
        return js::throwOutOfMemory(m_context);
    document.refreshElement(element);
    assignDocument(dom::asNode(element), owner);
    return wrap(dom::asNode(element));
}

js::Value ScriptDocument::performMember(Member member, js::Value self, int count, js::Value* arguments, bool& handled)
{
    dom::Node* node = unwrap(self);
    const auto decline = [&handled] {
        handled = false;
        return js::kUndefined;
    };
    if (!isTreeNode(node) || m_resolvingFormState)
        return decline();
    switch (member) {
    case Member::AppendChild:
        return count ? insertPlainly(node, arguments[0], nullptr, handled) : decline();
    case Member::InsertBefore: {
        if (count < 2)
            return decline();
        const bool append = js::isNull(arguments[1]) || js::isUndefined(arguments[1]);
        dom::Node* reference = append ? nullptr : unwrap(arguments[1]);
        if (!append && (!reference || reference->parent != node))
            return decline();
        return insertPlainly(node, arguments[0], reference, handled);
    }
    case Member::RemoveChild:
    case Member::Remove: {
        const bool selfRemoval = member == Member::Remove;
        dom::Node* target = selfRemoval ? node : count ? unwrap(arguments[0]) : nullptr;
        if (!isTreeNode(target) || !target->parent || (!selfRemoval && target->parent != node))
            return decline();
        if (mutatesPlainly(target->parent, target, false))
            removeChild(target);
        else if (js::isException(removeReacting(target, handled)))
            return js::kException;
        return selfRemoval ? js::kUndefined : arguments[0];
    }
    case Member::Contains: {
        if (!count)
            return decline();
        for (dom::Node* other = unwrap(arguments[0]); other; other = other->parent) {
            if (other == node)
                return js::kTrue;
        }
        return js::kFalse;
    }
    case Member::GetTextContent:
        if (node->type == LXB_DOM_NODE_TYPE_DOCUMENT || node->type == LXB_DOM_NODE_TYPE_DOCUMENT_TYPE)
            return js::kNull;
        return call(kGetText, 1, &self);
    case Member::GetNodeValue:
        return isCharacterData(node) ? call(kGetText, 1, &self) : js::kNull;
    case Member::GetData:
        return isCharacterData(node) ? call(kGetText, 1, &self) : decline();
    case Member::SetTextContent:
        return writeTextPlainly(node, self, arguments[0], true, handled);
    case Member::SetNodeValue:
        return isCharacterData(node) ? writeTextPlainly(node, self, arguments[0], true, handled) : decline();
    case Member::SetData:
        return isCharacterData(node) ? writeTextPlainly(node, self, arguments[0], false, handled) : decline();
    case Member::GetIsConnected:
        return js::newBool(m_context, inDocument(node));
    case Member::GetParentElement:
        return dom::isElement(node->parent) ? wrap(node->parent) : js::kNull;
    case Member::CreateElementNS: {
        if (node->type != LXB_DOM_NODE_TYPE_DOCUMENT || count < 2 || !js::isString(arguments[0]) || !js::isString(arguments[1]))
            return decline();
        Vector<char> nameSpace, name;
        if (!text(arguments[0], nameSpace) || !text(arguments[1], name))
            return js::kException;
        const StringView space(nameSpace.data(), nameSpace.size()), local(name.data(), name.size());
        if ((space != StringView("http://www.w3.org/2000/svg") && space != StringView("http://www.w3.org/1998/Math/MathML"))
            || !isUnprefixedName(local) || local == StringView("xmlns"))
            return decline();
        return createNamespacedElement(local, space, {}, ownerDocument(node));
    }
    case Member::QuerySelector:
        return count && js::isString(arguments[0]) ? query(node, arguments[0], QueryMode::First) : decline();
    default:
        break;
    }
    if (!dom::isElement(node))
        return decline();
    auto* element = dom::asElement(node);
    switch (member) {
    case Member::Matches:
    case Member::Closest:
        return count && js::isString(arguments[0])
            ? query(node, arguments[0], member == Member::Matches ? QueryMode::Matches : QueryMode::Closest) : decline();
    case Member::GetTagName:
        return call(kNodeName, 1, &self);
    case Member::GetLocalName:
        return call(kLocalName, 1, &self);
    case Member::GetValue: {
        StringView value;
        return plainInputValue(element, value) ? string(value) : decline();
    }
    case Member::SetValue: {
        const StringView type = isInput(element) ? kInputTypeNames[inputTypeIndex(dom::attribute(element, "type"))] : StringView();
        if (!holdsLine(type) || !js::isString(arguments[0]))
            return decline();
        Vector<char> value;
        if (!text(arguments[0], value))
            return js::kException;
        const StringView written(value.data(), value.size());
        if (!isSingleLine(type, written, element))
            return decline();
        dom::setFormControlValue(m_host->scriptDocument(), element, written);
        if (isConnected(node))
            m_host->scriptMutated(node, formControlMutation(element));
        return js::kUndefined;
    }
    case Member::GetChecked:
        return isInput(element) ? js::newBool(m_context, dom::formControlChecked(element)) : decline();
    case Member::SetChecked: {
        if (!isInput(element) || dom::attribute(element, "type").equalsIgnoringAsciiCase("radio"))
            return decline();
        dom::setFormControlChecked(m_host->scriptDocument(), element, js::toBool(m_context, arguments[0]) > 0);
        if (isConnected(node))
            m_host->scriptMutated(node, formControlMutation(element));
        return js::kUndefined;
    }
    case Member::GetId:
    case Member::GetClassName: {
        js::Value value = attributeText(findAttribute(element, member == Member::GetId ? StringView("id") : StringView("class"), true, {}));
        return js::isNull(value) ? js::newString(m_context, "") : value;
    }
    case Member::SetId:
    case Member::SetClassName:
        if (!js::isString(arguments[0]) || !writesPlainAttributes())
            return decline();
        {
            const StringView name = member == Member::SetId ? StringView("id") : StringView("class");
            return attributeWriteHasSideEffects(element, name) ? decline() : writePlainValue(element, name, arguments[0]);
        }
    case Member::GetAttribute:
    case Member::HasAttribute:
    case Member::SetAttribute:
    case Member::RemoveAttribute: {
        const bool write = member == Member::SetAttribute;
        const bool remove = member == Member::RemoveAttribute;
        if (count < (write ? 2 : 1) || !js::isString(arguments[0]) || (write && (js::isObject(arguments[1]) || js::isSymbol(arguments[1]))) || ((write || remove) && !writesPlainAttributes()))
            return decline();
        Vector<char> characters;
        if (!text(arguments[0], characters))
            return js::kException;
        if (lowercasesAttributeNames(element, ownerDocument(node)))
            lowercaseAscii(characters);
        const StringView name(characters.data(), characters.size());
        if (write) {
            if (!isAttributeName(name))
                return decline();
            const bool custom = isCustomElementName(element);
            const auto* previous = custom ? findAttribute(element, name, false, {}) : nullptr;
            if (custom ? attributeNameHasSideEffects(name) || (previous && previous->node.ns != LXB_NS__UNDEF) : attributeWriteHasSideEffects(element, name))
                return decline();
            js::Value value = js::isString(arguments[1]) ? arguments[1] : js::toString(m_context, arguments[1]);
            if (js::isException(value))
                return value;
            return custom ? writeCustomElementValue(self, element, previous, name, value) : writePlainValue(element, name, value);
        }
        const auto* attribute = findAttribute(element, name, false, {});
        if (member == Member::GetAttribute)
            return attributeText(attribute);
        if (member == Member::HasAttribute)
            return js::newBool(m_context, attribute != nullptr);
        if (!attribute)
            return js::kUndefined;
        if (!isAttributeName(name) || attribute->node.ns != LXB_NS__UNDEF || attributeWriteHasSideEffects(element, name))
            return decline();
        js::Value key = string(name);
        js::Value removal[] { self, key };
        js::Value result = js::isException(key) ? key : call(kRemoveAttribute, 2, removal);
        return result;
    }
    default:
        return decline();
    }
}

js::Value ScriptDocument::setTimer(js::Value callback, u32 delay, bool repeat, bool throttled, bool frame)
{
    if (!js::isFunction(m_context, callback) || m_timers.size() >= kMaximumTimers)
        return js::newInt32(m_context, 0);
    if (repeat && delay < kMinimumInterval)
        delay = kMinimumInterval;
    Timer* timer = constructAt<Timer>(memory::allocate(Pool::Script, sizeof(Timer)));
    timer->owner = this;
    timer->id = m_nextTimer++;
    timer->callback = callback;
    timer->interval = delay;
    timer->repeat = repeat;
    timer->suspended = false;
    timer->throttled = throttled;
    timer->deferred = false;
    timer->frame = frame;
    m_timers.push(timer);
    startTimer(*timer, delay);
    return js::newUint32(m_context, timer->id);
}

void ScriptDocument::startTimer(Timer& timer, u32 delay)
{
    if (timer.frame) {
        net::EventLoop& loop = m_host->scriptNetwork().loop;
        timer.timer = loop.scheduleAt(loop.nextRefresh(delay), &timerFired, &timer);
        return;
    }
    timer.deferred = timer.throttled && m_host->scriptThrottlesTimers();
    if (!timer.deferred) {
        timer.timer = m_host->scriptNetwork().loop.schedule(delay, &timerFired, &timer);
        return;
    }
    timer.due = platform::monotonicMilliseconds() + delay;
    scheduleDeferredTick();
}

void ScriptDocument::scheduleDeferredTick()
{
    u64 due = ~0ull;
    for (const Timer* timer : m_timers) {
        if (timer->deferred && timer->due < due)
            due = timer->due;
    }
    net::EventLoop& loop = m_host->scriptNetwork().loop;
    if (due == ~0ull) {
        loop.cancel(m_deferredTick);
        m_deferredTick = {};
        m_deferredTickTime = 0;
        return;
    }
    const u64 aligned = (due + kDeferredTimerPeriod - 1) / kDeferredTimerPeriod * kDeferredTimerPeriod;
    if (m_deferredTickTime == aligned)
        return;
    loop.cancel(m_deferredTick);
    const u64 now = platform::monotonicMilliseconds();
    m_deferredTickTime = aligned;
    m_deferredTick = loop.schedule(aligned > now ? static_cast<u32>(aligned - now) : 0, &deferredTimersDue, this);
}

void ScriptDocument::releaseDeferredTimers(u64 limit)
{
    net::EventLoop& loop = m_host->scriptNetwork().loop;
    const u64 now = platform::monotonicMilliseconds();
    while (true) {
        Timer* next = nullptr;
        for (Timer* timer : m_timers) {
            if (timer->deferred && timer->due <= limit && (!next || timer->due < next->due || (timer->due == next->due && timer->id < next->id)))
                next = timer;
        }
        if (!next)
            break;
        next->deferred = false;
        next->timer = loop.schedule(next->due > now ? static_cast<u32>(next->due - now) : 0, &timerFired, next);
    }
    scheduleDeferredTick();
}

void ScriptDocument::deferredTimersDue(void* opaque)
{
    auto& document = *static_cast<ScriptDocument*>(opaque);
    document.m_deferredTick = {};
    document.m_deferredTickTime = 0;
    if (!document.m_host->scriptFrozen())
        document.releaseDeferredTimers(platform::monotonicMilliseconds());
}

void ScriptDocument::visibilityChanged()
{
    if (!m_host->scriptThrottlesTimers())
        releaseDeferredTimers(~0ull);
    deviceActivityChanged();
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
        timer->callback.reset();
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
    timer->suspended = timer->owner->m_host->scriptFrozen();
    if (!timer->suspended)
        timer->owner->fireTimer(*timer);
}

void ScriptDocument::setFrozen(bool frozen)
{
    for (WorkerLoad* worker : m_workers)
        worker->setPaused(frozen);
    deviceActivityChanged();
    if (frozen)
        return;
    for (Timer* timer : m_timers) {
        if (!timer->suspended)
            continue;
        timer->suspended = false;
        timer->timer = m_host->scriptNetwork().loop.schedule(0, &timerFired, timer);
    }
    scheduleDeferredTick();
}

void ScriptDocument::fireTimer(Timer& timer)
{
    js::Scope scope(m_context);
    platform::trace::Scope timing("js.timer", m_host->scriptTraceNavigation(), m_host->scriptUrl().hostname());
    js::Value callback = timer.callback;
    ScriptRuntime& runtime = m_runtime;
    const bool callerHeldNoNodes = runtime.m_callerHoldsNoNodes;
    runtime.m_callerHoldsNoNodes = isSmallDevice() && !runtime.isRunning();
    timer.running = true;
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result = js::call(m_context, callback, js::kUndefined, 0, nullptr);
    m_runtime.endTask();
    if (js::isException(result))
        report("timer");
    timer.running = false;
    if (timer.repeat && !timer.cancelled)
        startTimer(timer, timer.interval);
    else
        clearTimer(timer.id);
    afterTask();
    runtime.m_callerHoldsNoNodes = callerHeldNoNodes;
}

js::Value ScriptDocument::startRequest(int count, js::Value* arguments)
{
    bool synchronous = count > 9 && js::toBool(m_context, arguments[9]) > 0;
    if (count < 5 || (!synchronous && !js::isFunction(m_context, arguments[4])))
        return js::newInt32(m_context, 0);
    Vector<char> method;
    Vector<char> address;
    if (!text(arguments[0], method) || !text(arguments[1], address))
        return js::kException;
    net::Url url;
    if (!net::Url::parse(StringView(address.data(), address.size()), &m_host->scriptBaseUrl(), url))
        return js::throwTypeError(m_context, "invalid URL");
    net::HttpMethod httpMethod;
    if (!parseMethod(StringView(method.data(), method.size()), httpMethod))
        return url.scheme() == "blob" ? (synchronous ? js::kNull : js::newInt32(m_context, 0)) : js::throwTypeError(m_context, "unsupported method");
    net::LoadOptions options;
    options.traceNavigation = m_host->scriptTraceNavigation();
    options.mode = net::RequestMode::Cors;
    options.credentials = net::CredentialsMode::SameOrigin;
    options.methodName = StringView(method.data(), method.size());
    options.referrer = &m_host->scriptUrl();
    options.referrerPolicy = m_host->scriptReferrerPolicy();
    net::Url referrer;
    bool keepalive = false;
    if (count > 5 && js::isObject(arguments[5])) {
        Vector<char> referrerText;
        Vector<char> policyText;
        const js::Value referrerValue = js::property(m_context, arguments[5], "referrer");
        const js::Value policyValue = js::property(m_context, arguments[5], "referrerPolicy");
        const js::Value observed = js::property(m_context, arguments[5], "observesUpload");
        const js::Value streamed = js::property(m_context, arguments[5], "streamedBody");
        const js::Value kept = js::property(m_context, arguments[5], "keepalive");
        if (js::isException(referrerValue) || js::isException(policyValue) || js::isException(observed) || js::isException(streamed) || js::isException(kept))
            return js::kException;
        keepalive = js::toBool(m_context, kept) > 0;
        options.streamedBody = js::toBool(m_context, streamed) > 0;
        options.forcesPreflight = js::toBool(m_context, observed) > 0;
        if (js::isString(referrerValue)) {
            if (!text(referrerValue, referrerText))
                return js::kException;
            options.referrer = net::Url::parse(StringView(referrerText.data(), referrerText.size()), nullptr, referrer) ? &referrer : nullptr;
        }
        if (js::isString(policyValue)) {
            if (!text(policyValue, policyText))
                return js::kException;
            options.referrerPolicy = net::parseReferrerPolicy(StringView(policyText.data(), policyText.size()), options.referrerPolicy);
        }
        static constexpr RequestOption<net::RequestMode> modes[] = { { "cors", net::RequestMode::Cors }, { "no-cors", net::RequestMode::NoCors }, { "same-origin", net::RequestMode::SameOrigin } };
        static constexpr RequestOption<net::CredentialsMode> credentials[] = { { "omit", net::CredentialsMode::Omit }, { "same-origin", net::CredentialsMode::SameOrigin }, { "include", net::CredentialsMode::Include } };
        static constexpr RequestOption<net::RedirectMode> redirects[] = { { "follow", net::RedirectMode::Follow }, { "error", net::RedirectMode::Error }, { "manual", net::RedirectMode::Manual } };
        static constexpr RequestOption<net::CacheMode> caches[] = { { "default", net::CacheMode::Default }, { "no-store", net::CacheMode::NoStore }, { "reload", net::CacheMode::Reload }, { "no-cache", net::CacheMode::NoCache }, { "force-cache", net::CacheMode::ForceCache }, { "only-if-cached", net::CacheMode::OnlyIfCached } };
        static const RequestOption<net::RequestDestination> destinations[] = { { "", net::RequestDestination::Empty }, { "script", net::RequestDestination::Script }, { "style", net::RequestDestination::Style }, { "track", net::RequestDestination::Track } };
        if (!readRequestOption(m_context, arguments[5], "mode", modes, options.mode) || !readRequestOption(m_context, arguments[5], "credentials", credentials, options.credentials) || !readRequestOption(m_context, arguments[5], "redirect", redirects, options.redirect) || !readRequestOption(m_context, arguments[5], "cache", caches, options.cacheMode) || !readRequestOption(m_context, arguments[5], "destination", destinations, options.destination))
            return js::kException;
    }
    if (options.mode == net::RequestMode::NoCors && !net::isCorsSafelistedMethod(httpMethod))
        return js::throwTypeError(m_context, "method is not allowed for no-cors requests");
    if (options.cacheMode == net::CacheMode::OnlyIfCached && options.mode != net::RequestMode::SameOrigin)
        return js::throwTypeError(m_context, "only-if-cached requires same-origin mode");
    options.method = httpMethod;
    Vector<char> lastEventId;
    if (count > 10 && !js::isUndefined(arguments[10])) {
        if (!text(arguments[10], lastEventId))
            return js::kException;
        for (char byte : lastEventId) {
            if (!byte || byte == '\r' || byte == '\n')
                return js::throwTypeError(m_context, "invalid event stream identifier");
        }
        options.lastEventId = StringView(lastEventId.data(), lastEventId.size());
    }
    options.reconnects = count > 10 && !js::isUndefined(arguments[10]);
    auto& network = m_host->scriptNetwork();
    if (synchronous) {
        net::EventLoop loop;
        if (!loop.initialize())
            return js::kNull;
        net::NetworkContext isolated { loop, network.resolver, network.tls, network.pool, network.userAgent, network.acceptLanguage, network.cookies, network.hsts, network.cache };
        isolated.transport = network.transport;
        isolated.filter = network.filter;
        options.userAgent = m_host->scriptUserAgent();
        js::Value result = js::kNull;
        {
            Request request(*this, 0, js::kUndefined, isolated);
            loadRequest(request, url, options, count, arguments);
            while (!request.finished && !m_runtime.interruptionRequested(m_host->scriptSession()))
                loop.runOnce(50);
            if (request.finished && request.resultError == net::NetError::None) {
                js::Value values[6];
                result = requestResponse(request, values, request.resultError) ? js::newArrayFrom(m_context, 6, values) : js::kException;
            }
            if (request.timingUrl.isValid())
                resourceTiming(request.timingUrl, request.resourceTiming, request.initiator);
        }
        loop.runOnce(0);
        return result;
    }
    options.group = m_host->scriptLoadGroup();
    void* requestStorage = memory::tryAllocate(Pool::Script, sizeof(Request));
    if (!requestStorage)
        return js::throwOutOfMemory(m_context);
    u32 id = m_nextRequest++;
    if (!id)
        id = m_nextRequest++;
    Request* request = constructAt<Request>(requestStorage, *this, id, arguments[4], network);
    request->keepalive = keepalive;
    m_requests.push(request);
    loadRequest(*request, url, options, count, arguments);
    return js::newUint32(m_context, id);
}

void ScriptDocument::loadRequest(Request& instance, const net::Url& url, net::LoadOptions& options, int count, js::Value* arguments)
{
    Request* request = &instance;
    request->streaming = request->id && count > 6 && js::toBool(m_context, arguments[6]) > 0;
    options.streamingResponse = request->streaming;
    if (count > 8 && js::toBool(m_context, arguments[8]) > 0)
        request->initiator = "xmlhttprequest";
    else if (options.destination == net::RequestDestination::Script)
        request->initiator = "script";
    if (count > 7) {
        auto* entry = static_cast<net::BlobUrlEntry*>(js::opaque(arguments[7], m_runtime.classId(ScriptClass::BlobUrl)));
        options.blobEntry = Ref<net::BlobUrlEntry>::retain(entry);
    }
    js::Value headers = arguments[2];
    const bool audits = count > 5 && js::isObject(arguments[5]) && js::toBool(m_context, js::property(m_context, arguments[5], "auditsLink")) > 0;
    if (js::isArray(headers)) {
        u32 length = 0;
        js::Value lengthValue = js::property(m_context, headers, "length");
        js::toUint32(m_context, &length, lengthValue);
        for (u32 index = 0; index + 1 < length; index += 2) {
            js::Value name = js::element(m_context, headers, index);
            js::Value value = js::element(m_context, headers, index + 1);
            Vector<char> nameText;
            Vector<char> valueText;
            if (text(name, nameText) && text(value, valueText)) {
                StringView headerName(nameText.data(), nameText.size());
                encodeIsomorphic(valueText);
                StringView headerValue(valueText.data(), valueText.size());
                if (!net::isForbiddenRequestHeader(headerName) && (options.mode != net::RequestMode::NoCors || audits || net::isCorsSafelistedHeader(headerName, headerValue)))
                    request->requestHeaders.add(headerName, headerValue);
            }
        }
    }
    if (!js::isNull(arguments[3]) && !js::isUndefined(arguments[3])) {
        size_t length = 0;
        uint8_t* bytes = js::arrayBufferBytes(m_context, &length, arguments[3]);
        if (bytes) {
            request->requestBody.append(bytes, length);
        } else {
            js::takeException(m_context);
            Vector<char> body;
            if (text(arguments[3], body))
                request->requestBody.append(reinterpret_cast<const u8*>(body.data()), body.size());
        }
    }
    options.siteForCookies = &m_host->scriptTopOrigin();
    options.crossSiteCookies = m_host->scriptCrossSiteCookies();
    options.upgradeInsecure = m_host->scriptUpgradesInsecure();
    options.initiator = &m_host->scriptOriginUrl();
    if (count > 5 && js::isObject(arguments[5])) {
        u32 id = 0;
        js::toUint32(m_context, &id, js::property(m_context, arguments[5], "worker"));
        for (const WorkerLoad* worker : m_workers) {
            if (id && worker->id() == id)
                options.initiator = &worker->origin();
        }
    }
    options.headers = &request->requestHeaders;
    if (!request->requestBody.isEmpty()) {
        options.body = request->requestBody.data();
        options.bodyLength = request->requestBody.size();
    }
    if (!request->loader->start(url, options)) {
        request->finalUrl = url.clone();
        request->onResourceFinished(net::NetError::ConnectionFailed);
    }
}

js::Value ScriptDocument::statusText(const net::ResourceLoader& loader)
{
    Vector<u16, Pool::Script> reason;
    for (char byte : loader.statusText())
        reason.push(static_cast<u8>(byte));
    return reason.isEmpty() ? js::newString(m_context, "") : js::newStringUtf16(m_context, reason.data(), reason.size());
}

bool ScriptDocument::requestResponse(Request& request, js::Value (&values)[6], net::NetError error)
{
    js::Value buffer = js::newArrayBuffer(m_context, request.body, request.bodySize, [](void*, void* bytes) { js::release(bytes); }, nullptr);
    if (js::isException(buffer))
        return false;
    request.body = nullptr;
    request.bodySize = request.bodyCapacity = 0;
    bool opaque = request.responseType == net::ResponseType::Opaque || request.responseType == net::ResponseType::OpaqueRedirect;
    values[0] = js::newInt32(m_context, error == net::NetError::None ? request.status : 0);
    values[1] = isomorphicString(m_context, StringView(request.headers.data(), request.headers.size()));
    values[2] = js::kUndefined;
    if (error == net::NetError::None)
        values[2] = statusText(*request.loader);
    values[3] = opaque ? js::newString(m_context, "") : string(request.finalUrl.href());
    values[4] = buffer;
    values[5] = js::newInt32(m_context, error == net::NetError::None ? static_cast<int>(request.responseType) : 0);
    if (js::isException(values[1]) || js::isException(values[2]) || js::isException(values[3]))
        return false;
    return true;
}

void ScriptDocument::requestFinished(Request& request, net::NetError error)
{
    js::Scope scope(m_context);
    platform::trace::Scope timing("js.network", m_host->scriptTraceNavigation(), m_host->scriptUrl().hostname());
    js::Value arguments[6];
    if (!requestResponse(request, arguments, error)) {
        report("response buffer");
        arguments[0] = js::newInt32(m_context, 0);
        arguments[1] = arguments[2] = arguments[3] = js::kUndefined;
        arguments[4] = js::kNull;
        arguments[5] = js::newInt32(m_context, 0);
    }
    js::Value callback = request.callback;
    m_runtime.beginInterruptibleTask(m_host->scriptNetwork().loop);
    js::Value result = js::call(m_context, callback, js::kUndefined, 6, arguments);
    m_runtime.endTask();
    if (js::isException(result))
        report("request");
    if (!request.reapTimer.isValid())
        request.reapTimer = m_host->scriptNetwork().loop.scheduleIO(&Request::reap, &request);
    afterTask();
}

static bool canvasNumbers(js::Context* context, js::Value value, Span<const double>& output)
{
    if (js::isNull(value))
        return true;
    size_t length = 0;
    const u8* bytes = js::arrayBufferBytes(context, &length, value);
    if (!bytes)
        return false;
    if (length % sizeof(double)) {
        js::throwTypeError(context, "Invalid canvas geometry length");
        return false;
    }
    output = { reinterpret_cast<const double*>(bytes), length / sizeof(double) };
    return true;
}

constexpr u32 kMaximumCanvasSource = 1u << 24;

static bool canvasPixels(js::Context* context, js::Value buffer, u32 bytesPerPixel, u8*& pixels, u32 width, u32 height)
{
    size_t length = 0;
    pixels = js::arrayBufferBytes(context, &length, buffer);
    if (!pixels)
        return false;
    if (!width || !height || width > kMaximumCanvasSource || height > kMaximumCanvasSource || static_cast<u64>(width) * height * bytesPerPixel != length) {
        js::throwTypeError(context, "Invalid canvas buffer length");
        return false;
    }
    return true;
}

static bool canvasBitmap(js::Context* context, js::Value* arguments, u32 bytesPerPixel, u8*& pixels, u32& width, u32& height)
{
    return js::toUint32(context, &width, arguments[1]) >= 0 && js::toUint32(context, &height, arguments[2]) >= 0
        && canvasPixels(context, arguments[0], bytesPerPixel, pixels, width, height);
}

constexpr usize kCanvasMatrixSize = 6;

static void boundingRect(const Vector<float, Pool::Script>& rects, double scrollX, double scrollY, double bounds[4])
{
    double left = INFINITY, top = INFINITY, right = -INFINITY, bottom = -INFINITY;
    for (usize index = 0; index < rects.size(); index += 4) {
        const double width = rects[index + 2], height = rects[index + 3];
        if (!width || !height)
            continue;
        const double x = rects[index] - scrollX, y = rects[index + 1] - scrollY;
        left = fmin(left, fmin(x, x + width));
        top = fmin(top, fmin(y, y + height));
        right = fmax(right, fmax(x, x + width));
        bottom = fmax(bottom, fmax(y, y + height));
    }
    const bool covers = left <= right;
    bounds[0] = covers ? left : rects[0] - scrollX;
    bounds[1] = covers ? top : rects[1] - scrollY;
    bounds[2] = covers ? right - left : rects[2];
    bounds[3] = covers ? bottom - top : rects[3];
}

enum InsertionKind : int {
    kInsertsFragment = 1,
    kInsertsAttached = 2,
    kInsertsForeign = 4,
    kInsertsShadowed = 8,
};

enum CanvasPatternSetting : usize {
    kPatternInverse,
    kPatternWidth = kPatternInverse + kCanvasMatrixSize,
    kPatternHeight,
    kPatternRepeatsX,
    kPatternRepeatsY,
    kPatternSmooth,
    kPatternSettingCount,
};

enum CanvasShadowSetting : usize {
    kShadowColor,
    kShadowBlur,
    kShadowOffsetX,
    kShadowOffsetY,
    kShadowSettingCount,
};

enum CanvasSetting : usize {
    kPaintOperation,
    kPaintColor,
    kPaintOpacity,
    kPaintRule,
    kPaintStroked,
    kPaintLineWidth,
    kPaintLineCap,
    kPaintLineJoin,
    kPaintMiterLimit,
    kPaintDashOffset,
    kPaintTransformed,
    kPaintMatrix,
    kCanvasSettingCount = kPaintMatrix + kCanvasMatrixSize,
};

enum CanvasPaintVerb : u32 {
    kCanvasFill = 16,
    kCanvasStroke,
    kCanvasPen,
};

static u32 canvasInteger(double value)
{
    return value >= 0 && value <= 0xffffffffu ? static_cast<u32>(value) : 0xffffffffu;
}

const double* ScriptDocument::canvasCommands(js::Value* arguments, CanvasPath*& path, usize& used)
{
    path = CanvasPath::from(arguments[0], m_runtime.classId(ScriptClass::CanvasPath));
    size_t length = 0;
    u32 count = 0;
    const u8* bytes = js::arrayBufferBytes(m_context, &length, arguments[1]);
    if (!bytes || js::toUint32(m_context, &count, arguments[2]) < 0)
        return nullptr;
    if (!path || count < kCanvasSettingCount || count > length / sizeof(double)) {
        js::throwTypeError(m_context, "Invalid canvas path");
        return nullptr;
    }
    used = count;
    return reinterpret_cast<const double*>(bytes);
}

const double* ScriptDocument::appendCanvasPath(js::Value* arguments, CanvasPath*& path)
{
    usize used = 0;
    const double* numbers = canvasCommands(arguments, path, used);
    if (!numbers)
        return nullptr;
    if (path->append({ numbers + kCanvasSettingCount, used - kCanvasSettingCount }) != used - kCanvasSettingCount) {
        js::throwTypeError(m_context, "Invalid canvas path");
        return nullptr;
    }
    return numbers;
}

CanvasQueue* ScriptDocument::canvasQueue(js::Value object)
{
    CanvasQueue* queue = CanvasQueue::from(object, m_runtime.classId(ScriptClass::CanvasQueue));
    if (!queue)
        js::throwTypeError(m_context, "Invalid canvas queue");
    return queue;
}

static bool canvasPattern(js::Context* context, js::Value* arguments, CanvasRecording& recording, paint::CanvasPattern& pattern, paint::CanvasPaint& paint)
{
    if (js::isNull(arguments[0]))
        return true;
    Span<const double> settings;
    if (!canvasNumbers(context, arguments[0], settings))
        return false;
    if (settings.size() != kPatternSettingCount) {
        js::throwTypeError(context, "Invalid canvas pattern");
        return false;
    }
    u8* pixels = nullptr;
    const u32 width = canvasInteger(settings[kPatternWidth]), height = canvasInteger(settings[kPatternHeight]);
    if (!canvasPixels(context, arguments[1], 4, pixels, width, height))
        return false;
    pattern.image = { pixels, width, height };
    memcpy(pattern.inverse, settings.data() + kPatternInverse, sizeof(pattern.inverse));
    pattern.repeatsX = settings[kPatternRepeatsX] != 0;
    pattern.repeatsY = settings[kPatternRepeatsY] != 0;
    pattern.smooth = settings[kPatternSmooth] != 0;
    recording.holdImage(arguments[1], pattern.image);
    paint.pattern = &pattern;
    return true;
}

static bool canvasShadow(js::Context* context, js::Value value, paint::CanvasShadow& shadow)
{
    Span<const double> settings;
    if (!canvasNumbers(context, value, settings))
        return false;
    if (settings.size() != kShadowSettingCount) {
        js::throwTypeError(context, "Invalid canvas shadow");
        return false;
    }
    shadow = { canvasInteger(settings[kShadowColor]), settings[kShadowBlur], settings[kShadowOffsetX], settings[kShadowOffsetY] };
    return true;
}

static bool canvasRule(js::Context* context, const double* settings, CanvasPath::Rule& rule)
{
    const u32 value = canvasInteger(settings[kPaintRule]);
    if (value >= static_cast<u32>(CanvasPath::Rule::Count)) {
        js::throwRangeError(context, "Invalid canvas fill rule");
        return false;
    }
    rule = static_cast<CanvasPath::Rule>(value);
    return true;
}

static bool numberList(js::Context* context, js::Value array, CanvasPath::Shape& output)
{
    const int plainCount = js::plainNumberCount(array);
    if (plainCount >= 0) {
        const usize before = output.size();
        output.resize(before + plainCount);
        if (js::plainNumbers(array, plainCount, output.data() + before))
            return true;
        output.resize(before);
    }
    i64 length = 0;
    if (js::length(context, array, &length) < 0)
        return false;
    for (i64 index = 0; index < length; ++index) {
        double number = 0;
        if (!js::elementNumber(context, array, static_cast<u32>(index), &number))
            return false;
        output.push(number);
    }
    return true;
}

static bool canvasStroke(js::Context* context, const double* settings, js::Value dash, CanvasPath::Shape& dashes, CanvasPath::Stroke& stroke)
{
    const u32 cap = canvasInteger(settings[kPaintLineCap]), join = canvasInteger(settings[kPaintLineJoin]);
    if (!numberList(context, dash, dashes))
        return false;
    stroke.dash = { dashes.data(), dashes.size() };
    stroke.pen.width = settings[kPaintLineWidth];
    stroke.pen.miterLimit = settings[kPaintMiterLimit];
    if (cap > static_cast<u32>(paint::StrokeCap::Square) || join > static_cast<u32>(paint::StrokeJoin::Bevel)
        || !(stroke.pen.width > 0) || !(stroke.pen.miterLimit > 0)) {
        js::throwTypeError(context, "Invalid canvas stroke");
        return false;
    }
    stroke.pen.cap = static_cast<paint::StrokeCap>(cap);
    stroke.pen.join = static_cast<paint::StrokeJoin>(join);
    memcpy(stroke.pen.matrix, settings + kPaintMatrix, sizeof(stroke.pen.matrix));
    stroke.dashOffset = settings[kPaintDashOffset];
    stroke.transformed = settings[kPaintTransformed] != 0;
    return true;
}

js::Value ScriptDocument::canvasShape(int count, js::Value* arguments)
{
    if (count < 4)
        return js::throwTypeError(m_context, "Invalid canvas shape arguments");
    CanvasPath* path = nullptr;
    const double* settings = appendCanvasPath(arguments, path);
    if (!settings)
        return js::kException;
    CanvasPath::Shape shape;
    if (settings[kPaintStroked] == 0) {
        CanvasPath::Rule rule;
        if (!canvasRule(m_context, settings, rule))
            return js::kException;
        path->pack(rule, shape);
    } else {
        CanvasPath::Shape dashes;
        CanvasPath::Stroke stroke {};
        if (!canvasStroke(m_context, settings, arguments[3], dashes, stroke))
            return js::kException;
        path->packStroke(stroke, shape);
    }
    return js::newArrayBufferCopy(m_context, reinterpret_cast<const u8*>(shape.data()), shape.size() * sizeof(double));
}

static bool decorateCanvasPaint(js::Context* context, js::Value* arguments, CanvasRecording& recording, paint::CanvasPattern& pattern, paint::CanvasPaint& paint)
{
    paint::CanvasShadow shadow;
    const bool casts = !js::isNull(arguments[2]);
    if ((casts && !canvasShadow(context, arguments[2], shadow)) || !canvasPattern(context, arguments, recording, pattern, paint))
        return false;
    if (casts)
        recording.castShadow(paint, shadow);
    if (paint.operation >= paint::CanvasOperation::FirstBlended)
        recording.blendNext(paint);
    return true;
}

js::Value ScriptDocument::paintCanvasPath(int count, js::Value* arguments)
{
    if (count < 10)
        return js::throwTypeError(m_context, "Invalid canvas paint arguments");
    CanvasQueue* queue = canvasQueue(arguments[0]);
    CanvasPath* path = nullptr;
    usize used = 0;
    const double* commands = queue ? canvasCommands(arguments + 1, path, used) : nullptr;
    if (!commands)
        return js::kException;
    paint::CanvasPaint drawing {};
    CanvasPath::Shape dashes;
    CanvasPath::Stroke stroke {};
    double settings[kCanvasSettingCount] {};
    bool hasPen = false;
    const bool hasDecorations = !js::isNull(arguments[7]) || !js::isNull(arguments[9]);
    if (!canvasNumbers(m_context, arguments[5], drawing.clips) || !canvasNumbers(m_context, arguments[6], drawing.gradient))
        return js::kException;
    for (usize offset = kCanvasSettingCount; offset < used;) {
        offset += path->append({ commands + offset, used - offset });
        if (offset == used)
            break;
        const u32 verb = canvasInteger(commands[offset++]);
        const usize numbers = verb == kCanvasFill ? kPaintStroked : verb == kCanvasStroke ? kPaintRule : verb == kCanvasPen ? kCanvasSettingCount - kPaintLineWidth : used;
        if (numbers > used - offset)
            return js::throwTypeError(m_context, "Invalid canvas commands");
        const double* const values = commands + offset;
        offset += numbers;
        if (verb == kCanvasPen) {
            memcpy(settings + kPaintLineWidth, values, numbers * sizeof(double));
            dashes.clear();
            if (!canvasStroke(m_context, settings, arguments[4], dashes, stroke))
                return js::kException;
            hasPen = true;
            continue;
        }
        const u32 mode = canvasInteger(values[kPaintOperation]);
        bool isDecorated = hasDecorations;
        if (mode >= static_cast<u32>(paint::CanvasOperation::FirstBlended)) {
            if (mode >= static_cast<u32>(paint::CanvasOperation::Count))
                return js::throwRangeError(m_context, "Invalid canvas operation");
            isDecorated = true;
        }
        drawing.operation = static_cast<paint::CanvasOperation>(mode);
        drawing.color = canvasInteger(values[kPaintColor]);
        drawing.opacity = static_cast<float>(values[kPaintOpacity]);
        CanvasPath::Rule rule;
        if (verb == kCanvasFill) {
            if (!canvasRule(m_context, values, rule))
                return js::kException;
        } else if (!hasPen) {
            return js::throwTypeError(m_context, "Invalid canvas stroke");
        }
        paint::CanvasPattern pattern;
        if (isDecorated && !decorateCanvasPaint(m_context, arguments + 7, queue->recording(), pattern, drawing))
            return js::kException;
        if (verb == kCanvasFill)
            queue->recording().fill(drawing, *path, rule);
        else
            queue->recording().stroke(drawing, *path, stroke);
        if (queue->recording().isFull())
            queue->prepare(CanvasQueue::Access::Submit);
    }
    return js::kUndefined;
}

js::Value ScriptDocument::paintCanvasBitmap(int operation, int count, js::Value* arguments)
{
    constexpr int imageArguments = 12, maskArguments = 13;
    if (count < (operation == kCanvasImage ? imageArguments : maskArguments))
        return js::throwTypeError(m_context, "Invalid canvas paint arguments");
    CanvasQueue* queue = canvasQueue(arguments[0]);
    u32 mode = 0;
    double opacity = 0;
    paint::CanvasPaint drawing {};
    Span<const double> geometry;
    if (!queue || js::toUint32(m_context, &mode, arguments[1]) < 0 || js::toUint32(m_context, &drawing.color, arguments[2]) < 0
        || js::toFloat64(m_context, &opacity, arguments[3]) < 0 || !canvasNumbers(m_context, arguments[4], drawing.clips)
        || !canvasNumbers(m_context, arguments[5], drawing.gradient) || !canvasNumbers(m_context, arguments[6], geometry))
        return js::kException;
    if (mode >= static_cast<u32>(paint::CanvasOperation::Count))
        return js::throwRangeError(m_context, "Invalid canvas operation");
    drawing.operation = static_cast<paint::CanvasOperation>(mode);
    drawing.opacity = static_cast<float>(opacity);
    paint::CanvasPlacement placement {};
    if (geometry.size() * sizeof(double) != sizeof(placement))
        return js::throwTypeError(m_context, "Invalid canvas placement");
    memcpy(&placement, geometry.data(), sizeof(placement));
    u8* pixels = nullptr;
    u32 width = 0, height = 0;
    if (!canvasBitmap(m_context, arguments + 7, operation == kCanvasImage ? 4 : 1, pixels, width, height))
        return js::kException;
    if (operation == kCanvasImage) {
        paint::CanvasShadow shadow;
        if (!js::isNull(arguments[11])) {
            if (!canvasShadow(m_context, arguments[11], shadow))
                return js::kException;
            queue->recording().castShadow(drawing, shadow);
        }
        if (drawing.operation >= paint::CanvasOperation::FirstBlended)
            queue->recording().blendNext(drawing);
        queue->recording().drawImage(drawing, arguments[7], { pixels, width, height }, js::toBool(m_context, arguments[10]) > 0, placement);
    } else {
        paint::CanvasPattern pattern;
        if (!decorateCanvasPaint(m_context, arguments + 10, queue->recording(), pattern, drawing))
            return js::kException;
        queue->recording().drawMask(drawing, { pixels, width, height }, placement);
    }
    return js::newBool(m_context, queue->recording().isFull());
}

js::Value ScriptDocument::executeCanvas(int count, js::Value* arguments)
{
    if (count < 2)
        return js::throwTypeError(m_context, "Invalid canvas execution arguments");
    CanvasQueue* queue = canvasQueue(arguments[0]);
    u32 access = 0;
    if (!queue || js::toUint32(m_context, &access, arguments[1]) < 0)
        return js::kException;
    if (access >= static_cast<u32>(CanvasQueue::Access::Count))
        return js::throwRangeError(m_context, "Invalid canvas access");
    queue->prepare(static_cast<CanvasQueue::Access>(access));
    return js::kUndefined;
}

js::Value ScriptDocument::presentCanvas(dom::Node* node, int count, js::Value* arguments)
{
    if (count < 2 || !dom::isElement(node) || !dom::isHtml(dom::asElement(node)) || dom::tagId(dom::asElement(node)) != LXB_TAG_CANVAS)
        return js::throwTypeError(m_context, "Invalid canvas element");
    if (js::isNull(arguments[1]))
        return js::newBool(m_context, m_host->scriptPresentCanvas(dom::asElement(node), {}));
    CanvasQueue* queue = canvasQueue(arguments[1]);
    return queue ? js::newBool(m_context, m_host->scriptPresentCanvas(dom::asElement(node), queue->picture())) : js::kException;
}

const webgl::Host ScriptDocument::kGraphicsHost { &graphicsClass, &graphicsSource, &graphicsPixels, &presentGraphics };

js::ClassId ScriptDocument::graphicsClass(js::Context* context)
{
    return static_cast<ScriptRuntime*>(js::runtimeOpaque(js::runtimeOf(context)))->classId(ScriptClass::GraphicsContext);
}

image::Image* ScriptDocument::graphicsSource(js::Context* context, js::Value element)
{
    auto* const document = static_cast<ScriptDocument*>(js::contextOpaque(context));
    dom::Node* const node = document ? document->unwrap(element) : nullptr;
    return node && dom::isElement(node) ? document->m_host->scriptCanvasSource(dom::asElement(node)) : nullptr;
}

Ref<image::Image> ScriptDocument::graphicsPixels(js::Context* context, const image::Image& picture, u32 width, u32 height)
{
    auto* const document = static_cast<ScriptDocument*>(js::contextOpaque(context));
    return document ? document->m_host->scriptSvgPixels(picture, width, height) : Ref<image::Image>();
}

bool ScriptDocument::presentGraphics(js::Context* context, js::Value canvas, Ref<image::Image>&& frame)
{
    auto* const document = static_cast<ScriptDocument*>(js::contextOpaque(context));
    dom::Node* const node = document ? document->unwrap(canvas) : nullptr;
    return node && dom::isElement(node) && document->m_host->scriptPresentCanvas(dom::asElement(node), move(frame));
}

js::Value ScriptDocument::resampleCanvas(int count, js::Value* arguments)
{
    if (count < 7)
        return js::throwTypeError(m_context, "Invalid canvas resampling arguments");
    u32 width = 0, height = 0;
    if (js::toUint32(m_context, &width, arguments[3]) < 0 || js::toUint32(m_context, &height, arguments[4]) < 0)
        return js::kException;
    if (!width || !height || width > 8192 || height > 8192 || static_cast<u64>(width) * height > (2u << 20))
        return js::throwRangeError(m_context, "Canvas bitmap exceeds the limit");
    u8* pixels = nullptr;
    u32 sourceWidth = 0, sourceHeight = 0;
    if (!canvasBitmap(m_context, arguments, 4, pixels, sourceWidth, sourceHeight))
        return js::kException;
    Vector<u8, Pool::Image> output;
    output.appendUninitialized(static_cast<usize>(width) * height * 4);
    paint::resampleCanvasBitmap({ pixels, sourceWidth, sourceHeight }, js::toBool(m_context, arguments[5]) > 0,
        js::toBool(m_context, arguments[6]) > 0, width, height, output.data());
    return js::newArrayBufferCopy(m_context, output.data(), output.size());
}

js::Value ScriptDocument::call(int operation, int count, js::Value* arguments)
{
    const NativeCallScope nativeScope(m_runtime.m_nativeCalls);
    const FrameLoopScope frameScope { m_runtime.m_frameLoop, m_runtime.m_frameLoop };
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
        case kNextShown:
        case kTreeVersion:
        case kIsHtml:
        case kGetAttribute:
        case kReadAttribute:
        case kControlValue:
        case kControlChecked:
        case kControlDisabled:
        case kControlUserValue:
        case kInputType:
        case kOwnerDocument:
        case kById:
        case kResolve:
        case kFormOwner:
        case kClosestControl:
            break;
        default:
            return js::kUndefined;
        }
    }
    js::Value first = count > 0 ? arguments[0] : js::kUndefined;
    dom::Node* node = unwrap(first);
    if (!node && operation != kForeignRealm) {
        if (Wrapper* foreign = foreignWrapper(first)) {
            u32 options = 0;
            if (operation == kEventRoute && count > 2) {
                if (js::toUint32(m_context, &options, arguments[2]) < 0)
                    return js::kException;
                js::Value unnumbered[] { arguments[0], arguments[1], js::newUint32(m_context, options & ((1u << kRouteTypeShift) - 1)) };
                return foreign->owner->call(operation, 3, unnumbered);
            }
            return foreign->owner->call(operation, count, arguments);
        }
    }
    dom::Document& document = m_host->scriptDocument();
    lxb_dom_document_t* raw = &document.raw()->dom_document;
    switch (operation) {
    case kRegisterCustomElements:
        m_customElement = first;
        m_customAttributeChanged = count > 1 ? arguments[1] : js::kUndefined;
        m_reactionFailed = count > 2 ? arguments[2] : js::kUndefined;
        m_host->scriptDocument().setParserElementHook(&parserElement, this);
        return js::kUndefined;
    case kRegisterTouch:
        m_touchDispatcher = first;
        return js::kUndefined;
    case kRegisterRealm:
        m_realm = first;
        if (count > 1) {
            m_windowActivity = arguments[1];
            if (m_runtime.m_windowsLeft)
                js::setProperty(m_context, m_windowActivity, "othersLeft", js::kTrue);
        }
        return js::kUndefined;
    case kForeignRealm: {
        if (node)
            return js::kNull;
        const Wrapper* foreign = foreignWrapper(first);
        return foreign ? static_cast<js::Value>(foreign->owner->m_realm) : js::kUndefined;
    }
    case kTransferNode:
    case kImportForeign: {
        Wrapper* foreign = count > 1 ? foreignWrapper(arguments[1]) : nullptr;
        if (!node || !foreign)
            return js::throwTypeError(m_context, "Invalid node");
        if (operation == kTransferNode)
            return transferNode(node, foreign);
        auto* copy = cloneTree(foreign->node, node, count > 2 && js::toBool(m_context, arguments[2]) > 0, foreign->owner);
        return copy ? wrap(copy) : js::throwOutOfMemory(m_context);
    }
    case kRegisterFormState:
        m_formState = first;
        m_host->scriptDocument().setFormStateResolver(&resolveFormState, this);
        return js::kUndefined;
    case kFormValidationChanged:
        if (dom::isElement(node) && isConnected(node))
            m_host->scriptMutated(node, Mutation::FormControl);
        return js::kUndefined;
    case kWriteMarkup: {
        if (node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT
            && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML)
            return js::throwDOMException(m_context, "InvalidStateError", "The document is XML");
        if (node == document.root() && m_dynamicMarkupDepth)
            return js::throwDOMException(m_context, "InvalidStateError", "The HTML parser is constructing a custom element");
        Vector<char> markup;
        if (count < 2 || !text(arguments[1], markup))
            return js::kException;
        if (node == document.root()) {
            auto* entry = entryDocument();
            if (!entry || !sharesOrigin(*entry))
                return js::throwDOMException(m_context, "SecurityError", "The document and caller have different origins");
            return js::newBool(m_context, m_host->scriptWriteMarkup(StringView(markup.data(), markup.size())));
        }
        auto* inert = inertDocumentFor(node);
        if (!inert)
            return js::throwDOMException(m_context, "InvalidStateError", "The document has no HTML parser");
        if (inert->ready_state != LXB_HTML_DOCUMENT_READY_STATE_LOADING)
            return js::kFalse;
        Vector<ParserPosition, Pool::Script> positions;
        collectMovedPositions(inert, positions);
        if (lxb_html_document_parse_chunk(inert, reinterpret_cast<const lxb_char_t*>(markup.data()), markup.size()) != LXB_STATUS_OK)
            return js::throwInternalError(m_context, "Unable to parse the document stream");
        return announceParsed(node, positions);
    }
    case kOpenMarkup: {
        if (node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT
            && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML)
            return js::throwDOMException(m_context, "InvalidStateError", "The document is XML");
        if (node == document.root() && m_dynamicMarkupDepth)
            return js::throwDOMException(m_context, "InvalidStateError", "The HTML parser is constructing a custom element");
        if (node != document.root()) {
            auto* inert = inertDocumentFor(node);
            if (!inert)
                return js::throwDOMException(m_context, "InvalidStateError", "The document has no HTML parser");
            dom::resetHtmlDocumentTree(inert);
            if (lxb_html_document_parse_chunk_begin(inert) != LXB_STATUS_OK)
                return js::throwInternalError(m_context, "Unable to open the document stream");
            inert->ready_state = LXB_HTML_DOCUMENT_READY_STATE_LOADING;
            forgetStreamed(node);
            m_streamedDocuments.push(node);
            return js::kTrue;
        }
        auto* entry = entryDocument();
        if (!entry || !sharesOrigin(*entry))
            return js::throwDOMException(m_context, "SecurityError", "The document and caller have different origins");
        const int result = m_host->scriptOpenMarkup(*entry->m_host);
        if (result < 0)
            return js::throwInternalError(m_context, "Unable to open the document stream");
        return js::newBool(m_context, result > 0);
    }
    case kCloseMarkup: {
        if (node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT
            && lxb_dom_interface_document(node)->type == LXB_DOM_DOCUMENT_DTYPE_XML)
            return js::throwDOMException(m_context, "InvalidStateError", "The document is XML");
        if (node == document.root() && m_dynamicMarkupDepth)
            return js::throwDOMException(m_context, "InvalidStateError", "The HTML parser is constructing a custom element");
        if (node == document.root())
            return m_host->scriptCloseMarkup() ? js::kUndefined : js::throwInternalError(m_context, "Unable to close the document stream");
        auto* inert = inertDocumentFor(node);
        if (!inert)
            return js::throwDOMException(m_context, "InvalidStateError", "The document has no HTML parser");
        if (inert->ready_state == LXB_HTML_DOCUMENT_READY_STATE_LOADING) {
            Vector<ParserPosition, Pool::Script> positions;
            collectMovedPositions(inert, positions);
            if (lxb_html_document_parse_chunk_end(inert) != LXB_STATUS_OK)
                return js::throwInternalError(m_context, "Unable to close the document stream");
            forgetStreamed(node);
            auto* parser = static_cast<lxb_html_parser_t*>(inert->dom_document.parser);
            inert->dom_document.parser = nullptr;
            lxb_html_parser_unref(parser);
            return announceParsed(node, positions);
        }
        return js::kUndefined;
    }
    case kInertDocumentLoading: {
        const auto* inert = inertDocumentFor(node);
        return js::newBool(m_context, inert && inert->ready_state == LXB_HTML_DOCUMENT_READY_STATE_LOADING);
    }
    case kDocumentVisible:
        return js::newBool(m_context, m_host->scriptVisible());
    case kBroadcastOpen:
        return count >= 2 ? openBroadcast(first, arguments[1]) : js::throwTypeError(m_context, "Invalid broadcast channel");
    case kBroadcastPost:
    case kBroadcastClose: {
        u32 id = 0;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        if (operation == kBroadcastPost)
            return count >= 3 ? postBroadcast(id, arguments[1], arguments[2]) : js::throwTypeError(m_context, "Missing broadcast message");
        closeBroadcast(id);
        return js::kUndefined;
    }
    case kJavaScriptMime: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        net::MimeType mime;
        return js::newBool(m_context, net::MimeType::parse(StringView(value.data(), value.size()), mime) && net::isJavaScriptMimeType(mime.essence()));
    }
    case kAdoptStyleSheets:
        return adoptStyleSheets(count, arguments);
    case kApplyAdoptedSheets:
        if (m_adoptedSheetsChanged) {
            m_adoptedSheetsChanged = false;
            m_host->scriptAdoptedSheetsChanged();
        }
        return js::kUndefined;
    case kEventRoute:
        return eventRoute(count, arguments);
    case kListenerActive: {
        const auto* wrapper = static_cast<Wrapper*>(js::opaque(first, m_runtime.classId(ScriptClass::Node)));
        if (count < 2 || (wrapper && wrapper->owner->m_discarded))
            return js::kFalse;
        js::Context* created = js::creationContext(m_context, arguments[1]);
        const auto* owner = static_cast<ScriptDocument*>(js::contextOpaque(created));
        return js::newBool(m_context, !created || created == m_runtime.m_windowProxyContext || (owner && !owner->m_discarded));
    }
    case kModuleChanged:
        m_host->scriptModuleChanged();
        return js::kUndefined;
    case kModulePrepare: {
        Vector<char> name;
        ScriptSource source;
        if (count < 4 || !js::isFunction(m_context, arguments[3]))
            return js::throwTypeError(m_context, "Invalid module preparation");
        if (!text(first, name) || !text(arguments[1], source.code))
            return js::kException;
        source.kind = js::CompileKind::Module;
        source.name.append(name.data(), name.size());
        source.name.push('\0');
        source.code.push('\0');
        Ref<PreparedScript> script = prepareScript(move(source), js::toBool(m_context, arguments[2]) > 0);
        if (!script)
            return js::kFalse;
        auto* preparation = constructAt<ModulePreparation>(memory::allocate(Pool::Script, sizeof(ModulePreparation)));
        preparation->owner = this;
        preparation->name = move(name);
        preparation->script = move(script);
        m_modulePreparations.push(preparation);
        if (!compileInBackground(*preparation->script, &modulePrepared, preparation, false))
            return js::kFalse;
        preparation->callback = arguments[3];
        return js::kTrue;
    }
    case kRequestUploaded: {
        u32 id = 0;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        for (const Request* request : m_requests) {
            if (request->id == id)
                return js::newInt64(m_context, static_cast<i64>(request->loader->uploadedBytes()));
        }
        return js::newInt32(m_context, 0);
    }
    case kMatchesIntegrity:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::MatchesIntegrity, count, arguments);
    case kMimeType:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::MimeType, count, arguments);
    case kExtractMimeType:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::ExtractMimeType, count, arguments);
    case kModuleValue: {
        CompiledModule module;
        if (count < 2 || !text(first, module.name))
            return count < 2 ? js::throwTypeError(m_context, "Invalid module value") : js::kException;
        module.name.push('\0');
        module.code = js::valueModule(m_context, module.name.data(), arguments[1]);
        module.name.pop();
        if (js::isException(module.code))
            return js::kException;
        m_modules.push(move(module));
        const auto& name = m_modules.last().name;
        m_moduleIndices.set(StringView(name.data(), name.size()), m_modules.size() - 1);
        return js::kUndefined;
    }
    case kModuleCompile:
    case kModuleEvaluate:
    case kModuleNamespace:
    case kModuleLink: {
        Vector<char> name;
        if (!text(first, name))
            return js::kException;
        platform::trace::Scope timing(operation == kModuleCompile ? "js.module.compile" : operation == kModuleLink ? "js.module.link" : operation == kModuleEvaluate ? "js.module.eval" : "js.module.namespace", m_host->scriptTraceNavigation(), StringView(name.data(), name.size()));
        const auto* index = m_moduleIndices.find(StringView(name.data(), name.size()));
        CompiledModule* found = index ? &m_modules[*index] : nullptr;
        if (!found && operation == kModuleCompile && count >= 3) {
            Vector<char> base;
            if (!text(arguments[2], base))
                return js::kException;
            js::Value code = js::kException;
            if (ModulePreparation* preparation = modulePreparation(StringView(name.data(), name.size()))) {
                code = compileScript(preparation->script->source(), preparation->script.get());
                destroyModulePreparation(preparation);
            } else {
                ScriptSource source;
                if (!text(arguments[1], source.code))
                    return js::kException;
                source.code.push('\0');
                source.name.append(name.data(), name.size());
                source.name.push('\0');
                source.kind = js::CompileKind::Module;
                code = compileScript(source, nullptr);
            }
            if (js::isException(code))
                return code;
            CompiledModule module;
            module.name = move(name);
            module.base = move(base);
            module.code = code;
            m_modules.push(move(module));
            found = &m_modules.last();
            m_moduleIndices.set(StringView(found->name.data(), found->name.size()), m_modules.size() - 1);
        }
        if (!found)
            return js::throwReferenceError(m_context, "Module is unavailable");
        if (operation == kModuleCompile)
            return js::moduleRequests(m_context, found->code);
        if (operation == kModuleNamespace)
            return js::moduleNamespace(m_context, found->code);
        if (js::linkModule(m_context, found->code) < 0)
            return js::kException;
        if (operation == kModuleLink)
            return js::kUndefined;
        return js::evaluateCompiled(m_context, found->code);
    }
    case kNavigationTiming: {
        const net::NavigationTiming& timing = m_host->scriptNavigationTiming();
        const auto relative = [&](u64 point) { return point ? (static_cast<double>(point) - m_timeOrigin) / 1000.0 : -1; };
        double values[] = { m_epochTimeOrigin, relative(platform::monotonicMicroseconds()), relative(timing.responseStart), relative(timing.responseEnd), relative(timing.interactive), relative(timing.contentLoadedStart), relative(timing.contentLoadedEnd), relative(timing.complete), relative(timing.loadStart), relative(timing.loadEnd), static_cast<double>(timing.type), static_cast<double>(timing.redirects),
            relative(timing.fetchStart), relative(timing.requestStart), static_cast<double>(timing.encodedSize), static_cast<double>(timing.decodedSize), static_cast<double>(timing.protocol) };
        js::Value result = js::newArray(m_context);
        for (u32 index = 0; index < sizeof(values) / sizeof(values[0]); ++index)
            js::setElement(m_context, result, index, js::newFloat64(m_context, values[index]));
        return result;
    }
    case kXmlNameValid: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        return js::newBool(m_context, dom::validXmlName(StringView(value.data(), value.size())));
    }
    case kAnimationOffset: {
        Vector<char> source;
        if (!text(first, source))
            return js::kException;
        const auto input = StringView(source.data(), source.size());
        Arena arena(Pool::Script, 256);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::ValueStream stream(tokens, input, { 0, static_cast<u32>(tokens.size()) }, arena);
        css::Value value;
        if (!css::consumeNumber(stream, value) || !stream.atEnd())
            return js::newFloat64(m_context, NAN);
        style::ConversionContext conversion { arena };
        return js::newFloat64(m_context, style::convertNumber(value, conversion));
    }
    case kAnimationValue: {
        Vector<char> property, source;
        if (count < 2 || !text(first, property) || !text(arguments[1], source))
            return js::kException;
        const auto id = css::lookupProperty(StringView(property.data(), property.size()));
        const auto input = StringView(source.data(), source.size());
        if (id == css::PropertyId::Invalid)
            return StringView(property.data(), property.size()).startsWith("--") ? string(input) : js::kNull;
        Arena arena(Pool::Script, 512);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::PropertySink sink;
        if (!css::parseProperty(id, tokens, input, { 0, static_cast<u32>(tokens.size()) }, false, { arena, false }, sink)
            || !sink.count)
            return js::kNull;
        if (css::isShorthand(id))
            return string(input.trimmedAsciiWhitespace());
        const auto* value = &sink.items[0].value;
        const bool easing = count > 2 && js::toBool(m_context, arguments[2]) > 0;
        if (easing) {
            if (sink.items[0].flags || css::cssWideKeyword(tokens, { 0, static_cast<u32>(tokens.size()) }) != css::Keyword::Invalid)
                return js::kNull;
            if (value->kind == css::ValueKind::List) {
                if (value->count != 1)
                    return js::kNull;
                value = value->items();
            }
        }
        Vector<char> output;
        if (easing && value->isKeyword(css::Keyword::StepStart))
            return js::newString(m_context, "steps(1, start)");
        if (easing && value->isKeyword(css::Keyword::StepEnd))
            return js::newString(m_context, "steps(1)");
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
        bool disabled = count > 1 && js::toBool(m_context, arguments[1]) > 0;
        const auto id = m_host->scriptSheetState(node, &disabled, count > 1);
        js::Value result = js::newArray(m_context);
        js::setElement(m_context, result, 0, js::newUint32(m_context, id));
        js::setElement(m_context, result, 1, js::newBool(m_context, disabled));
        return result;
    }
    case kPiAttributes: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION)
            return js::kNull;
        const auto& data = lxb_dom_interface_character_data(node)->data;
        Vector<dom::XmlPseudoAttribute> attributes;
        if (!dom::parseXmlPseudoAttributes(StringView(reinterpret_cast<const char*>(data.data), data.length), attributes))
            return js::kNull;
        js::Value result = js::newObject(m_context);
        for (const auto& attribute : attributes) {
            const auto name = js::newKeyLen(m_context, attribute.name.data(), attribute.name.size());
            js::setProperty(m_context, result, name, string(StringView(attribute.value.data(), attribute.value.size())));
        }
        return result;
    }
    case kStyleSheet: {
        if (!node || ownerDocument(node) != document.root())
            return js::kNull;
        Vector<char> source;
        bool write = count > 1;
        if (write && !text(arguments[1], source))
            return js::kException;
        Vector<char> output;
        int status = m_host->scriptStyleSheet(node, write, StringView(source.data(), source.size()), output);
        return status < 0 ? js::kFalse : !status ? js::kNull : write ? js::kTrue : string(StringView(output.data(), output.size()));
    }
    case kKeyframesName: {
        Vector<char> source;
        if (!text(first, source))
            return js::kException;
        Arena arena(Pool::Style, 256);
        css::TokenList tokens;
        const StringView input(source.data(), source.size());
        css::tokenize(input, arena, tokens);
        if (tokens.isEmpty() || tokens[0].type != css::TokenType::AtKeyword)
            return js::kNull;
        css::ValueStream stream(tokens, input, { 1, static_cast<u32>(tokens.size()) }, arena);
        const auto& name = stream.next();
        if ((name.type != css::TokenType::Ident && name.type != css::TokenType::String) || stream.peek().type != css::TokenType::LeftBrace)
            return js::kNull;
        return string(name.value);
    }
    case kKeyframeSelectors: {
        Vector<char> source;
        if (!text(first, source))
            return js::kException;
        StringView input(source.data(), source.size());
        Arena arena(Pool::Style, 512);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::ValueStream stream(tokens, input, { 0, static_cast<u32>(tokens.size()) }, arena);
        Vector<float, Pool::Style> offsets;
        if (!css::parseKeyframeOffsets(stream, offsets))
            return js::kNull;
        js::Value result = js::newArray(m_context);
        for (u32 index = 0; index < offsets.size(); ++index)
            js::setElement(m_context, result, index, js::newFloat64(m_context, offsets[index] * 100));
        return result;
    }
    case kCssRuleTexts: {
        Vector<char> source;
        if (!text(first, source))
            return js::kException;
        StringView input(source.data(), source.size());
        Arena arena(Pool::Style, 4096);
        css::TokenList tokens;
        css::tokenize(input, arena, tokens);
        css::SyntaxParser parser(tokens);
        js::Value result = js::newArray(m_context);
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
                js::setElement(m_context, result, count++, string(input.substring(firstToken.start, end - firstToken.start)));
        }
        return result;
    }
    case kIsBuffer:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::IsBuffer, count, arguments);
    case kDetachBuffer:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::DetachBuffer, count, arguments);
    case kSetModal:
        if (dom::isElement(node) && count > 1 && dom::isHtml(dom::asElement(node)) && dom::tagId(dom::asElement(node)) == LXB_TAG_DIALOG) {
            document.setModal(dom::asElement(node), js::toBool(m_context, arguments[1]) > 0);
            m_host->scriptMutated(node, Mutation::Document);
        }
        return js::kUndefined;
    case kFocusControl:
        if (dom::isElement(node) && count > 1 && ownerDocument(node) == document.root())
            m_host->scriptFocus(dom::asElement(node), js::toBool(m_context, arguments[1]) > 0, count > 2 && js::toBool(m_context, arguments[2]) > 0);
        return js::kUndefined;
    case kOpenChoices: {
        i64 length = 0;
        if (!dom::isElement(node) || count < 4 || ownerDocument(node) != document.root() || js::length(m_context, arguments[2], &length) < 0)
            return js::kUndefined;
        page::ChoiceList list;
        list.multiple = js::toBool(m_context, arguments[1]) > 0;
        for (u32 index = 0; index < length; ++index) {
            page::ChoiceItem item;
            u32 flags = 0;
            if (!text(js::element(m_context, arguments[2], index), item.label) || js::toUint32(m_context, &flags, js::element(m_context, arguments[3], index)) < 0)
                return js::kException;
            item.heading = flags & 1;
            item.enabled = flags & 2;
            item.chosen = flags & 4;
            list.items.push(move(item));
        }
        m_host->scriptOpenChoices(dom::asElement(node), move(list));
        return js::kUndefined;
    }
    case kChooseFiles: {
        page::FileRequest request;
        Vector<char> camera;
        if (!dom::isElement(node) || count < 4 || ownerDocument(node) != document.root())
            return js::kUndefined;
        if (!text(arguments[1], request.accept) || (!js::isNull(arguments[2]) && !text(arguments[2], camera)))
            return js::kException;
        request.capture = !js::isNull(arguments[2]);
        request.frontCamera = StringView(camera.data(), camera.size()).equalsIgnoringAsciiCase("user");
        request.multiple = js::toBool(m_context, arguments[3]) > 0;
        m_host->scriptChooseFiles(dom::asElement(node), move(request));
        return js::kUndefined;
    }
    case kControlValue: {
        if (!dom::isElement(node))
            return js::kNull;
        Vector<char> value;
        dom::formControlValue(dom::asElement(node), value);
        return string(StringView(value.data(), value.size()));
    }
    case kSetChosenFiles: {
        u32 files = 0;
        Vector<char> name;
        if (!dom::isElement(node) || count < 3)
            return js::kUndefined;
        if (js::toUint32(m_context, &files, arguments[1]) < 0 || !text(arguments[2], name))
            return js::kException;
        dom::setChosenFiles(document, dom::asElement(node), files, StringView(name.data(), name.size()));
        if (isConnected(node))
            m_host->scriptMutated(node, formControlMutation(dom::asElement(node)));
        return js::kUndefined;
    }
    case kSetControlValue: {
        if (!dom::isElement(node) || count < 2)
            return js::kUndefined;
        Vector<char> value;
        if (!text(arguments[1], value))
            return js::kException;
        dom::setFormControlValue(document, dom::asElement(node), StringView(value.data(), value.size()));
        if (isConnected(node))
            m_host->scriptMutated(node, formControlMutation(dom::asElement(node)));
        return js::kUndefined;
    }
    case kControlDisabled:
        return js::newBool(m_context, dom::isElement(node) && dom::formControlDisabled(dom::asElement(node)));
    case kControlUserValue: {
        const auto* elementData = dom::isElement(node) ? dom::data(dom::asElement(node)) : nullptr;
        return js::newBool(m_context, elementData && elementData->control && elementData->control->userValue);
    }
    case kDirtyControlValue: {
        if (!dom::isElement(node))
            return js::kFalse;
        auto* element = dom::asElement(node);
        if (count > 1 && js::toBool(m_context, arguments[1]) > 0) {
            dom::resetFormControlValue(element);
            if (isConnected(node))
                m_host->scriptMutated(node, Mutation::Document);
        }
        const auto* data = dom::data(element);
        return js::newBool(m_context, data && data->control && data->control->dirtyValue);
    }
    case kControlChecked: {
        if (!dom::isElement(node))
            return js::kFalse;
        if (count > 1 && js::toBool(m_context, arguments[1]) > 0) {
            const dom::ElementData* data = dom::data(dom::asElement(node));
            return js::newBool(m_context, data && (data->state & dom::kStateCheckedOverride));
        }
        return js::newBool(m_context, dom::formControlChecked(dom::asElement(node)));
    }
    case kSetControlChecked:
        if (dom::isElement(node) && count > 1) {
            const bool checked = js::toBool(m_context, arguments[1]) > 0;
            const bool keepsDirtiness = count > 2 && js::toBool(m_context, arguments[2]) > 0;
            if (!keepsDirtiness && dom::isHtml(dom::asElement(node)) && dom::tagId(dom::asElement(node)) == LXB_TAG_OPTION)
                dom::selectOptionByScript(document, dom::asElement(node), checked);
            else
                dom::setFormControlChecked(document, dom::asElement(node), checked);
            if (isConnected(node))
                m_host->scriptMutated(node, formControlMutation(dom::asElement(node)));
        }
        return js::kUndefined;
    case kResetControl:
        if (dom::isElement(node)) {
            dom::resetFormControl(dom::asElement(node));
            if (isConnected(node))
                m_host->scriptMutated(node, Mutation::Document);
        }
        return js::kUndefined;
    case kControlSelection: {
        if (!dom::isElement(node))
            return js::kNull;
        u32 start = 0;
        u32 end = 0;
        auto direction = dom::formControlSelection(dom::asElement(node), start, end);
        js::Value result = js::newArray(m_context);
        js::setElement(m_context, result, 0, js::newUint32(m_context, start));
        js::setElement(m_context, result, 1, js::newUint32(m_context, end));
        js::setElement(m_context, result, 2, js::newUint32(m_context, static_cast<u32>(direction)));
        return result;
    }
    case kSelectionPoint: {
        u32 point = 0;
        if (!dom::isElement(node) || !supportsTextSelection(dom::asElement(node)))
            return js::kNull;
        if (count < 2 || js::toUint32(m_context, &point, arguments[1]) < 0)
            return js::kException;
        u32 start = 0;
        u32 end = 0;
        const auto direction = dom::formControlSelection(dom::asElement(node), start, end);
        return js::newUint32(m_context, point == 0 ? start : point == 1 ? end : static_cast<u32>(direction));
    }
    case kSetControlSelection: {
        if (!dom::isElement(node) || count < 3)
            return js::kUndefined;
        u32 start = 0;
        u32 end = 0;
        if (js::toUint32(m_context, &start, arguments[1]) < 0 || js::toUint32(m_context, &end, arguments[2]) < 0)
            return js::kException;
        u32 direction = 0;
        if (count > 3 && js::toUint32(m_context, &direction, arguments[3]) < 0)
            return js::kException;
        if (direction > static_cast<u32>(dom::SelectionDirection::Backward))
            direction = 0;
        dom::setFormControlSelection(document, dom::asElement(node), start, end, static_cast<dom::SelectionDirection>(direction));
        if (ownerDocument(node) == document.root())
            m_host->scriptSelectionChanged(dom::asElement(node));
        return js::kUndefined;
    }
    case kElementMetric: {
        u32 metric = 0;
        if (count > 1 && js::toUint32(m_context, &metric, arguments[1]) < 0)
            return js::kException;
        return js::newFloat64(m_context, dom::isElement(node) ? m_host->scriptElementMetric(dom::asElement(node), metric) : 0);
    }
    case kElementFromPoint: {
        double x = 0;
        double y = 0;
        if (count < 2 || js::toFloat64(m_context, &x, first) < 0 || js::toFloat64(m_context, &y, arguments[1]) < 0)
            return js::kException;
        dom::Element* element = m_host->scriptElementAt(static_cast<float>(x), static_cast<float>(y));
        return element ? wrap(dom::asNode(element)) : js::kNull;
    }
    case kElementsFromPoint: {
        double x = 0;
        double y = 0;
        if (count < 2 || js::toFloat64(m_context, &x, first) < 0 || js::toFloat64(m_context, &y, arguments[1]) < 0)
            return js::kException;
        Vector<dom::Element*> elements;
        m_host->scriptElementsAt(static_cast<float>(x), static_cast<float>(y), elements);
        js::Value result = js::newArray(m_context);
        for (usize index = 0; index < elements.size(); ++index)
            js::setElement(m_context, result, static_cast<u32>(index), wrap(dom::asNode(elements[index])));
        return result;
    }
    case kRandomValues:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::RandomValues, count, arguments);
    case kEncodeUtf8:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::EncodeUtf8, count, arguments);
    case kParsedDetails:
        return parsedDetails(first);
    case kTextEncoding:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::TextEncoding, count, arguments);
    case kTextDecoder:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::TextDecoder, count, arguments);
    case kDecodeLegacyText:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::DecodeLegacyText, count, arguments);
    case kDecodeUtf8:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::DecodeUtf8, count, arguments);
    case kEncodeUtf8Into:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::EncodeUtf8Into, count, arguments);
    case kDocument:
        return wrap(document.root());
    case kDecodeResponseText:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::DecodeResponseText, count, arguments);
    case kParseHtmlResponse: {
        ResponseFormat format;
        if (count < 3 || !format.read(m_context, arguments[1], arguments[2]))
            return js::kException;
        const StringView essence = format.essence;
        const StringView charset = format.charset;
        const bool xml = format.xml;
        if (!xml && (essence != "text/html" || count < 4 || js::toBool(m_context, arguments[3]) <= 0))
            return js::kNull;
        size_t length = 0;
        const u8* bytes = js::arrayBufferBytes(m_context, &length, first);
        if (!bytes && js::hasException(m_context))
            return js::kException;
        auto* inert = newInertDocument();
        if (!inert)
            return js::throwOutOfMemory(m_context);
        Vector<char> encoding;
        if (xml) {
            Vector<char> error;
            const auto result = dom::parseXml(*inert, bytes, length, charset, encoding, error);
            if (result != dom::XmlParseResult::Success) {
                m_inertDocuments.remove(&inert->dom_document.node);
                lxb_html_document_destroy(inert);
                return result == dom::XmlParseResult::Malformed ? js::kNull : js::throwOutOfMemory(m_context);
            }
        } else {
            auto* parser = inertParser();
            if (!parser)
                return js::throwOutOfMemory(m_context);
            inert->dom_document.parser = parser;
            dom::Document decoded(document.atoms());
            const bool success = decoded.parseInert(*inert, bytes, length, charset);
            inert->dom_document.parser = nullptr;
            if (!success)
                return js::throwInternalError(m_context, "Unable to parse the HTML response");
            const auto name = decoded.encodingName();
            encoding.append(name.data(), name.length());
        }
        auto* root = &inert->dom_document.node;
        assignDocument(root, root, true);
        js::Value values[] { wrap(root), string(xml ? StringView("UTF-8") : StringView(encoding.data(), encoding.size())), string(essence) };
        for (const auto& value : values) {
            if (!js::isException(value))
                continue;
            return js::kException;
        }
        return js::newArrayFrom(m_context, 3, values);
    }
    case kCreateXmlDocument: {
        auto* inert = newInertDocument();
        if (!inert)
            return js::throwOutOfMemory(m_context);
        inert->dom_document.type = LXB_DOM_DOCUMENT_DTYPE_XML;
        return wrap(&inert->dom_document.node);
    }
    case kCreateDocumentType: {
        if (count < 4)
            return js::throwTypeError(m_context, "Invalid document type");
        Vector<char> name, publicId, systemId;
        if (!text(first, name) || !text(arguments[1], publicId) || !text(arguments[2], systemId))
            return js::kException;
        auto* target = lxb_dom_interface_document(ownerDocument(unwrap(arguments[3])));
        auto* type = lxb_dom_document_type_create(target, bytesOf(name), name.size(), bytesOf(publicId), publicId.size(),
            bytesOf(systemId), systemId.size(), nullptr);
        if (!type)
            return js::throwOutOfMemory(m_context);
        auto* created = lxb_dom_interface_node(type);
        assignDocument(created, &target->node);
        return wrap(created);
    }
    case kParseXml: {
        Vector<char> source;
        if (!text(first, source))
            return js::kException;
        auto* inert = newInertDocument();
        if (!inert)
            return js::throwOutOfMemory(m_context);
        Vector<char> encoding, error;
        const auto result = dom::parseXml(*inert, bytesOf(source), source.size(), "UTF-8", encoding, error);
        if (result == dom::XmlParseResult::AllocationFailure || (result == dom::XmlParseResult::Malformed
            && !dom::appendXmlParseError(*inert, StringView(error.data(), error.size())))) {
            m_inertDocuments.remove(&inert->dom_document.node);
            lxb_html_document_destroy(inert);
            return js::throwOutOfMemory(m_context);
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
            return js::kException;
        auto* inert = newInertDocument();
        if (!inert)
            return js::throwOutOfMemory(m_context);
        const bool prepared = dom::parseWellFormedDocument(document, *inert, StringView(html.data(), html.size()));
        if (!prepared) {
            auto* parser = inertParser();
            if (!parser)
                return js::throwOutOfMemory(m_context);
            inert->dom_document.parser = parser;
            auto status = lxb_html_document_parse(inert, bytesOf(html), html.size());
            inert->dom_document.parser = nullptr;
            if (status != LXB_STATUS_OK)
                return js::throwInternalError(m_context, "Unable to parse HTML");
        }
        auto* root = &inert->dom_document.node;
        assignDocument(root, root, !prepared);
        return wrap(root);
    }
    case kOwnerDocument:
        return node && node->type != LXB_DOM_NODE_TYPE_DOCUMENT ? wrap(ownerDocument(node)) : js::kNull;
    case kDocumentMode:
        return js::newBool(m_context, reinterpret_cast<lxb_dom_document_t*>(ownerDocument(node))->compat_mode == LXB_DOM_DOCUMENT_CMODE_QUIRKS);
    case kAdoptNode: {
        auto* child = count > 1 ? unwrap(arguments[1]) : nullptr;
        if (!node || node->type != LXB_DOM_NODE_TYPE_DOCUMENT || !child || child->type == LXB_DOM_NODE_TYPE_DOCUMENT || dom::shadowHost(child))
            return js::throwDOMException(m_context, "NotSupportedError", "Cannot adopt this node");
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
            document.prepareSubtree(content);
        return wrap(content);
    }
    case kDocumentTypeId: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_DOCUMENT_TYPE)
            return js::kNull;
        auto* type = reinterpret_cast<lxb_dom_document_type_t*>(node);
        size_t length = 0;
        const auto* value = count > 1 && js::toBool(m_context, arguments[1]) > 0
            ? lxb_dom_document_type_system_id(type, &length) : lxb_dom_document_type_public_id(type, &length);
        return value ? string(viewOf(value, length)) : js::newString(m_context, "");
    }
    case kAttachShadow: {
        if (!dom::isElement(node) || count < 2)
            return js::kNull;
        int32_t flags = 0;
        if (js::toInt32(m_context, &flags, arguments[1]) < 0)
            return js::kException;
        dom::Element* host = dom::asElement(node);
        dom::ElementData* entry = document.ensureData(host);
        if (entry->shadowRoot) {
            if (!(entry->shadowFlags & dom::kShadowDeclarative) || ((entry->shadowFlags ^ flags) & dom::kShadowClosed))
                return js::kNull;
            entry->shadowFlags &= ~dom::kShadowDeclarative;
            return wrap(entry->shadowRoot);
        }
        lxb_dom_document_fragment_t* fragment = lxb_dom_document_create_document_fragment(raw);
        if (!fragment)
            return js::throwOutOfMemory(m_context);
        fragment->node.user = host;
        entry->shadowRoot = &fragment->node;
        entry->shadowFlags = static_cast<u8>(flags) & (15 | dom::kShadowManual | dom::kShadowCaptions);
        document.noteShadowRoot();
        assignDocument(&fragment->node, ownerDocument(node));
        if (isConnected(node))
            m_host->scriptMutated(node, Mutation::Document);
        return wrap(&fragment->node);
    }
    case kShadowFlags: {
        dom::Element* host = dom::shadowHost(node);
        return js::newInt32(m_context, host ? dom::data(host)->shadowFlags : 0);
    }
    case kHasShadowRoots:
        return js::newBool(m_context, document.hasShadowRoots());
    case kHasSlots:
        return js::newBool(m_context, document.hasShadowRoots() && document.hasSlots());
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
            return js::throwTypeError(m_context, "Invalid slot");
        Vector<dom::Node*, Pool::Dom> nodes;
        for (int index = 1; index < count; ++index) {
            auto* child = unwrap(arguments[index]);
            if (!child || (!dom::isElement(child) && child->type != LXB_DOM_NODE_TYPE_TEXT))
                return js::throwTypeError(m_context, "An Element or Text node is required");
            nodes.push(child);
        }
        document.assignSlotNodes(dom::asElement(node), move(nodes));
        if (isConnected(node))
            m_host->scriptMutated(node, Mutation::Document);
        return js::kUndefined;
    }
    case kAssignedNodes: {
        js::Value result = js::newArray(m_context);
        if (js::isException(result) || !dom::isElement(node))
            return result;
        u32 index = 0;
        for (dom::Node* child = dom::firstAssignedNode(dom::asElement(node)); child; child = dom::nextRenderedChild(node, child)) {
            if (js::setElement(m_context, result, index++, wrap(child)) < 0)
                return js::kException;
        }
        return result;
    }
    case kComposedRoot:
        return wrap(count > 1 && js::toBool(m_context, arguments[1]) == 0 ? dom::treeRoot(node) : dom::shadowIncludingRoot(node));
    case kNodeType:
        return node ? js::newInt32(m_context, static_cast<i32>(node->type)) : js::kNull;
    case kNodeName: {
        if (!node)
            return js::kNull;
        if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            const auto* name = m_attachedAttributeNames.find(node);
            if (name) {
                const auto* data = lxb_dom_attr_data_by_id(node->owner_document->attrs, *name ? *name : node->local_name);
                return string(viewOf(lexbor_hash_entry_str(&data->entry), data->entry.length));
            }
        }
        if (dom::shadowHost(node))
            return js::newString(m_context, "#document-fragment");
        size_t length = 0;
        const lxb_char_t* name = node->type == LXB_DOM_NODE_TYPE_ELEMENT && dom::isHtml(dom::asElement(node))
            ? (lxb_dom_interface_document(ownerDocument(node))->type == LXB_DOM_DOCUMENT_DTYPE_HTML
                ? lxb_dom_element_qualified_name_upper(dom::asElement(node), &length)
                : lxb_dom_element_qualified_name(dom::asElement(node), &length))
            : lxb_dom_node_name(node, &length);
        return name ? string(viewOf(name, length)) : js::kNull;
    }
    case kLocalName:
        return node && dom::isElement(node) ? string(dom::localName(dom::asElement(node))) : js::kNull;
    case kIsHtml:
        return js::newBool(m_context, node && dom::isElement(node) && dom::isHtml(dom::asElement(node)));
    case kParent:
        return node ? wrap(node->parent) : js::kNull;
    case kContains: {
        if (!node || count < 2)
            return js::kFalse;
        for (dom::Node* other = unwrap(arguments[1]); other; other = other->parent) {
            if (other == node)
                return js::kTrue;
        }
        return js::kFalse;
    }
    case kStyleDeclarations: {
        Vector<char> source;
        if (!text(first, source))
            return js::kException;
        return styleDeclarations(m_context, m_host->scriptDocument().atoms(), StringView(source.data(), source.size()),
            count > 1 && js::toBool(m_context, arguments[1]) > 0);
    }
    case kStyleValue: {
        Vector<char> name;
        if (count < 2 || !text(first, name))
            return count < 2 ? js::kUndefined : js::kException;
        return styleValue(m_context, StringView(name.data(), name.size()), arguments[1],
            count > 2 && js::toBool(m_context, arguments[2]) > 0);
    }
    case kStyleCustomValue: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        return styleCustomValue(m_context, StringView(value.data(), value.size()));
    }
    case kStyleProperty: {
        Vector<char> name;
        if (!text(first, name))
            return js::kException;
        return styleProperty(m_context, StringView(name.data(), name.size()));
    }
    case kStyleNames:
        return styleNames(m_context);
    case kEditStyle:
    case kReadStyle:
    case kWriteSerializedStyle:
        if (!dom::isElement(node) || count < 2)
            return operation == kReadStyle ? js::kUndefined : js::kFalse;
        return styleOperation(operation, dom::asElement(node), count, arguments);
    case kStyleShorthand: {
        Vector<char> name;
        if (count < 2 || !text(first, name))
            return count < 2 ? js::kUndefined : js::kException;
        return styleShorthand(m_context, StringView(name.data(), name.size()), count - 1, arguments + 1);
    }
    case kFirstChild:
        return node ? wrap(node->first_child) : js::kNull;
    case kLastChild:
        return node ? wrap(node->last_child) : js::kNull;
    case kNextSibling:
        return node ? wrap(node->next) : js::kNull;
    case kPreviousSibling:
        return node ? wrap(node->prev) : js::kNull;
    case kFirstElementChild:
    case kNextElement: {
        auto* sibling = !node ? nullptr : operation == kFirstElementChild ? node->first_child : node->next;
        while (sibling && !dom::isElement(sibling))
            sibling = sibling->next;
        return wrap(sibling);
    }
    case kLastElementChild:
    case kPreviousElement: {
        auto* sibling = !node ? nullptr : operation == kLastElementChild ? node->last_child : node->prev;
        while (sibling && !dom::isElement(sibling))
            sibling = sibling->prev;
        return wrap(sibling);
    }
    case kChildElementCount: {
        u32 total = 0;
        for (auto* child = node ? node->first_child : nullptr; child; child = child->next)
            total += dom::isElement(child);
        return js::newUint32(m_context, total);
    }
    case kTreeVersion: {
        if (!node)
            return js::throwTypeError(m_context, "Invalid collection root");
        return js::newUint32(m_context, lxb_dom_mutation_version(count > 1 && js::toBool(m_context, arguments[1])));
    }
    case kRenderedText: {
        Vector<u16, Pool::Layout> rendered;
        if (node && dom::isElement(node) && m_host->scriptRenderedText(dom::asElement(node), rendered))
            return js::newStringUtf16(m_context, rendered.data(), rendered.size());
        return call(kGetText, 1, &first);
    }
    case kGetText: {
        if (!node)
            return js::kNull;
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
            return js::newString(m_context, "");
        js::Value result = string(viewOf(content, length));
        lxb_dom_document_destroy_text(node->owner_document, content);
        return result;
    }
    case kSetText: {
        if (!node || count < 2)
            return js::kUndefined;
        Vector<char> value;
        if (!text(arguments[1], value))
            return js::kException;
        if (node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
            auto* attribute = lxb_dom_interface_attr(node);
            if (lxb_dom_attr_set_value(attribute, bytesOf(value), value.size()) != LXB_STATUS_OK)
                return js::throwOutOfMemory(m_context);
            if (attribute->owner)
                attributeChanged(attribute->owner, attributeName(attribute, true), node->ns == LXB_NS__UNDEF);
            return js::kUndefined;
        }
        if (node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_COMMENT
            || node->type == LXB_DOM_NODE_TYPE_CDATA_SECTION || node->type == LXB_DOM_NODE_TYPE_PROCESSING_INSTRUCTION) {
            lxb_dom_node_text_content_set(node, bytesOf(value), value.size());
        } else {
            while (dom::Node* child = node->first_child) {
                lxb_dom_node_remove(child);
                nodeRemoved(child);
            }
            if (!value.isEmpty()) {
                auto* created = lxb_dom_interface_node(lxb_dom_document_create_text_node(raw, bytesOf(value), value.size()));
                if (!created)
                    return js::throwOutOfMemory(m_context);
                assignDocument(created, ownerDocument(node));
                lxb_dom_node_insert_child(node, created);
            }
        }
        mutated(dom::isElement(node) || dom::shadowHost(node) ? node : node->parent, Mutation::Children);
        runInsertedElements();
        return js::kUndefined;
    }
    case kReadAttribute:
    case kWritePlainAttribute: {
        const bool write = operation == kWritePlainAttribute;
        const js::Value declined = write ? js::kFalse : js::kNull;
        if (!dom::isElement(node) || count < (write ? 3 : 2) || (write && !js::isString(arguments[2])))
            return declined;
        auto* element = dom::asElement(node);
        Vector<char> name;
        if (!text(arguments[1], name))
            return js::kException;
        if (lowercasesAttributeNames(element, ownerDocument(node)))
            lowercaseAscii(name);
        const StringView publicName(name.data(), name.size());
        if (write && (!isAttributeName(publicName) || attributeWriteHasSideEffects(element, publicName)))
            return declined;
        if (!write)
            return attributeText(findAttribute(element, publicName, false, {}));
        js::Value result = writePlainValue(element, publicName, arguments[2]);
        return js::isException(result) ? result : js::kTrue;
    }
    case kTraceMeasure: {
        Vector<char> name;
        double start = 0, duration = 0;
        if (count < 3 || !text(first, name) || js::toFloat64(m_context, &start, arguments[1]) < 0
            || js::toFloat64(m_context, &duration, arguments[2]) < 0)
            return js::kException;
        platform::trace::measure(m_host->scriptTraceNavigation(), StringView(name.data(), name.size()), start, duration);
        return js::kUndefined;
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
            return set || remove ? js::kUndefined : js::kNull;
        Vector<char> name, value, namespaceUri;
        bool namespaced = count > namespaceIndex;
        if (!text(arguments[1], name) || (set && !text(arguments[2], value))
            || (namespaced && !js::isNull(arguments[namespaceIndex]) && !text(arguments[namespaceIndex], namespaceUri)))
            return js::kException;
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
                return js::kNull;
            size_t length = 0;
            bool namespacedAttribute = attribute->node.ns != LXB_NS__UNDEF;
            const auto* namespaceBytes = namespacedAttribute
                ? lxb_ns_by_id(node->owner_document->ns, attribute->node.ns, &length) : nullptr;
            js::Value values[] {
                string(attributeName(attribute, true)),
                namespaceBytes ? string(viewOf(namespaceBytes, length)) : js::kNull,
                string(attributeValue(*attribute)),
            };
            for (js::Value value : values) {
                if (!js::isException(value))
                    continue;
                return js::kException;
            }
            return js::newArrayFrom(m_context, 3, values);
        }
        if (!set && !remove)
            return attributeText(attribute);
        if (remove && !attribute)
            return js::kUndefined;
        if (set) {
            if (attribute) {
                if (!namespaced && attribute->node.ns == LXB_NS__UNDEF
                    && !reloadsUnchanged(attributeName(attribute, true))
                    && attributeValue(*attribute) == StringView(value.data(), value.size()))
                    return js::kUndefined;
                if (lxb_dom_attr_set_value(attribute, bytesOf(value), value.size()) != LXB_STATUS_OK)
                    return js::throwOutOfMemory(m_context);
            } else {
                attribute = lxb_dom_attr_interface_create(node->owner_document);
                if (!attribute)
                    return js::throwOutOfMemory(m_context);
                const auto status = namespaced
                    ? lxb_dom_attr_set_name_ns(attribute, bytesOf(namespaceUri), namespaceUri.size(), bytesOf(name), name.size())
                    : lxb_dom_attr_set_name(attribute, bytesOf(name), name.size(), false);
                if (status != LXB_STATUS_OK || lxb_dom_attr_set_value(attribute, bytesOf(value), value.size()) != LXB_STATUS_OK) {
                    lxb_dom_attr_interface_destroy(attribute);
                    return js::throwOutOfMemory(m_context);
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
            if (!wrapperFor(&attribute->node)) {
                forgetOwner(&attribute->node);
                lxb_dom_attr_interface_destroy(attribute);
            }
        }
        attributeChanged(element, changed, noNamespace);
        return js::kUndefined;
    }
    case kAttributes: {
        js::Value result = js::newArray(m_context);
        if (js::isException(result) || !dom::isElement(node))
            return result;
        u32 index = 0;
        bool namesOnly = count > 1 && js::toBool(m_context, arguments[1]) > 0;
        for (auto* attribute = dom::asElement(node)->first_attr; attribute; attribute = attribute->next) {
            js::Value entry = namesOnly ? string(attributeName(attribute, false)) : wrap(&attribute->node);
            if (js::isException(entry) || js::setElement(m_context, result, index++, entry) < 0)
                return js::kException;
        }
        return result;
    }
    case kAttributeLocalName:
    case kAttributeNamespace:
    case kAttributePrefix:
    case kAttributeOwner: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_ATTRIBUTE)
            return js::throwTypeError(m_context, "An Attr is required");
        auto* attribute = lxb_dom_interface_attr(node);
        if (operation == kAttributeOwner)
            return wrap(attribute->owner ? &attribute->owner->node : nullptr);
        if (operation == kAttributeLocalName)
            return string(attributeName(attribute, true));
        if (operation == kAttributePrefix) {
            if (!node->prefix)
                return js::kNull;
            const auto* prefix = lxb_ns_prefix_data_by_id(node->owner_document->prefix, node->prefix);
            return prefix ? string(viewOf(lexbor_hash_entry_str(&prefix->entry), prefix->entry.length)) : js::kNull;
        }
        if (node->ns == LXB_NS__UNDEF)
            return js::kNull;
        size_t length = 0;
        const auto* value = lxb_ns_by_id(node->owner_document->ns, node->ns, &length);
        return value ? string(viewOf(value, length)) : js::kNull;
    }
    case kCreateAttribute: {
        if (!node || node->type != LXB_DOM_NODE_TYPE_DOCUMENT || count < 2)
            return js::throwTypeError(m_context, "A document and name are required");
        Vector<char> name, ns;
        if (!text(arguments[1], name) || (count > 2 && !js::isNull(arguments[2]) && !text(arguments[2], ns)))
            return js::kException;
        auto* attribute = lxb_dom_attr_interface_create(raw);
        if (!attribute)
            return js::throwOutOfMemory(m_context);
        const auto status = count > 2
            ? lxb_dom_attr_set_name_ns(attribute, bytesOf(ns), ns.size(), bytesOf(name), name.size())
            : lxb_dom_attr_set_name(attribute, bytesOf(name), name.size(), false);
        if (status != LXB_STATUS_OK) {
            lxb_dom_attr_interface_destroy(attribute);
            return js::throwOutOfMemory(m_context);
        }
        assignDocument(&attribute->node, node);
        return wrap(&attribute->node);
    }
    case kAttachAttribute: {
        auto* attributeNode = count > 1 ? unwrap(arguments[1]) : nullptr;
        if (!dom::isElement(node) || !attributeNode || attributeNode->type != LXB_DOM_NODE_TYPE_ATTRIBUTE)
            return js::throwTypeError(m_context, "An Element and Attr are required");
        auto* element = dom::asElement(node);
        auto* attribute = lxb_dom_interface_attr(attributeNode);
        if (attribute->owner == element)
            return wrap(attributeNode);
        if (attribute->owner)
            return js::throwDOMException(m_context, "InUseAttributeError", "The attribute is already attached");
        const bool noNamespace = attributeNode->ns == LXB_NS__UNDEF;
        const StringView local = attributeName(attribute, true);
        size_t nsLength = 0;
        const auto* ns = noNamespace ? nullptr : lxb_ns_by_id(attributeNode->owner_document->ns, attributeNode->ns, &nsLength);
        auto* replaced = findAttribute(element, local, true, viewOf(ns, nsLength));
        auto* next = replaced ? replaced->next : nullptr;
        auto* owner = ownerDocument(node);
        js::Value result = wrap(replaced ? &replaced->node : nullptr);
        if (js::isException(result))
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
            return js::kNull;
        size_t length = 0;
        const lxb_char_t* value = nullptr;
        if (operation == kElementPrefix)
            value = lxb_dom_element_prefix(dom::asElement(node), &length);
        else if (node->ns != LXB_NS__UNDEF)
            value = lxb_ns_by_id(raw->ns, node->ns, &length);
        return value && length ? string(viewOf(value, length)) : js::kNull;
    }
    case kCreateElementNS: {
        if (count < 3)
            return js::throwTypeError(m_context, "Invalid namespaced element");
        Vector<char> name;
        Vector<char> nameSpace;
        Vector<char> prefix;
        if (!text(first, name) || (!js::isNull(arguments[1]) && !text(arguments[1], nameSpace)) || (!js::isNull(arguments[2]) && !text(arguments[2], prefix)))
            return js::kException;
        return createNamespacedElement(StringView(name.data(), name.size()), StringView(nameSpace.data(), nameSpace.size()),
            StringView(prefix.data(), prefix.size()), ownerDocument(count > 3 ? unwrap(arguments[3]) : nullptr));
    }
    case kCreateElement: {
        Vector<char> name;
        if (!text(first, name) || name.isEmpty())
            return js::throwTypeError(m_context, "invalid element name");
        auto* owner = ownerDocument(count > 1 ? unwrap(arguments[1]) : nullptr);
        auto* target = lxb_dom_interface_document(owner);
        if (target->type == LXB_DOM_DOCUMENT_DTYPE_HTML) {
            for (char& c : name)
                c = asciiToLower(c);
        }
        lxb_dom_element_t* element = lxb_dom_document_create_element(target, bytesOf(name), name.size(), nullptr);
        if (!element)
            return js::throwTypeError(m_context, "invalid element name");
        document.refreshElement(element);
        assignDocument(dom::asNode(element), ownerDocument(count > 1 ? unwrap(arguments[1]) : nullptr));
        js::Value created = createWrapper(lxb_dom_interface_node(element), count > 2 && js::isObject(arguments[2]) ? arguments[2] : js::kUndefined);
        if (count > 3) {
            u32 reactions = 0;
            if (js::toUint32(m_context, &reactions, arguments[3]) < 0)
                return js::kException;
            Wrapper* wrapper = wrapperFor(dom::asNode(element));
            auto* data = document.ensureData(element);
            if (!wrapper || !data)
                return js::throwOutOfMemory(m_context);
            wrapper->elementReactions = reactionIndex(reactions);
            data->customFlags |= dom::kCustomDefined;
        }
        return created;
    }
    case kElementTag: {
        Vector<char> name;
        if (!text(first, name))
            return js::kException;
        const auto* tag = lxb_tag_data_by_name(lxb_dom_interface_document(document.root())->tags, bytesOf(name), name.size());
        return js::newUint32(m_context, tag && tag->tag_id < LXB_TAG__LAST_ENTRY ? static_cast<u32>(tag->tag_id) : 0);
    }
    case kCreateTagged: {
        u32 tag = 0;
        if (js::toUint32(m_context, &tag, first) < 0)
            return js::kException;
        auto* owner = document.root();
        auto* element = tag > LXB_TAG__UNDEF && tag < LXB_TAG__LAST_ENTRY
            ? lxb_dom_interface_element(lxb_dom_document_create_interface(lxb_dom_interface_document(owner), tag, LXB_NS_HTML)) : nullptr;
        if (!element)
            return js::throwOutOfMemory(m_context);
        element->node.local_name = tag;
        element->node.ns = LXB_NS_HTML;
        element->custom_state = LXB_DOM_ELEMENT_CUSTOM_STATE_UNCUSTOMIZED;
        document.refreshElement(element);
        assignDocument(dom::asNode(element), owner);
        return wrap(dom::asNode(element));
    }
    case kCreateText:
    case kCreateComment: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        dom::Node* created = operation == kCreateText ? lxb_dom_interface_node(lxb_dom_document_create_text_node(raw, bytesOf(value), value.size())) : lxb_dom_interface_node(lxb_dom_document_create_comment(raw, bytesOf(value), value.size()));
        assignDocument(created, ownerDocument(count > 1 ? unwrap(arguments[1]) : nullptr));
        return wrap(created);
    }
    case kCreateCDATA:
    case kCreateProcessingInstruction: {
        const bool cdata = operation == kCreateCDATA;
        if (count < (cdata ? 1 : 2))
            return js::throwTypeError(m_context, "Invalid XML character data");
        auto* owner = ownerDocument(count > (cdata ? 1 : 2) ? unwrap(arguments[cdata ? 1 : 2]) : nullptr);
        auto* target = lxb_dom_interface_document(owner);
        if (cdata && target->type == LXB_DOM_DOCUMENT_DTYPE_HTML)
            return js::throwDOMException(m_context, "NotSupportedError", "CDATA is available in XML documents");
        Vector<char> label, value;
        if ((!cdata && !text(first, label)) || !text(cdata ? first : arguments[1], value))
            return js::kException;
        const auto data = StringView(value.data(), value.size());
        const auto name = StringView(label.data(), label.size());
        if ((cdata && data.find("]]>") != StringView::kNotFound) || (!cdata && (data.find("?>") != StringView::kNotFound || !dom::validXmlName(name))))
            return js::throwDOMException(m_context, "InvalidCharacterError", "Invalid XML character data");
        const auto* content = value.isEmpty() ? reinterpret_cast<const lxb_char_t*>("") : bytesOf(value);
        auto* created = cdata
            ? lxb_dom_interface_node(lxb_dom_document_create_cdata_section(target, content, value.size()))
            : lxb_dom_interface_node(lxb_dom_document_create_processing_instruction(target, bytesOf(label), label.size(), content, value.size()));
        if (!created)
            return js::throwOutOfMemory(m_context);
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
        if (!node)
            return js::throwTypeError(m_context, "invalid insertion");
        if (!child)
            return js::newBool(m_context, false);
        return insertChild(node, child, count > 2 ? unwrap(arguments[2]) : nullptr, count > 3 && js::toBool(m_context, arguments[3]) > 0);
    }
    case kInsertPlainly: {
        dom::Node* child = count > 1 ? unwrap(arguments[1]) : nullptr;
        if (!isTreeNode(node) || !isTreeNode(child))
            return js::kFalse;
        dom::Node* reference = count > 2 ? unwrap(arguments[2]) : nullptr;
        bool handled = true;
        const js::Value inserted = mutatesPlainly(node, child, false) ? insertChild(node, child, reference, false)
            : insertReacting(node, child, reference, handled);
        return js::isException(inserted) ? js::kException : js::newBool(m_context, handled);
    }
    case kRemove:
        if (node && node->parent)
            removeChild(node);
        return js::kUndefined;
    case kRemovePlainly:
        if (!isTreeNode(node) || !node->parent)
            return js::kFalse;
        if (!mutatesPlainly(node->parent, node, false)) {
            bool handled = true;
            const js::Value removed = removeReacting(node, handled);
            return js::isException(removed) ? js::kException : js::newBool(m_context, handled);
        }
        removeChild(node);
        return js::kTrue;
    case kReplaceChildrenPlainly: {
        const bool inserts = count > 1 && js::isObject(arguments[1]);
        dom::Node* child = inserts ? unwrap(arguments[1]) : nullptr;
        if (!isTreeNode(node) || !mutatesPlainly(node, node, true) || (inserts && (!isTreeNode(child) || !mutatesPlainly(node, child, false))))
            return js::kFalse;
        js::Value clearing[] { first, js::newString(m_context, "") };
        if (js::isException(clearing[1]) || js::isException(call(kSetText, 2, clearing)))
            return js::kException;
        return child && js::isException(insertChild(node, child, nullptr, false)) ? js::kException : js::kTrue;
    }
    case kNodesEqual:
        return js::newBool(m_context, nodesEqual(node, count > 1 ? unwrap(arguments[1]) : nullptr));
    case kClone: {
        if (!node)
            return js::kNull;
        auto* destination = count > 2 ? unwrap(arguments[2]) : ownerDocument(node);
        if (!destination || destination->type != LXB_DOM_NODE_TYPE_DOCUMENT)
            return js::throwTypeError(m_context, "Invalid destination document");
        bool deep = count > 1 && js::toBool(m_context, arguments[1]) > 0;
        auto* copy = cloneTree(node, destination, deep);
        return copy ? wrap(copy) : js::throwOutOfMemory(m_context);
    }
    case kInnerHtml:
    case kOuterHtml: {
        if (!node)
            return js::kNull;
        if (operation == kInnerHtml) {
            if (auto* content = templateContent(node))
                node = content;
        }
        lexbor_str_t output {};
        lxb_status_t status = operation == kInnerHtml ? lxb_html_serialize_deep_str(node, &output) : lxb_html_serialize_tree_str(node, &output);
        js::Value result = status == LXB_STATUS_OK && output.data ? string(viewOf(output.data, output.length)) : js::newString(m_context, "");
        if (output.data)
            lexbor_str_destroy(&output, node->owner_document->text, false);
        return result;
    }
    case kParseXmlFragment: {
        if (!node || count < 2)
            return js::kNull;
        Vector<char> wrapped;
        if (!text(arguments[1], wrapped))
            return js::kException;
        auto* owner = ownerDocument(node);
        auto* target = lxb_dom_interface_document(owner);
        auto* fragment = lxb_dom_document_create_document_fragment(target);
        if (!fragment)
            return js::throwOutOfMemory(m_context);
        const auto result = dom::parseXmlFragment(*target, fragment->node, StringView(wrapped.data(), wrapped.size()));
        if (result != dom::XmlParseResult::Success) {
            lxb_dom_node_destroy_deep(&fragment->node);
            if (result == dom::XmlParseResult::AllocationFailure)
                return js::throwOutOfMemory(m_context);
            return js::throwDOMException(m_context, "SyntaxError", "The XML fragment is malformed");
        }
        assignDocument(&fragment->node, owner, true);
        return wrap(&fragment->node);
    }
    case kSetInnerHtml:
    case kParseFragment: {
        dom::Element* host = dom::shadowHost(node);
        if ((!dom::isElement(node) && !host) || count < 2)
            return js::kUndefined;
        Vector<char> html = move(m_markup);
        html.clear();
        if (!text(arguments[1], html))
            return js::kException;
        dom::Node* parsed = nullptr;
        bool prepared = false;
        auto* owner = ownerDocument(node);
        bool inert = owner != document.root();
        auto* context = host ? host : dom::asElement(node);
        if (!html.isEmpty() || (dom::isHtml(context) && dom::tagId(context) == LXB_TAG_HTML)) {
            parsed = dom::parseWellFormedFragment(document, context->node, StringView(html.data(), html.size()));
            prepared = parsed;
            if (!parsed) {
                auto* parser = inertParser();
                if (!parser)
                    return js::throwOutOfMemory(m_context);
                bool scripting = raw->scripting;
                raw->scripting = !inert && scripting;
                auto status = lxb_html_parse_fragment_chunk_begin(parser, document.raw(), context->node.local_name, context->node.ns);
                raw->scripting = scripting;
                if (status == LXB_STATUS_OK && lxb_html_parse_fragment_chunk_process(parser, bytesOf(html), html.size()) == LXB_STATUS_OK)
                    parsed = lxb_html_parse_fragment_chunk_end(parser);
            }
            if (!parsed)
                return js::throwInternalError(m_context, "Unable to parse fragment markup");
        }
        if (html.capacity() <= kRetainedMarkup)
            m_markup = move(html);
        const bool needsOwner = inert || !prepared;
        if (operation == kParseFragment) {
            auto* fragment = lxb_dom_document_create_document_fragment(raw);
            if (!fragment) {
                if (parsed)
                    lxb_dom_node_destroy_deep(parsed);
                return js::throwOutOfMemory(m_context);
            }
            assignDocument(&fragment->node, owner);
            while (parsed && parsed->first_child) {
                auto* child = parsed->first_child;
                lxb_dom_node_remove(child);
                if (needsOwner)
                    assignDocument(child, owner, !prepared);
                lxb_dom_node_insert_child(&fragment->node, child);
            }
            if (parsed)
                lxb_dom_node_destroy(parsed);
            const bool runsScripts = count > 2 && js::toBool(m_context, arguments[2]) > 0;
            for (dom::Node* child = &fragment->node; runsScripts && child; child = dom::nextInTree(&fragment->node, child)) {
                if (dom::isElement(child) && child->local_name == LXB_TAG_SCRIPT)
                    document.ensureData(dom::asElement(child))->inertScript = false;
            }
            return wrap(&fragment->node);
        }
        if (auto* content = templateContent(node))
            node = content;
        const bool connected = isConnected(node);
        while (dom::Node* child = node->last_child) {
            if (connected) {
                m_host->scriptWillDetach(child);
                m_host->scriptWillRemove(child);
            }
            lxb_dom_node_remove(child);
            nodeRemoved(child);
        }
        if (parsed) {
            while (parsed->first_child) {
                dom::Node* child = parsed->first_child;
                lxb_dom_node_remove(child);
                if (needsOwner)
                    assignDocument(child, owner, !prepared);
                lxb_dom_node_insert_child(node, child);
                mutated(child, Mutation::Insertion);
            }
            lxb_dom_node_destroy(parsed);
        }
        if (isConnected(node))
            m_host->scriptMutated(node, Mutation::Children);
        runInsertedElements();
        return js::kUndefined;
    }
    case kQuery:
    case kQueryAll:
    case kMatches: {
        if (!node || count < 2)
            return operation == kQueryAll ? js::newArray(m_context) : js::kNull;
        return query(node, arguments[1], operation == kQuery ? QueryMode::First : operation == kQueryAll ? QueryMode::All : QueryMode::Matches);
    }
    case kQueryCollection:
    case kClosest:
        if (!node || count < (operation == kClosest ? 2 : 3))
            return js::throwTypeError(m_context, "Invalid query");
        return query(node, arguments[1], operation == kClosest ? QueryMode::Closest : QueryMode::Collection, count > 2 ? arguments[2] : js::kUndefined);
    case kNeedsReactions: {
        dom::Node* target = count > 1 ? unwrap(arguments[1]) : nullptr;
        if (!node || !target || count < 5)
            return js::kTrue;
        return js::newBool(m_context, needsReactions(node, target, js::toBool(m_context, arguments[2]) > 0,
            js::toBool(m_context, arguments[3]) > 0, js::toBool(m_context, arguments[4]) > 0));
    }
    case kCustomElements: {
        if (!node || count < 3)
            return js::kNull;
        Vector<dom::Node*, Pool::Script> found;
        collectCustomElements(node, js::toBool(m_context, arguments[1]) > 0, js::toBool(m_context, arguments[2]) > 0, &found);
        return found.isEmpty() ? js::kNull : wrapAll(found);
    }
    case kSlotRoots: {
        Vector<dom::Node*, Pool::Script> roots;
        dom::Node* added = count > 1 ? unwrap(arguments[1]) : nullptr;
        dom::Node* containing = node ? dom::treeRoot(node) : nullptr;
        if (containing && dom::shadowHost(containing) && (containsSlot(containing) || (added && containsSlot(added))))
            roots.push(containing);
        dom::Node* own = dom::isElement(node) ? dom::shadowRoot(dom::asElement(node)) : nullptr;
        if (own && containsSlot(own))
            roots.push(own);
        return wrapAll(roots);
    }
    case kNoteListeners: {
        u32 types = 0;
        if (count < 2 || js::toUint32(m_context, &types, arguments[1]) < 0)
            return js::kException;
        auto* wrapper = static_cast<Wrapper*>(js::opaque(first, m_runtime.classId(ScriptClass::Node)));
        (wrapper ? wrapper->listenerTypes : m_windowListenerTypes) |= types;
        u32 typeNumber = 0;
        if (count > 2 && js::toUint32(m_context, &typeNumber, arguments[2]) < 0)
            return js::kException;
        Vector<char> unnumberedHandler;
        if (count > 3) {
            Vector<char> type;
            if (!text(arguments[3], type))
                return js::kException;
            const u32 notification = notificationIndex(StringView(type.data(), type.size()));
            if (notification < kNotificationCount)
                m_notificationListeners[notification] |= types | types >> kCaptureTypeShift;
            auto& name = eventHandlerName(typeNumber, unnumberedHandler);
            if (name.isEmpty()) {
                name.append("on", 2);
                name.append(type.data(), type.size());
            }
        }
        if (!dom::isElement(node) || !dom::asElement(node)->first_attr)
            return js::kFalse;
        const auto& handler = eventHandlerName(typeNumber, unnumberedHandler);
        return js::newBool(m_context, dom::hasAttribute(dom::asElement(node), StringView(handler.data(), handler.size())));
    }
    case kEventPath:
        return node && count > 2 ? eventPath(node, js::toBool(m_context, arguments[1]) > 0, js::toBool(m_context, arguments[2]) > 0) : js::kNull;
    case kEventTargets:
        return node && count > 1 ? eventTargets(node, arguments[1]) : js::kNull;
    case kNextListener:
        return nextListener(count, arguments);
    case kClickTraits:
        return !dom::isElement(node) || !dom::isHtml(dom::asElement(node)) ? js::newInt32(m_context, -1)
            : js::newUint32(m_context, clickTraits(node, count > 1 && js::toBool(m_context, arguments[1]) > 0));
    case kSetPopover:
        if (dom::isElement(node) && count > 1 && dom::isHtml(dom::asElement(node))) {
            document.setPopover(dom::asElement(node), js::toBool(m_context, arguments[1]) > 0);
            m_host->scriptMutated(node, Mutation::Document);
        }
        return js::kUndefined;
    case kClickSubject: {
        dom::Node* subject = nullptr;
        return findClickSubject(node, count < 2 || js::toBool(m_context, arguments[1]) > 0, subject) ? wrap(subject) : js::kUndefined;
    }
    case kCheckInsertion:
        return checkInsertion(node, count > 1 ? unwrap(arguments[1]) : nullptr, count > 2 ? unwrap(arguments[2]) : nullptr,
            count > 3 && js::toBool(m_context, arguments[3]) > 0);
    case kInsertionKind: {
        dom::Node* const inserted = count > 1 ? unwrap(arguments[1]) : nullptr;
        if (!node || !inserted)
            return js::throwTypeError(m_context, "An insertion requires two nodes.");
        const int kind = (inserted->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT ? kInsertsFragment : 0) | (inserted->parent ? kInsertsAttached : 0)
            | (ownerDocument(inserted) != ownerDocument(node) ? kInsertsForeign : 0) | (document.hasShadowRoots() ? kInsertsShadowed : 0);
        return js::newInt32(m_context, kind);
    }
    case kRunInsertedElements:
        runInsertedElements();
        return js::kUndefined;
    case kNextShown: {
        i32 shown = 0;
        if (count < 3 || js::toInt32(m_context, &shown, arguments[2]) < 0)
            return js::kException;
        for (dom::Node* current = nextWithin(node, unwrap(arguments[1])); current; current = nextWithin(node, current)) {
            if (static_cast<u32>(shown) & (1u << (static_cast<u32>(current->type) - 1)))
                return wrap(current);
        }
        return js::kNull;
    }
    case kClosestControl: {
        Vector<char> tag;
        if (!node || count < 2)
            return js::kNull;
        if (!text(arguments[1], tag))
            return js::kException;
        for (dom::Node* current = node->parent; current; current = current->parent) {
            if (dom::isElement(current) && dom::isHtml(dom::asElement(current)) && dom::localName(dom::asElement(current)) == StringView(tag.data(), tag.size()))
                return wrap(current);
        }
        return js::kNull;
    }
    case kInputTypes: {
        js::Value names = js::newArray(m_context);
        for (u32 index = 0; index < sizeof(kInputTypeNames) / sizeof(kInputTypeNames[0]); ++index)
            js::setElement(m_context, names, index, string(kInputTypeNames[index]));
        return names;
    }
    case kInputType:
        return js::newUint32(m_context, dom::isElement(node) ? inputTypeIndex(dom::attribute(dom::asElement(node), "type")) : 0);
    case kCopyEvent:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::CopyEvent, count, arguments);
    case kDefineTrusted:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::DefineTrusted, count, arguments);
    case kMutationFlag: {
        u32 flag = 0;
        if (count < 2 || js::toUint32(m_context, &flag, first) < 0)
            return js::kException;
        m_mutationFlags = js::toBool(m_context, arguments[1]) > 0 ? m_mutationFlags | flag : m_mutationFlags & ~flag;
        if (flag == kChildListsObserved)
            m_host->scriptDocument().recordParserMoves(m_mutationFlags & kChildListsObserved);
        return js::kUndefined;
    }
    case kNodesFragment: {
        i64 length = 0;
        if (!node || count < 2 || js::length(m_context, arguments[1], &length) < 0)
            return js::kNull;
        if (m_mutationFlags & kStylesPending)
            return js::kNull;
        Vector<js::Value, Pool::Script> values;
        bool nodes = true;
        for (i64 index = 0; index < length && nodes; ++index) {
            values.push(js::element(m_context, arguments[1], static_cast<u32>(index)));
            dom::Node* added = unwrap(values.last());
            nodes = isTreeNode(added) && (!added->parent || mutatesPlainly(added->parent, added, false));
        }
        js::Value fragment = js::kNull;
        if (nodes) {
            auto* created = lxb_dom_interface_node(lxb_dom_document_create_document_fragment(raw));
            if (created)
                assignDocument(created, node);
            fragment = created ? wrap(created) : js::throwOutOfMemory(m_context);
        }
        dom::Node* container = nodes && !js::isException(fragment) ? unwrap(fragment) : nullptr;
        for (usize index = 0; container && index < values.size(); ++index) {
            if (js::isException(insertChild(container, unwrap(values[index]), nullptr, false)))
                return js::kException;
        }
        return fragment;
    }
    case kHasToken: {
        Vector<char> name, token;
        if (!dom::isElement(node) || count < 3 || !text(arguments[1], name) || !text(arguments[2], token))
            return count < 3 ? js::kFalse : js::kException;
        const auto* attribute = findAttribute(dom::asElement(node), StringView(name.data(), name.size()), true, {});
        return js::newBool(m_context, attribute && holdsToken(attributeValue(*attribute), StringView(token.data(), token.size())));
    }
    case kEditToken:
        return dom::isElement(node) && count > 3 ? editToken(dom::asElement(node), count, arguments) : js::kNull;
    case kEditTokens:
        return dom::isElement(node) && count > 2 ? editTokens(dom::asElement(node), count, arguments) : js::kUndefined;
    case kMember:
        return count > 1 ? createMember(first, arguments[1]) : js::kUndefined;
    case kNoteCustomElement:
        if (auto* wrapper = wrapperFor(node))
            wrapper->customElement = true;
        if (auto* data = dom::isElement(node) ? document.ensureData(dom::asElement(node)) : nullptr)
            data->customFlags |= dom::kCustomPending;
        return js::kUndefined;
    case kDefineReactions:
        return defineReactions(count, arguments);
    case kUntouchedElement: {
        Vector<char> name;
        if (!dom::isElement(node) || count < 3 || !text(arguments[2], name))
            return js::kFalse;
        auto* element = dom::asElement(node);
        return js::newBool(m_context, !element->first_attr && !node->first_child && !node->parent && dom::isHtml(element)
            && ownerDocument(node) == unwrap(arguments[1]) && dom::localName(element) == StringView(name.data(), name.size()));
    }
    case kConnectionChanged: {
        Wrapper* wrapper = wrapperFor(node);
        const bool connects = count > 1 && js::toBool(m_context, arguments[1]) > 0;
        if (!wrapper || wrapper->connectionReported == connects || (connects && !inDocument(node)))
            return js::kFalse;
        wrapper->connectionReported = connects;
        return js::kTrue;
    }
    case kSetCustomElement: {
        u32 reactions = 0;
        if (count > 2 && js::toUint32(m_context, &reactions, arguments[2]) < 0)
            return js::kException;
        if (Wrapper* wrapper = wrapperFor(node))
            wrapper->elementReactions = reactionIndex(reactions);
        auto* data = dom::isElement(node) ? document.ensureData(dom::asElement(node)) : nullptr;
        if (!data)
            return js::kUndefined;
        const bool associated = count > 1 && js::toBool(m_context, arguments[1]) > 0;
        data->customFlags |= dom::kCustomDefined | (associated ? dom::kCustomFormAssociated : 0);
        if (associated)
            m_listedForm = nullptr;
        if (isConnected(node)) {
            if (associated)
                m_host->scriptMutated(node, Mutation::FormControl);
            m_host->scriptMutated(node, Mutation::CustomState);
        }
        return js::kUndefined;
    }
    case kSetCustomStates: {
        i64 length = 0;
        if (!dom::isElement(node) || count < 2)
            return js::kUndefined;
        if (js::length(m_context, arguments[1], &length) < 0)
            return js::kException;
        Vector<Atom, Pool::Dom> states;
        for (i64 index = 0; index < length; ++index) {
            js::Value item = js::element(m_context, arguments[1], static_cast<u32>(index));
            Vector<char> name;
            if (js::isException(item) || !text(item, name))
                return js::kException;
            states.push(document.atoms().intern(StringView(name.data(), name.size())));
        }
        document.setCustomStates(dom::asElement(node), move(states));
        if (isConnected(node))
            m_host->scriptMutated(node, Mutation::CustomState);
        return js::kUndefined;
    }
    case kById: {
        Vector<char> id;
        if (!text(first, id))
            return js::kException;
        if (id.isEmpty())
            return js::kNull;
        dom::Node* root = count > 1 ? unwrap(arguments[1]) : document.root();
        auto* element = m_identifiedElements.find(root, StringView(id.data(), id.size()));
        return element ? wrap(dom::asNode(element)) : js::kNull;
    }
    case kResizeGeometry: {
        double values[9] {};
        if (node && dom::isElement(node))
            m_host->scriptResizeGeometry(dom::asElement(node), values);
        js::Value result = js::newArray(m_context);
        for (u32 index = 0; index < 9; ++index)
            js::setElement(m_context, result, index, js::newFloat64(m_context, values[index]));
        return result;
    }
    case kSvgTransform: {
        PlaneTransform transform;
        if (!node || !dom::isElement(node) || !m_host->scriptSvgTransform(dom::asElement(node), transform))
            return js::kNull;
        js::Value values[] { js::newFloat64(m_context, transform.a), js::newFloat64(m_context, transform.b),
            js::newFloat64(m_context, transform.c), js::newFloat64(m_context, transform.d),
            js::newFloat64(m_context, transform.e), js::newFloat64(m_context, transform.f) };
        return js::newArrayFrom(m_context, 6, values);
    }
    case kSvgBounds: {
        PlaneRect bounds {};
        if (!node || !dom::isElement(node) || !m_host->scriptSvgBounds(dom::asElement(node), bounds))
            return js::kNull;
        js::Value values[] { js::newFloat64(m_context, bounds.x), js::newFloat64(m_context, bounds.y),
            js::newFloat64(m_context, bounds.width), js::newFloat64(m_context, bounds.height) };
        return js::newArrayFrom(m_context, 4, values);
    }
    case kCaretPosition:
    case kCaretAtPoint: {
        double x, y;
        if (count < 2)
            return js::kNull;
        if (js::toFloat64(m_context, &x, first) < 0 || js::toFloat64(m_context, &y, arguments[1]) < 0)
            return js::kException;
        u32 offset = 0;
        auto* container = operation == kCaretPosition ? m_host->scriptCaretPosition(x, y, offset) : m_host->scriptCaretAt(x, y, offset);
        if (!container)
            return js::kNull;
        js::Value pair[] { wrap(container), js::newUint32(m_context, offset) };
        return js::newArrayFrom(m_context, 2, pair);
    }
    case kPlaceFieldCaret: {
        double x, y;
        if (!dom::isElement(node) || count < 3 || ownerDocument(node) != document.root())
            return js::kUndefined;
        if (js::toFloat64(m_context, &x, arguments[1]) < 0 || js::toFloat64(m_context, &y, arguments[2]) < 0)
            return js::kException;
        m_host->scriptPlaceFieldCaret(dom::asElement(node), static_cast<float>(x), static_cast<float>(y));
        return js::kUndefined;
    }
    case kSetPageSelection: {
        auto* end = count >= 4 ? unwrap(arguments[2]) : nullptr;
        u32 firstOffset = 0, lastOffset = 0;
        if (end && (js::toUint32(m_context, &firstOffset, arguments[1]) < 0
            || js::toUint32(m_context, &lastOffset, arguments[3]) < 0))
            return js::kException;
        m_host->scriptSelection(end ? node : nullptr, firstOffset, end, lastOffset);
        return js::kUndefined;
    }
    case kClientRects:
    case kTextClientRects: {
        js::Value result = js::newArray(m_context);
        if (js::isException(result) || !node)
            return result;
        Vector<float, Pool::Script> rects;
        if (operation == kClientRects && dom::isElement(node))
            m_host->scriptElementRects(dom::asElement(node), rects);
        if (operation == kTextClientRects && node->type == LXB_DOM_NODE_TYPE_TEXT && count > 2) {
            u32 start, end;
            if (js::toUint32(m_context, &start, arguments[1]) < 0 || js::toUint32(m_context, &end, arguments[2]) < 0)
                return js::kException;
            m_host->scriptTextRects(node, start, end, rects);
        }
        for (usize index = 0; index < rects.size(); ++index) {
            if (js::setElement(m_context, result, index, js::newFloat64(m_context, rects[index])) < 0)
                return js::kException;
        }
        return result;
    }
    case kBoundingRect: {
        if (!node || !dom::isElement(node))
            return js::throwTypeError(m_context, "Illegal invocation");
        Vector<float, Pool::Script> rects;
        m_host->scriptElementRects(dom::asElement(node), rects);
        double bounds[4] = { 0, 0, 0, 0 };
        if (!rects.isEmpty()) {
            float scrollX = 0, scrollY = 0;
            m_host->scriptScrollPosition(scrollX, scrollY);
            boundingRect(rects, scrollX, scrollY, bounds);
        }
        js::Value values[] { js::newFloat64(m_context, bounds[0]), js::newFloat64(m_context, bounds[1]),
            js::newFloat64(m_context, bounds[2]), js::newFloat64(m_context, bounds[3]) };
        return js::newArrayFrom(m_context, 4, values);
    }
    case kRect: {
        float rect[4] = { 0, 0, 0, 0 };
        if (node && dom::isElement(node))
            m_host->scriptElementRect(dom::asElement(node), rect);
        js::Value result = js::newArray(m_context);
        for (u32 index = 0; index < 4; ++index)
            js::setElement(m_context, result, index, js::newFloat64(m_context, rect[index]));
        return result;
    }
    case kCookie: {
        if (m_host->scriptOpaqueOrigin())
            return js::throwDOMException(m_context, "SecurityError", "The document has an opaque origin");
        net::NetworkContext& network = m_host->scriptNetwork();
        if (!network.cookies)
            return js::newString(m_context, "");
        Vector<char, Pool::Network> header;
        network.cookies->buildCookieHeader(m_host->scriptOriginUrl(), scriptCookieContext(*m_host), platform::wallClockSeconds(), header);
        return js::newStringLen(m_context, header.data(), header.size());
    }
    case kSetCookie: {
        if (m_host->scriptOpaqueOrigin())
            return js::throwDOMException(m_context, "SecurityError", "The document has an opaque origin");
        net::NetworkContext& network = m_host->scriptNetwork();
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        if (network.cookies)
            network.cookies->setFromHeader(m_host->scriptOriginUrl(), StringView(value.data(), value.size()), scriptCookieContext(*m_host), platform::wallClockSeconds());
        return js::kUndefined;
    }
    case kCanvasDecode: {
        size_t length = 0;
        const u8* bytes = js::arrayBufferBytes(m_context, &length, first);
        if (!bytes)
            return js::kException;
        image::ImageInfo info {};
        if (!length || length > image::kMaximumEncodedSize || !image::readImageInfo(bytes, length, info))
            return js::kNull;
        if (count > 1 && js::toBool(m_context, arguments[1]) > 0)
            info = image::unturned(info);
        const u32 level = image::levelWithin(info, kCanvasSourcePixels);
        if (static_cast<u64>(image::scaledDimension(info.width, level)) * image::scaledDimension(info.height, level) > kCanvasSourcePixels)
            return js::kNull;
        image::Bitmap bitmap {};
        if (info.format == image::ImageFormat::Svg) {
            const auto picture = image::Image::create();
            picture->finish(picture->append(bytes, length));
            if (!copySvgPixels(*m_host, *picture, image::scaledDimension(info.width, level), image::scaledDimension(info.height, level), bitmap))
                return js::kNull;
        } else if (!image::decodeImage(bytes, length, info, level, bitmap)) {
            return js::kNull;
        }
        paint::unpackCanvasPixels(bitmap.pixels, static_cast<usize>(bitmap.width) * bitmap.height);
        js::Value output = js::newArrayBufferCopy(m_context, reinterpret_cast<const u8*>(bitmap.pixels), static_cast<usize>(bitmap.width) * bitmap.height * 4);
        u32 width = bitmap.width, height = bitmap.height;
        image::releaseBitmap(bitmap);
        if (js::isException(output))
            return output;
        js::Value result = js::newArray(m_context);
        if (js::isException(result))
            return result;
        js::setElement(m_context, result, 0, js::newUint32(m_context, 0));
        js::setElement(m_context, result, 1, js::newUint32(m_context, info.width));
        js::setElement(m_context, result, 2, js::newUint32(m_context, info.height));
        js::setElement(m_context, result, 3, js::kTrue);
        js::setElement(m_context, result, 4, output);
        js::setElement(m_context, result, 5, js::newUint32(m_context, width));
        js::setElement(m_context, result, 6, js::newUint32(m_context, height));
        return result;
    }
    case kCanvasSource: {
        if (!dom::isElement(node) || !dom::isHtml(dom::asElement(node)) || (dom::tagId(dom::asElement(node)) != LXB_TAG_IMG && dom::tagId(dom::asElement(node)) != LXB_TAG_VIDEO))
            return js::kNull;
        image::Image* image = m_host->scriptCanvasSource(dom::asElement(node));
        if (!image || !image->isDecodable())
            return js::kNull;
        u32 existing = 0;
        if (count > 1 && js::toUint32(m_context, &existing, arguments[1]) < 0)
            return js::kException;
        if (existing && image->id() == existing)
            return js::kTrue;
        const auto info = count > 2 && js::toBool(m_context, arguments[2]) > 0 ? image::unturned(image->info()) : image->info();
        const u32 level = image::levelWithin(info, kCanvasSourcePixels);
        u32 columns = image::scaledDimension(info.width, level), rows = image::scaledDimension(info.height, level);
        if (static_cast<u64>(columns) * rows > kCanvasSourcePixels)
            return js::kNull;
        js::Value output = js::kNull;
        if (image->originClean()) {
            image::Bitmap bitmap {};
            const bool decoded = info.format == image::ImageFormat::Svg ? copySvgPixels(*m_host, *image, columns, rows, bitmap)
                : image->copyPixels(info, level, bitmap);
            if (!decoded)
                return js::kNull;
            columns = bitmap.width;
            rows = bitmap.height;
            const usize pixels = static_cast<usize>(columns) * rows;
            paint::unpackCanvasPixels(bitmap.pixels, pixels);
            output = js::newArrayBufferCopy(m_context, reinterpret_cast<const u8*>(bitmap.pixels), pixels * 4);
            image::releaseBitmap(bitmap);
            if (js::isException(output))
                return output;
        }
        js::Value result = js::newArray(m_context);
        if (js::isException(result))
            return result;
        js::setElement(m_context, result, 0, js::newUint32(m_context, image->id()));
        js::setElement(m_context, result, 1, js::newUint32(m_context, info.width));
        js::setElement(m_context, result, 2, js::newUint32(m_context, info.height));
        js::setElement(m_context, result, 3, js::newBool(m_context, image->originClean()));
        js::setElement(m_context, result, 4, output);
        js::setElement(m_context, result, 5, js::newUint32(m_context, columns));
        js::setElement(m_context, result, 6, js::newUint32(m_context, rows));
        return result;
    }
    case kCanvasPaint:
        return paintCanvasPath(count, arguments);
    case kCanvasImage:
    case kCanvasMask:
        return paintCanvasBitmap(operation, count, arguments);
    case kCanvasQueue: {
        u32 width = 0, height = 0;
        if (count < 3)
            return js::throwTypeError(m_context, "Invalid canvas queue arguments");
        if (js::toUint32(m_context, &width, arguments[0]) < 0 || js::toUint32(m_context, &height, arguments[1]) < 0)
            return js::kException;
        if (!width || !height || width > 8192 || height > 8192 || static_cast<u64>(width) * height > (2u << 20))
            return js::throwRangeError(m_context, "Canvas bitmap exceeds the limit");
        return CanvasQueue::create(m_context, m_runtime.classId(ScriptClass::CanvasQueue), width, height, js::toBool(m_context, arguments[2]) > 0);
    }
    case kCanvasExecute:
        return executeCanvas(count, arguments);
    case kCanvasResample:
        return resampleCanvas(count, arguments);
    case kCanvasPath:
        if (!count)
            return CanvasPath::create(m_context, m_runtime.classId(ScriptClass::CanvasPath));
        if (CanvasPath* path = nullptr; count < 3 || !appendCanvasPath(arguments, path))
            return count < 3 ? js::throwTypeError(m_context, "Invalid canvas path arguments") : js::kException;
        return js::kUndefined;
    case kCanvasAddPath: {
        CanvasPath* path = count < 3 ? nullptr : CanvasPath::from(first, m_runtime.classId(ScriptClass::CanvasPath));
        const CanvasPath* added = path ? CanvasPath::from(arguments[1], m_runtime.classId(ScriptClass::CanvasPath)) : nullptr;
        Span<const double> matrix;
        if (!added || !canvasNumbers(m_context, arguments[2], matrix) || matrix.size() != kCanvasMatrixSize)
            return js::hasException(m_context) ? js::kException : js::throwTypeError(m_context, "Invalid canvas path arguments");
        path->append(*added, matrix.data());
        return js::kUndefined;
    }
    case kCanvasPathData: {
        CanvasPath* path = count < 2 ? nullptr : CanvasPath::from(first, m_runtime.classId(ScriptClass::CanvasPath));
        Vector<char> data;
        if (!path)
            return js::throwTypeError(m_context, "Invalid canvas path arguments");
        if (!text(arguments[1], data))
            return js::kException;
        path->append(StringView(data.data(), data.size()));
        return js::kUndefined;
    }
    case kCanvasShape:
        return canvasShape(count, arguments);
    case kWatchMediaElements:
        m_mediaElementsCallback = first;
        if (document.hasMediaElements())
            queueMediaElementsCallback(this);
        else
            document.setMediaElementHook(&queueMediaElementsCallback, this);
        return js::kUndefined;
    case kMediaAvailable:
        return js::newBool(m_context, m_host->scriptMediaAvailable());
    case kMediaPlays: {
        Vector<char> type, codecs;
        if (count < 2 || !text(first, type) || !text(arguments[1], codecs))
            return js::kException;
        return js::newBool(m_context, m_host->scriptMediaPlays(StringView(type.data(), type.size()), StringView(codecs.data(), codecs.size())));
    }
    case kMedia: {
        if (!node || !dom::isElement(node) || count < 2)
            return js::kNull;
        u32 command = 0;
        double value = 0, extra = 0;
        Vector<char> source;
        if (js::toUint32(m_context, &command, arguments[1]) < 0
            || (command == 1 && (count < 3 || !text(arguments[2], source)))
            || ((command == 4 || command == 5 || command == 8) && (count < 3 || js::toFloat64(m_context, &value, arguments[2]) < 0))
            || (command == 5 && (count < 4 || js::toFloat64(m_context, &extra, arguments[3]) < 0)))
            return js::kException;
        if (command == 10) {
            Vector<media::Track> tracks;
            m_host->scriptMediaTracks(dom::asElement(node), tracks);
            js::Value list = js::newArray(m_context);
            for (u32 index = 0; index < tracks.size() && !js::isException(list); ++index) {
                const media::Track& track = tracks[index];
                js::Value fields[] { js::newBool(m_context, track.audio), js::newInt32(m_context, static_cast<i32>(track.id)),
                    string(StringView::fromCString(track.language)), js::newBool(m_context, track.enabled) };
                if (js::setElement(m_context, list, index, js::newArrayFrom(m_context, 4, fields)) < 0)
                    return js::kException;
            }
            return list;
        }
        if (command == 11) {
            u32 index = 0;
            if (count < 4 || js::toUint32(m_context, &index, arguments[2]) < 0)
                return js::kException;
            m_host->scriptChooseMediaTrack(dom::asElement(node), index, js::toBool(m_context, arguments[3]));
            return js::kUndefined;
        }
        double state[10] {};
        StringView url = m_host->scriptMedia(dom::asElement(node), command, StringView(source.data(), source.size()), value, extra, state);
        if (url.isEmpty())
            return js::kNull;
        if (command && command != 7 && command != 9)
            return string(url);
        js::Value result = js::newArray(m_context);
        if (js::isException(result))
            return result;
        for (u32 index = 0; index < 10; ++index) {
            if (js::setElement(m_context, result, index, js::newFloat64(m_context, state[index])) < 0)
                return js::kException;
        }
        return result;
    }
    case kFontsLoading:
        return js::newBool(m_context, m_host->scriptFontsLoading());
    case kFontCheck: {
        Vector<char> font, value;
        if (count < 2 || !text(first, font) || !text(arguments[1], value))
            return js::kException;
        if (font.size() > (16u << 10) || value.size() > (32u << 10))
            return js::newInt32(m_context, -1);
        return js::newInt32(m_context, m_host->scriptFontCheck(StringView(font.data(), font.size()), StringView(value.data(), value.size()), count > 2 && js::toBool(m_context, arguments[2])));
    }
    case kFontFace: {
        if (count < 2)
            return js::kException;
        u32 command;
        u32 id;
        if (js::toUint32(m_context, &command, first) < 0 || js::toUint32(m_context, &id, arguments[1]) < 0)
            return js::kException;
        if (command > static_cast<u32>(FontFaceCommand::Release))
            return js::throwRangeError(m_context, "Invalid font face command");
        Vector<char> name;
        Vector<char> value;
        const u8* data = nullptr;
        size_t length = 0;
        if (count > 2 && !js::isUndefined(arguments[2]) && !text(arguments[2], name))
            return js::kException;
        if (count > 3 && !js::isUndefined(arguments[3])) {
            if (js::isArrayBuffer(arguments[3])) {
                data = js::arrayBufferBytes(m_context, &length, arguments[3]);
                if (!data)
                    return js::kException;
            } else if (!text(arguments[3], value)) {
                return js::kException;
            }
        }
        if (name.size() > (64u << 10) || value.size() > (64u << 10))
            return js::newInt32(m_context, -1);
        return js::newInt32(m_context, m_host->scriptFontFace(static_cast<FontFaceCommand>(command), id, StringView(name.data(), name.size()),
            StringView(value.data(), value.size()), data, length));
    }
    case kCanvasText: {
        if (count < 5 || !node || !dom::isElement(node))
            return js::kNull;
        Vector<char> font;
        Vector<char> value;
        if (!text(arguments[1], font) || !text(arguments[2], value))
            return js::kException;
        double strokeWidth = 0;
        if (count > 5 && js::toFloat64(m_context, &strokeWidth, arguments[5]) < 0)
            return js::kException;
        CanvasText output;
        if (!m_host->scriptCanvasText(dom::asElement(node), StringView(font.data(), font.size()), StringView(value.data(), value.size()),
                js::toBool(m_context, arguments[3]) > 0, js::toBool(m_context, arguments[4]) > 0, static_cast<float>(strokeWidth), count == 5, output))
            return js::kNull;
        if (count == 5)
            return string(StringView(output.font.data(), output.font.size()));
        const double numbers[] = { output.width, output.left, output.right, output.top, output.bottom, output.ascent, output.descent,
            output.rtl ? 1.0 : 0.0, static_cast<double>(output.maskLeft), static_cast<double>(output.maskTop),
            static_cast<double>(output.maskWidth), static_cast<double>(output.maskHeight) };
        constexpr u32 numberCount = sizeof(numbers) / sizeof(numbers[0]);
        js::Value values[numberCount + 1];
        for (u32 index = 0; index < numberCount; ++index)
            values[index] = js::newFloat64(m_context, numbers[index]);
        const bool masked = !output.mask.isEmpty();
        if (masked) {
            values[numberCount] = js::newArrayBufferCopy(m_context, output.mask.data(), output.mask.size());
            if (js::isException(values[numberCount]))
                return js::kException;
        }
        return js::newArrayFrom(m_context, numberCount + masked, values);
    }
    case kCanvasTextState: {
        u32 direction = 0;
        if (count < 2 || !node || !dom::isElement(node))
            return js::newUint32(m_context, 0);
        if (js::toUint32(m_context, &direction, arguments[1]) < 0)
            return js::kException;
        if (direction >= static_cast<u32>(TextDirection::Count))
            return js::throwRangeError(m_context, "Invalid text direction");
        bool rightToLeft = false;
        const u32 generation = m_host->scriptCanvasTextState(dom::asElement(node), static_cast<TextDirection>(direction), rightToLeft);
        return js::newUint32(m_context, generation << 1 | rightToLeft);
    }
    case kColorInput: {
        Vector<char> input;
        if (!text(first, input))
            return js::kException;
        u32 color = 0x000000ff;
        css::parseColorToSrgb(StringView(input.data(), input.size()), color);
        return js::newUint32(m_context, color);
    }
    case kCanvasColor: {
        Vector<char> input;
        if (!text(first, input))
            return js::kException;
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
            return js::kNull;
        stream.skipWhitespace();
        if (!stream.atEnd())
            return js::kNull;
        u32 current = 0x000000ff;
        if (count > 1 && js::toUint32(m_context, &current, arguments[1]) < 0)
            return js::kException;
        return js::newUint32(m_context, css::resolveColor(color, { current, false }, scratch));
    }
    case kCanvasPresent:
        return presentCanvas(node, count, arguments);
    case kDeviceLibrary:
        return createDeviceLibrary(first);
    case kTextTrackLibrary: {
        static const char source[] =
#include "script/track_prelude.inc"
            ;
        js::Value install = js::evaluate(m_context, source, sizeof(source) - 1, "matterhorn:track", true);
        return js::isException(install) ? install : js::call(m_context, install, js::kUndefined, 1, &first);
    }
    case kUserActivated:
        return js::newBool(m_context, m_host->scriptHasUserActivation());
    case kFullscreen:
        if (!count)
            return js::newBool(m_context, m_host->scriptFullscreenAllowed());
        if (js::toBool(m_context, first) > 0)
            return js::newBool(m_context, m_host->scriptEnterFullscreen());
        m_host->scriptLeaveFullscreen();
        return js::kUndefined;
    case kSetFullscreen: {
        u32 elements = 0;
        if (!dom::isElement(node) || count < 3 || js::toUint32(m_context, &elements, arguments[2]) < 0)
            return js::kUndefined;
        document.setFullscreen(dom::asElement(node), js::toBool(m_context, arguments[1]) > 0, count > 3 && js::toBool(m_context, arguments[3]) > 0);
        m_host->scriptFullscreenElements(elements);
        m_host->scriptMutated(node, Mutation::Document);
        return js::kUndefined;
    }
    case kGraphicsLibrary:
        if (!count)
            return js::newBool(m_context, webgl::isAvailable());
        return webgl::createLibrary(m_context, kGraphicsHost, first);
    case kEncodeCanvas: {
        if (count < 3)
            return js::throwTypeError(m_context, "Invalid canvas bitmap");
        u32 width = 0;
        u32 height = 0;
        if (js::toUint32(m_context, &width, arguments[0]) < 0 || js::toUint32(m_context, &height, arguments[1]) < 0)
            return js::kException;
        u64 pixels = static_cast<u64>(width) * height;
        if (pixels > (2u << 20) || width > 8192 || height > 8192)
            return js::throwRangeError(m_context, "Canvas bitmap exceeds the limit");
        if (!pixels)
            return js::kNull;
        size_t length = 0;
        const u8* bytes = js::arrayBufferBytes(m_context, &length, arguments[2]);
        if (!bytes)
            return js::kException;
        if (length != pixels * 4)
            return js::throwTypeError(m_context, "Invalid canvas buffer length");
        if (count > 4 && js::toBool(m_context, arguments[3]) > 0) {
            i32 quality;
            if (js::toInt32(m_context, &quality, arguments[4]) < 0)
                return js::kException;
            Vector<u8, Pool::Image> jpeg;
            return image::encodeCanvasJpeg(bytes, width, height, quality, jpeg)
                ? js::newArrayBufferCopy(m_context, jpeg.data(), jpeg.size()) : js::kNull;
        }
        spng_ctx* encoder = spng_ctx_new(SPNG_CTX_ENCODER);
        if (!encoder)
            return js::throwOutOfMemory(m_context);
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
        js::Value result = png ? js::newArrayBufferCopy(m_context, static_cast<const u8*>(png), pngLength) : js::kNull;
        free(png);
        spng_ctx_free(encoder);
        return result;
    }
    case kFrameId:
        return js::newUint32(m_context, node && dom::isElement(node) ? m_host->scriptFrameId(dom::asElement(node)) : 0);
    case kInstallWindowIndices: {
        if (!js::isFunction(m_context, first))
            return js::throwTypeError(m_context, "Invalid indexed Window lookup");
        js::setIndexedGlobalLookup(m_context, first);
        return js::kUndefined;
    }
    case kCreateWindowProperties: {
        if (count != 3 || !js::isFunction(m_context, arguments[1]))
            return js::throwTypeError(m_context, "Invalid named properties object");
        const auto id = m_runtime.classId(ScriptClass::WindowProperties);
        js::Value object = js::newObjectOfClass(m_context, first, id);
        if (js::isException(object))
            return object;
        js::setSlot(object, 0, arguments[1]);
        const auto tag = js::valueToKey(m_context, arguments[2]);
        const auto status = !tag ? -1 : js::defineValue(m_context, object, tag,
            js::newString(m_context, "WindowProperties"), 0);
        if (status < 0)
            return js::kException;
        return object;
    }
    case kWindowNamedElements:
    case kWindowNamedFrame: {
        Vector<char> buffer;
        if (!text(first, buffer))
            return js::kException;
        const StringView name(buffer.data(), buffer.size());
        if (name.isEmpty())
            return js::kUndefined;
        if (operation == kWindowNamedFrame) {
            const auto frame = m_host->scriptNamedChild(name, m_frameId);
            return frame ? windowView(frame) : js::kUndefined;
        }
        js::Value list = js::kUndefined;
        u32 index = 0;
        auto* root = document.root();
        for (auto* current = root; current; current = dom::nextInTree(root, current)) {
            if (!dom::isElement(current))
                continue;
            auto* element = dom::asElement(current);
            if (dom::attribute(element, "id") != name
                && (!contributesWindowName(element) || dom::attribute(element, "name") != name))
                continue;
            if (js::isUndefined(list)) {
                list = js::newArray(m_context);
                if (js::isException(list))
                    return list;
            }
            if (js::setElement(m_context, list, index++, wrap(current)) < 0)
                return js::kException;
        }
        return list;
    }
    case kWindowName: {
        Vector<char> buffer;
        if (count && !text(first, buffer)) return js::kException;
        StringView name(buffer.data(), buffer.size());
        name = m_host->scriptWindowName(count ? &name : nullptr);
        return js::newStringLen(m_context, name.data(), name.length());
    }
    case kIsPopup:
        return js::newBool(m_context, m_host->scriptIsPopup());
    case kDomainSettable: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        return js::newBool(m_context, m_host->scriptDomainSettable(StringView(value.data(), value.size())));
    }
    case kRefuseAccess:
        return js::throwDOMException(m_context, "SecurityError", "Access to this window is restricted by its origin");
    case kKeepsWindows:
        return js::newBool(m_context, js::keepsWindows());
    case kFixPrototype:
        if (js::isObject(first))
            js::fixPrototype(first);
        return js::kUndefined;
    case kWindowTarget: {
        if (js::keepsWindows()) {
            if (!js::isWindow(first))
                return js::kUndefined;
            return js::canAccessWindow(m_context, first) ? first : call(kRefuseAccess, 0, nullptr);
        }
        if (js::isUndefined(m_runtime.m_windowProxyFactory))
            return js::kUndefined;
        auto* previous = m_runtime.m_proxyCaller;
        m_runtime.m_proxyCaller = this;
        js::Value target = js::call(m_context, js::property(m_context, m_runtime.m_windowProxyFactory, "target"), js::kUndefined, 1, &first);
        m_runtime.m_proxyCaller = previous;
        return target;
    }
    case kWindowOrigin: {
        u32 id;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        bool attached = false;
        Vector<char, Pool::Network> origin;
        if (const auto* window = m_host->scriptFrameWindow(id, attached))
            window->describeOrigin(origin);
        return string(StringView(origin.data(), origin.size()));
    }
    case kWindowClosed: {
        u32 id;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        return js::newBool(m_context, m_host->scriptWindowClosed(id));
    }
    case kWindowProxy: {
        u32 id;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        return windowProxy(id, count > 1 && js::toBool(m_context, arguments[1]) > 0);
    }
    case kWindowOpener:
    case kWindowAction: {
        u32 id, action = 0;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        if (operation == kWindowAction) {
            if (count > 1 && js::toUint32(m_context, &action, arguments[1]) < 0)
                return js::kException;
            m_host->scriptWindowAction(id, action);
            return js::kUndefined;
        }
        const auto opener = m_host->scriptOpener(id, count > 1 && js::toBool(m_context, arguments[1]) > 0);
        return opener == ~0u ? js::kNull : js::newUint32(m_context, opener);
    }
    case kProxyPostMessage: {
        js::Value values[] { first, count > 1 ? arguments[1] : js::kUndefined,
            count > 2 ? arguments[2] : js::kUndefined, count > 3 ? arguments[3] : js::kUndefined };
        return postWindowMessage(m_context, js::kUndefined, 4, values);
    }
    case kOpenWindow: {
        if (m_runtime.isTerminating())
            return js::kNull;
        Vector<char> address, target, policy;
        if (count < 2 || !text(first, address) || !text(arguments[1], target) || (count > 3 && !text(arguments[3], policy)))
            return js::kException;
        auto* entry = entryDocument();
        if (!entry || !sharesOrigin(*entry))
            return js::kNull;
        net::Url url;
        if (!address.isEmpty() && !net::Url::parse(StringView(address.data(), address.size()), &entry->m_host->scriptBaseUrl(), url, entry->m_host->scriptDocument().encodingName()))
            return js::throwDOMException(m_context, "SyntaxError", "Invalid window URL");
        u32 id;
        const bool activated = (count > 2 && js::toBool(m_context, arguments[2]) > 0) || entry->m_host->scriptHasUserActivation();
        if (!m_host->scriptOpenWindow(StringView(target.data(), target.size()), address.isEmpty() ? nullptr : &url, id,
            activated, StringView(policy.data(), policy.size()), entry->m_host, count > 4 && js::toBool(m_context, arguments[4]) > 0, nullptr,
            count > 5 && js::toBool(m_context, arguments[5]) > 0) || id == ~0u)
            return js::kNull;
        if (id == m_frameId)
            return m_window;
        bool attached = false;
        ScriptDocument* frame = m_host->scriptFrameWindow(id, attached);
        if (frame && sharesOrigin(*frame))
            return frame->m_window;
        return windowView(id);
    }
    case kDownload: {
        Vector<char> address, name, policy;
        if (count < 3 || !text(first, address) || !text(arguments[1], name) || !text(arguments[2], policy))
            return js::kException;
        net::Url url;
        return js::newBool(m_context, net::Url::parse(StringView(address.data(), address.size()), nullptr, url)
            && m_host->scriptDownload(url, StringView(name.data(), name.size()), StringView(policy.data(), policy.size())));
    }
    case kDocumentReferrer:
        return string(m_host->scriptReferrer());
    case kStorageEstimate: {
        if (m_host->scriptOpaqueOrigin())
            return js::kNull;
        Vector<char, Pool::Network> origin;
        storageKey(origin);
        StringView key(origin.data(), origin.size());
        const u64 usage = indexedDBUsage(storageProfile(), key) + cacheStorageUsage(storageProfile(), key);
        js::Value result = js::newArray(m_context);
        js::setElement(m_context, result, 0, js::newFloat64(m_context, static_cast<double>(usage)));
        js::setElement(m_context, result, 1, js::newFloat64(m_context, static_cast<double>(indexedDBQuota() + cacheStorageQuota())));
        return result;
    }
    case kNavigationServerTiming:
        return string(m_host->scriptServerTiming());
    case kDocumentLastModified:
        return js::newFloat64(m_context, m_host->scriptLastModified());
    case kNotifyUserActivation:
        m_host->scriptNotifyUserActivation();
        return js::kUndefined;
    case kProxyNamedChild: {
        u32 parent;
        Vector<char> name;
        if (count < 2 || js::toUint32(m_context, &parent, first) < 0 || !text(arguments[1], name))
            return js::kException;
        auto* entry = entryDocument();
        if (!entry || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup())
            return js::kUndefined;
        const auto id = m_host->scriptNamedChild(StringView(name.data(), name.size()), parent);
        return id ? windowProxy(id, true) : js::kUndefined;
    }
    case kFrameWindow:
    case kFrameDocument:
    case kFrameRelations:
    case kFrameNavigate: {
        u32 id = operation == kFrameRelations && !count ? m_frameId : 0;
        if (count && js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        if (operation == kFrameRelations) {
            u32 parent = 0;
            Vector<u32, Pool::Script> children;
            if (!m_host->scriptFrameRelations(id, parent, children))
                return js::kNull;
            js::Value array = js::newArray(m_context);
            js::setElement(m_context, array, 0, js::newUint32(m_context, parent));
            for (u32 index = 0; index < children.size(); ++index)
                js::setElement(m_context, array, index + 1, js::newUint32(m_context, children[index]));
            return array;
        }
        if (operation == kFrameNavigate) {
            if (count < 3)
                return js::kFalse;
            Vector<char> urlText;
            if (!text(arguments[1], urlText))
                return js::kException;
            auto* entry = entryDocument();
            if (!entry || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup())
                return js::kFalse;
            net::Url url;
            if (!net::Url::parse(StringView(urlText.data(), urlText.size()), &entry->m_host->scriptBaseUrl(), url, entry->m_host->scriptDocument().encodingName()))
                return js::throwDOMException(m_context, "SyntaxError", "Invalid navigation URL");
            return js::newBool(m_context, entry->m_host->scriptNavigateFrame(id, url, js::toBool(m_context, arguments[2]) > 0));
        }
        bool attached = false;
        ScriptDocument* frame = m_host->scriptFrameWindow(id, attached);
        if (!attached)
            return js::kUndefined;
        auto* entry = entryDocument();
        if (!entry || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup() || !frame
            || !sharesOrigin(*frame) || !entry->sharesOrigin(*frame))
            return js::kNull;
        if (operation == kFrameDocument)
            return frame->wrap(frame->m_host->scriptDocument().root());
        return js::globalObject(frame->m_context);
    }
    case kCurrentFrameId:
        return js::newUint32(m_context, m_frameId);
    case kAllowsAuthorCode:
        return js::newBool(m_context, m_host->scriptAllowsAuthorCode());
    case kTouchBlocking: {
        const bool blocking = count > 1 && js::toBool(m_context, arguments[1]) > 0;
        if (count && js::isNull(arguments[0]))
            m_windowBlocksTouch = blocking;
        else if (Wrapper* wrapper = count ? wrapperFor(unwrap(arguments[0])) : nullptr)
            wrapper->blocksTouch = blocking;
        else
            return js::kUndefined;
        m_host->scriptTouchBlockingChanged();
        return js::kUndefined;
    }
    case kAllowsForms:
        return js::newBool(m_context, m_host->scriptAllowsForms());
    case kOpaqueOrigin:
        return js::newBool(m_context, m_host->scriptOpaqueOrigin());
    case kRegisterFrame:
        if (count >= 7) {
            m_frameProxy.reset();
            m_frameBinding.reset();
            m_prepareWindowMessage.reset();
            m_receiveWindowMessage.reset();
            m_windowMessageException.reset();
            m_frameProxy = arguments[0];
            m_frameBinding = arguments[1];
            m_prepareWindowMessage = arguments[2];
            m_receiveWindowMessage = arguments[3];
            m_windowMessageException = arguments[4];
            m_departPorts = arguments[5];
            m_receivePortPacket = arguments[6];
        }
        return js::kUndefined;
    case kRegisterLocks:
        m_receiveLock = first;
        return js::kUndefined;
    case kLockRequest:
        return requestLock(count, arguments);
    case kLockQuery:
        return queryLocks();
    case kLockRelease: {
        u32 worker = 0, id = 0;
        if (count < 2 || js::toUint32(m_context, &worker, first) < 0 || js::toUint32(m_context, &id, arguments[1]) < 0)
            return js::kException;
        releaseLock(worker, id);
        return js::kUndefined;
    }
    case kSendPortPacket:
        return sendPortPacket(count, arguments);
    case kDocumentSerial:
        return js::newUint32(m_context, m_serial);
    case kClonePortData: {
        size_t length = 0;
        u8* bytes = js::serialize(m_context, &length, first);
        if (!bytes)
            return js::kException;
        js::Value result = js::deserialize(m_context, bytes, length);
        js::release(bytes);
        return result;
    }
    case kFramePostMessage: {
        js::Value callback = js::newFunction(m_context, &postWindowMessage, "postWindowMessage", 4);
        if (js::isException(callback))
            return callback;
        js::Value data[] = { callback, first };
        js::Value result = js::newFunctionData(m_context, &callWindowMessage, "postMessage", 1, 0, 2, data);
        return result;
    }
    case kCreateBlobUrl: {
        if (count < 2)
            return js::throwTypeError(m_context, "Invalid Blob URL data");
        Vector<char> type;
        Vector<char> address;
        if (!text(first, type) || (count > 2 && !text(arguments[2], address)))
            return js::kException;
        size_t length = 0;
        const u8* body = js::arrayBufferBytes(m_context, &length, arguments[1]);
        if (!body)
            return js::kException;
        auto entry = m_host->scriptNetwork().blobUrls.create(this, m_host->scriptOriginUrl(), StringView(type.data(), type.size()), body, length, StringView(address.data(), address.size()));
        if (!entry)
            return js::throwDOMException(m_context, "QuotaExceededError", "Object URL storage is unavailable");
        return string(entry->key());
    }
    case kCaptureBlobUrl: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        net::Url url;
        if (!net::Url::parse(StringView(value.data(), value.size()), nullptr, url) || url.scheme() != "blob")
            return js::kUndefined;
        auto entry = m_host->scriptNetwork().blobUrls.find(url);
        if (!entry || !net::isSameOrigin(m_host->scriptOriginUrl(), entry->origin()))
            return js::kUndefined;
        js::Value object = js::newObjectClass(m_context, m_runtime.classId(ScriptClass::BlobUrl));
        if (!js::isException(object))
            js::setOpaque(object, entry.leak());
        return object;
    }
    case kRevokeBlobUrl: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        net::Url url;
        if (net::Url::parse(StringView(value.data(), value.size()), nullptr, url) && url.scheme() == "blob")
            m_host->scriptNetwork().blobUrls.revoke(url, m_host->scriptOriginUrl());
        return js::kUndefined;
    }
    case kWorkerStart: {
        if (count < 5 || !js::isFunction(m_context, arguments[1]))
            return js::throwTypeError(m_context, "Invalid worker callback");
        Vector<char> value;
        Vector<char> name;
        if (!text(first, value) || !text(arguments[2], name))
            return js::kException;
        net::Url url;
        if (!net::Url::parse(StringView(value.data(), value.size()), &m_host->scriptBaseUrl(), url))
            return js::newInt64(m_context, -1);
        if (url.scheme() == "blob") {
            auto entry = m_host->scriptNetwork().blobUrls.find(url);
            if (entry && !net::isSameOrigin(m_host->scriptOriginUrl(), entry->origin()))
                return js::newInt64(m_context, -2);
        } else if (url.scheme() != "data" && ((url.scheme() != "http" && url.scheme() != "https") || !url.username().isEmpty() || !url.password().isEmpty()
            || !net::isSameOrigin(m_host->scriptOriginUrl(), url))) {
            return js::newInt64(m_context, -2);
        }
        net::CredentialsMode credentials = net::CredentialsMode::SameOrigin;
        if (count > 5 && js::isString(arguments[5])) {
            Vector<char> requested;
            if (!text(arguments[5], requested))
                return js::kException;
            const StringView mode(requested.data(), requested.size());
            credentials = mode == "omit" ? net::CredentialsMode::Omit : mode == "include" ? net::CredentialsMode::Include : credentials;
        }
        size_t navigatorSize = 0;
        u8* navigatorBytes = js::serialize(m_context, &navigatorSize, arguments[4]);
        if (!navigatorBytes)
            return js::kException;
        Vector<u8, Pool::Script> navigator;
        navigator.append(navigatorBytes, navigatorSize);
        js::release(navigatorBytes);
        if (!m_nextWorker || !m_runtime.reserveWorker())
            return js::newInt64(m_context, -3);
        void* storage = memory::tryAllocate(Pool::Script, sizeof(WorkerLoad));
        if (!storage) {
            m_runtime.releaseWorker();
            return js::throwOutOfMemory(m_context);
        }
        u32 id = m_nextWorker++;
        WorkerLoad* worker = constructAt<WorkerLoad>(storage, *this, id, arguments[1], move(url), move(name), move(navigator), js::toBool(m_context, arguments[3]) == 1, credentials);
        m_workers.push(worker);
        worker->start();
        return js::newUint32(m_context, id);
    }
    case kWorkerSend:
    case kWorkerTerminate: {
        u32 id = 0;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        for (WorkerLoad* worker : m_workers) {
            if (worker->id() != id)
                continue;
            if (operation == kWorkerTerminate) {
                worker->terminate();
                return js::kUndefined;
            }
            if (count < 2)
                return js::throwTypeError(m_context, "Missing worker message");
            size_t size = 0;
            u8* bytes = js::serialize(m_context, &size, arguments[1]);
            if (!bytes) {
                js::takeException(m_context);
                return js::newInt32(m_context, 1);
            }
            const auto kind = count > 2 && js::toBool(m_context, arguments[2]) == 1 ? WorkerThread::MessageKind::Network : WorkerThread::MessageKind::Data;
            bool posted = size <= WorkerThread::maximumMessage && worker->post(bytes, size, kind);
            js::release(bytes);
            return js::newInt32(m_context, posted ? 0 : 2);
        }
        return js::newInt32(m_context, 3);
    }
    case kStorageRegister:
        if (js::isUndefined(m_storageReceiver) && js::isFunction(m_context, first)) {
            m_storageReceiver = first;
            m_runtime.m_storageDocuments.push(this);
        }
        return js::kUndefined;
    case kStorageNotify: {
        if (count < 4 || m_host->scriptOpaqueOrigin())
            return js::kUndefined;
        const bool session = js::toBool(m_context, first) > 0;
        js::Value args[] = { first, arguments[1], arguments[2], arguments[3], string(m_host->scriptUrl().href()) };
        for (ScriptDocument* target : m_runtime.m_storageDocuments) {
            if (target == this || !sharesStorage(*target) || (session && target->m_host->scriptSession() != m_host->scriptSession()))
                continue;
            js::Value result = js::call(target->m_context, target->m_storageReceiver, js::kUndefined, 5, args);
            if (js::isException(result))
                js::takeException(target->m_context);
        }
        return js::kUndefined;
    }
    case kStorage: {
        Vector<char, Pool::Network> origin;
        storageKey(origin);
        StringView key(origin.data(), origin.size());
        if (m_host->scriptOpaqueOrigin() || key == "null")
            return js::throwDOMException(m_context, "SecurityError", "The document has an opaque origin");
        u32 command = 0;
        if (count < 2)
            return js::throwTypeError(m_context, "Expected a storage command");
        if (js::toUint32(m_context, &command, arguments[1]) < 0)
            return js::kException;
        const auto storageCommand = static_cast<WebStorageCommand>(command);
        const bool session = js::toBool(m_context, first) > 0;
        WebStorageArea* area = storageArea(session, key);
        return area ? callWebStorage(m_context, *area, storageCommand, count - 2, arguments + 2) : js::kException;
    }
    case kIndexedDBConnection:
    case kIndexedDBLock:
    case kIndexedDBUnlock:
    case kIndexedDBRead:
    case kIndexedDBWrite: {
        if (m_host->scriptOpaqueOrigin())
            return js::throwDOMException(m_context, "SecurityError", "The document has an opaque origin");
        Vector<char, Pool::Network> origin;
        storageKey(origin);
        return m_indexedDB.call(m_context, storageProfile(), StringView(origin.data(), origin.size()),
            static_cast<IndexedDBCommand>(operation - kIndexedDBConnection), count, arguments);
    }
    case kOrigin: {
        Vector<char, Pool::Network> origin;
        net::serializeOrigin(m_host->scriptOriginUrl(), origin);
        return string(StringView(origin.data(), origin.size()));
    }
    case kSecureContext:
        return js::newBool(m_context, m_host->scriptSecureContext());
    case kHref: {
        if (!sharesOriginWithAllWindows()) {
            const auto* entry = entryDocument();
            if (!entry || !entry->sharesOrigin(*this))
                return js::throwDOMException(m_context, "SecurityError", "Access to this Location is restricted by its origin");
        }
        const StringView href = m_host->scriptUrl().href();
        if (StringView(m_hrefText.data(), m_hrefText.size()) != href || m_hrefText.isEmpty()) {
            js::Value value = string(href);
            if (js::isException(value))
                return value;
            m_hrefValue = value;
            m_hrefText.clear();
            m_hrefText.append(href.data(), href.length());
        }
        return m_hrefValue;
    }
    case kBaseHref:
        return string(m_host->scriptBaseUrl().href());
    case kResolve: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        net::Url url;
        const net::Url* base = count > 1 && js::isNull(arguments[1]) ? nullptr : &m_host->scriptBaseUrl();
        if (!net::Url::parse(StringView(value.data(), value.size()), base, url, document.encodingName()))
            return js::kNull;
        return string(url.href());
    }
    case kNavigate: {
        Vector<char> value;
        if (!text(first, value))
            return js::kException;
        net::Url url;
        if (net::Url::parse(StringView(value.data(), value.size()), &m_host->scriptBaseUrl(), url, document.encodingName()))
            m_host->scriptNavigate(url, count > 1 && js::toBool(m_context, arguments[1]) > 0);
        return js::kUndefined;
    }
    case kReload: {
        const auto* entry = entryDocument();
        if (!entry || !entry->sharesOrigin(*this) || entry->m_host->scriptWindowGroup() != m_host->scriptWindowGroup()
            || !entry->m_host->scriptCanNavigateFrame(m_frameId))
            return js::throwDOMException(m_context, "SecurityError", "The document cannot reload this context");
        m_host->scriptReload();
        return js::kUndefined;
    }
    case kHistory: {
        if (!count)
            return js::newUint32(m_context, static_cast<u32>(m_host->scriptHistoryLength()));
        i32 delta = 0;
        js::toInt32(m_context, &delta, first);
        m_host->scriptHistory(delta);
        return js::kUndefined;
    }
    case kSetTimer: {
        u32 delay = 0;
        if (count > 1)
            js::toUint32(m_context, &delay, arguments[1]);
        return setTimer(first, delay, count > 2 && js::toBool(m_context, arguments[2]) > 0, count > 3 && js::toBool(m_context, arguments[3]) > 0, count > 4 && js::toBool(m_context, arguments[4]) > 0);
    }
    case kClearTimer: {
        u32 id = 0;
        js::toUint32(m_context, &id, first);
        clearTimer(id);
        return js::kUndefined;
    }
    case kNow:
        return js::newFloat64(m_context, count && js::toBool(m_context, first) > 0
            ? m_host->scriptAnimationClock() + (static_cast<double>(m_host->scriptNavigationTiming().start) - m_timeOrigin) / 1000.0
            : (static_cast<double>(platform::monotonicMicroseconds()) - m_timeOrigin) / 1000.0);
    case kRequest:
        return startRequest(count, arguments);
    case kRequestPause: {
        u32 id = 0;
        js::toUint32(m_context, &id, first);
        for (Request* request : m_requests) {
            if (request->id == id && request->streaming && !request->finished) {
                u32 peak = 0;
                if (count > 2)
                    js::toUint32(m_context, &peak, arguments[2]);
                if (peak > request->peakQueued)
                    request->peakQueued = peak;
                bool paused = count > 1 && js::toBool(m_context, arguments[1]) > 0;
                if (paused && !request->paused)
                    ++request->pauses;
                request->paused = paused;
                request->loader->setReadPaused(paused);
                break;
            }
        }
        return js::kUndefined;
    }
    case kAbort: {
        u32 id = 0;
        js::toUint32(m_context, &id, first);
        for (Request* request : m_requests) {
            if (request->id == id && !request->finished) {
                request->finished = true;
                request->loader->cancel();
                if (!request->reapTimer.isValid())
                    request->reapTimer = m_host->scriptNetwork().loop.scheduleIO(&Request::reap, request);
                break;
            }
        }
        return js::kUndefined;
    }
    case kViewport: {
        ViewportMetrics metrics {};
        m_host->scriptViewport(metrics);
        js::Value result = js::newArray(m_context);
        const float values[] = { roundf(metrics.width), roundf(metrics.height), metrics.pixelRatio, roundf(metrics.screenWidth), roundf(metrics.screenHeight),
            static_cast<float>(metrics.orientation), static_cast<float>(metrics.orientationAngle) };
        for (u32 index = 0; index < sizeof(values) / sizeof(values[0]); ++index)
            js::setElement(m_context, result, index, js::newFloat64(m_context, values[index]));
        return result;
    }
    case kVisualViewport: {
        VisualViewport viewport;
        m_host->scriptVisualViewport(viewport);
        js::Value result = js::newArray(m_context);
        const float values[] = { viewport.scale, viewport.width, viewport.height };
        for (u32 index = 0; index < 3; ++index)
            js::setElement(m_context, result, index, js::newFloat64(m_context, values[index]));
        return result;
    }
    case kLog: {
        static const char* const kLevels[] = { "log", "warn", "error" };
        i32 level = 0;
        js::toInt32(m_context, &level, first);
        Vector<char> message;
        if (count > 1) {
            if (js::isArray(arguments[1])) {
                u32 length = 0;
                js::Value size = js::property(m_context, arguments[1], "length");
                js::toUint32(m_context, &length, size);
                for (u32 index = 0; index < length; ++index) {
                    if (index)
                        message.append(" ", 1);
                    js::Value part = js::element(m_context, arguments[1], index);
                    describe(part, message);
                }
            } else {
                describe(arguments[1], message);
            }
            fprintf(stderr, "[console.%s] %.*s\n", kLevels[level < 0 || level > 2 ? 0 : level], static_cast<int>(message.size()), message.data());
            if (level >= 2)
                platform::trace::error(m_host->scriptTraceNavigation(), StringView(message.data(), message.size()));
        }
        return js::kUndefined;
    }
    case kInstallIntl:
    case kPrivateKey:
    case kCollatorLocales:
    case kCollator:
    case kCollatorCompare:
    case kIntlData:
    case kNumberFormat:
    case kFormatNumber:
    case kDateFormat:
    case kFormatDate:
        return intlData(m_context, m_runtime.m_intl, static_cast<IntlOperation>(operation - kInstallIntl), m_host->scriptTraceNavigation(), count, arguments);
    case kRegisterRejection:
        m_rejectionHandler = first;
        return js::kUndefined;
    case kRegisterErrorReporter:
        m_errorReporter = first;
        return js::kUndefined;
    case kErrorSite:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::ErrorSite, count, arguments);
    case kRegisterPerformance:
        m_performanceRecord = first;
        return js::kUndefined;
    case kRegisterParserMoves:
        m_parserMoved = first;
        return js::kUndefined;
    case kRegisterFontFaces:
        m_fontFacesChanged = first;
        return js::kUndefined;
    case kRegister:
        if (count >= 4) {
            m_dispatcher.reset();
            m_prototypeFor.reset();
            m_setCurrentScript.reset();
            m_geometryChanged.reset();
            m_dispatcher = arguments[0];
            m_prototypeFor = arguments[1];
            m_setCurrentScript = arguments[2];
            m_geometryChanged = arguments[3];
            if (count > 4) {
                m_controlAction = arguments[4];
            }
            if (count > 8) {
                m_documentBinding = arguments[8];
            }
            if (count > 7) {
                m_moduleControl.reset();
                m_moduleResolve.reset();
                m_moduleImport.reset();
                m_moduleControl = arguments[5];
                m_moduleResolve = arguments[6];
                m_moduleImport = arguments[7];
            }
        }
        return js::kUndefined;
    case kMatchMedia: {
        Vector<char> media;
        if (!text(first, media))
            return js::kException;
        return js::newBool(m_context, m_host->scriptMatchMedia(StringView(media.data(), media.size())));
    }
    case kUserAgent:
        return string(m_host->scriptUserAgent());
    case kAcceptLanguage:
        return string(m_host->scriptNetwork().acceptLanguage);
    case kTimeZone:
        return intlData(m_context, m_runtime.m_intl, IntlOperation::TimeZone, m_host->scriptTraceNavigation(), count, arguments);
    case kUrlParts:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::UrlParts, count, arguments);
    case kFormOwner: {
        dom::Element* owner = dom::isElement(node) ? dom::formOwner(document, dom::asElement(node)) : nullptr;
        return owner ? wrap(dom::asNode(owner)) : js::kNull;
    }
    case kFormControls: {
        js::Value result = js::newArray(m_context);
        if (!dom::isElement(node))
            return result;
        const bool images = count > 1 && js::toBool(m_context, arguments[1]) > 0;
        formControls(dom::asElement(node));
        u32 index = 0;
        for (dom::Element* control : images ? m_formImages : m_formControls)
            js::setElement(m_context, result, index++, wrap(dom::asNode(control)));
        return result;
    }
    case kRegisterFormHooks:
        m_namedControls = first;
        m_assignOption = count > 1 ? arguments[1] : js::kUndefined;
        return js::kUndefined;
    case kControlIndeterminate: {
        if (!dom::isElement(node))
            return js::kFalse;
        if (count > 1) {
            auto& state = document.ensureData(dom::asElement(node))->state;
            state = js::toBool(m_context, arguments[1]) > 0 ? state | dom::kStateIndeterminate : state & ~dom::kStateIndeterminate;
            if (isConnected(node))
                m_host->scriptMutated(node, formControlMutation(dom::asElement(node)));
            return js::kUndefined;
        }
        const auto* data = dom::data(dom::asElement(node));
        return js::newBool(m_context, data && (data->state & dom::kStateIndeterminate));
    }
    case kSetUrlPart:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::SetUrlPart, count, arguments);
    case kParseForm:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::ParseForm, count, arguments);
    case kPushState: {
        if (count < 3)
            return js::throwTypeError(m_context, "invalid history entry");
        net::Url url;
        const bool replacesUrl = !js::isNull(first);
        if (replacesUrl) {
            Vector<char> value;
            if (!text(first, value))
                return js::kException;
            if (!net::Url::parse(StringView(value.data(), value.size()), &m_host->scriptBaseUrl(), url))
                return js::throwDOMException(m_context, "SecurityError", "The history URL is invalid");
        }
        size_t size = 0;
        u8* bytes = js::serialize(m_context, &size, arguments[2]);
        if (!bytes)
            return js::kException;
        if (size > kMaximumHistoryState) {
            js::release(bytes);
            return js::throwDOMException(m_context, "QuotaExceededError", "The history state is too large");
        }
        Vector<u8> state;
        state.append(bytes, size);
        js::release(bytes);
        if (!m_host->scriptPushState(replacesUrl ? &url : nullptr, js::toBool(m_context, arguments[1]) > 0, move(state)))
            return js::throwDOMException(m_context, "SecurityError", "The URL cannot be used in a document with a different origin");
        return js::kUndefined;
    }
    case kAncestorOrigins: {
        Vector<char> origins;
        m_host->scriptAncestorOrigins(origins);
        js::Value result = js::newArray(m_context);
        u32 index = 0;
        for (usize start = 0; start < origins.size();) {
            usize end = start;
            while (origins[end] != '\n')
                ++end;
            js::setElement(m_context, result, index++, string(StringView(origins.data() + start, end - start)));
            start = end + 1;
        }
        return result;
    }
    case kHistoryState: {
        if (!count)
            return js::newUint32(m_context, m_host->scriptHistoryVersion());
        const auto& state = m_host->scriptHistoryState();
        return js::canDeserialize(m_context, state.data(), state.size()) ? js::deserialize(m_context, state.data(), state.size()) : js::kUndefined;
    }
    case kScrollRestoration: {
        const bool manual = count && js::toBool(m_context, first) > 0;
        return js::newBool(m_context, m_host->scriptManualScrollRestoration(count ? &manual : nullptr));
    }
    case kStopLoading:
        m_host->scriptStop();
        return js::kUndefined;
    case kSupports: {
        Vector<char> condition;
        if (!text(first, condition))
            return js::kException;
        css::StyleSheetParseOptions options { document.atoms() };
        return js::newBool(m_context, css::evaluateSupportsCondition(StringView(condition.data(), condition.size()), options));
    }
    case kSelectionLine: {
        u32 offset;
        if (count < 4 || js::toUint32(m_context, &offset, arguments[1]) < 0)
            return js::kException;
        u32 movement;
        if (js::toUint32(m_context, &movement, arguments[3]) < 0)
            return js::kException;
        auto* target = m_host->scriptSelectionLine(node, offset, js::toBool(m_context, arguments[2]) > 0, movement);
        if (!target)
            return js::kNull;
        js::Value result = js::newArray(m_context);
        js::setElement(m_context, result, 0, wrap(target));
        js::setElement(m_context, result, 1, js::newUint32(m_context, offset));
        return result;
    }
    case kSelectionBoundary: {
        if (count < 4 || !node || node->type != LXB_DOM_NODE_TYPE_TEXT)
            return js::kUndefined;
        u32 offset;
        if (js::toUint32(m_context, &offset, arguments[1]) < 0)
            return js::kException;
        const auto* textNode = lxb_dom_interface_character_data(node);
        Vector<u16, Pool::Script> characters;
        Utf16Sink<Pool::Script> sink(characters);
        Utf8Decoder decoder;
        const auto& data = textNode->data;
        if (data.length)
            decoder.decode(data.data, data.length, sink);
        decoder.finish(sink);
        const bool forward = js::toBool(m_context, arguments[2]) > 0;
        const bool word = js::toBool(m_context, arguments[3]) > 0;
        const auto boundary = word ? forward ? &text::nextWordBoundary : &text::previousWordBoundary
                                   : forward ? &text::nextGraphemeBoundary : &text::previousGraphemeBoundary;
        return js::newUint32(m_context, boundary(characters.data(), characters.size(), offset));
    }
    case kRenderingTick:
        return js::newFloat64(m_context, (static_cast<double>(m_host->scriptRenderingTick()) - m_timeOrigin) / 1000.0);
    case kAnimationPseudo: {
        Vector<char> textValue;
        if (!text(first, textValue))
            return js::kException;
        auto value = StringView(textValue.data(), textValue.size());
        const bool legacy = !value.startsWith("::") && (value.equalsIgnoringAsciiCase(":before")
            || value.equalsIgnoringAsciiCase(":after") || value.equalsIgnoringAsciiCase(":first-line") || value.equalsIgnoringAsciiCase(":first-letter"));
        if (!legacy && !value.startsWith("::"))
            return js::kNull;
        value = value.substring(legacy ? 1 : 2);
        const auto type = css::pseudoElementForName(value);
        if (type == css::PseudoElement::None)
            return js::kNull;
        const auto name = css::pseudoElementName(type);
        Vector<char> result;
        result.append("::", 2);
        result.append(name.data(), name.length());
        return string(StringView(result.data(), result.size()));
    }
    case kCommitAnimation: {
        u32 id;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        Arena arena(Pool::Script, 512);
        Vector<style::AnimationStyleValue, Pool::Script> properties;
        const auto result = m_host->scriptCommitAnimation(id, properties, arena);
        if (result == 1)
            return js::throwDOMException(m_context, "NoModificationAllowedError", "The animation target cannot have an inline style");
        if (result == 2)
            return js::throwDOMException(m_context, "InvalidStateError", "The animation target is not rendered");
        js::Value output = js::newArray(m_context);
        for (u32 index = 0; index < properties.size(); ++index) {
            js::Value pair = js::newArray(m_context);
            js::setElement(m_context, pair, 0, string(properties[index].name));
            js::setElement(m_context, pair, 1, string(properties[index].value));
            js::setElement(m_context, output, index, pair);
        }
        return output;
    }
    case kCreateAnimation:
        return js::newUint32(m_context, m_host->scriptCreateAnimation());
    case kAnimationKeyframes: {
        u32 id;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        Arena arena(Pool::Script, 512);
        Vector<style::AnimationFrameInput, Pool::Script> frames;
        m_host->scriptAnimationKeyframes(id, frames, arena);
        js::Value result = js::newArray(m_context);
        for (u32 index = 0; index < frames.size(); ++index) {
            js::Value frame = js::newArray(m_context);
            js::setElement(m_context, frame, 0, js::newFloat64(m_context, frames[index].offset));
            js::setElement(m_context, frame, 1, string(frames[index].declarations));
            js::setElement(m_context, result, index, frame);
        }
        return result;
    }
    case kConfigureAnimation: {
        if (count < 12)
            return js::kFalse;
        u32 id;
        if (js::toUint32(m_context, &id, first) < 0)
            return js::kException;
        auto* target = unwrap(arguments[1]);
        double values[5];
        for (u32 index = 0; index < 5; ++index) {
            if (js::toFloat64(m_context, &values[index], arguments[index + 2]) < 0)
                return js::kException;
        }
        Vector<char> direction, fill, easing, composition, pseudo;
        if (!text(arguments[7], direction) || !text(arguments[8], fill) || !text(arguments[9], easing)
            || !text(arguments[10], composition) || !text(arguments[11], pseudo))
            return js::kException;
        auto view = [](const Vector<char>& value) { return StringView(value.data(), value.size()); };
        style::AnimationTiming timing {
            values[0], values[1], values[3], css::lookupKeyword(view(direction)), css::lookupKeyword(view(fill)),
            false, values[2], values[4]
        };
        Arena arena(Pool::Script, 512);
        Vector<style::AnimationFrameInput, Pool::Script> frames;
        const bool replace = count > 12 && !js::isNull(arguments[12]);
        if (replace) {
            js::Value array = arguments[12];
            js::Value length = js::property(m_context, array, "length");
            u32 number;
            const int valid = js::toUint32(m_context, &number, length);
            if (valid < 0)
                return js::kException;
            for (u32 index = 0; index < number; ++index) {
                js::Value frame = js::element(m_context, array, index);
                js::Value start = js::element(m_context, frame, 0);
                js::Value declarations = js::element(m_context, frame, 1);
                js::Value composite = js::element(m_context, frame, 2);
                Vector<char> composition;
                const bool validComposition = text(composite, composition);
                double offset;
                Vector<char> data;
                const bool read = js::toFloat64(m_context, &offset, start) == 0 && text(declarations, data);
                if (!read || !validComposition)
                    return js::kException;
                frames.push({ offset, StringView(arena.copyString(data.data(), data.size()), data.size()),
                    css::lookupKeyword(StringView(composition.data(), composition.size())) });
            }
        }
        return js::newBool(m_context, m_host->scriptConfigureAnimation(id, dom::isElement(target) ? dom::asElement(target) : nullptr,
            timing, view(easing), view(composition), view(pseudo), frames.data(), static_cast<u32>(frames.size()), replace, count > 13 && js::toBool(m_context, arguments[13]) > 0));
    }
    case kAnimations: {
        Vector<u32, Pool::Script> ids;
        m_host->scriptAnimations(node, count > 1 && js::toBool(m_context, arguments[1]) > 0, ids);
        js::Value result = js::newArray(m_context);
        for (u32 index = 0; index < ids.size(); ++index)
            js::setElement(m_context, result, index, js::newUint32(m_context, ids[index]));
        return result;
    }
    case kAnimation: {
        u32 id = 0, code = 0;
        if (js::toUint32(m_context, &id, first) < 0 || (count > 1 && js::toUint32(m_context, &code, arguments[1]) < 0))
            return js::kException;
        if (code > static_cast<u32>(style::AnimationAction::Persist))
            return js::kFalse;
        const auto action = static_cast<style::AnimationAction>(code);
        if (action != style::AnimationAction::Read) {
            double number = __builtin_nan("");
            if (count > 2 && !js::isNull(arguments[2]) && js::toFloat64(m_context, &number, arguments[2]) < 0)
                return js::kException;
            auto* target = count > 3 ? unwrap(arguments[3]) : nullptr;
            if (action == style::AnimationAction::StartTime && !isnan(number))
                number += (static_cast<double>(m_timeOrigin) - m_host->scriptNavigationTiming().start) / 1000.0;
            return js::newBool(m_context, m_host->scriptAnimationAction(id, action, number, dom::isElement(target) ? dom::asElement(target) : nullptr));
        }
        const auto time = [&](double n) { return __builtin_isnan(n) ? js::kNull : js::newFloat64(m_context, n); };
        style::AnimationInfo info;
        if (!m_host->scriptAnimationInfo(id, info))
            return js::kNull;
        const double start = info.start - m_timeOrigin / 1000.0;
        StringView pseudo;
        switch (info.pseudo) {
        case css::PseudoElement::Before: pseudo = "::before"; break;
        case css::PseudoElement::After: pseudo = "::after"; break;
        case css::PseudoElement::Marker: pseudo = "::marker"; break;
        case css::PseudoElement::Backdrop: pseudo = "::backdrop"; break;
        default: break;
        }
        js::Value result = js::newArray(m_context);
        js::Value values[] {
            string(info.name), info.target ? wrap(dom::asNode(info.target)) : js::kNull, time(info.time), time(start),
            time(info.rate), js::newUint32(m_context, static_cast<u32>(info.state)), js::newBool(m_context, info.hasTimeline),
            js::newBool(m_context, info.hasEffect), time(info.timing.duration), time(info.timing.delay), time(info.timing.endDelay),
            time(info.timing.iterations), time(info.timing.iterationStart), string(css::keywordName(info.timing.direction)),
            string(css::keywordName(info.timing.fill)), string(pseudo), js::newBool(m_context, info.transition), time(info.progress), time(info.iteration), js::newUint32(m_context, info.replaceState),
            js::newUint32(m_context, info.pendingEvents), js::newBool(m_context, info.reportedFinished)
        };
        for (u32 index = 0; index < sizeof(values) / sizeof(*values); ++index)
            js::setElement(m_context, result, index, values[index]);
        return result;
    }
    case kRegisterProperty: {
        Vector<char> name, syntax, initial;
        if (count < 4 || !text(arguments[0], name) || !text(arguments[1], syntax) || (!js::isNull(arguments[3]) && !text(arguments[3], initial)))
            return js::kException;
        const StringView value(initial.data(), initial.size());
        return js::newUint32(m_context, m_host->scriptRegisterProperty(StringView(name.data(), name.size()), StringView(syntax.data(), syntax.size()),
            js::toBool(m_context, arguments[2]) > 0, js::isNull(arguments[3]) ? nullptr : &value));
    }
    case kComputedStyle: {
        if (!node || !dom::isElement(node) || count < 2)
            return js::newString(m_context, "");
        Vector<char> property;
        if (!text(arguments[1], property))
            return js::kException;
        Vector<char> value, pseudo;
        if (count > 2 && !text(arguments[2], pseudo))
            return js::kException;
        m_host->scriptComputedStyle(dom::asElement(node), StringView(property.data(), property.size()), StringView(pseudo.data(), pseudo.size()), value);
        return js::newStringLen(m_context, value.data(), value.size());
    }
    case kScrollTo: {
        double x = 0;
        double y = 0;
        u32 behavior = 0;
        if (js::toFloat64(m_context, &x, first) < 0 || (count > 1 && js::toFloat64(m_context, &y, arguments[1]) < 0)
            || (count > 2 && js::toUint32(m_context, &behavior, arguments[2]) < 0))
            return js::kException;
        const bool directed = count > 3 && js::toBool(m_context, arguments[3]) > 0;
        m_host->scriptScrollTo(static_cast<float>(x), static_cast<float>(y), static_cast<ScrollBehavior>(behavior), directed);
        return js::kUndefined;
    }
    case kDialog: {
        i32 kind = 0;
        js::toInt32(m_context, &kind, first);
        if (kind < 0 || kind > static_cast<i32>(DialogKind::OfferCopy))
            return js::kUndefined;
        Vector<char> message;
        Vector<char> fallback;
        if ((count > 1 && !text(arguments[1], message)) || (count > 2 && !text(arguments[2], fallback)))
            return js::kException;
        Vector<char> answer;
        u64 started = platform::monotonicMilliseconds();
        bool accepted = m_host->scriptDialog(static_cast<DialogKind>(kind), StringView(message.data(), message.size()), StringView(fallback.data(), fallback.size()), answer);
        m_runtime.extendDeadline(platform::monotonicMilliseconds() - started);
        if (static_cast<DialogKind>(kind) == DialogKind::Prompt || static_cast<DialogKind>(kind) == DialogKind::Paste)
            return accepted ? js::newStringLen(m_context, answer.data(), answer.size()) : js::kNull;
        return js::newBool(m_context, accepted);
    }
    case kScrollPosition: {
        float x = 0;
        float y = 0;
        m_host->scriptScrollPosition(x, y);
        js::Value result = js::newArray(m_context);
        js::setElement(m_context, result, 0, js::newFloat64(m_context, x));
        js::setElement(m_context, result, 1, js::newFloat64(m_context, y));
        return result;
    }
    case kElementScrollPosition: {
        float x = 0, y = 0;
        if (dom::isElement(node) && ownerDocument(node) == document.root())
            m_host->scriptElementScrollPosition(dom::asElement(node), x, y);
        js::Value values[] { js::newFloat64(m_context, x), js::newFloat64(m_context, y) };
        return js::newArrayFrom(m_context, 2, values);
    }
    case kElementScrollTo: {
        double x, y;
        u32 behavior = 0;
        if (!dom::isElement(node) || count < 3 || ownerDocument(node) != document.root())
            return js::kUndefined;
        if (js::toFloat64(m_context, &x, arguments[1]) < 0 || js::toFloat64(m_context, &y, arguments[2]) < 0
            || (count > 3 && js::toUint32(m_context, &behavior, arguments[3]) < 0))
            return js::kException;
        const bool directed = count > 5 && js::toBool(m_context, arguments[5]) > 0;
        const auto position = m_host->scriptElementScrollTo(dom::asElement(node), static_cast<float>(x), static_cast<float>(y), static_cast<ScrollBehavior>(behavior), directed);
        if (count > 4 && js::toBool(m_context, arguments[4]) > 0) {
            js::Value values[] { js::newFloat64(m_context, position.x), js::newFloat64(m_context, position.y) };
            return js::newArrayFrom(m_context, 2, values);
        }
        return js::kUndefined;
    }
    case kScrollPortRect: {
        if (!dom::isElement(node) || count < 6 || ownerDocument(node) != document.root())
            return js::kNull;
        double values[4];
        for (int index = 0; index < 4; ++index) {
            if (js::toFloat64(m_context, &values[index], arguments[index + 1]) < 0)
                return js::kException;
        }
        PlaneRect rect { static_cast<float>(values[0]), static_cast<float>(values[1]), static_cast<float>(values[2]), static_cast<float>(values[3]) };
        if (!m_host->scriptScrollPortRect(dom::asElement(node), rect, js::toBool(m_context, arguments[5]) > 0))
            return js::kNull;
        js::Value result[] { js::newFloat64(m_context, rect.x), js::newFloat64(m_context, rect.y),
            js::newFloat64(m_context, rect.width), js::newFloat64(m_context, rect.height) };
        return js::newArrayFrom(m_context, 4, result);
    }
    case kReveal: {
        u32 values[4] {};
        for (int index = 0; index < 4 && index + 1 < count; ++index) {
            if (js::toUint32(m_context, &values[index], arguments[index + 1]) < 0)
                return js::kException;
        }
        if (!dom::isElement(node) || ownerDocument(node) != document.root() || values[0] > static_cast<u32>(ScrollAlignment::CenterIfNeeded)
            || values[1] > static_cast<u32>(ScrollAlignment::CenterIfNeeded) || values[2] > static_cast<u32>(ScrollBehavior::Smooth))
            return js::kUndefined;
        RevealOptions options;
        options.block = static_cast<ScrollAlignment>(values[0]);
        options.inlineAxis = static_cast<ScrollAlignment>(values[1]);
        options.behavior = static_cast<ScrollBehavior>(values[2]);
        options.nearestContainer = values[3] != 0;
        m_host->scriptReveal(dom::asElement(node), options);
        return js::kUndefined;
    }
    case kOffsetParent: {
        auto* parent = dom::isElement(node) && ownerDocument(node) == document.root() ?
            m_host->scriptOffsetParent(dom::asElement(node)) : nullptr;
        return parent ? wrap(dom::asNode(parent)) : js::kNull;
    }
    case kImageState: {
        ImageMetrics metrics { 0, 0, ImageState::Broken, StringView() };
        if (node && dom::isElement(node) && !m_host->scriptImage(dom::asElement(node), metrics))
            metrics = ImageMetrics { 0, 0, ImageState::Broken, StringView() };
        js::Value result = js::newArray(m_context);
        js::setElement(m_context, result, 0, js::newUint32(m_context, metrics.width));
        js::setElement(m_context, result, 1, js::newUint32(m_context, metrics.height));
        js::setElement(m_context, result, 2, js::newInt32(m_context, static_cast<i32>(metrics.state)));
        js::setElement(m_context, result, 3, string(metrics.source));
        return result;
    }
    case kSubmit: {
        Vector<char> address, target, policy, body, type;
        if (count < 6 || !text(first, address) || !text(arguments[1], target) || !text(arguments[2], policy) || !text(arguments[5], type))
            return js::kException;
        const bool post = !js::isNull(arguments[4]);
        size_t length = 0;
        const u8* bytes = post ? js::arrayBufferBytes(m_context, &length, arguments[4]) : nullptr;
        if (post && !bytes) {
            js::takeException(m_context);
            if (!text(arguments[4], body))
                return js::kException;
            bytes = reinterpret_cast<const u8*>(body.data());
            length = body.size();
        }
        net::Url url;
        if (!net::Url::parse(StringView(address.data(), address.size()), &m_host->scriptBaseUrl(), url))
            return js::kUndefined;
        const FormBody form { StringView(reinterpret_cast<const char*>(bytes), length), StringView(type.data(), type.size()) };
        u32 id;
        m_host->scriptOpenWindow(StringView(target.data(), target.size()), &url, id, m_host->scriptHasUserActivation(),
            StringView(policy.data(), policy.size()), nullptr, js::toBool(m_context, arguments[3]) > 0, post ? &form : nullptr);
        return js::kUndefined;
    }
    case kSelectOptions: {
        js::Value result = js::newArray(m_context);
        u32 index = 0;
        for (dom::Element* option = dom::isElement(node) ? dom::nextOption(dom::asElement(node), nullptr) : nullptr; option;
            option = dom::nextOption(dom::asElement(node), option))
            js::setElement(m_context, result, index++, wrap(dom::asNode(option)));
        return result;
    }
    case kSelectedOption: {
        dom::Element* option = dom::isElement(node) ? dom::selectedOption(dom::asElement(node)) : nullptr;
        return option ? wrap(dom::asNode(option)) : js::kNull;
    }
    case kChildText: {
        Vector<char> value;
        for (auto* child = node ? node->first_child : nullptr; child; child = child->next) {
            if (child->type == LXB_DOM_NODE_TYPE_TEXT || child->type == LXB_DOM_NODE_TYPE_CDATA_SECTION) {
                const auto& data = reinterpret_cast<lxb_dom_character_data_t*>(child)->data;
                value.append(reinterpret_cast<const char*>(data.data), data.length);
            }
        }
        return string(StringView(value.data(), value.size()));
    }
    case kOutputEncoding: {
        Vector<char> labels;
        if (!text(first, labels))
            return js::kException;
        return string(net::outputEncodingName(labels.isEmpty() ? document.encodingName() : StringView(labels.data(), labels.size())));
    }
    case kLoadStreams:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::StreamLibrary, count, arguments);
    case kRunMicrotasks:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::RunMicrotasks, count, arguments);
    case kCompressor:
        return webData(m_context, m_runtime.classId(ScriptClass::Compression), WebDataOperation::Compressor, count, arguments);
    case kCompress:
        return webData(m_context, m_runtime.classId(ScriptClass::Compression), WebDataOperation::Compress, count, arguments);
    case kDefineLazy:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::DefineLazy, count, arguments);
    case kEncodeText:
        return webData(m_context, m_runtime.classId(ScriptClass::TextDecoder), WebDataOperation::EncodeText, count, arguments);
    default:
        return js::kUndefined;
    }
}

}
