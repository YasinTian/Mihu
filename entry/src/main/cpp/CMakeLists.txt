cmake_minimum_required(VERSION 3.5.0)
project(mihu_napi)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

if(DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif()

set(CMAKE_SKIP_RPATH TRUE)
add_library(mihomo_core SHARED IMPORTED)
set_target_properties(mihomo_core PROPERTIES
    IMPORTED_LOCATION ${NATIVERENDER_ROOT_PATH}/../../../libs/${OHOS_ARCH}/libmihomo_core.so
    IMPORTED_SONAME "libmihomo_core.so"
)

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

add_library(mihu_napi SHARED mihu_napi.cpp)
target_link_libraries(mihu_napi PUBLIC mihomo_core libace_napi.z.so hilog_ndk.z)
