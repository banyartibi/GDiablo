// Files in a folder whose name has accents, and what Windows does otherwise with them (plan item 22): host/stream.hpp,
// host/paths.hpp and utils/file_util.h.
#include "host_test.hpp"

#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <memory>
#include <string>

#include "host/paths.hpp"
#include "host/stream.hpp"
#include "utils/file_util.h"

using namespace devilution;

#ifdef _WIN32 // on Linux test_game_controller.cpp has it
namespace devilution {

[[noreturn]] void app_fatal(string_view) // for utils/log.hpp; the real one ends the game
{
	std::abort();
}

} // namespace devilution
#endif

namespace {

const std::string Folder = "d1de files \xC3\x81rv\xC3\xADzt\xC5\xB1r\xC5\x91";

struct Accents {
	Accents()
	{
		std::filesystem::create_directory(std::filesystem::u8path(Folder));
	}
	~Accents()
	{
		std::error_code ec;
		std::filesystem::remove_all(std::filesystem::u8path(Folder), ec);
	}
};

bool Write(const std::string &name, const std::string &text)
{
	const std::unique_ptr<host::Stream> file = host::OpenFile((Folder + "/" + name).c_str(), "wb");
	return file != nullptr && file->Write(text.data(), 1, text.size()) == text.size();
}

std::string Read(const std::string &name)
{
	const std::unique_ptr<host::Stream> file = host::OpenFile((Folder + "/" + name).c_str(), "rb");
	if (file == nullptr)
		return "(none)";
	std::string text(static_cast<size_t>(file->Size()), '\0');
	file->Read(text.data(), 1, text.size());
	return text;
}

} // namespace

HOST_TEST(files_in_a_folder_with_accents)
{
	const Accents folder;
	const std::string text = "one\r\ntwo\n\x1A three";
	CHECK(Write("h\xC5\x91s.hsv", text));
	CHECK(Read("h\xC5\x91s.hsv") == text);
	CHECK(FileExists(Folder + "/h\xC5\x91s.hsv"));
	CHECK(!FileExists(Folder + "/nobody.hsv"));
	uintmax_t size = 0;
	CHECK(GetFileSize((Folder + "/h\xC5\x91s.hsv").c_str(), &size) && size == text.size());
	RemoveFile((Folder + "/h\xC5\x91s.hsv").c_str());
	CHECK(!FileExists(Folder + "/h\xC5\x91s.hsv"));
}

HOST_TEST(files_renamed_over_one_that_exists)
{
	const Accents folder;
	CHECK(Write("new", "new") && Write("old", "old one"));
	RenameFile((Folder + "/new").c_str(), (Folder + "/old").c_str());
	CHECK(Read("old") == "new");
	CHECK(Read("new") == "(none)");
}

HOST_TEST(files_a_folder_is_no_file)
{
	const Accents folder;
	CHECK(host::OpenFile(Folder.c_str(), "rb") == nullptr);
}

HOST_TEST(files_the_programs_own_folder)
{
	const std::string own = host::ExecutableDir();
	CHECK(!own.empty() && std::filesystem::is_directory(std::filesystem::u8path(own)));
	CHECK(own.back() == '/' || own.back() == '\\');
}
