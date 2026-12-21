#pragma once

#include <cstdint>

namespace openrm::skee
{
	// presets may contain an outdated load order index
	constexpr std::uint32_t RuntimeFormId(std::uint32_t a_saved, std::uint8_t a_full,
		std::uint16_t a_light, bool a_isLight)
	{
		if (a_full == 0xff || (a_isLight && a_light > 0xfff)) {
			return 0;
		}
		return a_isLight ? 0xfe000000u | (static_cast<std::uint32_t>(a_light) << 12) | (a_saved & 0xfff) : (static_cast<std::uint32_t>(a_full) << 24) | (a_saved & 0xffffff);
	}
}
