# Based on SkyHorizon3/SKSE-Example-Plugin, ng @ 6842f12809c7e115ecc7fb711d1c499382b1ea9b.
# Files are listed like powerofthree's plugins (cmake/sourcelist.cmake, cmake/headerlist.cmake);
# CommonLib comes from the parent project rather than a second, incompatible copy.
cmake_minimum_required(VERSION 3.25)
# The single OpenRaceMenu SKSE plugin (previews, dialogs and the RaceSexMenu input hook).
project(OpenRaceMenu VERSION ${OPENRM_VERSION} LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
include(cmake/headerlist.cmake)
include(cmake/sourcelist.cmake)
source_group(TREE "${CMAKE_CURRENT_SOURCE_DIR}" FILES ${headers} ${sources})
add_library(${PROJECT_NAME} SHARED ${headers} ${sources})
configure_file(cmake/Plugin.h.in "${CMAKE_CURRENT_BINARY_DIR}/cmake/Plugin.h" @ONLY)
configure_file(cmake/Version.rc.in "${CMAKE_CURRENT_BINARY_DIR}/cmake/version.rc" @ONLY)
target_sources(${PROJECT_NAME} PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/cmake/version.rc")
target_include_directories(${PROJECT_NAME} PRIVATE include "${CMAKE_CURRENT_BINARY_DIR}/cmake")
target_compile_options(${PROJECT_NAME} PRIVATE /utf-8 /Zc:preprocessor)
# Keep local crash symbols for the optimized preview DLL; PDBs are not packaged.
target_compile_options(${PROJECT_NAME} PRIVATE $<$<CONFIG:Release>:/Zi>)
target_link_options(${PROJECT_NAME} PRIVATE $<$<CONFIG:Release>:/DEBUG:FULL> $<$<CONFIG:Release>:/OPT:REF> $<$<CONFIG:Release>:/OPT:ICF>)
target_compile_definitions(${PROJECT_NAME} PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX)
set(ORM_NIFLY_SOURCE "" CACHE PATH "Local checkout of the pinned nifly (optional)")
if(NOT ORM_NIFLY_SOURCE OR NOT EXISTS "${ORM_NIFLY_SOURCE}/CMakeLists.txt")
    include(FetchContent)
    FetchContent_Declare(nifly GIT_REPOSITORY https://github.com/ousnius/nifly.git GIT_TAG cca0a770094bb962fb28ea1fec5ea903e68fda8e)
    FetchContent_MakeAvailable(nifly)
else()
    add_subdirectory("${ORM_NIFLY_SOURCE}" nifly SYSTEM)
endif()
find_package(directxtk CONFIG REQUIRED)
find_package(directxtex CONFIG REQUIRED)
find_package(glaze CONFIG REQUIRED)
add_subdirectory(../compat "${CMAKE_CURRENT_BINARY_DIR}/skee-compat")
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/vendor/skee-renderer/shader_vs.hlsl" ORM_CDX_VERTEX_SOURCE)
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/vendor/skee-renderer/shader_ps.hlsl" ORM_CDX_PIXEL_SOURCE)
# Shader edits must regenerate the embedded header on the next build.
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/vendor/skee-renderer/shader_vs.hlsl"
    "${CMAKE_CURRENT_SOURCE_DIR}/vendor/skee-renderer/shader_ps.hlsl")
configure_file(vendor/skee-renderer/CDXShaders.h.in "${CMAKE_CURRENT_BINARY_DIR}/cmake/CDXShaders.h" @ONLY)
add_library(sculpt_preview STATIC vendor/skee-renderer/CDXPreview.cpp src/SculptPreview.cpp)
target_include_directories(sculpt_preview PUBLIC include vendor/skee-renderer PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/cmake")
target_compile_definitions(sculpt_preview PUBLIC WIN32_LEAN_AND_MEAN NOMINMAX)
target_link_libraries(sculpt_preview PUBLIC Microsoft::DirectXTK Microsoft::DirectXTex d3d11 d3dcompiler)
add_library(preview_scene STATIC
    src/OffscreenRenderer.cpp src/NifGeometry.cpp src/PreviewScene.cpp src/PaintScene.cpp
    src/PaintPreview.cpp src/StartupIndex.cpp src/StartupCache.cpp)
target_include_directories(preview_scene PUBLIC include)
target_compile_definitions(preview_scene PUBLIC WIN32_LEAN_AND_MEAN NOMINMAX)
target_link_libraries(preview_scene PUBLIC nifly glaze::glaze Microsoft::DirectXTK Microsoft::DirectXTex d3d11 d3dcompiler)
# Preset preview logic without game types (document, context ranking, face tint).
add_library(preset_core STATIC src/PresetContext.cpp src/PresetDocument.cpp src/PresetTint.cpp)
target_include_directories(preset_core PUBLIC include)
target_compile_definitions(preset_core PUBLIC WIN32_LEAN_AND_MEAN NOMINMAX)
target_compile_options(preset_core PRIVATE /utf-8)
target_link_libraries(preset_core PUBLIC sculpt_preview glaze::glaze Microsoft::DirectXTex)
# openrm.ini reader / writer.
add_library(openrm_settings STATIC src/Settings.cpp)
target_include_directories(openrm_settings PUBLIC include)
target_compile_options(openrm_settings PRIVATE /utf-8)
target_link_libraries(${PROJECT_NAME} PRIVATE CommonLibSSE skee_compat preview_scene sculpt_preview preset_core openrm_settings Microsoft::DirectXTex)
# powerofthree layout: the plugin gets src/PCH.h, so CommonLib always precedes Windows
# headers regardless of include order in the sources.
target_precompile_headers(${PROJECT_NAME} PRIVATE src/PCH.h)
foreach(target ${PROJECT_NAME} preview_scene preset_core openrm_settings sculpt_preview skee_compat)
    orm_warnings(${target})
endforeach()
