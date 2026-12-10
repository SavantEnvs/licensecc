#!/usr/bin/env bash
#
# mayhem/build.sh — build licensecc's fuzz harnesses and its upstream test suite.
#
# Runs in the commit image as `mayhem` in /mayhem; CC/CXX/SANITIZER_FLAGS/LIB_FUZZING_ENGINE/
# STANDALONE_FUZZ_MAIN come from the base image. Idempotent and offline:
#  * lccgen (upstream's extern/license-generator submodule) is built from its pinned source cached in
#    the image at $LCCGEN_SRC (mayhem/cmake/lccgen-subproject.cmake), so CMake never runs
#    `git submodule update`.
#  * The licensing project (RSA key pair + generated headers) is committed under
#    mayhem/lcc-project/DEFAULT, so every (re)build embeds the same public key and the committed
#    fixture/seed licenses, signed with that key, stay valid. lccgen only creates keys that are missing.
#  * LCC_NTP_CHECK=0 (LCC_NTP_CHECK_NO, upstream's offline setting in licensecc_properties.h): dates
#    are checked against the system clock instead of querying pool.ntp.org on every license.
# Build trees live under build/ (gitignored upstream: `build/*`).
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
: "${LCCGEN_SRC:=/opt/toolchains/deps/lcc-license-generator-35595f0/src}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
PROJ="$SRC/mayhem/lcc-project"
LCC_INC="$PROJ/DEFAULT/include/licensecc/DEFAULT"
COMMON_CMAKE=(-DLCC_PROJECTS_BASE_DIR="$PROJ" -DLCC_PROJECT_NAME=DEFAULT -DSTATIC_RUNTIME=OFF
              -DCMAKE_PROJECT_licensecc_INCLUDE="$SRC/mayhem/cmake/lccgen-subproject.cmake"
              -Dlccgen_DIR="$SRC/mayhem/cmake" -DLCCGEN_SOURCE_DIR="$LCCGEN_SRC"
              -DLCCGEN_CXX_FLAGS="-O2 -g -gdwarf-3")

# 1) The library, instrumented (sanitizers + SanCov) with DWARF 3, no tests.
#    CMAKE_BUILD_TYPE=None keeps asserts (no -DNDEBUG); -O1 for speed.
#    LOG_DISABLED (upstream's switch in src/library/base/logger.h) compiles the library's logger out:
#    it appends every acquire_license() verdict to $TMPDIR/open-license.log, a file outside the scratch
#    dir that would grow without bound across fuzz inputs.
FUZZ_CXXFLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -O1 -fsanitize=fuzzer-no-link -DLCC_NTP_CHECK=0 -DLOG_DISABLED=1"
cmake -S . -B build/fuzz "${COMMON_CMAKE[@]}" -DCMAKE_BUILD_TYPE=None -DBUILD_TESTING=OFF \
      -DCMAKE_CXX_FLAGS="$FUZZ_CXXFLAGS"
cmake --build build/fuzz -j"$MAYHEM_JOBS" --target licensecc
LIB="$SRC/build/fuzz/src/library/liblicensecc.a"

# 2) Harnesses: libFuzzer binary + standalone reproducer each, LSan off (SPEC §6.2 item 15).
mkdir -p build/harness
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o build/harness/lsan_off.o
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o build/harness/standalone_main.o
# fuzz_lccinspector compiles upstream's src/inspector/inspector.cpp into the harness (main renamed).
for name in fuzz_acquire_license_plain fuzz_acquire_license_path fuzz_lccinspector; do
  src="mayhem/harnesses/$name.cpp"
  flags=($SANITIZER_FLAGS $DEBUG_FLAGS -O1 -std=c++11 -DLCC_NTP_CHECK=0 -DLOG_DISABLED=1 -I"$SRC/include" -I"$LCC_INC")
  $CXX "${flags[@]}" $LIB_FUZZING_ENGINE "$src" build/harness/lsan_off.o "$LIB" \
       -lcrypto -lpthread -ldl -o "$SRC/$name"
  $CXX "${flags[@]}" "$src" build/harness/standalone_main.o build/harness/lsan_off.o "$LIB" \
       -lcrypto -lpthread -ldl -o "$SRC/$name-standalone"
done

# 3) The upstream test suite and lccinspector, with the project's normal flags (oracle build).
cmake -S . -B build/tests "${COMMON_CMAKE[@]}" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=ON \
      -DCMAKE_CXX_FLAGS="-DLCC_NTP_CHECK=0 $COVERAGE_FLAGS" -DCMAKE_EXE_LINKER_FLAGS="$COVERAGE_FLAGS"
cmake --build build/tests -j"$MAYHEM_JOBS"
