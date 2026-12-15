# Included by libavif's project() before it looks for dependencies.
# The build uses the unmerged avif target and packages each archive separately.
if(DAV1D_PREFIX)
  add_library(dav1d::dav1d STATIC IMPORTED GLOBAL)
  set_target_properties(dav1d::dav1d PROPERTIES AVIF_LOCAL ON
    IMPORTED_LOCATION "${DAV1D_PREFIX}/lib/libdav1d.a"
    INTERFACE_INCLUDE_DIRECTORIES "${DAV1D_PREFIX}/include")
endif()

if(YUV_SOURCE)
  enable_language(CXX)
  file(GLOB sources "${YUV_SOURCE}/source/*.cc")
  list(FILTER sources EXCLUDE REGEX "/compare[^/]*\\.cc$")
  add_library(yuv STATIC ${sources})
  add_library(yuv::yuv ALIAS yuv)
  set_target_properties(yuv PROPERTIES AVIF_LOCAL ON)
  # AOM vendors the individual headers without the umbrella header.
  file(WRITE "${CMAKE_BINARY_DIR}/libyuv.h" "")
  foreach(header version convert convert_argb convert_from convert_from_argb planar_functions scale scale_argb scale_uv)
    file(APPEND "${CMAKE_BINARY_DIR}/libyuv.h" "#include <libyuv/${header}.h>\n")
  endforeach()
  target_include_directories(yuv PUBLIC "${YUV_SOURCE}/include" "${CMAKE_BINARY_DIR}")
  file(STRINGS "${YUV_SOURCE}/include/libyuv/version.h" version REGEX "^#define LIBYUV_VERSION [0-9]+")
  string(REGEX MATCH "[0-9]+" LIBYUV_VERSION "${version}")
  set(libyuv_FOUND ON)
endif()
