SHELL := /bin/bash
.DEFAULT_GOAL := all
ONEGRAM_ROOT := $(abspath ..)
THEOS ?= $(HOME)/theos
ONEGRAM_ARCH ?= armv7
ONEGRAM_TARGET := $(shell python3 -B scripts/toolchain_flags.py "$(ONEGRAM_ARCH)" "$(ONEGRAM_SDK)" "$(ONEGRAM_EDITION)")
ifneq ($(words $(ONEGRAM_TARGET)),4)
$(error Unsupported architecture and SDK combination: $(ONEGRAM_ARCH) $(ONEGRAM_SDK))
endif
override ONEGRAM_SDK_VERSION := $(word 1,$(ONEGRAM_TARGET))
ONEGRAM_DEPLOYMENT := $(word 2,$(ONEGRAM_TARGET))
ONEGRAM_OUTPUT_DIR := $(filter-out -,$(word 3,$(ONEGRAM_TARGET)))
ONEGRAM_CXX_LIBRARY := $(word 4,$(ONEGRAM_TARGET))
GENERATED_DIR := generated$(addprefix /,$(ONEGRAM_OUTPUT_DIR))
APPLICATION_OUTPUT := build$(addprefix /,$(ONEGRAM_OUTPUT_DIR))
THEOS_OBJ_DIR_NAME := obj/$(if $(findstring /,$(ONEGRAM_OUTPUT_DIR)),$(ONEGRAM_SDK_VERSION)/)$(ONEGRAM_ARCH)-build
ifeq ($(ONEGRAM_ARCH),armv6)
THEOS_DEPLOYMENT := $(ONEGRAM_DEPLOYMENT)
TARGET_OS_DEPLOYMENT_VERSION := $(ONEGRAM_DEPLOYMENT)
endif
ifeq ($(ONEGRAM_ARCH),armv6)
override ONEGRAM_PLUGINS := 0
else
ifeq ($(wildcard $(ONEGRAM_ROOT)/OnegramPlugins/OGPlugins.h),)
ifeq ($(ONEGRAM_PLUGINS),1)
$(error ONEGRAM_PLUGINS=1 requires $(ONEGRAM_ROOT)/OnegramPlugins)
endif
override ONEGRAM_PLUGINS := 0
endif
ONEGRAM_PLUGINS ?= 1
ifneq ($(filter-out 0 1,$(ONEGRAM_PLUGINS)),)
$(error Unsupported ONEGRAM_PLUGINS $(ONEGRAM_PLUGINS); expected 0 or 1)
endif
ifeq ($(ONEGRAM_PLUGINS),0)
THEOS_OBJ_DIR_NAME := $(THEOS_OBJ_DIR_NAME)-noplugins
endif
endif
ifeq ($(ONEGRAM_LAUNCH_PROFILE),1)
THEOS_OBJ_DIR_NAME := $(THEOS_OBJ_DIR_NAME)-launch
endif
ifeq ($(ONEGRAM_ARCH),armv6)
override ONEGRAM_MATERIAL := 0
endif
ONEGRAM_MATERIAL ?= 0
ifneq ($(filter-out 0 1,$(ONEGRAM_MATERIAL)),)
$(error Unsupported ONEGRAM_MATERIAL $(ONEGRAM_MATERIAL); expected 0 or 1)
endif
ifeq ($(ONEGRAM_MATERIAL),1)
THEOS_OBJ_DIR_NAME := $(THEOS_OBJ_DIR_NAME)-material
endif
ONEGRAM_WEB_APPS ?= 1
ifneq ($(filter-out 0 1,$(ONEGRAM_WEB_APPS)),)
$(error Unsupported ONEGRAM_WEB_APPS $(ONEGRAM_WEB_APPS); expected 0 or 1)
endif
ifneq ($(ONEGRAM_ARCH),armv6)
ifeq ($(ONEGRAM_WEB_APPS),0)
THEOS_OBJ_DIR_NAME := $(THEOS_OBJ_DIR_NAME)-nowebapps
endif
endif
ONEGRAM_CHECKS ?= 0
ifneq ($(filter-out 0 1,$(ONEGRAM_CHECKS)),)
$(error Unsupported ONEGRAM_CHECKS $(ONEGRAM_CHECKS); expected 0 or 1)
endif
export ONEGRAM_CHECKS ONEGRAM_ARCH ONEGRAM_SDK_VERSION ONEGRAM_DEPLOYMENT ONEGRAM_DIAGNOSTICS ONEGRAM_LAUNCH_PROFILE ONEGRAM_PLUGINS ONEGRAM_MATERIAL ONEGRAM_WEB_APPS
export ONEGRAM_GENERATED_DIR := $(GENERATED_DIR)
THEOS_DEPLOYMENT ?= $(ONEGRAM_DEPLOYMENT)
TARGET := iphone:clang:$(ONEGRAM_SDK_VERSION):$(THEOS_DEPLOYMENT)
ARCHS := $(ONEGRAM_ARCH)
DEBUG := 0
FINALPACKAGE := 1
GO_EASY_ON_ME := 1
USE_DEPS := 1
XCODE_CONFIGURATION ?= Release Hockeyapp
XCODE_TARGET ?= Telegram
HOST_OS := $(shell uname -s)
ifeq ($(HOST_OS),Darwin)
XCODE_TOOLCHAIN_DIR ?= $(THEOS)/toolchain/macos/iphone
LEGACY_CLANG_DIR ?= $(XCODE_TOOLCHAIN_DIR)
THEOS_PLATFORM_SDK_ROOT := $(XCODE_TOOLCHAIN_DIR)
PREFIX := $(XCODE_TOOLCHAIN_DIR)/bin/
TARGET_LIBTOOL := $(XCODE_TOOLCHAIN_DIR)/bin/libtool
TARGET_LIPO := $(XCODE_TOOLCHAIN_DIR)/bin/lipo
TARGET_STRIP := $(XCODE_TOOLCHAIN_DIR)/bin/strip
TARGET_CODESIGN := $(XCODE_TOOLCHAIN_DIR)/bin/ldid
TARGET_DSYMUTIL := $(XCODE_TOOLCHAIN_DIR)/bin/dsymutil
else
XCODE_TOOLCHAIN_DIR ?= $(THEOS)/toolchain/linux/iphone
LEGACY_CLANG_DIR ?= $(ONEGRAM_ROOT)/theos/generated/toolchains/clang+llvm-3.2-x86_64-linux-ubuntu-12.04
endif
XCODE_DEVELOPER_FRAMEWORKS_DIR ?= $(ISYSROOT)/Developer/Library/Frameworks
XCODE_USER_LIBRARY_DIR ?= $(HOME)/Library
ifeq ($(ONEGRAM_CXX_LIBRARY),libc++)
REAL_TARGET_CC := $(XCODE_TOOLCHAIN_DIR)/bin/clang
REAL_TARGET_CXX := $(XCODE_TOOLCHAIN_DIR)/bin/clang++
else
REAL_TARGET_CC := $(LEGACY_CLANG_DIR)/bin/clang
REAL_TARGET_CXX := $(LEGACY_CLANG_DIR)/bin/clang++
endif
ONEGRAM_REUSE_OBJECTS ?= 1
ifneq ($(filter-out 0 1,$(ONEGRAM_REUSE_OBJECTS)),)
$(error Unsupported ONEGRAM_REUSE_OBJECTS $(ONEGRAM_REUSE_OBJECTS); expected 0 or 1)
endif
export ONEGRAM_REUSE_OBJECTS
OBJECT_REUSE_LAUNCHER := $(if $(filter 1,$(ONEGRAM_REUSE_OBJECTS)),python3 -E -S $(ONEGRAM_ROOT)/theos/scripts/reuse_objects.py)
TARGET_CC := $(OBJECT_REUSE_LAUNCHER) ccache $(REAL_TARGET_CC)
TARGET_CXX := $(OBJECT_REUSE_LAUNCHER) ccache $(REAL_TARGET_CXX)
ifeq ($(ONEGRAM_ARCH),armv6)
ARMV6_TARGET_TRIPLE := armv6-apple-ios$(ONEGRAM_DEPLOYMENT)
ARMV6_PLATFORM_FLAGS := -target $(ARMV6_TARGET_TRIPLE) -miphoneos-version-min=$(ONEGRAM_DEPLOYMENT)
ARMV6_RESERVED_REGISTER_FLAGS := $(if $(filter Darwin,$(HOST_OS)),-ffixed-r9,-mllvm -arm-reserve-r9)
export IPHONEOS_DEPLOYMENT_TARGET := $(ONEGRAM_DEPLOYMENT)
TARGET_CC += $(ARMV6_PLATFORM_FLAGS) $(ARMV6_RESERVED_REGISTER_FLAGS)
TARGET_CXX += $(ARMV6_PLATFORM_FLAGS) $(ARMV6_RESERVED_REGISTER_FLAGS)
endif
ifeq ($(HOST_OS),Darwin)
TARGET_CC += -target $(ONEGRAM_ARCH)-apple-ios$(ONEGRAM_DEPLOYMENT)
TARGET_CXX += -target $(ONEGRAM_ARCH)-apple-ios$(ONEGRAM_DEPLOYMENT)
endif
CORE_CXX := ccache $(REAL_TARGET_CXX)
CORE_CC := ccache $(REAL_TARGET_CC)
CORE_JOBS ?= 8
ARMV6_JOBS ?= $(CORE_JOBS)
MATERIAL_JOBS ?= auto
MATERIAL_SHARE ?= 1
V8_JOBS ?= $(CORE_JOBS)
XCODE_ARCLITE ?= $(ONEGRAM_ROOT)/theos/lib/libarclite_iphoneos.a
XCODE_COMPILER_RT ?= $(ONEGRAM_ROOT)/theos/lib/libclang_rt.ios.a
ifeq ($(ONEGRAM_ARCH),armv6)
XCODE_ARCLITE := $(ONEGRAM_ROOT)/theos/generated/armv6/products/libarclite_iphoneos.a
XCODE_COMPILER_RT := $(ONEGRAM_ROOT)/theos/generated/armv6/products/libclang_rt.ios.a
endif
GRAPH_INPUTS := $(wildcard ../*.xcconfig ../Telegraph.xcodeproj/project.pbxproj ../submodules/*/*.xcodeproj/project.pbxproj ../thirdparty/*/*.xcodeproj/project.pbxproj)
ONEGRAM_OBJECT_ROOT := $(abspath $(or $(_THEOS_LOCAL_DATA_DIR),.theos)/$(THEOS_OBJ_DIR_NAME))
ONEGRAM_GENERATION_CONTEXT := $(ONEGRAM_ROOT)|$(abspath $(GENERATED_DIR))|$(ONEGRAM_ARCH)|$(ONEGRAM_SDK_VERSION)|$(XCODE_CONFIGURATION)|$(THEOS)
ifneq ($(_ONEGRAM_VALIDATED_CONTEXT),$(ONEGRAM_GENERATION_CONTEXT))
GENERATION_CONTEXT_CHECK := $(shell python3 scripts/generate.py --ensure-context --configuration "$(XCODE_CONFIGURATION)" || echo ONEGRAM_GENERATION_FAILED)
ifneq ($(findstring ONEGRAM_GENERATION_FAILED,$(GENERATION_CONTEXT_CHECK)),)
$(error Unable to prepare generated build files)
endif
ifneq ($(HOST_OS),Darwin)
ifneq ($(ONEGRAM_CXX_LIBRARY),libc++)
LEGACY_DEPENDENCY_CHECK := $(shell python3 scripts/fix_legacy_dependencies.py --compiler "$(REAL_TARGET_CC)" --objects "$(ONEGRAM_OBJECT_ROOT)" || echo ONEGRAM_DEPENDENCIES_FAILED)
ifneq ($(findstring ONEGRAM_DEPENDENCIES_FAILED,$(LEGACY_DEPENDENCY_CHECK)),)
$(error Unable to prepare legacy compiler dependencies)
endif
endif
endif
ifeq ($(ONEGRAM_CXX_LIBRARY),libc++)
SYSTEM_DEPENDENCY_CHECK := $(shell python3 scripts/trim_system_dependencies.py --sdk "$(THEOS)/sdks/iPhoneOS$(ONEGRAM_SDK_VERSION).sdk" --objects "$(ONEGRAM_OBJECT_ROOT)" || echo ONEGRAM_DEPENDENCIES_FAILED)
ifneq ($(findstring ONEGRAM_DEPENDENCIES_FAILED,$(SYSTEM_DEPENDENCY_CHECK)),)
$(error Unable to trim system compiler dependencies)
endif
endif
export _ONEGRAM_VALIDATED_CONTEXT := $(ONEGRAM_GENERATION_CONTEXT)
endif
$(GENERATED_DIR)/dependencies.mk: Makefile $(GRAPH_INPUTS) scripts/generate.py scripts/xcode_graph.py scripts/toolchain_flags.py
	python3 scripts/generate.py --configuration "$(XCODE_CONFIGURATION)"
	@touch $@
$(GENERATED_DIR)/%.mk: $(GENERATED_DIR)/dependencies.mk
	@test -f "$@" || python3 scripts/generate.py --configuration "$(XCODE_CONFIGURATION)"
include $(GENERATED_DIR)/dependencies.mk
XCODE_LIBRARIES := $(filter-out libLegacyDatabase libMtProtoKitDynamic,$(XCODE_LIBRARIES))
XCODE_LIBRARIES += libOnegramRuntime libOnegramPlatform libOnegramUI libOnegramCore
ifeq ($(ONEGRAM_PLUGINS),1)
XCODE_LIBRARIES += libOnegramPlugins
endif
ifeq ($(XCODE_TARGET),libOnegramRuntime)
include OnegramRuntime.mk
else ifeq ($(XCODE_TARGET),libOnegramCore)
include OnegramCore.mk
else ifeq ($(XCODE_TARGET),libOnegramPlatform)
include OnegramPlatform.mk
else ifeq ($(XCODE_TARGET),libOnegramUI)
include OnegramUI.mk
else ifeq ($(XCODE_TARGET),libOnegramPlugins)
include OnegramPlugins.mk
else
include $(GENERATED_DIR)/$(XCODE_TARGET).mk
endif
ifeq ($(XCODE_TARGET),libLegacyComponents)
libLegacyComponents_CFLAGS += -I$(ONEGRAM_ROOT)/OnegramPlatform
endif
ifeq ($(XCODE_TARGET),Telegram)
ifneq ($(ONEGRAM_ARCH),armv6)
ifeq ($(ONEGRAM_WEB_APPS),1)
MATTERHORN_DIR := $(ONEGRAM_ROOT)/Matterhorn
MATTERHORN_BUILD_DIR := $(abspath .theos/$(THEOS_OBJ_DIR_NAME)/matterhorn)
MATTERHORN_OBJECT := $(MATTERHORN_BUILD_DIR)/Matterhorn.a
V8_OUTPUT_DIR := $(abspath $(GENERATED_DIR))
Telegram_LDFLAGS += "$(MATTERHORN_OBJECT)" '-Wl,-u,_OBJC_CLASS_$$_MHBrowserController' -framework CoreMedia -framework CoreVideo -lxml2
Telegram_LINK_INPUTS += $(MATTERHORN_OBJECT)
endif
endif
ifeq ($(ONEGRAM_ARCH),armv6)
Telegram_LDFLAGS := $(subst -weak_framework PassKit,,$(Telegram_LDFLAGS))
Telegram_LDFLAGS := $(subst -framework WebP,$(GENERATED_DIR)/products/libWebP.a,$(Telegram_LDFLAGS))
Telegram_LINK_INPUTS := $(filter-out $(ONEGRAM_ROOT)/thirdparty/WebP.framework/WebP,$(Telegram_LINK_INPUTS))
Telegram_LINK_INPUTS += $(GENERATED_DIR)/products/libWebP.a
endif
Telegram_CFLAGS += -I$(ONEGRAM_ROOT)/OnegramRuntime -I$(ONEGRAM_ROOT)/OnegramPlatform -I$(ONEGRAM_ROOT)/OnegramUI
Telegram_CFLAGS += -I$(ONEGRAM_ROOT)/theos/$(GENERATED_DIR)/libvpx/include
Telegram_CFLAGS += -I$(ONEGRAM_ROOT)/theos/$(GENERATED_DIR)/pocketsphinx-config-$(ONEGRAM_ARCH) -I$(ONEGRAM_ROOT)/theos/$(GENERATED_DIR)/dependency-sources/pocketsphinx-5.0.4/include
ifeq ($(ONEGRAM_MATERIAL),1)
ONEGRAM_MATERIAL_SOURCES := ../Telegraph/TGMaterialBundle.m ../Telegraph/TGMaterialTheme.m ../Telegraph/TGMaterialColors.m ../Telegraph/TGMaterialPersonalColors.m ../Telegraph/TGMaterialColorChoicesItem.m ../Telegraph/TGMaterialColorsController.m ../Telegraph/TGMaterialRootController.m ../Telegraph/TGMaterialChatController.m ../Telegraph/TGMaterialChatAttachments.m ../Telegraph/TGMaterialChatMedia.m ../Telegraph/TGMaterialChatRecorder.m ../Telegraph/TGMaterialChatKeyboard.m ../Telegraph/TGMaterialFormRows.m ../Telegraph/TGMaterialFormView.m ../Telegraph/TGMaterialListView.m ../Telegraph/TGMaterialDialogPickerController.m ../Telegraph/TGMaterialNavigationBarDecorator.m ../Telegraph/TGMaterialImageSource.m ../Telegraph/TGMaterialMusicCover.m ../Telegraph/TGMaterialMusicPlayerView.m ../Telegraph/TGMaterialMusicPlayerBarView.m ../Telegraph/TGMaterialMusicPlayerMiniView.m ../Telegraph/TGMaterialPlayerCoverView.m ../Telegraph/TGMaterialPlayerLyricsView.m ../Telegraph/TGMaterialPlayerQueueView.m ../Telegraph/TGMaterialPlayerStyle.m ../Telegraph/TGMaterialPlayerStyleEditorView.m ../Telegraph/TGMaterialRingPlayButton.m
Telegram_FILES += $(ONEGRAM_MATERIAL_SOURCES)
$(foreach source,$(ONEGRAM_MATERIAL_SOURCES),$(eval $(source)_CFLAGS = -fobjc-arc -std=gnu99))
Telegram_CFLAGS += -DONEGRAM_MATERIAL=1
endif
Telegram_LDFLAGS += $(GENERATED_DIR)/products/libOnegramUI.a $(GENERATED_DIR)/products/libOnegramPlatform.a $(GENERATED_DIR)/products/libOnegramRuntime.a $(GENERATED_DIR)/products/libOnegramCore.a
Telegram_LINK_INPUTS += $(GENERATED_DIR)/products/libOnegramUI.a $(GENERATED_DIR)/products/libOnegramPlatform.a $(GENERATED_DIR)/products/libOnegramRuntime.a $(GENERATED_DIR)/products/libOnegramCore.a
ifneq ($(ONEGRAM_ARCH),armv6)
ONEGRAM_TOR_LIBS := $(GENERATED_DIR)/products/libtor.a $(GENERATED_DIR)/products/libevent.a $(GENERATED_DIR)/products/libsodium.a
Telegram_LDFLAGS += $(ONEGRAM_TOR_LIBS) -lz -lresolv
Telegram_LINK_INPUTS += $(ONEGRAM_TOR_LIBS)
endif
Telegram_LDFLAGS += $(GENERATED_DIR)/products/libpocketsphinx.a
Telegram_LINK_INPUTS += $(GENERATED_DIR)/products/libpocketsphinx.a
ifeq ($(ONEGRAM_PLUGINS),1)
Telegram_LDFLAGS += $(GENERATED_DIR)/products/libOnegramPlugins.a $(GENERATED_DIR)/products/libpython3.11.a $(GENERATED_DIR)/products/libwebpdemux.a -lz -lbz2
Telegram_LINK_INPUTS += $(GENERATED_DIR)/products/libOnegramPlugins.a $(GENERATED_DIR)/products/libpython3.11.a $(GENERATED_DIR)/products/libwebpdemux.a
endif
ifneq ($(ONEGRAM_CXX_LIBRARY),libc++)
Telegram_LDFLAGS += $(XCODE_COMPILER_RT)
Telegram_LINK_INPUTS += $(XCODE_COMPILER_RT)
endif
ifeq ($(ONEGRAM_ARCH),armv6)
ARMV6_CRT := $(GENERATED_DIR)/products/crt1-armv6.o
Telegram_LDFLAGS := -L$(GENERATED_DIR)/products $(Telegram_LDFLAGS)
Telegram_LDFLAGS += -Wl,-alias_list,$(ONEGRAM_ROOT)/theos/compat/ios3/OnegramBlocksRuntimeAliases.txt
Telegram_LDFLAGS += -Wl,-exported_symbols_list,$(ONEGRAM_ROOT)/theos/compat/ios3/OnegramExportedSymbols.txt
Telegram_LINK_INPUTS += $(ONEGRAM_ROOT)/theos/compat/ios3/OnegramBlocksRuntimeAliases.txt $(ONEGRAM_ROOT)/theos/compat/ios3/OnegramExportedSymbols.txt
Telegram_LDFLAGS += -nostartfiles $(ARMV6_CRT) $(GENERATED_DIR)/products/libdispatch.a
Telegram_LINK_INPUTS += $(ARMV6_CRT) $(GENERATED_DIR)/products/libdispatch.a $(GENERATED_DIR)/products/libxml2.dylib
endif
ifneq ($(ONEGRAM_LAUNCH_PROFILE),1)
ONEGRAM_LAUNCH_ORDER_FILE := $(wildcard $(ONEGRAM_ROOT)/theos/launch-order/$(ONEGRAM_ARCH).order)
ifneq ($(ONEGRAM_LAUNCH_ORDER_FILE),)
Telegram_LDFLAGS += -Wl,-order_file,$(ONEGRAM_LAUNCH_ORDER_FILE)
Telegram_LINK_INPUTS += $(ONEGRAM_LAUNCH_ORDER_FILE)
endif
endif
endif
OPTFLAG = $($(XCODE_TARGET)_OPTFLAG)
ifeq ($(XCODE_TARGET),Telegram)
APPLICATION_NAME := Telegram
else
LIBRARY_NAME := $(XCODE_TARGET)
THEOS_LINKAGE_TYPE := static
_THEOS_LIBRARY_TYPE := static
STRIP := 0
$(XCODE_TARGET)_LINKAGE_TYPE := static
$(XCODE_TARGET)_INSTALL := 0
endif
include $(THEOS)/makefiles/common.mk
ifeq ($(ONEGRAM_CXX_LIBRARY),libc++)
MODULESFLAGS := $(filter-out -fbuild-session-file=% -fbuild-session-timestamp=% -fmodules-validate-once-per-build-session,$(MODULESFLAGS))
endif
export CCACHE_DIRECT := true
export CCACHE_DEPEND := true
export CCACHE_SLOPPINESS := modules
ONEGRAM_CACHE_HEADER_MAPS := $(patsubst -I%,%,$(filter -I%.hmap,$($(XCODE_TARGET)_CFLAGS)))
export CCACHE_EXTRAFILES := $(subst $(space),:,$(strip $(ONEGRAM_CACHE_HEADER_MAPS)))
ifeq ($(HOST_OS),Darwin)
ifneq ($(ONEGRAM_CXX_LIBRARY),libc++)
$(XCODE_TARGET)_CFLAGS += -I$(ONEGRAM_ROOT)/theos/compat/libstdcxx
endif
$(XCODE_TARGET)_CFLAGS += -Wno-error=parentheses -Wno-error=int-conversion -Wno-error=incompatible-function-pointer-types -Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=incompatible-pointer-types
endif
ifeq ($(ONEGRAM_CXX_LIBRARY),libc++)
$(XCODE_TARGET)_CFLAGS += -fmodules-cache-path=$(ONEGRAM_OBJECT_ROOT)/modules
endif
ifeq ($(ONEGRAM_LAUNCH_PROFILE),1)
$(XCODE_TARGET)_CFLAGS += -DONEGRAM_LAUNCH_PROFILE=1 -finstrument-functions
endif
ifeq ($(ONEGRAM_PLUGINS),0)
$(XCODE_TARGET)_CFLAGS += -DONEGRAM_PLUGINS=0
endif
$(XCODE_TARGET)_CFLAGS += -include $(ONEGRAM_ROOT)/OnegramRuntime/OGDiagnosticsLogging.h
_THEOS_INTERNAL_IFLAGS_C =
_THEOS_INTERNAL_CFLAGS = $(OPTFLAG) $(DEBUGFLAG)
ifeq ($(XCODE_TARGET),Telegram)
ifeq ($(ONEGRAM_CXX_LIBRARY),libc++)
Telegram_LDFLAGS += -Wl,-sdk_version,$(ONEGRAM_SDK_VERSION)
endif
Telegram_RESOURCE_DIRS := $(ONEGRAM_ROOT)/ios6style
Telegram_RESOURCE_FILES += $(ONEGRAM_ROOT)/thirdparty/quirc/LICENSE $(ONEGRAM_ROOT)/thirdparty/qrcodegen/LICENSE.qrcodegen $(ONEGRAM_ROOT)/OnegramCore/LICENSE.mlkem-native
Telegram_CODESIGN_FLAGS = -S$(ONEGRAM_ROOT)/theos/Telegram.entitlements
include $(THEOS_MAKE_PATH)/rules.mk
include response-link.mk
include $(THEOS_MAKE_PATH)/application.mk
before-all::
	@if test "$(ONEGRAM_CXX_LIBRARY)" = libc++; then mkdir -p "$(ONEGRAM_OBJECT_ROOT)/modules"; fi
	@if ! test -x "$(REAL_TARGET_CC)" || ! test -x "$(REAL_TARGET_CXX)"; then ONEGRAM_GENERATED_DIR=generated python3 scripts/setup_legacy_clang.py; fi && \
	if test "$(ONEGRAM_ARCH)" = armv6; then python3 scripts/build_armv6_dependencies.py --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --cc "$(REAL_TARGET_CC)" --jobs "$(ARMV6_JOBS)"; fi && \
	if test "$(ONEGRAM_ARCH)" = arm64; then python3 scripts/build_arm64_dependencies.py --deployment "$(ONEGRAM_DEPLOYMENT)" --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)"; fi && \
	if test "$(ONEGRAM_ARCH)" = armv7; then python3 scripts/build_armv7_dependencies.py --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --deployment "$(ONEGRAM_DEPLOYMENT)"; fi && \
	if test "$(ONEGRAM_MATERIAL)" = 1; then python3 scripts/build_material.py --arch "$(ONEGRAM_ARCH)" --deployment "$(ONEGRAM_DEPLOYMENT)" --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --arclite "$(XCODE_ARCLITE)" --tools generated/material-tools --output "$(GENERATED_DIR)/material" --jobs "$(MATERIAL_JOBS)" --share "$(MATERIAL_SHARE)"; fi && \
	if test "$(ONEGRAM_PLUGINS)" = 1; then python3 scripts/build_python.py --arch "$(ONEGRAM_ARCH)" --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --deployment "$(ONEGRAM_DEPLOYMENT)" --jobs "$(CORE_JOBS)"; fi && \
	if test "$(ONEGRAM_CHECKS)" = 1; then python3 scripts/preflight.py --toolchain "$(XCODE_TOOLCHAIN_DIR)" --sdk "$(ISYSROOT)" --sdk-version "$(ONEGRAM_SDK_VERSION)" --arclite "$(XCODE_ARCLITE)" --compiler-rt "$(XCODE_COMPILER_RT)"; fi
ifneq ($(ONEGRAM_ARCH),armv6)
ifeq ($(ONEGRAM_WEB_APPS),1)
	@echo "V8 $(ONEGRAM_ARCH): $(V8_OUTPUT_DIR)/v8" >&$${ONEGRAM_LIVE_FD:-1}
	@python3 "$(MATTERHORN_DIR)/tools/v8/build_v8.py" --arch "$(ONEGRAM_ARCH)" --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --deployment "$(ONEGRAM_DEPLOYMENT)" --host generated/v8-host --tools generated/material-tools --output "$(V8_OUTPUT_DIR)" --jobs "$(V8_JOBS)"
	@echo "V8 $(ONEGRAM_ARCH) ready" >&$${ONEGRAM_LIVE_FD:-1}
	@$(MAKE) --no-print-directory -C "$(MATTERHORN_DIR)" -f engine.mk BUILD_DIR="$(MATTERHORN_BUILD_DIR)" ARCH="$(ONEGRAM_ARCH)" DEPLOYMENT="$(ONEGRAM_DEPLOYMENT)" SDK="$(ISYSROOT)" TOOLCHAIN="$(XCODE_TOOLCHAIN_DIR)" V8_BUILD="$(V8_OUTPUT_DIR)/v8"
endif
endif
	@$(MAKE) --no-print-directory _THEOS_MAKE_PARALLEL=yes onegram-libraries
	@python3 scripts/build_extensions.py --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --products "$(GENERATED_DIR)/products" --output "$(GENERATED_DIR)/extensions"
	@python3 scripts/build_core.py --cc "$(CORE_CXX)" --c-compiler "$(CORE_CC)" --sdk "$(ISYSROOT)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --jobs "$(CORE_JOBS)"
after-all::
	@python3 scripts/package_app.py --app "$(THEOS_OBJ_DIR)/Telegram.app" --ldid "$(TARGET_CODESIGN)" $(if $(filter 0,$(ONEGRAM_PACKAGE_IPA)),--stage-only)
ifeq ($(ONEGRAM_CHECKS)$(filter 0,$(ONEGRAM_PACKAGE_IPA)),1)
	@python3 scripts/verify_binary.py $(APPLICATION_OUTPUT)/Payload/Telegram.app/Telegram --tools "$(XCODE_TOOLCHAIN_DIR)/bin"
endif
ONEGRAM_LIBRARY_GOALS := $(addprefix onegram-library-,$(XCODE_LIBRARIES))
.PHONY: onegram-libraries $(ONEGRAM_LIBRARY_GOALS)
onegram-libraries: $(ONEGRAM_LIBRARY_GOALS)
$(ONEGRAM_LIBRARY_GOALS): onegram-library-%:
	@$(MAKE) --no-print-directory XCODE_TARGET=$* _THEOS_MAKE_PARALLEL= all
else
include $(THEOS_MAKE_PATH)/library.mk
after-all::
	@mkdir -p $(GENERATED_DIR)/products
	@cmp -s "$(THEOS_OBJ_DIR)/$(XCODE_TARGET).a" "$(GENERATED_DIR)/products/$(XCODE_TARGET).a" || cp "$(THEOS_OBJ_DIR)/$(XCODE_TARGET).a" "$(GENERATED_DIR)/products/$(XCODE_TARGET).a"
	@case "$(XCODE_TARGET)" in libOnegram*) ;; *) python3 scripts/export_headers.py "$(XCODE_TARGET)" ;; esac
endif
ifeq ($(HOST_OS),Darwin)
TARGET_LD = $(XCODE_TOOLCHAIN_DIR)/bin/clang++ -target $(ONEGRAM_ARCH)-apple-ios$(ONEGRAM_DEPLOYMENT)
else
TARGET_LD = $(THEOS)/toolchain/linux/iphone/bin/clang++
ifeq ($(ONEGRAM_ARCH),armv6)
TARGET_LD += $(ARMV6_PLATFORM_FLAGS)
endif
endif
_THEOS_INTERNAL_LDFLAGS := $(filter-out -lroot%,$(_THEOS_INTERNAL_LDFLAGS))
ALL_DEPFLAGS = -MT $@ -MD -MP -MF "$(THEOS_OBJ_DIR)/$<.$(_THEOS_OBJ_FILE_TAG).Td"
.PHONY: generate ipa preflight
generate:
	python3 scripts/generate.py --configuration "$(XCODE_CONFIGURATION)"
preflight:
	python3 scripts/preflight.py --toolchain "$(XCODE_TOOLCHAIN_DIR)" --sdk "$(ISYSROOT)" --sdk-version "$(ONEGRAM_SDK_VERSION)" --arclite "$(XCODE_ARCLITE)" --compiler-rt "$(XCODE_COMPILER_RT)"
ipa: all
ONEGRAM_SLICE_GOALS := onegram-slice-armv6 onegram-slice-armv7 onegram-slice-arm64
.PHONY: $(ONEGRAM_SLICE_GOALS)
$(ONEGRAM_SLICE_GOALS): onegram-slice-%:
	$(MAKE) ONEGRAM_ARCH=$* ONEGRAM_SDK= ONEGRAM_PACKAGE_IPA=0 _THEOS_MAKE_PARALLEL= all
.PHONY: universal
universal:
	$(MAKE) ONEGRAM_EDITION=onegram ONEGRAM_ARCH=armv7 _THEOS_MAKE_PARALLEL=yes CORE_JOBS=$$((($(CORE_JOBS) + 1) / 2)) V8_JOBS=$$((($(V8_JOBS) + 1) / 2)) MATERIAL_SHARE=2 onegram-slice-armv7 onegram-slice-arm64
	python3 scripts/package_universal.py --ldid "$(TARGET_CODESIGN)" --toolchain "$(XCODE_TOOLCHAIN_DIR)"
.PHONY: universal3
universal3:
	$(MAKE) ONEGRAM_EDITION=classic ONEGRAM_ARCH=armv7 _THEOS_MAKE_PARALLEL=yes CORE_JOBS=$$((($(CORE_JOBS) + 2) / 3)) ARMV6_JOBS=$$((($(ARMV6_JOBS) + 2) / 3)) V8_JOBS=$$((($(V8_JOBS) + 1) / 2)) MATERIAL_SHARE=2 $(ONEGRAM_SLICE_GOALS)
	python3 scripts/package_universal.py --ldid "$(TARGET_CODESIGN)" --toolchain "$(XCODE_TOOLCHAIN_DIR)" --architectures armv6 armv7 arm64
.PHONY: armv6
armv6:
	$(MAKE) ONEGRAM_ARCH=armv6 ONEGRAM_SDK= all
after-clean::
	rm -rf $(GENERATED_DIR)/products $(GENERATED_DIR)/core $(APPLICATION_OUTPUT)/Payload $(APPLICATION_OUTPUT)/Onegram.ipa build/universal
