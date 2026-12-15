cmake_minimum_required(VERSION 3.25)
project(DeviousPlaytime VERSION 1.1.1 LANGUAGES CXX)

set(COMMONLIB "${CMAKE_CURRENT_SOURCE_DIR}/external/CommonLibSSE-NG-alandtse" CACHE PATH "CommonLibSSE-NG checkout")
set(BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(ENABLE_SKYRIM_SE ON CACHE BOOL "" FORCE)
set(ENABLE_SKYRIM_AE ON CACHE BOOL "" FORCE)
set(ENABLE_SKYRIM_VR OFF CACHE BOOL "" FORCE)

if(MSVC)
    # Keep source_location strings relative in the plugin and CommonLib.
    file(TO_NATIVE_PATH "${CMAKE_CURRENT_SOURCE_DIR}" playtime_prefix)
    file(TO_NATIVE_PATH "${COMMONLIB}" commonlib_prefix)
    add_compile_options("/d1trimfile:${playtime_prefix}" "/d1trimfile:${commonlib_prefix}")
endif()
add_subdirectory("${COMMONLIB}" commonlib)
include("${COMMONLIB}/cmake/CommonLibSSE.cmake")

set(plugin_sources
    native/plugin.cpp
    native/ExprMatcher.cpp
    native/DeviceScanner.cpp
    native/PapyrusBindings.cpp
    native/IniConfig.cpp
)

add_commonlibsse_plugin(DeviousPlaytime
    NAME "DeviousPlaytime"
    AUTHOR "Devious Playtime"
    VERSION ${PROJECT_VERSION}
    SOURCES ${plugin_sources}
)

target_precompile_headers(DeviousPlaytime PRIVATE native/pch.h)
target_compile_definitions(DeviousPlaytime PRIVATE NOMINMAX DPT_VERSION="${PROJECT_VERSION}")
