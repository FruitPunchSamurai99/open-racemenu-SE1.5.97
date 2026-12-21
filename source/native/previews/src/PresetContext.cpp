#include "PresetContext.h"
#include "TextUtil.h"

#include <algorithm>
#include <array>
#include <cctype>
#include <utility>

namespace openrm::presets
{
	namespace
	{
		std::string path_words(std::string_view a_path)
		{
			auto words = openrm::text::to_lower(a_path);
			std::ranges::replace_if(words, [](unsigned char a_c) { return !std::isalnum(a_c); }, ' ');
			return " " + words + " ";
		}

		bool can_use(const PartConstraint& a_part, const Context& a_candidate)
		{
			const bool sex = a_candidate.sex == 0 ? a_part.male : a_part.female;
			return sex && std::ranges::contains(a_part.races, a_candidate.race);
		}
	}

	int ContextHintScore(std::string_view a_path, std::string_view a_headNames, std::string_view a_raceName, std::string_view a_raceId, unsigned a_sex)
	{
		const auto                                                              path = path_words(a_path);
		const auto                                                              headNames = openrm::text::to_lower(a_headNames);
		const auto                                                              raceName = openrm::text::to_lower(a_raceName);
		const auto                                                              raceId = openrm::text::to_lower(a_raceId);
		int                                                                     score = raceId.contains("vampire") ? SCORE_VAMPIRE : 0;
		constexpr std::array<std::pair<std::string_view, std::string_view>, 10> ALIASES{ { { "argonian", "argonian" }, { "breton", "breton" }, { "dark elf", "dunmer" }, { "high elf", "altmer" }, { "imperial", "imperial" }, { "khajiit", "khajiit" }, { "nord", "nord" }, { "orc", "orc" }, { "redguard", "redguard" }, { "wood elf", "bosmer" } } };
		for (const auto& [label, id] : ALIASES) {
			auto engineName = std::string(label);
			std::erase(engineName, ' ');
			const auto stem = std::string(id);
			if (raceName == label || raceId == stem + "race" || raceId == stem + "racevampire" || raceId == engineName + "race" || raceId == engineName + "racevampire") {
				if (path.contains(" " + std::string(label) + " ") || path.contains(" " + stem + " ")) {
					score += SCORE_PATH_RACE;
				}
				if (headNames.contains(id) || headNames.contains(engineName)) {
					score += SCORE_HEAD_NAMES;
				}
			}
		}
		if (path.contains(a_sex ? " female " : " male ")) {
			score += SCORE_PATH_SEX;
		}
		return score;
	}

	int CustomRaceScore(std::string_view a_path, std::string_view a_raceId, const RaceHints& a_hints)
	{
		int                      score = (a_hints.defaultFace ? SCORE_DEFAULT_FACE : 0) + (a_hints.ownPlugin ? SCORE_OWN_PLUGIN : 0);
		const auto               words = path_words(a_path);
		std::vector<std::string> tokens;
		std::string              current;
		std::string              joined;
		for (std::size_t i = 0; i <= a_raceId.size(); ++i) {
			const auto c = static_cast<unsigned char>(i < a_raceId.size() ? a_raceId[i] : '_');
			const bool split = !std::isalnum(c) || (std::isupper(c) && !current.empty() && std::islower(static_cast<unsigned char>(current.back())));
			if (split && !current.empty()) {
				tokens.push_back(openrm::text::to_lower(current));
				current.clear();
			}
			if (std::isalnum(c)) {
				current += static_cast<char>(c);
			}
		}
		std::vector<std::string> names;
		for (const auto& t : tokens) {
			if (t != "race" && t != "vampire" && t != "female" && t != "male") {
				names.push_back(t);
				joined += t;
			}
		}
		if (names.size() > 1) {
			names.push_back(joined);
		}
		const auto named = std::ranges::any_of(names, [&](const std::string& a_name) {
			return a_name.size() >= 3 && words.contains(" " + a_name + " ");
		});
		return named ? score + SCORE_PATH_RACE_ID : score;
	}

	int PartMatchScore(const std::vector<PartConstraint>& a_parts, const Context& a_candidate)
	{
		const auto usable = std::ranges::count_if(a_parts, [&](const PartConstraint& a_part) { return a_part.resolved && can_use(a_part, a_candidate); });
		return static_cast<int>(usable) * SCORE_PART_MATCH;
	}

	ContextResult InferContext(const std::vector<PartConstraint>& a_parts, const std::vector<Context>& a_available)
	{
		ContextResult result;
		result.missingParts = static_cast<std::size_t>(std::ranges::count(a_parts, false, &PartConstraint::resolved));
		for (const auto candidate : a_available) {
			if (!candidate.race || candidate.sex > 1) {
				continue;
			}
			const bool valid = std::ranges::all_of(a_parts, [&](const PartConstraint& a_part) { return !a_part.resolved || can_use(a_part, candidate); });
			if (valid && !std::ranges::contains(result.candidates, candidate)) {
				result.candidates.push_back(candidate);
			}
		}
		result.inferred = !a_parts.empty() && !result.missingParts && result.candidates.size() == 1;
		return result;
	}
}
