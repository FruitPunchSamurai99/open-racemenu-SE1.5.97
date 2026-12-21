cmake_minimum_required(VERSION 4.2)
include(cmake/Version.cmake)
project(OpenRaceMenu VERSION ${OPENRM_VERSION} LANGUAGES NONE)

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
set(FFDEC_CLI "" CACHE FILEPATH "FFDec command-line executable")
if(NOT FFDEC_CLI)
    find_program(_FFDEC NAMES ffdec-cli.exe ffdec ffdec.sh
        HINTS "${CMAKE_CURRENT_SOURCE_DIR}/tools/FFDec" NO_DEFAULT_PATH)
    if(NOT _FFDEC)
        message(FATAL_ERROR "FFDec required. Set FFDEC_CLI or provide tools/FFDec.")
    endif()
    set(FFDEC_CLI "${_FFDEC}")
endif()

include(ImportToSWF)
include(SWFXMLPatch)
set(AS_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/source/actionscript")
AS_GlobalAssemble_Init(AS_SOURCE_DIR "${AS_SOURCE_DIR}")
include(source/swfsources.cmake)
AS_GlobalAssemble_Finalize()
add_custom_target(ActionScript ALL DEPENDS ${AS_TARGETS})

add_custom_target(native
    COMMAND "${CMAKE_COMMAND}" --preset Skyrim1_7_104
    COMMAND "${CMAKE_COMMAND}" --build --preset Skyrim1_7_104
    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/source/native"
    VERBATIM)

set(ORM_NATIVE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/build/native/previews/Release" CACHE PATH "Folder with OpenRaceMenu.dll")
add_custom_target(package_mod
    COMMAND "${CMAKE_COMMAND}" "-DBUILD_DIR=${CMAKE_CURRENT_BINARY_DIR}" "-DSOURCE_DIR=${CMAKE_CURRENT_SOURCE_DIR}"
        "-DVERSION=${PROJECT_VERSION}" "-DNATIVE_DIR=${ORM_NATIVE_DIR}" -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/Package.cmake"
    DEPENDS ActionScript native VERBATIM)
