cmake_minimum_required(VERSION 3.21)

project(OnegramMaterial LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

get_filename_component(ONEGRAM_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
set(ONEGRAM_QML_MATERIAL_DIR "${ONEGRAM_ROOT}/thirdparty/qt/QmlMaterial" CACHE PATH "QmlMaterial source tree")

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml QmlModels Quick)
if(NOT TARGET Qt6::QuickShapesPrivate)
  find_package(Qt6 REQUIRED COMPONENTS QuickShapesPrivate)
endif()
if(NOT TARGET Qt6::QuickPrivate)
  find_package(Qt6 REQUIRED COMPONENTS QuickPrivate)
endif()
qt_standard_project_setup(REQUIRES 6.12)

set(QML_MATERIAL_BUILD_TYPE STATIC CACHE STRING "" FORCE)
set(QM_BUILD_EXAMPLE OFF CACHE BOOL "" FORCE)
set(QM_BUILD_TESTS OFF CACHE BOOL "" FORCE)
add_subdirectory("${ONEGRAM_QML_MATERIAL_DIR}" qml_material EXCLUDE_FROM_ALL)

qt_add_library(OnegramMaterialUi STATIC
  Source/OGMaterialFilterModel.h
  Source/OGMaterialFilterModel.cpp
  Source/OGMaterialImages.h
  Source/OGMaterialImages.cpp
  Source/OGMaterialLineText.h
  Source/OGMaterialLineText.cpp
  Source/OGMaterialListModel.h
  Source/OGMaterialListModel.cpp
  Source/OGMaterialMessageText.h
  Source/OGMaterialMessageText.cpp
  Source/OGMaterialPlayer.h
  Source/OGMaterialPlayer.cpp
  Source/OGMaterialPlayerCovers.h
  Source/OGMaterialPlayerCovers.cpp
  Source/OGMaterialPlayerPalette.h
  Source/OGMaterialPlayerPalette.cpp
  Source/OGMaterialShell.h
  Source/OGMaterialShell.cpp
  Source/OGMaterialTheme.h
  Source/OGMaterialTheme.cpp
  Source/OGMaterialWavyLine.h
  Source/OGMaterialWavyLine.cpp)

target_include_directories(OnegramMaterialUi PUBLIC Source)
target_link_libraries(OnegramMaterialUi PUBLIC Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick)
target_link_libraries(OnegramMaterialUi PRIVATE material_color)

qt_add_qml_module(OnegramMaterialUi
  URI Onegram.Material
  VERSION 1.0
  RESOURCE_PREFIX /
  OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/qml/Onegram/Material
  IMPORTS
    Qcm.Material
  QML_FILES
    Qml/Shell.qml
    Qml/PageTheme.qml
    Qml/TabList.qml
    Qml/TouchRow.qml
    Qml/RowIcon.qml
    Qml/ChatsPage.qml
    Qml/ChatRow.qml
    Qml/ContactsPage.qml
    Qml/ContactRow.qml
    Qml/SettingsPage.qml
    Qml/SettingsRow.qml
    Qml/ProfileCard.qml
    Qml/PeerAvatar.qml
    Qml/ScallopShape.qml
    Qml/UnreadBadge.qml
    Qml/UnreadOnlyPanel.qml
    Qml/FolderTabs.qml
    Qml/EmptyState.qml
    Qml/ConnectionBanner.qml
    Qml/SessionReviewBanner.qml
    Qml/SearchField.qml
    Qml/ChatPage.qml
    Qml/MessageBubble.qml
    Qml/MessagePoll.qml
    Qml/ChatComposer.qml
    Qml/FormPage.qml
    Qml/FormRow.qml
    Qml/FormLine.qml
    Qml/FormLeading.qml
    Qml/FormSlider.qml
    Qml/FormSwitch.qml
    Qml/FormActions.qml
    Qml/FormProfile.qml
    Qml/FormChips.qml
    Qml/FormFastScroller.qml
    Qml/FormTabs.qml
    Qml/Player.qml
    Qml/PlayerActionsRow.qml
    Qml/PlayerBackdrop.qml
    Qml/PlayerCoverExtension.qml
    Qml/PlayerColor.js
    Qml/PlayerControlsRow.qml
    Qml/PlayerCover.qml
    Qml/PlayerCoverDeck.qml
    Qml/PlayerHeaderButton.qml
    Qml/PlayerIcon.qml
    Qml/PlayerIcons.js
    Qml/PlayerMorphButton.qml
    Qml/PlayerPalette.qml
    Qml/PlayerSeekBar.qml
    Qml/PlayerSpring.qml
    Qml/PlayerText.qml)

qt_add_resources(OnegramMaterialUi onegram_material_fonts
  PREFIX /Onegram/Material/Fonts
  BASE Resources/Fonts
  FILES
    Resources/Fonts/Roboto-Regular.ttf
    Resources/Fonts/Roboto-Medium.ttf
    Resources/Fonts/Roboto-Bold.ttf)

if(IOS)
  enable_language(OBJC OBJCXX)

  add_library(OnegramMaterial MODULE
    Public/OGMaterial.h
    Source/OGMaterialConversion.h
    Source/OGMaterialConversion.mm
    Source/OGMaterialEngine.h
    Source/OGMaterialEngine.mm
    Source/OGMaterialFrameClock.h
    Source/OGMaterialFrameClock.mm
    Source/OGMaterialImageProvider.h
    Source/OGMaterialImageProvider.mm
    Source/OGMaterialPlayerView.h
    Source/OGMaterialPlayerView.mm
    Source/OGMaterialRuntime.mm
    Source/OGMaterialShellView.h
    Source/OGMaterialShellView.mm)

  set_target_properties(OnegramMaterial PROPERTIES
    BUNDLE TRUE
    BUNDLE_EXTENSION bundle
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/Bundle/Info.plist.in"
    MACOSX_BUNDLE_BUNDLE_NAME OnegramMaterial
    MACOSX_BUNDLE_GUI_IDENTIFIER dev.IllyaGIF.Onegram.Material
    MACOSX_BUNDLE_SHORT_VERSION_STRING 1.0
    MACOSX_BUNDLE_BUNDLE_VERSION 1)
  target_include_directories(OnegramMaterial PRIVATE Public)
  target_compile_options(OnegramMaterial PRIVATE "$<$<COMPILE_LANGUAGE:OBJC,OBJCXX>:-fobjc-arc>")
  target_link_options(OnegramMaterial PRIVATE
    -Wl,-dead_strip
    -Wl,-x
    -Wl,-U,__availability_version_check
    "-Wl,-exported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/Bundle/exported_symbols.txt")

  if(CMAKE_OSX_DEPLOYMENT_TARGET VERSION_LESS 5.0)
    set(ONEGRAM_ARCLITE "" CACHE FILEPATH "libarclite_iphoneos.a for ARC before iOS 5")
    if(NOT EXISTS "${ONEGRAM_ARCLITE}")
      message(FATAL_ERROR "ONEGRAM_ARCLITE must point to libarclite_iphoneos.a")
    endif()
    target_link_options(OnegramMaterial PRIVATE "-Wl,-force_load,${ONEGRAM_ARCLITE}")
  endif()

  target_link_libraries(OnegramMaterial PRIVATE
    OnegramMaterialUi
    OnegramMaterialUiplugin
    qml_materialplugin
    "${ONEGRAM_CXX_RUNTIME}/lib/libclang_rt.onegram.a")

  qt_import_plugins(OnegramMaterial INCLUDE Qt6::QIOSIntegrationPlugin)
  qt_import_qml_plugins(OnegramMaterial)

  set(ONEGRAM_MATERIAL_OUTPUT "" CACHE PATH "Directory to install OnegramMaterial.bundle into")
  if(ONEGRAM_MATERIAL_OUTPUT)
    install(TARGETS OnegramMaterial LIBRARY DESTINATION "${ONEGRAM_MATERIAL_OUTPUT}")
  endif()
endif()
