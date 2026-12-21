#pragma once

#include <cstdint>
#include <map>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace openrm::presets
{
	struct PartIdentity
	{
		std::string   identifier;
		std::uint32_t savedFormID{ 0 };
	};

	struct Tint
	{
		std::uint32_t index{ 0 };
		std::uint32_t color{ 0 };
		std::string   texture;
	};

	struct Document
	{
		[[nodiscard]] std::optional<std::uint32_t> SkinTone() const;

		// members
		std::vector<PartIdentity>            parts;
		std::map<std::uint32_t, std::string> mods;
		std::vector<Tint>                    tints;
		std::optional<std::uint32_t>         hairColor;
	};

	[[nodiscard]] Document                   ParseDocument(std::string_view a_bytes);
	[[nodiscard]] std::optional<std::string> PresetPath(std::string a_path);

	struct ResolvedIdentity
	{
		std::string   plugin;
		std::string   editorID;
		std::uint32_t localID{ 0 };
		bool          valid{ false };
	};

	[[nodiscard]] ResolvedIdentity ResolveIdentity(const PartIdentity& a_part, const Document& a_doc);
}
