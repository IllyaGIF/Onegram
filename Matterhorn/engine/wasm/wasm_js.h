#pragma once

struct JSContext;
struct JSRuntime;

namespace mh::wasm {

void registerRuntimeClasses(JSRuntime* runtime);
void unregisterRuntimeClasses(JSRuntime* runtime);
bool installWebAssembly(JSContext* context);

}
