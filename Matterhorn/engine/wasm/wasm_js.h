#pragma once

#include "js/js.h"


namespace mh::wasm {

void registerRuntimeClasses(js::Runtime* runtime);
void unregisterRuntimeClasses(js::Runtime* runtime);
bool installWebAssembly(js::Context* context);

}
