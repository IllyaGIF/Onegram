SHELL := /bin/sh
.DEFAULT_GOAL := all
.DELETE_ON_ERROR:

BUILD_DIR ?= build
ARCH ?= armv7
DEPLOYMENT ?= 4.3
SCRIPT_ENGINE ?= $(if $(filter armv6,$(ARCH)),quickjs,v8)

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
    third_party/jpeg/src third_party/webp third_party/gif/include \
    third_party/freetype/include third_party/harfbuzz/src
DEFINITIONS := SPNG_STATIC Z_PREFIX NGHTTP2_STATICLIB HAVE_ARPA_INET_H HAVE_NETINET_IN_H \
    LEXBOR_STATIC= HAVE_FREETYPE
INSTRUCTION_SET_armv6 := -marm -ffixed-r9 -Xclang -triple -Xclang armv6-apple-ios2.0.0 -Xclang -target-cpu -Xclang arm1176jzf-s
INSTRUCTION_SET_armv7 := -mthumb
SYSTEM_CLASSES_armv6 := -include app/armv6/system_classes.h
INSTRUCTION_SET := $(INSTRUCTION_SET_$(ARCH))
V8_DEPLOYMENT := $(if $(filter arm64,$(ARCH)),7.0,5.0)
LINK_TIME_FLAGS ?=
PROFILE_armv6 := tools/profile/armv6.profile
PROFILE := $(or $(PROFILE_$(ARCH)),tools/profile/engine.profile)
PROFILE_FLAGS_armv6 = $(PROFILE_FLAGS_armv7)
PROFILE_FLAGS_armv7 := -fprofile-use=$(PROFILE) -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date -Wno-backend-plugin
COMMON_FLAGS := -target $(ARCH)-apple-ios$(DEPLOYMENT) -isysroot "$(SDK)" $(INSTRUCTION_SET) -O2 $(LINK_TIME_FLAGS) -fblocks \
    -Wall -Wextra -Werror $(addprefix -I,$(INCLUDE_DIRS)) $(addprefix -D,$(DEFINITIONS)) \
    '-DMBEDTLS_CONFIG_FILE="net/mbedtls_config.h"' \
    '-DFT_CONFIG_OPTIONS_H="text/freetype_options.h"' \
    '-DFT_CONFIG_MODULES_H="text/freetype_modules.h"' \
    '-DHB_CONFIG_OVERRIDE_H="text/harfbuzz_config.h"'
C_FLAGS := -std=gnu11 -Wno-unused-parameter -Wno-sign-compare -Wno-unused-function -Wno-implicit-fallthrough
CXX_FLAGS := -std=c++20 -fno-exceptions -fno-rtti -nostdinc++ -Wno-unused-parameter \
    -I"$(SDK)/usr/include/libxml2"

SOURCE_LISTS := $(sort $(wildcard third_party/*.sources))
SOURCES := $(sort $(wildcard engine/*/*.cpp app/*.cpp app/*.mm)) $(if $(filter armv6,$(ARCH)),$(wildcard app/armv6/*.mm))
ifeq ($(SCRIPT_ENGINE),v8)
ifeq ($(wildcard $(V8_BUILD)/v8.mk),)
$(error V8 is missing: run tools/v8/build_v8.py and pass its v8 directory as V8_BUILD)
endif
include $(V8_BUILD)/v8.mk
SOURCE_LISTS := $(filter-out third_party/quickjs.sources,$(SOURCE_LISTS))
SOURCES := $(filter-out engine/js/quickjs_% engine/script/script_memory.cpp,$(SOURCES)) engine/js/v8_access.cc engine/js/v8_unicode.cc third_party/quickjs/libunicode.c
else
include tools/builtins.mk
SOURCES := $(filter-out engine/js/v8_%,$(SOURCES))
$(BUILD_DIR)/engine/js/quickjs_backend.cpp.o: $(BUILTINS)
$(BUILD_DIR)/engine/js/quickjs_backend.cpp.o: SOURCE_FLAGS := -I"$(BUILD_DIR)/generated"
endif
ifeq ($(ARCH),armv6)
SOURCE_LISTS := $(filter-out third_party/dav1d.sources,$(SOURCE_LISTS))
SOURCES := $(filter-out engine/image/avif%,$(SOURCES))
else
COMMON_FLAGS += -DMH_AVIF
AV1_ASSEMBLY := $(if $(filter arm64,$(ARCH)),third_party/dav1d/src/arm/64,third_party/dav1d/src/arm/32)
SOURCES += third_party/dav1d/src/arm/cpu.c $(filter-out %/util.S %_tmpl.S,$(wildcard $(AV1_ASSEMBLY)/*.S))
endif
SOURCES := $(sort $(SOURCES) $(shell cat $(SOURCE_LISTS)))
OBJECTS := $(addprefix $(BUILD_DIR)/,$(addsuffix .o,$(SOURCES)))
AV1_OBJECTS := $(filter $(BUILD_DIR)/third_party/dav1d/%,$(OBJECTS))
AV1_DEEP_OBJECTS := $(patsubst %_tmpl.c.o,%_tmpl.16.c.o,$(filter %_tmpl.c.o,$(AV1_OBJECTS)))
OBJECTS += $(AV1_DEEP_OBJECTS)

V8_FLAGS := -target $(ARCH)-apple-ios$(V8_DEPLOYMENT) -isysroot "$(SDK)" $(INSTRUCTION_SET) -O2 -Wall -Wextra -Werror -std=c++20 -fno-exceptions -fno-rtti \
    $(V8_CONFIGURATION) -Iengine -isystem "$(V8_SOURCE)/include"
$(BUILD_DIR)/engine/js/v8_backend.cpp.o: engine/js/v8_backend.cpp engine.mk
	@mkdir -p "$(@D)"
	"$(V8_COMPILER)" $(V8_FLAGS) -MMD -MP -c "$<" -o "$@"
$(BUILD_DIR)/engine/js/v8_%.cc.o: engine/js/v8_%.cc engine.mk
	@mkdir -p "$(@D)"
	"$(V8_COMPILER)" $(V8_FLAGS) -isystem "$(V8_SOURCE)" -isystem "$(V8_GENERATED)" -I. -MMD -MP -c "$<" -o "$@"

FREETYPE_OBJECTS := $(filter $(BUILD_DIR)/third_party/freetype/%,$(OBJECTS))
JPEG_OBJECTS := $(filter $(BUILD_DIR)/third_party/jpeg/%,$(OBJECTS))
HARFBUZZ_OBJECTS := $(filter $(BUILD_DIR)/third_party/harfbuzz/%,$(OBJECTS))
QUICKJS_OBJECTS := $(filter $(BUILD_DIR)/third_party/quickjs/%,$(OBJECTS))
$(FREETYPE_OBJECTS): SOURCE_FLAGS := -DFT2_BUILD_LIBRARY
$(JPEG_OBJECTS): SOURCE_FLAGS := -Ithird_party/jpeg/simd/arm
$(HARFBUZZ_OBJECTS): SOURCE_FLAGS := -isystem engine/stdlib -Wno-ambiguous-reversed-operator
$(QUICKJS_OBJECTS): SOURCE_FLAGS := -DNDEBUG
AV1_FLAGS := -Ithird_party/dav1d -Ithird_party/dav1d/include -Ithird_party/dav1d/include/dav1d -DNDEBUG -fno-stack-check
$(AV1_OBJECTS): SOURCE_FLAGS := $(AV1_FLAGS)
$(filter %_tmpl.c.o,$(AV1_OBJECTS)): SOURCE_FLAGS := $(AV1_FLAGS) -DBITDEPTH=8
$(AV1_DEEP_OBJECTS): SOURCE_FLAGS := $(AV1_FLAGS) -DBITDEPTH=16
$(filter $(BUILD_DIR)/app/%.mm.o,$(OBJECTS)): SOURCE_FLAGS := -Wno-deprecated-declarations
$(filter $(BUILD_DIR)/app/armv6/%,$(OBJECTS)): SOURCE_FLAGS := -Wno-deprecated-declarations -fno-lto
$(BUILD_DIR)/engine/base/memory_functions.cpp.o: SOURCE_FLAGS := -fno-lto

.PHONY: all objects
all: $(BUILD_DIR)/Matterhorn.a
objects: $(BUILD_DIR)/objects.list

$(BUILD_DIR)/objects.list: $(OBJECTS) $(V8_LIBRARY) $(SOURCE_LISTS) engine.mk
	$(file >$@,$(subst $(space),$(newline),$(OBJECTS)))

$(BUILD_DIR)/Matterhorn.a: $(BUILD_DIR)/objects.list $(V8_LIBRARY) exports.txt tools/separate_code.py
ifeq ($(ARCH),armv7)
	python3 tools/separate_code.py --linker "$(MACHO_LINKER)" --libtool "$(TOOLCHAIN)/bin/libtool" --sdk "$(SDK)" \
	    --engine "$<" --v8 "$(V8_BUILD)/library.objects" --exports exports.txt --output "$@"
else
	"$(MACHO_LINKER)" -r -arch $(ARCH) -syslibroot "$(SDK)" -filelist "$<" $(V8_LIBRARY) -exported_symbols_list exports.txt -o "$(@:.a=.o)"
	"$(TOOLCHAIN)/bin/libtool" -static -o "$@" "$(@:.a=.o)"
endif

$(BUILD_DIR)/%.c.o: %.c $(PROFILE) engine.mk
	@mkdir -p "$(@D)"
	"$(CLANG)" $(COMMON_FLAGS) $(C_FLAGS) $(PROFILE_FLAGS_$(ARCH)) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(AV1_DEEP_OBJECTS): $(BUILD_DIR)/%.16.c.o: %.c $(PROFILE) engine.mk
	@mkdir -p "$(@D)"
	"$(CLANG)" $(COMMON_FLAGS) $(C_FLAGS) $(PROFILE_FLAGS_$(ARCH)) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(BUILD_DIR)/%.S.o: %.S engine.mk
	@mkdir -p "$(@D)"
	"$(CLANG)" -target $(ARCH)-apple-ios$(DEPLOYMENT) -isysroot "$(SDK)" $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(BUILD_DIR)/%.cpp.o: %.cpp $(PROFILE) engine.mk
	@mkdir -p "$(@D)"
	"$(CLANGXX)" $(COMMON_FLAGS) $(CXX_FLAGS) $(PROFILE_FLAGS_$(ARCH)) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(BUILD_DIR)/%.cc.o: %.cc $(PROFILE) engine.mk
	@mkdir -p "$(@D)"
	"$(CLANGXX)" $(COMMON_FLAGS) $(CXX_FLAGS) $(PROFILE_FLAGS_$(ARCH)) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

$(BUILD_DIR)/%.mm.o: %.mm engine.mk
	@mkdir -p "$(@D)"
	"$(CLANGXX)" $(COMMON_FLAGS) $(CXX_FLAGS) $(SYSTEM_CLASSES_$(ARCH)) $(SOURCE_FLAGS) -MMD -MP -c "$<" -o "$@"

empty :=
space := $(empty) $(empty)
define newline


endef

-include $(OBJECTS:.o=.d)
