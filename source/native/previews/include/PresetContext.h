#pragma once

#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace openrm::presets
{
	struct Context
	{
		std::uint32_t race{ 0 };
		std::uint8_t  sex{ 0 };
		bool          operator==(const Context&) const = default;
	};

	struct PartConstraint
	{
		bool resolved{ true };
		bool male{ false };
		bool female{ false };
		// an empty race list doesn't mean all races
		std::vector<std::uint32_t> races;
	};

	struct ContextResult
	{
		std::vector<Context> candidates;
		std::size_t          missingParts{ 0 };
		bool                 inferred{ false };
	};

	inline constexpr int SCORE_DEFAULT_FACE = 2000;
	inline constexpr int SCORE_PATH_RACE = 1000;
	inline constexpr int SCORE_PATH_RACE_ID = 800;
	inline constexpr int SCORE_OWN_PLUGIN = 600;
	inline constexpr int SCORE_PATH_SEX = 500;
	inline constexpr int SCORE_HEAD_NAMES = 100;
	inline constexpr int SCORE_PART_MATCH = 50;
	inline constexpr int SCORE_VAMPIRE = -100;

	[[nodiscard]] int ContextHintScore(std::string_view a_path, std::string_view a_headNames, std::string_view a_raceName, std::string_view a_raceId, unsigned a_sex);

	struct RaceHints
	{
		bool defaultFace{ false };
		bool ownPlugin{ false };
	};

	[[nodiscard]] int CustomRaceScore(std::string_view a_path, std::string_view a_raceId, const RaceHints& a_hints);

	[[nodiscard]] int PartMatchScore(const std::vector<PartConstraint>& a_parts, const Context& a_candidate);

	[[nodiscard]] ContextResult InferContext(const std::vector<PartConstraint>& a_parts, const std::vector<Context>& a_available);
}
