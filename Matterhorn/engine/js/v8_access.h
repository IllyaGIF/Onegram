#pragma once

#include <v8.h>

namespace mh::js::access {

v8::Local<v8::Context> callingContext(v8::Isolate*, v8::Local<v8::Context> skip);
v8::Local<v8::Context> entryContext(v8::Isolate*);
bool isRunningScript(v8::Isolate*);
v8::Maybe<bool> preventExtensions(v8::Local<v8::Context>, v8::Local<v8::Object>);
void discardMicrotasks(v8::Local<v8::Context>);
bool hasMicrotasks(v8::Isolate*);
void markNative(v8::Local<v8::UnboundScript>);
void installUnicodeTables();
void collectKeepingScripts(v8::Isolate*);
void shrinkYoungGeneration(v8::Isolate*, unsigned long capacity);
void discardCompiledScripts(v8::Isolate*);
void releaseCompilerMemory();
void cancelConcurrentCompilation(v8::Isolate*);
v8::Local<v8::Value> fastElement(v8::Isolate*, v8::Local<v8::Value> array, unsigned index);
bool fastElementNumber(v8::Local<v8::Value> array, unsigned index, double* output);
int fastNumberCount(v8::Local<v8::Value> array);
bool fastNumbers(v8::Local<v8::Value> array, int count, double* output);
bool fastSetElement(v8::Isolate*, v8::Local<v8::Value> array, unsigned index, v8::Local<v8::Value> value);
const unsigned char* asciiContent(v8::Isolate*, v8::Local<v8::String>, int* length);
v8::Local<v8::Object> fastInstance(v8::Isolate*, v8::Local<v8::Function> constructor);
v8::Local<v8::Object> anchoredInstance(v8::Isolate*, v8::Local<v8::Function> constructor, int count, void* const* pointers, unsigned long& anchor);
void* internalPointer(v8::Local<v8::Object>, int field);
void setInternalPointer(v8::Local<v8::Object>, int field, void* pointer);
void* contextPointer(v8::Local<v8::Context>, int field);
void setContextPointer(v8::Local<v8::Context>, int field, void* pointer);
void setInternalPointers(v8::Isolate*, v8::Local<v8::Object>, int count, void* const* pointers);
bool internalPointers(v8::Local<v8::Value>, int minimum, int first, void** firstPointer, int second, void** secondPointer);
void setDetachable(v8::Local<v8::ArrayBuffer> buffer, bool detachable);
bool isWindow(v8::Local<v8::Value>);
bool canAccessWindow(v8::Local<v8::Context>, v8::Local<v8::Object> window);
void fixPrototype(v8::Local<v8::Object>);
bool isUntouched(v8::Local<v8::Object>, unsigned long& untouchedShape);

}
