#pragma once

#include <SKSE/SKSE.h>

namespace openrm
{
	inline constexpr REL::Version  MINIMUM_RUNTIME16{ 1, 6, 640, 0 };
	inline constexpr std::uint32_t ADDRESS_LIBRARY_V5_FLAG = 1u << 1;

	[[nodiscard]] inline bool SupportedRuntime(const SKSE::QueryInterface* a_skse)
	{
		if (!a_skse || a_skse->IsEditor()) {
			return false;
		}
		const auto version = a_skse->RuntimeVersion();
		if (version.major() != 1) {
			return false;
		}
		return (version.minor() == 6 && version >= MINIMUM_RUNTIME16) || version.minor() == 7;
	}

	constexpr void AddressLibraryMetadata(SKSE::PluginVersionData& a_version)
	{
		a_version.UsesAddressLibrary();
		a_version.UsesUpdatedStructs();
		a_version.versionIndependenceEx |= ADDRESS_LIBRARY_V5_FLAG;
	}
}
