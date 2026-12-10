# Injected with -DCMAKE_PROJECT_licensecc_INCLUDE=<this file> by mayhem/build.sh.
#
# Upstream builds lccgen (the key/license generator its build runs to create the project key pair)
# from the extern/license-generator git submodule, which its cmake/Findlccgen.cmake fetches with
# `git submodule update` (network). The image caches that submodule's pinned source under
# /opt/toolchains/deps, and this file adds it as the same subdirectory upstream would, so the build
# runs offline. lccgen is a build tool, not fuzzed code: it is compiled with LCCGEN_CXX_FLAGS
# (no sanitizers), so the ASan/LSan runtime never runs during the build.
set(_lcc_saved_cxx_flags "${CMAKE_CXX_FLAGS}")
set(CMAKE_CXX_FLAGS "${LCCGEN_CXX_FLAGS}")
add_subdirectory("${LCCGEN_SOURCE_DIR}" "${CMAKE_BINARY_DIR}/extern/license-generator" EXCLUDE_FROM_ALL)
set(CMAKE_CXX_FLAGS "${_lcc_saved_cxx_flags}")
