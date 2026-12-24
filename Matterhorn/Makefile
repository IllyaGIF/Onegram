SHELL := /bin/sh
.DEFAULT_GOAL := all
.DELETE_ON_ERROR:

BUILD_DIR ?= build
ARCH ?= armv7
DEPLOYMENT ?= 4.3

ifeq ($(strip $(SDK)),)
$(error SDK must point to the iPhoneOS SDK)
endif
ifeq ($(strip $(TOOLCHAIN)),)
$(error TOOLCHAIN must point to the Apple cross toolchain)
endif

CLANG := $(TOOLCHAIN)/bin/clang
CLANGXX := $(TOOLCHAIN)/bin/clang++
MACHO_LINKER := $(TOOLCHAIN)/bin/ld

INCLUDE_DIRS := engine app third_party third_party/mbedtls/include third_party/zlib \
    third_party/brotli/include third_party/nghttp2/lib/includes third_party/lexbor/include \
    third_party/quickjs third_party/jpeg/src third_party/webp third_party/gif/include \
    third_party/freetype/include third_party/harfbuzz/src
DEFINITIONS := SPNG_STATIC Z_PREFIX NGHTTP2_STATICLIB HAVE_ARPA_INET_H HAVE_NETINET_IN_H \
    LEXBOR_STATIC= HAVE_FREETYPE
COMMON_FLAGS := -target $(ARCH)-apple-ios$(DEPLOYMENT) -isysroot "$(SDK)" -mthumb -O2 -fblocks \
    -Wall -Wextra -Werror $(addprefix -I,$(INCLUDE_DIRS)) $(addprefix -D,$(DEFINITIONS)) \
    '-DMBEDTLS_CONFIG_FILE="net/mbedtls_config.h"' \
    '-DFT_CONFIG_OPTIONS_H="text/freetype_options.h"' \
    '-DFT_CONFIG_MODULES_H="text/freetype_modules.h"' \
    '-DHB_CONFIG_OVERRIDE_H="text/harfbuzz_config.h"'
C_FLAGS := -std=gnu11 -Wno-unused-parameter -Wno-sign-compare -Wno-unused-function -Wno-implicit-fallthrough
CXX_FLAGS := -std=c++20 -fno-exceptions -fno-rtti -nostdinc++ -Wno-unused-parameter \
    -I"$(SDK)/usr/include/libxml2"

include tools/builtins.mk

SOURCE_LISTS := $(sort $(wildcard third_party/*.sources))
SOURCES := $(sort $(wildcard engine/*/*.cpp app/*.cpp app/*.mm) $(shell cat $(SOURCE_LISTS)))
SOURCES := $(filter-out engine/script/prelude.cpp,$(SOURCES))
OBJECTS := $(addprefix $(BUILD_DIR)/,$(addsuffix .o,$(SOURCES)))

$(BUILD_DIR)/engine/script/script_document.cpp.o: $(BUILTINS)
$(BUILD_DIR)/engine/script/script_document.cpp.o: SOURCE_FLAGS := -I"$(BUILD_DIR)/generated"

FREETYPE_OBJECTS := $(filter $(BUILD_DIR)/third_party/freetype/%,$(OBJECTS))
JPEG_OBJECTS := $(filter $(BUILD_DIR)/third_party/jpeg/%,$(OBJECTS))
HARFBUZZ_OBJECTS := $(filter $(BUILD_DIR)/third_party/harfbuzz/%,$(OBJECTS))
QUICKJS_OBJECTS := $(filter $(BUILD_DIR)/third_party/quickjs/%,$(OBJECTS))
$(FREETYPE_OBJECTS): SOURCE_FLAGS := -DFT2_BUILD_LIBRARY
$(JPEG_OBJECTS): SOURCE_FLAGS := -Ithird_party/jpeg/simd/arm
$(HARFBUZZ_OBJECTS): SOURCE_FLAGS := -isystem engine/stdlib -Wno-ambiguous-reversed-operator
$(QUICKJS_OBJECTS): SOURCE_FLAGS := -DNDEBUG

.PHONY: all
all: $(BUILD_DIR)/Matterhorn.o

$(BUILD_DIR)/Matterhorn.o: $(OBJECTS) $(SOURCE_LISTS) Makefile exports.txt
	$(file >$(BUILD_DIR)/objects.list,$(subst $(space),$(newline),$(OBJECTS)))
	"$(MACHO_LINKER)" -r -arch $(ARCH) -syslibroot "$(SDK)" -filelist "$(BUILD_DIR)/objects.list" \
	    -exported_symbols_list exports.txt -o "$@"

$(BUILD_DIR)/%.c.o: %.c Makefile
	@mkdir -p "$(@D)"
	"$(CLANG)" $(COMMON_FLAGS) $(C_FLAGS) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(BUILD_DIR)/%.cpp.o: %.cpp Makefile
	@mkdir -p "$(@D)"
	"$(CLANGXX)" $(COMMON_FLAGS) $(CXX_FLAGS) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(BUILD_DIR)/%.cc.o: %.cc Makefile
	@mkdir -p "$(@D)"
	"$(CLANGXX)" $(COMMON_FLAGS) $(CXX_FLAGS) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(BUILD_DIR)/%.mm.o: %.mm Makefile
	@mkdir -p "$(@D)"
	"$(CLANGXX)" $(COMMON_FLAGS) $(CXX_FLAGS) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

empty :=
space := $(empty) $(empty)
define newline


endef

-include $(OBJECTS:.o=.d)
