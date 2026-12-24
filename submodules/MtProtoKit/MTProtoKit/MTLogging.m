#define ONEGRAM_LOG_IMPLEMENTATION 1


#import "MTLogging.h"

static void (*loggingFunction)(NSString *, va_list args) = NULL;
static bool OGMTLogSwitch = true;

#undef MTLogEnabled
#undef MTLog
bool MTLogEnabled() {
    return OGDiagnosticsEnabled() && loggingFunction != NULL && OGMTLogSwitch;
}

void MTLog(NSString *format, ...) {
    if (!MTLogEnabled())
        return;
    va_list L;
    va_start(L, format);
    if (loggingFunction != NULL) {
        loggingFunction(format, L);
    }
    va_end(L);
}

void MTLogSetLoggingFunction(void (*function)(NSString *, va_list args)) {
    loggingFunction = function;
}

void MTLogSetEnabled(bool enabled) {
    OGMTLogSwitch = enabled;
}
