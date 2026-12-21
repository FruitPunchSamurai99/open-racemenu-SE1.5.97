#pragma once

#include <cstdint>

namespace openrm::presets
{
	inline constexpr std::uint32_t FACE_TINT_FEATURE = 4;
	inline constexpr std::uint32_t SKIN_TINT_FEATURE = 5;

	[[nodiscard]] inline bool PortraitSurface(bool a_faceGenBranch, std::uint32_t a_feature)
	{
		return a_faceGenBranch && (a_feature == FACE_TINT_FEATURE || a_feature == SKIN_TINT_FEATURE);
	}
}
