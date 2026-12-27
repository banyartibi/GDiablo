/**
 * @file dev_class_rules.hpp
 *
 * Dev only (_DEBUG): writes down what the hero classes are made of (plan item 105, the Warlock), so that
 * test_class_rules_engine.gd can prove that the six old ones, their drops and their levels stay as they were.
 */
#pragma once

#include <string>

namespace devilution {

/**
 * @brief A JSON object of lists of numbers. Engine thread only, in a single player game: it borrows MyPlayer, the
 * monster types and the shops, holds the bridge lock meanwhile and puts everything back. "" without _DEBUG.
 */
std::string DumpClassRules();

} // namespace devilution
