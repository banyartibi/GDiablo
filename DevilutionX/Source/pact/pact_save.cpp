#include "pact/pact_save.hpp"

#include <algorithm>
#include <iterator>
#include <memory>
#include <vector>

#include "loadsave.h"
#include "pact/pact_demons.hpp"
#include "pact/pact_spells.hpp"
#include "player.h"
#include "utils/endian_read.hpp"
#include "utils/endian_write.hpp"

namespace devilution {

namespace {

constexpr const char *PartName = "pact";
constexpr uint32_t Version = 1;

bool Skipped; // for tests

} // namespace

void SavePact(SaveWriter &saveWriter, const Player &player)
{
	if (player._pClass != HeroClass::Warlock || Skipped) {
		saveWriter.RemoveHashEntry(PartName);
		return;
	}
	std::vector<uint8_t> part(sizeof(uint32_t));
	WriteLE32(part.data(), Version);
	part.insert(part.end(), std::begin(player._pSplLvl), std::end(player._pSplLvl));
	const DemonState demon = GetDemonState();
	part.push_back(demon.alive ? 1 : 0);
	part.resize(part.size() + sizeof(uint32_t));
	WriteLE32(&part[part.size() - sizeof(uint32_t)], static_cast<uint32_t>(demon.life));
	part.push_back(static_cast<uint8_t>(BoundCount()));
	for (int place : BoundDemons())
		part.push_back(static_cast<uint8_t>(place));
	const std::vector<LeftDemon> &left = LeftDemons(); // since 0.6.2; an older game does not read on to here
	const size_t count = std::min<size_t>(left.size(), UINT8_MAX);
	part.push_back(static_cast<uint8_t>(count));
	for (size_t i = 0; i < count; i++) {
		part.push_back(left[i].level);
		part.push_back(left[i].place);
		part.resize(part.size() + sizeof(uint16_t));
		WriteLE16(&part[part.size() - sizeof(uint16_t)], left[i].type);
	}
	SavePart(saveWriter, PartName, part.data(), part.size());
}

void LoadPact(std::optional<SaveReader> archive, Player &player)
{
	std::fill(&player._pSplLvl[MAX_SPELLS], std::end(player._pSplLvl), 0); // of the hero before him
	if (player._pClass != HeroClass::Warlock)
		return;
	NewDemon(); // for a save without his part
	size_t size = 0;
	const std::unique_ptr<byte[]> part = archive ? ReadArchive(*archive, PartName, &size) : nullptr;
	constexpr size_t Levels = std::size(decltype(player._pSplLvl) {});
	if (part != nullptr && size >= sizeof(uint32_t) + Levels) {
		const auto *data = reinterpret_cast<const uint8_t *>(part.get());
		if (LoadLE32(data) <= Version) {
			for (size_t i = 0; i < Levels; i++) {
				if (IsPactSpell(static_cast<SpellID>(i)))
					player._pSplLvl[i] = std::min<uint8_t>(data[sizeof(uint32_t) + i], MaxSpellLevel);
			}
			const uint8_t *demon = data + sizeof(uint32_t) + Levels;
			const uint8_t *bound = demon + 1 + sizeof(uint32_t);
			const uint8_t *end = data + size;
			if (bound <= end)
				SetDemonState({ demon[0] != 0, static_cast<int>(LoadLE32(demon + 1)) });
			if (bound < end && *bound <= end - bound - 1) // DemonAfterLoad() looks whether they are there
				SetBoundDemons({ bound + 1, bound + 1 + *bound });
			if (bound < end && *bound + 1 < end - bound) {
				const uint8_t *entry = bound + 1 + *bound;
				std::vector<LeftDemon> left(*entry++);
				constexpr ptrdiff_t EntrySize = 4;
				if (static_cast<ptrdiff_t>(left.size()) * EntrySize <= end - entry) {
					for (LeftDemon &demon : left) {
						demon = { entry[0], entry[1], LoadLE16(entry + 2) };
						entry += EntrySize;
					}
					SetLeftDemons(std::move(left));
				}
			}
		}
	}
	KnowFirstSpell(player);
}

#ifdef _DEBUG
void DevSkipPact(bool skip)
{
	Skipped = skip;
}
#endif

} // namespace devilution
