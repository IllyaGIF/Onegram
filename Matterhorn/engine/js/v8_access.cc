#include "js/v8_access.h"

#include "src/api/api-inl.h"
#include "src/codegen/compilation-cache.h"
#include "src/execution/frames-inl.h"
#include "src/execution/isolate-inl.h"
#include "src/execution/microtask-queue.h"
#include "src/execution/protectors-inl.h"
#include "src/execution/vm-state-inl.h"
#include "src/handles/global-handles-inl.h"
#include "src/heap/factory-inl.h"
#include "src/heap/heap.h"
#include "src/heap/memory-pool.h"
#include "src/init/isolate-group.h"
#include "src/objects/embedder-data-slot-inl.h"
#include "src/objects/js-array-buffer-inl.h"
#include "src/objects/js-array-inl.h"
#include "src/objects/js-function-inl.h"
#include "src/objects/js-objects-inl.h"
#include "src/objects/script-inl.h"
#include "src/objects/shared-function-info-inl.h"
#include "src/zone/accounting-allocator.h"

namespace mh::js::access {

namespace i = v8::internal;

v8::Local<v8::Context> callingContext(v8::Isolate* isolate, v8::Local<v8::Context> skip)
{
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    i::Handle<i::NativeContext> ignored;
    if (!skip.IsEmpty())
        ignored = v8::Utils::OpenHandle(*skip);
    for (i::JavaScriptStackFrameIterator frames(internal); !frames.done(); frames.Advance()) {
        i::Tagged<i::JSFunction> function = frames.frame()->function();
        if (!IsScript(function->shared()->script()))
            continue;
        i::Tagged<i::NativeContext> realm = function->native_context();
        if (ignored.is_null() || realm != *ignored)
            return v8::Utils::ToLocal(i::handle(realm, internal));
    }
    return {};
}

bool isRunningScript(v8::Isolate* isolate)
{
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    i::DisallowGarbageCollection stable;
    std::vector<i::Tagged<i::SharedFunctionInfo>> functions;
    for (i::JavaScriptStackFrameIterator frames(internal); !frames.done(); frames.Advance()) {
        if (!frames.frame()->is_optimized()) {
            if (frames.frame()->function()->shared()->IsSubjectToDebugging())
                return true;
            continue;
        }
        functions.clear();
        frames.frame()->GetFunctions(&functions);
        for (i::Tagged<i::SharedFunctionInfo> function : functions) {
            if (function->IsSubjectToDebugging())
                return true;
        }
    }
    return false;
}

v8::Local<v8::Context> entryContext(v8::Isolate* isolate)
{
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    i::Handle<i::NativeContext> entry;
    for (i::JavaScriptStackFrameIterator frames(internal); !frames.done(); frames.Advance()) {
        i::Tagged<i::JSFunction> function = frames.frame()->function();
        if (IsScript(function->shared()->script()))
            entry = i::handle(function->native_context(), internal);
    }
    if (entry.is_null())
        return {};
    return v8::Utils::ToLocal(entry);
}

v8::Maybe<bool> preventExtensions(v8::Local<v8::Context> context, v8::Local<v8::Object> target)
{
    auto* internal = reinterpret_cast<i::Isolate*>(v8::Isolate::GetCurrent());
    i::HandleScope handles(internal);
    v8::CallDepthScope<true> depth(internal, context);
    i::VMState<v8::OTHER> state(internal);
    return i::JSReceiver::PreventExtensions(internal, v8::Utils::OpenHandle(*target), i::kDontThrow);
}

void discardMicrotasks(v8::Local<v8::Context> context)
{
    auto* internal = reinterpret_cast<i::Isolate*>(v8::Isolate::GetCurrent());
    v8::Utils::OpenHandle(*context)->native_context()->set_microtask_queue(internal, nullptr);
}

bool hasMicrotasks(v8::Isolate* isolate)
{
    return reinterpret_cast<i::Isolate*>(isolate)->default_microtask_queue()->size() != 0;
}

void releaseCompilerMemory() { i::AccountingAllocator::ReleaseSpareSegments(); }

void cancelConcurrentCompilation(v8::Isolate* isolate)
{
    reinterpret_cast<i::Isolate*>(isolate)->AbortConcurrentOptimization(i::BlockingBehavior::kBlock);
}

void collectKeepingScripts(v8::Isolate* isolate)
{
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    internal->AbortConcurrentOptimization(i::BlockingBehavior::kDontBlock);
    internal->ClearSerializerData();
    if (auto* pool = i::IsolateGroup::current()->memory_pool())
        pool->ReleaseImmediately(internal);
    internal->heap()->CollectAllGarbage(i::GCFlag::kReduceMemoryFootprint, i::GarbageCollectionReason::kMemoryPressure, v8::kGCCallbackFlagCollectAllAvailableGarbage);
}

void shrinkYoungGeneration(v8::Isolate* isolate, unsigned long capacity)
{
    auto* heap = reinterpret_cast<i::Isolate*>(isolate)->heap();
    if (heap->NewSpaceCapacity() > capacity)
        heap->ReduceNewSpaceSizeForTesting();
}

void discardCompiledScripts(v8::Isolate* isolate)
{
    reinterpret_cast<i::Isolate*>(isolate)->compilation_cache()->Clear();
}

static bool arrayElement(i::Tagged<i::Object> value, unsigned index, i::Tagged<i::JSArray>* array)
{
    if (!IsJSArray(value))
        return false;
    *array = i::Cast<i::JSArray>(value);
    return index < static_cast<unsigned>((*array)->elements()->length()) && IsSmi((*array)->length())
        && index < static_cast<unsigned>(i::Smi::ToInt((*array)->length()));
}

v8::Local<v8::Value> fastElement(v8::Isolate* isolate, v8::Local<v8::Value> value, unsigned index)
{
    i::Tagged<i::JSArray> array;
    if (!arrayElement(*v8::Utils::OpenHandle(*value), index, &array) || !i::IsSmiOrObjectElementsKind(array->GetElementsKind()))
        return {};
    i::Tagged<i::Object> found = i::Cast<i::FixedArray>(array->elements())->get(static_cast<int>(index));
    if (IsTheHole(found))
        return {};
    return v8::Utils::ToLocal(i::handle(found, reinterpret_cast<i::Isolate*>(isolate)));
}

bool fastElementNumber(v8::Local<v8::Value> value, unsigned index, double* output)
{
    i::Tagged<i::JSArray> array;
    if (!arrayElement(*v8::Utils::OpenHandle(*value), index, &array))
        return false;
    const auto kind = array->GetElementsKind();
    if (i::IsDoubleElementsKind(kind)) {
        i::Tagged<i::FixedDoubleArray> numbers = i::Cast<i::FixedDoubleArray>(array->elements());
        if (numbers->is_the_hole(static_cast<int>(index)))
            return false;
        *output = numbers->get_scalar(static_cast<int>(index));
        return true;
    }
    if (!i::IsSmiOrObjectElementsKind(kind))
        return false;
    i::Tagged<i::Object> found = i::Cast<i::FixedArray>(array->elements())->get(static_cast<int>(index));
    if (!IsNumber(found))
        return false;
    *output = i::Object::NumberValue(found);
    return true;
}

int fastNumberCount(v8::Local<v8::Value> value)
{
    i::Tagged<i::Object> found = *v8::Utils::OpenHandle(*value);
    if (!IsJSArray(found))
        return -1;
    i::Tagged<i::JSArray> array = i::Cast<i::JSArray>(found);
    if (!IsSmi(array->length()))
        return -1;
    const int length = i::Smi::ToInt(array->length());
    return length <= static_cast<int>(array->elements()->length().value()) ? length : -1;
}

bool fastNumbers(v8::Local<v8::Value> value, int count, double* output)
{
    i::Tagged<i::JSArray> array = i::Cast<i::JSArray>(*v8::Utils::OpenHandle(*value));
    const auto kind = array->GetElementsKind();
    if (!count)
        return true;
    if (i::IsDoubleElementsKind(kind)) {
        i::Tagged<i::FixedDoubleArray> numbers = i::Cast<i::FixedDoubleArray>(array->elements());
        for (int index = 0; index < count; ++index) {
            if (numbers->is_the_hole(index))
                return false;
            output[index] = numbers->get_scalar(index);
        }
        return true;
    }
    if (!i::IsSmiOrObjectElementsKind(kind))
        return false;
    i::Tagged<i::FixedArray> elements = i::Cast<i::FixedArray>(array->elements());
    for (int index = 0; index < count; ++index) {
        i::Tagged<i::Object> found = elements->get(index);
        if (!IsNumber(found))
            return false;
        output[index] = i::Object::NumberValue(found);
    }
    return true;
}

bool fastSetElement(v8::Isolate* isolate, v8::Local<v8::Value> value, unsigned index, v8::Local<v8::Value> element)
{
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    i::Handle<i::Object> target = v8::Utils::OpenHandle(*value);
    if (!IsJSArray(*target))
        return false;
    i::Handle<i::JSArray> array = i::Cast<i::JSArray>(target);
    if (!i::IsSmiOrObjectElementsKind(array->GetElementsKind()) || !array->map()->is_extensible() || !IsSmi(array->length())
        || index != static_cast<unsigned>(i::Smi::ToInt(array->length())) || index > 65535
        || !i::Protectors::IsNoElementsIntact(internal) || i::JSArray::HasReadOnlyLength(array)
        || !IsJSArray(array->map()->prototype())
        || !internal->IsInCreationContext(i::Cast<i::JSObject>(array->map()->prototype()), i::Context::INITIAL_ARRAY_PROTOTYPE_INDEX))
        return false;
    return i::JSObject::AddDataElement(internal, array, index, v8::Utils::OpenHandle(*element), i::NONE).FromMaybe(false);
}

const unsigned char* asciiContent(v8::Isolate* isolate, v8::Local<v8::String> value, int* length)
{
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    i::Handle<i::String> text = i::String::Flatten(internal, v8::Utils::OpenHandle(*value));
    i::DisallowGarbageCollection still;
    const i::String::FlatContent content = text->GetFlatContent(still);
    if (!content.IsOneByte())
        return nullptr;
    const auto bytes = content.ToOneByteVector();
    if (static_cast<int>(i::NonAsciiStart(bytes.begin(), bytes.length())) != bytes.length())
        return nullptr;
    *length = bytes.length();
    return bytes.begin();
}

v8::Local<v8::Object> fastInstance(v8::Isolate* isolate, v8::Local<v8::Function> constructor)
{
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    i::Handle<i::JSReceiver> receiver = v8::Utils::OpenHandle(*constructor);
    if (!IsJSFunction(*receiver) || !i::Cast<i::JSFunction>(*receiver)->has_initial_map())
        return {};
    i::Handle<i::Map> map(i::Cast<i::JSFunction>(*receiver)->initial_map(), internal);
    const auto kind = i::IsJSApiWrapperObjectMap(*map) ? i::NewJSObjectType::kMaybeEmbedderFieldsAndApiWrapper : i::NewJSObjectType::kNoEmbedderFieldsAndNoApiWrapper;
    return v8::Utils::ToLocal(internal->factory()->NewJSObjectFromMap(map, i::AllocationType::kYoung, {}, kind));
}

static_assert(!COMPRESS_POINTERS_BOOL && i::EmbedderDataSlot::kTaggedPayloadOffset == 0);

static bool isTemplateObject(i::Tagged<i::Map> map) { return i::Internals::CanHaveInternalField(map->instance_type()); }

static i::Tagged<i::Object> templateField(i::Tagged<i::JSObject> object, int field)
{
    return i::Tagged<i::Object>(v8::base::AsAtomicWord::Relaxed_Load(reinterpret_cast<i::Address*>(
        object.address() + i::JSAPIObjectWithEmbedderSlots::kHeaderSize + field * i::kEmbedderDataSlotSize)));
}

static void* storedPointer(i::Tagged<i::Object> stored) { return IsSmi(stored) ? reinterpret_cast<void*>(stored.ptr()) : nullptr; }

static void storePointer(i::EmbedderDataSlot slot, void* pointer)
{
    const auto address = reinterpret_cast<i::Address>(pointer);
    CHECK(HAS_SMI_TAG(address));
    slot.store_smi(i::Tagged<i::Smi>(address));
}

void* internalPointer(v8::Local<v8::Object> target, int field)
{
    i::DisallowGarbageCollection still;
    const i::Tagged<i::JSObject> object = i::Cast<i::JSObject>(*v8::Utils::OpenHandle(*target));
    return storedPointer(isTemplateObject(object->map()) ? templateField(object, field) : i::EmbedderDataSlot(object, field).load_tagged());
}

void setInternalPointer(v8::Local<v8::Object> target, int field, void* pointer)
{
    i::DisallowGarbageCollection still;
    storePointer(i::EmbedderDataSlot(i::Cast<i::JSObject>(*v8::Utils::OpenHandle(*target)), field), pointer);
}

void* contextPointer(v8::Local<v8::Context> context, int field)
{
    i::DisallowGarbageCollection still;
    return storedPointer(i::EmbedderDataSlot(i::Cast<i::EmbedderDataArray>(v8::Utils::OpenHandle(*context)->embedder_data()), field).load_tagged());
}

void setContextPointer(v8::Local<v8::Context> context, int field, void* pointer)
{
    i::DisallowGarbageCollection still;
    storePointer(i::EmbedderDataSlot(i::Cast<i::EmbedderDataArray>(v8::Utils::OpenHandle(*context)->embedder_data()), field), pointer);
}

void setInternalPointers(v8::Isolate*, v8::Local<v8::Object> target, int count, void* const* pointers)
{
    i::DisallowGarbageCollection still;
    i::Tagged<i::JSObject> object = i::Cast<i::JSObject>(*v8::Utils::OpenHandle(*target));
    if (!isTemplateObject(object->map())) {
        for (int index = 0; index < count; ++index)
            storePointer(i::EmbedderDataSlot(object, index), pointers[index]);
        return;
    }
    auto* fields = reinterpret_cast<i::Address*>(object.address() + i::JSAPIObjectWithEmbedderSlots::kHeaderSize);
    for (int index = 0; index < count; ++index) {
        const auto address = reinterpret_cast<i::Address>(pointers[index]);
        CHECK(HAS_SMI_TAG(address));
        v8::base::AsAtomicWord::Relaxed_Store(fields + index * i::kEmbedderDataSlotSizeInTaggedSlots, address);
        fields[index * i::kEmbedderDataSlotSizeInTaggedSlots + 1] = i::kNullAddress;
    }
}

bool internalPointers(v8::Local<v8::Value> value, int minimum, int first, void** firstPointer, int second, void** secondPointer)
{
    i::DisallowGarbageCollection still;
    i::Tagged<i::Object> found = *v8::Utils::OpenHandle(*value);
    if (!IsJSObject(found))
        return false;
    i::Tagged<i::JSObject> object = i::Cast<i::JSObject>(found);
    const i::Tagged<i::Map> map = object->map();
    const bool direct = isTemplateObject(map);
    const int count = direct ? (((map->instance_size() - i::JSAPIObjectWithEmbedderSlots::kHeaderSize) >> i::kTaggedSizeLog2) - map->GetInObjectProperties()) / i::kEmbedderDataSlotSizeInTaggedSlots
                             : object->GetEmbedderFieldCount();
    if (count < minimum)
        return false;
    const i::Tagged<i::Object> firstStored = direct ? templateField(object, first) : i::EmbedderDataSlot(object, first).load_tagged();
    const i::Tagged<i::Object> secondStored = direct ? templateField(object, second) : i::EmbedderDataSlot(object, second).load_tagged();
    if (!IsSmi(firstStored) || !IsSmi(secondStored))
        return false;
    *firstPointer = reinterpret_cast<void*>(firstStored.ptr());
    *secondPointer = reinterpret_cast<void*>(secondStored.ptr());
    return true;
}

v8::Local<v8::Object> anchoredInstance(v8::Isolate* isolate, v8::Local<v8::Function> constructor, int count, void* const* pointers, unsigned long& anchor)
{
    const auto created = fastInstance(isolate, constructor);
    if (created.IsEmpty())
        return {};
    setInternalPointers(isolate, created, count, pointers);
    auto* internal = reinterpret_cast<i::Isolate*>(isolate);
    anchor = reinterpret_cast<unsigned long>(internal->global_handles()->Create(*v8::Utils::OpenHandle(*created)).location());
    return created;
}

void setDetachable(v8::Local<v8::ArrayBuffer> buffer, bool detachable)
{
    v8::Utils::OpenHandle(*buffer)->set_is_detachable(detachable);
}

bool isWindow(v8::Local<v8::Value> value)
{
    return IsJSGlobalProxy(*v8::Utils::OpenHandle(*value));
}

bool canAccessWindow(v8::Local<v8::Context> context, v8::Local<v8::Object> window)
{
    const auto accessing = v8::Utils::OpenHandle(*context);
    auto* internal = reinterpret_cast<i::Isolate*>(v8::Isolate::GetCurrent());
    return internal->MayAccess(i::handle(accessing->native_context(), internal), i::Cast<i::JSObject>(v8::Utils::OpenHandle(*window)));
}

void fixPrototype(v8::Local<v8::Object> target)
{
    i::Handle<i::JSReceiver> receiver = v8::Utils::OpenHandle(*target);
    auto* isolate = reinterpret_cast<i::Isolate*>(v8::Isolate::GetCurrent());
    if (IsJSGlobalProxy(*receiver))
        receiver = i::handle(i::Cast<i::JSReceiver>(receiver->map()->prototype()), isolate);
    if (!IsJSObject(*receiver) || receiver->map()->is_immutable_proto())
        return;
    const auto shape = i::Map::TransitionToImmutableProto(isolate, i::handle(receiver->map(), isolate));
    i::JSObject::MigrateToMap(isolate, i::Cast<i::JSObject>(receiver), shape);
}

bool isUntouched(v8::Local<v8::Object> target, unsigned long& untouchedShape)
{
    i::DisallowGarbageCollection still;
    const i::Tagged<i::JSReceiver> receiver = *v8::Utils::OpenHandle(*target);
    const i::Tagged<i::Map> map = receiver->map();
    if (!i::InstanceTypeChecker::IsJSObject(map->instance_type()))
        return false;
    const i::Tagged<i::JSObject> object = i::Cast<i::JSObject>(receiver);
    const i::ReadOnlyRoots roots = i::GetReadOnlyRoots();
    if (object->elements() != roots.empty_fixed_array() || object->raw_properties_or_hash() != roots.empty_fixed_array())
        return false;
    if (map.ptr() == untouchedShape)
        return true;
    const i::Tagged<i::Object> constructor = map->GetConstructor();
    if (!IsJSFunction(constructor))
        return false;
    const i::Tagged<i::JSFunction> function = i::Cast<i::JSFunction>(constructor);
    if (!function->has_initial_map() || function->initial_map() != map)
        return false;
    untouchedShape = map.ptr();
    return true;
}

void markNative(v8::Local<v8::UnboundScript> script)
{
    auto shared = i::Cast<i::SharedFunctionInfo>(v8::Utils::OpenHandle(*script));
    i::Cast<i::Script>(shared->script())->set_type(i::Script::Type::kExtension);
}

}
