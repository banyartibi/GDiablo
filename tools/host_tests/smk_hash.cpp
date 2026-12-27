// smk_hash <file.smk>: prints the SHA-256 of every decoded frame (8-bit pixels) and palette (768 bytes), one
// line per frame as "<index> <frame sha256> <palette sha256>", then "audio <sha256 of all decoded PCM>" over
// every audio track in order. Used by scripts/sdl_baseline.sh to prove the video path decodes identically
// before and after the SDL-free core change (plan item 87).
#include <SmackerDecoder.h>
#include <openssl/evp.h>

#include <cstdint>
#include <cstdio>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "host/stream.hpp"

namespace {
std::string Sha256(const void *data, size_t size)
{
	unsigned char digest[EVP_MAX_MD_SIZE];
	unsigned int len = 0;
	EVP_Digest(data, size, digest, &len, EVP_sha256(), nullptr);
	static const char *hex = "0123456789abcdef";
	std::string out;
	for (unsigned int i = 0; i < len; ++i) {
		out += hex[digest[i] >> 4];
		out += hex[digest[i] & 15];
	}
	return out;
}
} // namespace

int main(int argc, char **argv)
{
	if (argc != 2) {
		std::fprintf(stderr, "usage: %s <file.smk>\n", argv[0]);
		return 2;
	}
	std::unique_ptr<devilution::host::Stream> file = devilution::host::OpenFile(argv[1], "rb");
	if (file == nullptr) {
		std::fprintf(stderr, "cannot open %s\n", argv[1]);
		return 2;
	}
	SmackerHandle handle = Smacker_Open(std::move(file));
	if (!handle.isValid) {
		std::fprintf(stderr, "not a Smacker file: %s\n", argv[1]);
		return 2;
	}
	uint32_t width = 0;
	uint32_t height = 0;
	Smacker_GetFrameSize(handle, width, height);
	const uint32_t frames = Smacker_GetNumFrames(handle);
	const uint32_t tracks = Smacker_GetNumAudioTracks(handle);
	std::vector<uint8_t> frame(static_cast<size_t>(width) * height);
	std::vector<uint8_t> palette(768);
	std::vector<std::vector<int16_t>> audio(tracks);
	for (uint32_t i = 0; i < frames; ++i) {
		Smacker_GetPalette(handle, palette.data());
		Smacker_GetFrame(handle, frame.data());
		std::printf("%u %s %s\n", i, Sha256(frame.data(), frame.size()).c_str(), Sha256(palette.data(), palette.size()).c_str());
		for (uint32_t t = 0; t < tracks; ++t) {
			const SmackerAudioInfo info = Smacker_GetAudioTrackDetails(handle, t);
			std::vector<int16_t> buf(info.idealBufferSize / 2 + 1);
			const uint32_t bytes = Smacker_GetAudioData(handle, t, buf.data());
			audio[t].insert(audio[t].end(), buf.begin(), buf.begin() + bytes / 2);
		}
		if (i + 1 < frames)
			Smacker_GetNextFrame(handle);
	}
	std::vector<int16_t> all;
	for (const auto &t : audio)
		all.insert(all.end(), t.begin(), t.end());
	std::printf("audio %s\n", Sha256(all.data(), all.size() * sizeof(int16_t)).c_str());
	Smacker_Close(handle);
	return 0;
}
