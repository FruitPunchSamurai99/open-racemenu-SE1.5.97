cmake_minimum_required(VERSION 3.25)
include("${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/Version.cmake")
project(OpenRaceMenuNative VERSION ${OPENRM_VERSION} LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
# RaceMenu 0.5.0.0 on the AE runtimes (1.6.640+, 1.7): AE layouts and IDs only, no SE / VR.
option(ENABLE_SKYRIM_SE "Compile Skyrim SE support" OFF)
option(ENABLE_SKYRIM_AE "Compile Skyrim AE support" ON)
option(ENABLE_SKYRIM_VR "Compile Skyrim VR support" OFF)
if(ENABLE_SKYRIM_SE OR NOT ENABLE_SKYRIM_AE OR ENABLE_SKYRIM_VR)
    message(FATAL_ERROR "OpenRaceMenu native builds target the AE runtimes 1.6.640+ and 1.7 only (SE=OFF, AE=ON, VR=OFF).")
endif()
# Skyrim 1.7 needs this NG line: runtime >= 6 is AE and Address Library format 5 is read.
# Never link an older cached NG binary.
set(ORM_COMMONLIB_SOURCE "" CACHE PATH "Local checkout of the pinned CommonLib (optional)")
set(BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(SKSE_SUPPORT_PATCH_SAFETY OFF CACHE BOOL "" FORCE)
set(COMMONLIB_ENABLE_IPO OFF CACHE BOOL "" FORCE)
if(ORM_COMMONLIB_SOURCE AND EXISTS "${ORM_COMMONLIB_SOURCE}/CMakeLists.txt")
    add_subdirectory("${ORM_COMMONLIB_SOURCE}" commonlib SYSTEM)
else()
    # The pinned CommonLibSSE-NG revision (published in the CommonLibVR repository) that
    # supports runtime 1.7 and Address Library v5.
    include(FetchContent)
    FetchContent_Declare(CommonLibSSE GIT_REPOSITORY https://github.com/alandtse/CommonLibVR.git GIT_TAG 0e167dd4c3981d586a53953e2c1a608e2c4ccedf)
    FetchContent_MakeAvailable(CommonLibSSE)
endif()
# powerofthree's warning level for our own code; CommonLib, nifly and vcpkg headers are external.
function(orm_warnings target)
    target_compile_options(${target} PRIVATE /MP /W4 /WX /external:anglebrackets /external:W0)
endfunction()
# One SKSE plugin: OpenRaceMenu.dll (previews/); the input hook lives in previews/src/InputHook.cpp.
add_subdirectory(previews)
