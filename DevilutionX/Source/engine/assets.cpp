#include "engine/assets.hpp"

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <string>

#include "host/environment.hpp"
#include "init.h"
#include "utils/file_util.h"
#include "utils/log.hpp"
#include "utils/paths.h"
#include "utils/str_cat.hpp"

#ifndef UNPACKED_MPQS
#include "mpq/mpq_stream.hpp"
#endif

namespace devilution {

// Plan item 35: same D1DE_REPO_ROOT pattern as RemasterRoot() in remaster_exporter.cpp
static std::string D1deRepoRoot()
{
	return host::Environment("D1DE_REPO_ROOT").value_or("");
}

namespace {

#ifdef UNPACKED_MPQS
char *FindUnpackedMpqFile(char *relativePath)
{
	char *path = nullptr;
	const auto at = [&](const std::optional<std::string> &unpackedDir) -> bool {
		if (!unpackedDir)
			return false;
		path = relativePath - unpackedDir->size();
		std::memcpy(path, unpackedDir->data(), unpackedDir->size());
		if (FileExists(path))
			return true;
		path = nullptr;
		return false;
	};
	at(font_data_path) || at(lang_data_path)
	    || (gbIsHellfire && at(hellfire_data_path))
	    || at(spawn_data_path) || at(diabdat_data_path);
	return path;
}
#else
std::unique_ptr<host::Stream> OpenOptionalFile(const std::string &path)
{
	return host::OpenFile(path.c_str(), "rb");
}

bool FindMpqFile(const char *filename, MpqArchive **archive, uint32_t *fileNumber)
{
	std::string mpqName;
	const char *query = filename;
	if (std::strchr(filename, '/') != nullptr) {
		mpqName = filename;
		for (char &c : mpqName) {
			if (c == '/') c = '\\';
		}
		query = mpqName.c_str();
	}
	const MpqArchive::FileHash fileHash = MpqArchive::CalculateFileHash(query);
	const auto at = [=](std::optional<MpqArchive> &src) -> bool {
		if (src && src->GetFileNumber(fileHash, *fileNumber)) {
			*archive = &(*src);
			return true;
		}
		return false;
	};

	return at(font_mpq) || at(lang_mpq) || at(devilutionx_mpq)
	    || (gbIsHellfire && (at(hfvoice_mpq) || at(hfmusic_mpq) || at(hfbarb_mpq) || at(hfbard_mpq) || at(hfmonk_mpq) || at(hellfire_mpq))) || at(spawn_mpq) || at(diabdat_mpq);
}
#endif

} // namespace

#ifdef UNPACKED_MPQS
AssetRef FindAsset(const char *filename)
{
	AssetRef result;
	result.path[0] = '\0';

	const string_view filenameStr = filename;
	char pathBuf[AssetRef::PathBufSize];
	char *const pathEnd = pathBuf + AssetRef::PathBufSize;
	char *const relativePath = &pathBuf[AssetRef::PathBufSize - filenameStr.size() - 1];
	*BufCopy(relativePath, filenameStr) = '\0';

#ifndef _WIN32
	std::replace(relativePath, pathEnd, '\\', '/');
#endif
	// Absolute path:
	if (relativePath[0] == '/') {
		if (FileExists(relativePath)) {
			*BufCopy(result.path, string_view(relativePath, filenameStr.size())) = '\0';
		}
		return result;
	}

	// Unpacked MPQ file:
	char *const unpackedMpqPath = FindUnpackedMpqFile(relativePath);
	if (unpackedMpqPath != nullptr) {
		*BufCopy(result.path, string_view(unpackedMpqPath, pathEnd - unpackedMpqPath)) = '\0';
		return result;
	}

	// The `/assets` directory next to the devilutionx binary.
	const std::string &assetsPathPrefix = paths::AssetsPath();
	char *assetsPath = relativePath - assetsPathPrefix.size();
	std::memcpy(assetsPath, assetsPathPrefix.data(), assetsPathPrefix.size());
	if (FileExists(assetsPath)) {
		*BufCopy(result.path, string_view(assetsPath, pathEnd - assetsPath)) = '\0';
	}
	return result;
}
#else
AssetRef FindAsset(const char *filename)
{
	AssetRef result;
	std::string relativePath = filename;
#ifndef _WIN32
	std::replace(relativePath.begin(), relativePath.end(), '\\', '/');
#endif

	if (relativePath[0] == '/') {
		result.directHandle = OpenOptionalFile(relativePath);
		if (result.directHandle != nullptr) {
			return result;
		}
	}

	// Files in the `PrefPath()` directory can override MPQ contents.
	{
		const std::string path = paths::PrefPath() + relativePath;
		result.directHandle = OpenOptionalFile(path);
		if (result.directHandle != nullptr) {
			LogVerbose("Loaded MPQ file override: {}", path);
			return result;
		}
	}

	// 1. The assets folder of the repo (DevilutionX's own files: fonts, panels, translations):
	if (const std::string root = D1deRepoRoot(); !root.empty()) {
		const std::string wsPath = root + "/assets/" + relativePath;
		result.directHandle = OpenOptionalFile(wsPath);
		if (result.directHandle != nullptr) {
			Log("Loaded from the repo's assets folder: {}", wsPath);
			return result;
		}
	}

	// 2. The assets folder that the host set:
	result.directHandle = OpenOptionalFile(paths::AssetsPath() + relativePath);
	if (result.directHandle != nullptr) {
		Log("Loaded from the assets folder: {}", paths::AssetsPath() + relativePath);
		return result;
	}

	// Look for the file in all the MPQ archives:
	std::string mpqName = filename;
	for (char &c : mpqName) {
		if (c == '/') c = '\\';
	}
	if (FindMpqFile(mpqName.c_str(), &result.archive, &result.fileNumber)) {
		result.filename = std::move(mpqName);
		return result;
	}

	return result;
}
#endif

AssetHandle OpenAsset(AssetRef &&ref, bool threadsafe)
{
#if UNPACKED_MPQS
	return AssetHandle { OpenFile(ref.path, "rb") };
#else
	if (ref.archive != nullptr)
		return AssetHandle { OpenMpqFileStream(*ref.archive, ref.fileNumber, ref.filename.c_str(), threadsafe) };
	return AssetHandle { std::move(ref.directHandle) };
#endif
}

AssetHandle OpenAsset(const char *filename, bool threadsafe)
{
	AssetRef ref = FindAsset(filename);
	if (!ref.ok())
		return AssetHandle {};
	return OpenAsset(std::move(ref), threadsafe);
}

AssetHandle OpenAsset(const char *filename, size_t &fileSize, bool threadsafe)
{
	AssetRef ref = FindAsset(filename);
	if (!ref.ok())
		return AssetHandle {};
	fileSize = ref.size();
	return OpenAsset(std::move(ref), threadsafe);
}

std::unique_ptr<host::Stream> OpenAssetAsStream(const char *filename, bool threadsafe)
{
#ifdef UNPACKED_MPQS
	AssetRef ref = FindAsset(filename);
	if (!ref.ok())
		return nullptr;
	return host::OpenFile(ref.path, "rb");
#else
	return OpenAsset(filename, threadsafe).handle;
#endif
}

} // namespace devilution
