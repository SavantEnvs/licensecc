// lccinspector's license check: verifyLicense() in upstream's src/inspector/inspector.cpp, run on an
// untrusted .lic file. It calls acquire_license(LICENSE_PATH) for the default project, then parses the
// same file with SimpleIni (LoadFile + GetAllSections) and, for every section, copies the section name
// into CallerInformations::feature_name and calls acquire_license() for that feature.
//
// inspector.cpp is compiled into this harness unchanged, with its main() renamed, so verifyLicense()
// (a static function) is called as the inspector calls it for `lccinspector <file>`.
// State kept across inputs: the library's static facade and the host's hardware identification (not
// input-dependent), and std::cout/std::cerr pointed at no buffer (set once below), so the per-input
// verdict lines are not written.
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <string>
#include <unordered_map>
#include <vector>
#include <unistd.h>

#define main lccinspector_main
#include "../../src/inspector/inspector.cpp"
#undef main

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	std::cout.rdbuf(nullptr);
	std::cerr.rdbuf(nullptr);
	return 0;
}

// The input is written to a scratch .lic file whose path is the inspector's argument.
extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	const char* tmp = getenv("TMPDIR");
	if (tmp == nullptr || tmp[0] == '\0') tmp = "/tmp";
	char path[256];
	int n = snprintf(path, sizeof path, "%s/lccinsp-XXXXXX.lic", tmp);
	// verifyLicense copies the path into LicenseLocation::licenseData (char[LCC_API_MAX_LICENSE_DATA_LENGTH]).
	if (n <= 0 || (size_t)n >= sizeof path || (size_t)n >= LCC_API_MAX_LICENSE_DATA_LENGTH) return 0;
	int fd = mkstemps(path, 4);
	if (fd < 0) return 0;
	size_t off = 0;
	while (off < size) {
		ssize_t w = write(fd, data + off, size - off);
		if (w <= 0) break;
		off += (size_t)w;
	}
	close(fd);
	verifyLicense(path);
	unlink(path);
	return 0;
}
