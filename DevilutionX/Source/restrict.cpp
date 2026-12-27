/**
 * @file restrict.cpp
 *
 * Implementation of functionality for checking if the game will be able run on the system.
 */

#include "appfat.h"
#include "host/stream.hpp"
#include "utils/file_util.h"
#include "utils/paths.h"

namespace devilution {

void ReadOnlyTest()
{
	const std::string path = paths::PrefPath() + "Diablo1ReadOnlyTest.foo";
	if (host::OpenFile(path.c_str(), "w") == nullptr) {
		DirErrorDlg(paths::PrefPath());
	}

	RemoveFile(path.c_str());
}

} // namespace devilution
