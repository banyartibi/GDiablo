// Extract one decrypted, decompressed file from a (possibly encrypted) MPQ archive.
//
//   extract_mpq_file <archive.mpq> <internal/name> <output/path>
//
// Plan task T-4: the level files of DIABDAT.MPQ are encrypted, which mpyq (Python) cannot
// read and 7-Zip cannot open at all. libmpq - vendored in the DevilutionX build tree and
// already decrypting the game's MPQs at runtime - can, so this tiny dumper links against
// liblibmpq.a and can recreate extracted_assets/levels/... from the player's own MPQ. Rule #12: everything extracted is
// derived from Blizzard's art and stays local, never committed.
//
// The name lookup tries the given spelling plus case/separator variants; classic Diablo
// archives store e.g. LEVELS\L1DATA\L1.CEL.
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <filesystem>

#include <libmpq/mpq.h>

namespace fs = std::filesystem;

static std::vector<std::string> nameVariants(const std::string &name)
{
	std::vector<std::string> variants;
	variants.push_back(name);
	for (bool upper : { true, false }) {
		for (char sep : { '\\', '/' }) {
			std::string variant;
			for (char c : name) {
				if (c == '\\' || c == '/') {
					variant.push_back(sep);
				} else {
					variant.push_back(upper ? static_cast<char>(std::toupper(static_cast<unsigned char>(c)))
						: static_cast<char>(std::tolower(static_cast<unsigned char>(c))));
				}
			}
			variants.push_back(variant);
		}
	}
	return variants;
}

int main(int argc, char **argv)
{
	if (argc < 4) {
		std::fprintf(stderr, "Usage: %s <archive.mpq> <internal/name> <output/path>\n", argv[0]);
		return 1;
	}
	mpq_archive_s *archive = nullptr;
	int32_t rc = libmpq__archive_open(&archive, argv[1], -1);
	if (rc != 0) {
		std::fprintf(stderr, "Cannot open %s: %s\n", argv[1], libmpq__strerror(rc));
		return 2;
	}
	uint32_t fileNumber = 0;
	for (const std::string &variant : nameVariants(argv[2])) {
		uint32_t number = 0;
		if (libmpq__file_number(archive, variant.c_str(), &number) == 0 && number != 0) {
			fileNumber = number;
			break;
		}
	}
	if (fileNumber == 0) {
		std::fprintf(stderr, "File not found in archive: %s\n", argv[2]);
		libmpq__archive_close(archive);
		return 3;
	}
	libmpq__off_t unpacked = 0;
	rc = libmpq__file_size_unpacked(archive, fileNumber, &unpacked);
	if (rc != 0 || unpacked <= 0) {
		std::fprintf(stderr, "Size query failed for %s: %s\n", argv[2], libmpq__strerror(rc));
		libmpq__archive_close(archive);
		return 4;
	}
	std::vector<unsigned char> buffer(static_cast<size_t>(unpacked));
	libmpq__off_t transferred = 0;
	rc = libmpq__file_read(archive, fileNumber, buffer.data(), unpacked, &transferred);
	libmpq__archive_close(archive);
	if (rc != 0 || transferred != unpacked) {
		std::fprintf(stderr, "Read failed for %s: %s (%lld of %lld bytes)\n", argv[2], libmpq__strerror(rc),
			static_cast<long long>(transferred), static_cast<long long>(unpacked));
		return 4;
	}
	const fs::path out(argv[3]);
	std::error_code ec;
	fs::create_directories(out.parent_path(), ec);
	FILE *f = std::fopen(out.c_str(), "wb");
	if (f == nullptr) {
		std::fprintf(stderr, "Cannot write %s\n", argv[3]);
		return 5;
	}
	const size_t written = std::fwrite(buffer.data(), 1, buffer.size(), f);
	std::fclose(f);
	if (written != buffer.size()) {
		std::fprintf(stderr, "Short write on %s\n", argv[3]);
		return 5;
	}
	std::printf("%s -> %s (%lld bytes)\n", argv[2], argv[3], static_cast<long long>(unpacked));
	return 0;
}