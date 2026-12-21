#pragma once

#include <cstdint>

namespace openrm::skee
{
	// RaceMenu 0.5.0.0
	struct Versions
	{
		std::uint32_t preset{ 0 };
		std::uint32_t overrides{ 0 };
		std::uint32_t transforms{ 0 };
		std::uint32_t morphs{ 0 };
		std::uint32_t overlays{ 0 };
	};

	inline constexpr Versions REQUIRED{ 1, 2, 3, 5, 2 };

	[[nodiscard]] constexpr bool Supported(Versions a_v)
	{
		return a_v.preset == REQUIRED.preset && a_v.overrides == REQUIRED.overrides && a_v.transforms == REQUIRED.transforms &&
		       a_v.morphs == REQUIRED.morphs && a_v.overlays == REQUIRED.overlays;
	}
}
