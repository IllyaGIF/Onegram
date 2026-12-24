.DELETE_ON_ERROR:

HOST_CC ?= cc
HOST_CXX ?= c++
HOST_DIR := $(BUILD_DIR)/host
HOST_SOURCES := $(shell cat third_party/quickjs.sources)
HOST_OBJECTS := $(addprefix $(HOST_DIR)/,$(addsuffix .o,$(HOST_SOURCES) engine/script/prelude.cpp tools/compile_builtins.cpp))
BUILTINS := $(BUILD_DIR)/generated/builtins.inc

.PHONY: builtins
builtins: $(BUILTINS)

$(BUILTINS): $(HOST_DIR)/compile_builtins
	@mkdir -p "$(@D)"
	"$<" > "$@"

$(HOST_DIR)/compile_builtins: $(HOST_OBJECTS) third_party/quickjs.sources
	$(HOST_CXX) $(HOST_OBJECTS) -lm -pthread -o "$@"

$(HOST_DIR)/%.c.o: %.c tools/builtins.mk
	@mkdir -p "$(@D)"
	$(HOST_CC) -std=gnu11 -O1 -MMD -MP -c "$<" -o "$@"

$(HOST_DIR)/%.cpp.o: %.cpp tools/builtins.mk
	@mkdir -p "$(@D)"
	$(HOST_CXX) -std=c++20 -Iengine -Ithird_party -MMD -MP -c "$<" -o "$@"

-include $(HOST_OBJECTS:.o=.d)
