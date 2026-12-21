macro(Add_SWF _TARGET_NAME _SWF_REL _XML_PATH)
    set(_SKIP_IN_RELEASE FALSE)
    set(_RAW_SOURCES ${ARGN})
    set(_SOURCES "")
    
    # A stack to keep track of the current path prefix
    set(_PREFIX_STACK "")
    set(_CURRENT_PREFIX "")
    set(_LAST_TOKEN "")

    foreach(_token IN LISTS _RAW_SOURCES)
        if("${_token}" STREQUAL "SKIP_IN_RELEASE")
            set(_SKIP_IN_RELEASE TRUE)
            set(_LAST_TOKEN "") # Keywords cannot be directory names
        elseif("${_token}" STREQUAL "{")
            # Validation: Check if the preceding token is a valid folder name
            if("${_LAST_TOKEN}" STREQUAL "" OR "${_LAST_TOKEN}" STREQUAL "{" OR "${_LAST_TOKEN}" STREQUAL "}")
                message(FATAL_ERROR "Add_SWF(${_TARGET_NAME}): '{' must be preceded by a directory name. Found: '${_LAST_TOKEN}'")
            endif()

            # The directory name was added to _SOURCES in the 'else' branch; remove it
            list(LENGTH _SOURCES _len)
            if(_len GREATER 0)
                math(EXPR _last_idx "${_len} - 1")
                list(REMOVE_AT _SOURCES ${_last_idx})
            endif()
            
            list(APPEND _PREFIX_STACK "${_LAST_TOKEN}")
            string(REPLACE ";" "/" _CURRENT_PREFIX "${_PREFIX_STACK}")
            set(_LAST_TOKEN "") # Reset to prevent nested push of same token
        elseif("${_token}" STREQUAL "}")
            # Validation: Check for stack underflow
            list(LENGTH _PREFIX_STACK _len)
            if(_len EQUAL 0)
                message(FATAL_ERROR "Add_SWF(${_TARGET_NAME}): Unexpected '}' found without matching '{'.")
            endif()

            # Pop from stack
            math(EXPR _last_idx "${_len} - 1")
            list(REMOVE_AT _PREFIX_STACK ${_last_idx})
            
            if(_PREFIX_STACK)
                string(REPLACE ";" "/" _CURRENT_PREFIX "${_PREFIX_STACK}")
            else()
                set(_CURRENT_PREFIX "")
            endif()
            set(_LAST_TOKEN "") # Reset after closing a block
        else()
            # Regular file or a potential directory name
            if(_CURRENT_PREFIX)
                list(APPEND _SOURCES "${_CURRENT_PREFIX}/${_token}")
            else()
                list(APPEND _SOURCES "${_token}")
            endif()
            set(_LAST_TOKEN "${_token}")
        endif()
    endforeach()

    # Validation: Check for unmatched open braces
    list(LENGTH _PREFIX_STACK _len)
    if(_len GREATER 0)
        message(FATAL_ERROR "Add_SWF(${_TARGET_NAME}): Missing closing '}' for directories: ${_PREFIX_STACK}")
    endif()

    # --- Logic for build starts here ---
    if(NOT (_SKIP_IN_RELEASE AND CMAKE_BUILD_TYPE STREQUAL "Release"))
        set(_BASE_SWF "${CMAKE_CURRENT_BINARY_DIR}/interface/base/${_SWF_REL}")
        set(_FINAL_SWF "${CMAKE_CURRENT_BINARY_DIR}/interface/${_SWF_REL}")

        # Rebuild base from XML
        Add_XML_Base(
            OUTPUT_SWF "${_BASE_SWF}"
            XML_PATH   "${_XML_PATH}"
        )

        # Inject ActionScript sources into that base
        Add_AS(
            TARGET_NAME  AS_${_TARGET_NAME}
            SWF_REL      "${_SWF_REL}"
            SWF_INPUT    "${_BASE_SWF}"
            SWF_OUTPUT   "${_FINAL_SWF}"
            SOURCES      ${_SOURCES}
            FRAME_SOURCES ${SWF_FRAME_SOURCES}
            FRAME_ROOT "${SWF_FRAME_ROOT}"
        )

        list(APPEND AS_TARGETS           AS_${_TARGET_NAME})
        list(APPEND SWF_COMPILED_OUTPUTS ${AS_${_TARGET_NAME}_OUTPUT})
    else()
        message(STATUS "[Build] Skipping ${_TARGET_NAME} (release build)")
    endif()
endmacro()
set(SWF_FRAME_SOURCES Frames/frame_1/DoAction.as)
Add_SWF(racesex_menu racesex_menu.swf racesex_menu.xml
    OpenRaceMenu/openracemenu {
        Bridge.as Model.as Widgets.as Navigation.as LeftList.as Motion.as Menu.as TextEntry.as Sculpt.as Presets.as PresetApply.as PresetHost.as Camera.as Colors.as Dyes.as Details.as
        compat { Skee.as Apprentice.as }
    }
    Common/openrm/ScrollBar.as Common/openrm/Layout.as
)
set(SWF_FRAME_ROOT "${AS_SOURCE_DIR}/Frames/BottomBar")
set(SWF_FRAME_SOURCES Frames/BottomBar/BottomBar.as)
Add_SWF(skyui_bottombar openrm/bottombar.swf skyui/bottombar.xml BottomBar/openrm/BottomBar.as)
set(SWF_FRAME_SOURCES "")
Add_SWF(skyui_buttonart openrm/buttonart.swf skyui/buttonart.xml)
# Loading spinner library (Skyrim's spinner art, no vanilla menu): imported by details/presets.
Add_SWF(openrm_spinner openrm/spinner.swf openrm/spinner.xml)
# Art used by several movies (scrollbar, filter menu, frames ...): imported by all of them.
Add_SWF(openrm_shared openrm/shared.swf openrm/shared.xml)
# Race skill-bonus icons (vector shapes): imported by racesex_menu.
Add_SWF(openrm_icons openrm/icons.swf openrm/icons.xml)
set(SWF_FRAME_ROOT "${AS_SOURCE_DIR}/Frames/ColorPicker")
set(SWF_FRAME_SOURCES Frames/ColorPicker/frame_1/DoAction.as)
Add_SWF(openrm_colorpicker openrm/colorpicker.swf openrm/colorpicker.xml
    ColorPicker/openrm/ColorPicker.as Common/openrm/Layout.as)
set(SWF_FRAME_ROOT "${AS_SOURCE_DIR}/Frames/MeshEditor")
set(SWF_FRAME_SOURCES Frames/MeshEditor/frame_1/DoAction.as)
Add_SWF(openrm_mesheditor openrm/mesheditor.swf openrm/mesheditor.xml
    MeshEditor/openrm/MeshEditor.as Common/openrm/Layout.as)
set(SWF_FRAME_ROOT "${AS_SOURCE_DIR}/Frames/Details")
set(SWF_FRAME_SOURCES Frames/Details/frame_1/DoAction.as)
Add_SWF(openrm_details openrm/details.swf openrm/details.xml
    Details/openrm/Details.as Common/openrm/ScrollBar.as Common/openrm/Layout.as)
set(SWF_FRAME_ROOT "${AS_SOURCE_DIR}/Frames/Presets")
set(SWF_FRAME_SOURCES Frames/Presets/frame_1/DoAction.as)
Add_SWF(openrm_presets openrm/presets.swf openrm/presets.xml
    Presets/openrm/PresetBrowser.as Presets/openrm/PresetIndex.as Common/openrm/ScrollBar.as Common/openrm/Layout.as)
