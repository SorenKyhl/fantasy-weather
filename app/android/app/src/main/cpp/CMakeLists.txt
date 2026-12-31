cmake_minimum_required(VERSION 3.22)
project(snowfall LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
include(FetchContent)

# Only pinned public source archives. Asset files stay in the Flutter bundle.
function(fetch_dep name archive sha)
    # An optional offline cache can supply the same unpacked dependencies.
    if(DEFINED ENV{GLOBE_DEPS} AND IS_DIRECTORY "$ENV{GLOBE_DEPS}/${${name}_folder}")
        string(TOUPPER "${name}" upper)
        set(FETCHCONTENT_SOURCE_DIR_${upper} "$ENV{GLOBE_DEPS}/${${name}_folder}" CACHE PATH "")
    endif()
    FetchContent_Declare(${name} URL "https://codeload.github.com/${archive}"
        URL_HASH SHA256=${sha})
    FetchContent_GetProperties(${name})
    if(NOT ${name}_POPULATED)
        FetchContent_Populate(${name})
    endif()
    set(${name}_SOURCE_DIR "${${name}_SOURCE_DIR}" PARENT_SCOPE)
endfunction()
set(lzfse_folder lzfse-lzfse-1.0)
set(json_folder json-3.12.0)
set(stb_folder stb-013ac3beddff3dbffafd5177e7972067cd2b5083)
set(astc_folder astc-encoder-5.3.0)
fetch_dep(lzfse lzfse/lzfse/tar.gz/refs/tags/lzfse-1.0
    cf85f373f09e9177c0b21dbfbb427efaedc02d035d2aade65eb58a3cbf9ad267)
fetch_dep(json nlohmann/json/tar.gz/refs/tags/v3.12.0
    4b92eb0c06d10683f7447ce9406cb97cd4b453be18d7279320f7b2f025c10187)
fetch_dep(stb nothings/stb/tar.gz/013ac3beddff3dbffafd5177e7972067cd2b5083
    b01aa93e1a968aed55f43e072c98ee401d2f20e897aabdb1a166c7166886ed11)
fetch_dep(astc ARM-software/astc-encoder/tar.gz/refs/tags/5.3.0
    6bd248f460b90576f90a5499c0f6b8d785b3af3837bcab82607d9a3b5bba77e2)

set(LZ "${lzfse_SOURCE_DIR}/src")
add_library(unpack STATIC ${LZ}/lzfse_decode.c ${LZ}/lzfse_decode_base.c
    ${LZ}/lzfse_fse.c ${LZ}/lzvn_decode_base.c)
target_include_directories(unpack PUBLIC ${LZ})
set(ASTCENC_CLI OFF CACHE BOOL "" FORCE)
set(ASTCENC_ISA_NONE ON CACHE BOOL "" FORCE)
set(ASTCENC_UNIVERSAL_BUILD OFF CACHE BOOL "" FORCE)
set(ASTCENC_DECOMPRESSOR ON CACHE BOOL "" FORCE)
set(ASTCENC_WERROR OFF CACHE BOOL "" FORCE)
add_subdirectory(${astc_SOURCE_DIR} astc EXCLUDE_FROM_ALL)

get_filename_component(APP "${CMAKE_CURRENT_SOURCE_DIR}/../../../../.." ABSOLUTE)
set(LAB "${APP}/../labs/android")
set(TRANSLATE "${APP}/android/shaders/compile.py")
set(MSL "${APP}/assets/shaders")
# City toys all use the same calibrated square. Take only names from
# CastModel, never a filename supplied by a platform channel.
set(CAST "${APP}/lib/globe/cast.dart")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CAST}")
file(STRINGS "${CAST}" CITY_CASES REGEX "^  city[A-Z][a-zA-Z]*[(]'")
if(NOT CITY_CASES)
    message(FATAL_ERROR "No city objects in CastModel")
endif()
set(CITY_TABLE "")
set(CITY_IDS "")
foreach(line IN LISTS CITY_CASES)
    string(REGEX MATCH "city[A-Z][a-zA-Z]*" name "${line}")
    string(REGEX MATCH "'([a-z-]+)'" id "${line}")
    string(APPEND CITY_IDS "{\"${CMAKE_MATCH_1}\", \"${name}\"},\n")
    foreach(ext .cast .webp -28.webp -44.webp)
        if(NOT EXISTS "${APP}/assets/cast/${name}${ext}")
            message(FATAL_ERROR "Missing cast asset for ${name}${ext}")
        endif()
    endforeach()
    string(APPEND CITY_TABLE "{\"${name}\", cityFit},\n")
endforeach()
file(GENERATE OUTPUT city-models.inc CONTENT "${CITY_TABLE}")
file(GENERATE OUTPUT city-ids.inc CONTENT "${CITY_IDS}")

# A paired take can ship before the public enum gains a standalone case.
# Generate the native fits from the same bundled catalog that selects props.
set(PIECE_CATALOG "${APP}/assets/cast/motion-catalog.json")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${PIECE_CATALOG}")
file(READ "${PIECE_CATALOG}" BOOK)
string(JSON PIECES GET "${BOOK}" pieces)
string(JSON PIECE_COUNT LENGTH "${PIECES}")
math(EXPR LAST_PIECE "${PIECE_COUNT} - 1")
set(PIECE_TABLE "")
foreach(index RANGE ${LAST_PIECE})
    string(JSON name MEMBER "${PIECES}" ${index})
    if(NOT name MATCHES "^[a-zA-Z][a-zA-Z0-9_]*$" OR
       NOT EXISTS "${APP}/assets/cast/${name}.cast" OR
       NOT EXISTS "${APP}/assets/cast/${name}.webp")
        message(FATAL_ERROR "Invalid cast piece ${name}")
    endif()
    foreach(key center foot scale pitch)
        string(JSON kind TYPE "${PIECES}" "${name}" "${key}")
        if(NOT kind STREQUAL "NUMBER")
            message(FATAL_ERROR "Non-numeric cast fit for ${name}.${key}")
        endif()
        string(JSON ${key} GET "${PIECES}" "${name}" "${key}")
    endforeach()
    if(name STREQUAL "inviteTicket")
        set(shadow .388f)
    else()
        set(shadow .405f)
    endif()
    # Like a city, every standalone piece previews above the skyline.
    string(APPEND PIECE_TABLE "{\"${name}\", {float(${center}), float(${foot}), float(${scale}), float(${pitch}), ${shadow}, 1, true}},\n")
endforeach()
file(GENERATE OUTPUT piece-models.inc CONTENT "${PIECE_TABLE}")


find_package(Python3 3.9 REQUIRED COMPONENTS Interpreter)
find_program(GLSLC glslc HINTS "${CMAKE_ANDROID_NDK}/shader-tools/${ANDROID_HOST_TAG}"
    "${CMAKE_ANDROID_NDK}/shader-tools/darwin-x86_64"
    "${CMAKE_ANDROID_NDK}/shader-tools/linux-x86_64" REQUIRED)
add_custom_command(OUTPUT shaders.inc
    COMMAND ${Python3_EXECUTABLE} ${TRANSLATE} --glslc ${GLSLC} --out ${CMAKE_CURRENT_BINARY_DIR}
    DEPENDS ${TRANSLATE} ${MSL}/Earth.metal ${MSL}/CityBars.metal ${MSL}/CityWeather.metal ${MSL}/Cast.metal
    VERBATIM)

add_library(earth STATIC shaders.inc gpu.cpp assets.cpp renderer.cpp camera.cpp cities.cpp scene.cpp probe.cpp tiles.cpp weather.cpp layout.cpp duel.cpp
    cast/asset.cpp cast/motion.cpp cast/choreography.cpp cast/grip.cpp cast/object.cpp cast/interaction.cpp
    cast/stage.cpp cast/commands.cpp cast/cue.cpp telemetry.cpp)
target_include_directories(earth PUBLIC . "${json_SOURCE_DIR}/single_include"
    PRIVATE ${stb_SOURCE_DIR} ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(earth PRIVATE unpack astcdec-none-static)
target_compile_options(earth PRIVATE -ffp-contract=off -Wall -Wextra -Wno-missing-field-initializers)
if(ANDROID)
    target_compile_definitions(earth PUBLIC VK_USE_PLATFORM_ANDROID_KHR)
    add_library(snowfall SHARED android.cpp)
    target_link_libraries(snowfall PRIVATE earth android vulkan log)
else()
    find_package(Vulkan REQUIRED)
    target_link_libraries(earth PUBLIC Vulkan::Vulkan)
    add_executable(plates "${LAB}/plates.cpp")
    target_link_libraries(plates PRIVATE earth)
    add_executable(plan "${LAB}/plan.cpp")
    target_link_libraries(plan PRIVATE earth)
endif()

option(GLOBE_TESTS "Build the standalone renderer tests" OFF)
if(GLOBE_TESTS)
    add_executable(rig-trace "${LAB}/rig_trace.cpp")
    target_link_libraries(rig-trace PRIVATE earth)
    target_compile_options(rig-trace PRIVATE -ffp-contract=off -Wall -Wextra)
    add_executable(earth-tests "${LAB}/native-tests.cpp")
    target_link_libraries(earth-tests PRIVATE earth)
    target_compile_options(earth-tests PRIVATE -ffp-contract=off -Wall -Wextra)
    if(ANDROID)
        target_link_libraries(rig-trace PRIVATE android vulkan log)
        target_link_libraries(earth-tests PRIVATE android vulkan log)
    endif()
endif()
