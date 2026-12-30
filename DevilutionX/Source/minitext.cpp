/**
 * @file minitext.cpp
 *
 * Implementation of scrolling dialog text.
 */
#include <cstdint>
#include <string>
#include <vector>

#include "DiabloUI/ui_flags.hpp"
#include "control.h"
#include "engine/clx_sprite.hpp"
#include "engine/dx.h"
#include "engine/render/primitive_render.hpp"
#include "engine/render/text_render.hpp"
#include "engine/sound.h"
#include "playerdat.hpp"
#include "textdat.h"
#include "utils/language.h"
#include "utils/stdcompat/string_view.hpp"

namespace devilution {

bool qtextflag;
int16_t g_ActiveSpeechId = -1;

namespace {

std::vector<std::string> TextLines;

void LoadText(string_view text)
{
	TextLines.clear();

	const std::string paragraphs = WordWrapString(text, 543, GameFont30);

	size_t previous = 0;
	while (true) {
		size_t next = paragraphs.find('\n', previous);
		TextLines.emplace_back(paragraphs.substr(previous, next - previous));
		if (next == std::string::npos)
			break;
		previous = next + 1;
	}
}

} // namespace

void InitQTextMsg(_speech_id m)
{
	g_ActiveSpeechId = static_cast<int16_t>(m);
	_sfx_id sfxnr = Speeches[m].sfxnr;
	const _sfx_id *classSounds = herosounds[static_cast<size_t>(VoiceOf(MyPlayer->_pClass))];
	switch (sfxnr) {
	case PS_WARR1:
		sfxnr = classSounds[static_cast<size_t>(HeroSpeech::ChamberOfBoneLore)];
		break;
	case PS_WARR10:
		sfxnr = classSounds[static_cast<size_t>(HeroSpeech::ValorLore)];
		break;
	case PS_WARR11:
		sfxnr = classSounds[static_cast<size_t>(HeroSpeech::HallsOfTheBlindLore)];
		break;
	case PS_WARR12:
		sfxnr = classSounds[static_cast<size_t>(HeroSpeech::WarlordOfBloodLore)];
		break;
	case PS_WARR54:
		sfxnr = classSounds[static_cast<size_t>(HeroSpeech::InSpirituSanctum)];
		break;
	case PS_WARR55:
		sfxnr = classSounds[static_cast<size_t>(HeroSpeech::PraedictumOtium)];
		break;
	case PS_WARR56:
		sfxnr = classSounds[static_cast<size_t>(HeroSpeech::EfficioObitusUtInimicus)];
		break;
	default:
		break;
	}
	if (Speeches[m].scrlltxt) {
		QuestLogIsOpen = false;
		LoadText(_(Speeches[m].txtstr));
		qtextflag = true;
	}
	PlaySFX(sfxnr);
}

std::vector<std::string> GetRawQTextLines()
{
	if (!qtextflag)
		return {};
	return TextLines;
}

void DismissRawQText()
{
	g_ActiveSpeechId = -1;
	if (qtextflag) {
		qtextflag = false;
		if (leveltype == DTYPE_TOWN || !gbSoundOn) // unheard it is over when he has read it
			stream_stop();
	}
}

} // namespace devilution
