// Shared body of the licensecc acquire_license() fuzz harnesses.
// Each harness defines LCC_FUZZ_DATA_TYPE (a LCC_LICENSE_DATA_TYPE), and LCC_FUZZ_FILE_INPUT for
// LICENSE_PATH, before including this file.
//
// The license is the untrusted input of licensecc: it reaches the library through the
// LicenseLocation the caller passes to acquire_license(), either inline (LICENSE_PLAIN_DATA) or as a
// ';'-separated list of file paths (LICENSE_PATH). There is no LICENSE_ENCODED target: every 1-2 byte
// license encodes to a padded 4-char string on which license::unbase64 (base64.cpp:130) underflows, so
// it crashes on libFuzzer's built-in first input; unbase64 is still fuzzed on arbitrary text through the
// client-signature field.
// Every input is verified twice: once for the default project (no CallerInformations), once for
// the feature "FEATUREX", so both the project and the per-feature lookup paths are reached.
//
// State kept across inputs: the library's static facade (license locator strategies and the
// verifier, which are configured at compile time and not changed by a license) and the
// hardware-identification results of the host, which do not depend on the input.
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <unistd.h>

#include <licensecc/licensecc.h>

static LCC_EVENT_TYPE lcc_verify(const LicenseLocation* loc) {
	LicenseInfo info;
	memset(&info, 0, sizeof info);
	LCC_EVENT_TYPE r = acquire_license(nullptr, loc, &info);
	CallerInformations ci;
	memset(&ci, 0, sizeof ci);
	strncpy(ci.feature_name, "FEATUREX", sizeof ci.feature_name - 1);
	memset(&info, 0, sizeof info);
	acquire_license(&ci, loc, &info);
	return r;
}

#ifdef LCC_FUZZ_FILE_INPUT
// The input is written to a scratch .lic file whose path is passed as the license location.
extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	const char* tmp = getenv("TMPDIR");
	if (tmp == nullptr || tmp[0] == '\0') tmp = "/tmp";
	LicenseLocation loc;
	memset(&loc, 0, sizeof loc);
	int n = snprintf(loc.licenseData, sizeof loc.licenseData, "%s/lccfuzz-XXXXXX.lic", tmp);
	if (n <= 0 || (size_t)n >= sizeof loc.licenseData) return 0;
	int fd = mkstemps(loc.licenseData, 4);
	if (fd < 0) return 0;
	size_t off = 0;
	while (off < size) {
		ssize_t w = write(fd, data + off, size - off);
		if (w <= 0) break;
		off += (size_t)w;
	}
	close(fd);
	loc.license_data_type = LICENSE_PATH;
	lcc_verify(&loc);
	unlink(loc.licenseData);
	return 0;
}
#else
extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	LicenseLocation loc;
	memset(&loc, 0, sizeof loc);
	// API contract (datatypes.h): licenseData is a NUL-terminated char[LCC_API_MAX_LICENSE_DATA_LENGTH].
	if (size >= sizeof loc.licenseData) return -1;
	memcpy(loc.licenseData, data, size);
	loc.license_data_type = (LCC_LICENSE_DATA_TYPE)LCC_FUZZ_DATA_TYPE;
	lcc_verify(&loc);
	return 0;
}
#endif
