// host/stream.hpp and host/png.hpp (plan item 87, Task 11), compared with SDL_RWops and SDL_image.
#include "host_test.hpp"

#include <SDL.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <memory>
#include <random>
#include <string>
#include <vector>

#include "host/png.hpp"
#include "host/stream.hpp"

#ifdef D1DE_HAVE_SDL_IMAGE
extern "C" int IMG_SavePNG(SDL_Surface *surface, const char *file);
extern "C" SDL_Surface *IMG_LoadPNG_RW(SDL_RWops *src);
#endif

using namespace devilution;

namespace {

struct TempDir {
	std::filesystem::path path;

	TempDir()
	{
		std::string name = (std::filesystem::temp_directory_path() / "d1de_stream_XXXXXX").string();
		path = ::mkdtemp(name.data());
	}
	~TempDir() { std::filesystem::remove_all(path); }

	std::string File(const char *name) const { return (path / name).string(); }
};

std::vector<uint8_t> RandomBytes(size_t size, unsigned seed)
{
	std::mt19937 rng(seed);
	std::vector<uint8_t> bytes(size);
	for (uint8_t &b : bytes)
		b = static_cast<uint8_t>(rng());
	return bytes;
}

void WriteFile(const std::string &path, const std::vector<uint8_t> &bytes)
{
	std::ofstream(path, std::ios::binary).write(reinterpret_cast<const char *>(bytes.data()), bytes.size());
}

std::vector<uint8_t> ReadFile(const std::string &path)
{
	std::ifstream in(path, std::ios::binary);
	return { std::istreambuf_iterator<char>(in), {} };
}

int SdlWhence(host::Whence whence)
{
	return whence == host::Whence::Set ? RW_SEEK_SET : whence == host::Whence::Cur ? RW_SEEK_CUR : RW_SEEK_END;
}

/** The same random reads and seeks on both; seeks stay inside the data. */
void CompareWithRWops(SDL_RWops *rw, host::Stream &stream, int64_t size, unsigned seed)
{
	std::mt19937 rng(seed);
	CHECK(stream.Size() == size);
	CHECK(stream.Size() == SDL_RWsize(rw));
	std::vector<uint8_t> a(5000);
	std::vector<uint8_t> b(5000);
	for (int i = 0; i < 2000; ++i) {
		if (rng() % 2 == 0) {
			const int64_t target = rng() % (size + 1);
			const auto whence = static_cast<host::Whence>(rng() % 3);
			const int64_t offset = whence == host::Whence::Set ? target : whence == host::Whence::Cur ? target - stream.Tell() : target - size;
			CHECK(stream.Seek(offset, whence) == target);
			CHECK(SDL_RWseek(rw, offset, SdlWhence(whence)) == target);
		} else {
			const size_t objectSize = 1 + rng() % 9;
			const size_t count = rng() % 500;
			const size_t read = stream.Read(a.data(), objectSize, count);
			CHECK(read == SDL_RWread(rw, b.data(), objectSize, count));
			CHECK(std::equal(a.begin(), a.begin() + read * objectSize, b.begin()));
		}
		CHECK(stream.Tell() == SDL_RWtell(rw));
	}
}

std::vector<uint8_t> TestImage(int w, int h)
{
	std::vector<uint8_t> rgba = RandomBytes(static_cast<size_t>(w) * h * 4, 7);
	for (int i = 0; i < w * h; ++i) { // sprite-like: flat areas, clear pixels, some noise
		if (i % 5 != 0) {
			rgba[i * 4 + 0] = static_cast<uint8_t>(i / w);
			rgba[i * 4 + 1] = 40;
			rgba[i * 4 + 2] = 90;
			rgba[i * 4 + 3] = i % 3 == 0 ? 0 : 255;
		}
	}
	return rgba;
}

bool Load(const std::string &path, std::vector<uint8_t> &rgba, int &w, int &h)
{
	const std::unique_ptr<host::Stream> in = host::OpenFile(path.c_str(), "rb");
	return in != nullptr && host::LoadPngRGBA(*in, rgba, w, h);
}

} // namespace

HOST_TEST(stream_missing_file_is_null)
{
	TempDir dir;
	CHECK(host::OpenFile(dir.File("missing").c_str(), "rb") == nullptr);
	CHECK(std::string(host::GetStreamError()).find("missing") != std::string::npos);
	CHECK(host::OpenFile(dir.path.c_str(), "rb") == nullptr);
	CHECK(host::OpenFile("", "rb") == nullptr);
	CHECK(host::OpenFile(nullptr, "rb") == nullptr);
}

HOST_TEST(stream_read_seek_tell_size_match_rwops)
{
	TempDir dir;
	const std::vector<uint8_t> bytes = RandomBytes(20011, 1);
	WriteFile(dir.File("data"), bytes);
	SDL_RWops *rw = SDL_RWFromFile(dir.File("data").c_str(), "rb");
	const std::unique_ptr<host::Stream> stream = host::OpenFile(dir.File("data").c_str(), "rb");
	CHECK(rw != nullptr && stream != nullptr);
	CompareWithRWops(rw, *stream, bytes.size(), 2);
	SDL_RWclose(rw);
}

HOST_TEST(stream_memory_matches_rwops)
{
	const std::vector<uint8_t> bytes = RandomBytes(3001, 3);
	SDL_RWops *rw = SDL_RWFromConstMem(bytes.data(), static_cast<int>(bytes.size()));
	const std::unique_ptr<host::Stream> stream = host::OpenMemory(bytes.data(), bytes.size());
	CHECK(rw != nullptr && stream != nullptr);
	CompareWithRWops(rw, *stream, bytes.size(), 4);
	SDL_RWclose(rw);
}

HOST_TEST(stream_memory_bounds)
{
	const uint8_t bytes[10] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 };
	const std::unique_ptr<host::Stream> stream = host::OpenMemory(bytes, sizeof(bytes));
	uint8_t out[16] = {};
	CHECK(stream->Read(out, 1, 16) == 10);
	CHECK(out[9] == 9 && out[10] == 0);
	CHECK(stream->Read(out, 1, 1) == 0);
	CHECK(stream->Seek(-3, host::Whence::End) == 7);
	CHECK(stream->Read(out, 4, 1) == 0); // only three bytes are left
	CHECK(stream->Write(out, 1, 1) == 0); // read only
	CHECK(stream->Read(out, 0, 5) == 0);
}

HOST_TEST(stream_write_then_read_back)
{
	TempDir dir;
	const std::vector<uint8_t> bytes = RandomBytes(1000, 5);
	{
		const std::unique_ptr<host::Stream> out = host::OpenFile(dir.File("out").c_str(), "wb");
		CHECK(out != nullptr);
		CHECK(out->Write(bytes.data(), 10, 100) == 100);
		CHECK(out->Tell() == 1000);
		CHECK(out->Size() == 1000);
	} // the destructor closes the file
	CHECK(ReadFile(dir.File("out")) == bytes);
}

HOST_TEST(png_round_trip)
{
	TempDir dir;
	const std::vector<uint8_t> image = TestImage(61, 47);
	CHECK(host::SavePngRGBA(dir.File("a.png").c_str(), image.data(), 61, 47, 61 * 4));
	std::vector<uint8_t> loaded;
	int w = 0;
	int h = 0;
	CHECK(Load(dir.File("a.png"), loaded, w, h));
	CHECK(w == 61 && h == 47);
	CHECK(loaded == image);
	CHECK(!host::SavePngRGBA(dir.File("no/such/folder.png").c_str(), image.data(), 61, 47, 61 * 4));
}

HOST_TEST(png_broken_file_fails)
{
	TempDir dir;
	const std::vector<uint8_t> image = TestImage(61, 47);
	CHECK(host::SavePngRGBA(dir.File("a.png").c_str(), image.data(), 61, 47, 61 * 4));
	std::vector<uint8_t> bytes = ReadFile(dir.File("a.png"));
	std::vector<uint8_t> loaded;
	int w = 0;
	int h = 0;
	bytes.resize(bytes.size() / 2);
	WriteFile(dir.File("cut.png"), bytes);
	CHECK(!Load(dir.File("cut.png"), loaded, w, h));
	WriteFile(dir.File("noise.png"), RandomBytes(500, 6));
	CHECK(!Load(dir.File("noise.png"), loaded, w, h));
	WriteFile(dir.File("empty.png"), {});
	CHECK(!Load(dir.File("empty.png"), loaded, w, h));
}

#ifdef D1DE_HAVE_SDL_IMAGE
HOST_TEST(png_save_matches_img_savepng)
{
	TempDir dir;
	for (const int width : { 1, 64, 97 }) {
		const int height = 128;
		std::vector<uint8_t> image = TestImage(width, height);
		SDL_Surface *surface = SDL_CreateRGBSurfaceWithFormatFrom(image.data(), width, height, 32, width * 4, SDL_PIXELFORMAT_RGBA32);
		CHECK(IMG_SavePNG(surface, dir.File("sdl.png").c_str()) == 0);
		SDL_FreeSurface(surface);
		CHECK(host::SavePngRGBA(dir.File("host.png").c_str(), image.data(), width, height, width * 4));
		CHECK(ReadFile(dir.File("sdl.png")) == ReadFile(dir.File("host.png"))); // the same bytes, not only pixels
	}
}
#endif
