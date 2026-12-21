#include "PresetDocument.h"
#include "TextUtil.h"

#include <algorithm>
#include <charconv>
#include <cmath>
#include <glaze/json.hpp>
#include <stdexcept>

namespace openrm::presets::detail
{
	// buffers are views, not null-terminated strings
	inline constexpr glz::opts READ{ .null_terminated = false, .error_on_unknown_keys = false };

	// the parts of a RaceMenu preset the preview reads; numbers come signed or unsigned
	struct Version
	{
		std::optional<double> signature;
		std::optional<double> formatVersion;
	};

	struct Defaults
	{
		std::optional<std::vector<double>> presets;
		std::optional<std::vector<double>> morphs;
	};

	struct Morphs
	{
		std::optional<glz::raw_json> defaults;
	};

	struct Mod
	{
		std::optional<double>      index;
		std::optional<std::string> name;
	};

	struct HeadPart
	{
		std::optional<std::string> formIdentifier;
		std::optional<double>      formId;
	};

	struct TintInfo
	{
		std::optional<double>      index;
		std::optional<double>      color;
		std::optional<std::string> texture;
	};

	struct Actor
	{
		std::optional<glz::raw_json> hairColor;
	};

	struct Preset
	{
		std::optional<Version>               version;
		std::optional<glz::raw_json>         morphs;
		std::optional<std::vector<Mod>>      mods;
		std::optional<std::vector<HeadPart>> headParts;
		std::optional<std::vector<TintInfo>> tintInfo;
		std::optional<glz::raw_json>         actor;
	};

	// wraps like RaceMenu's signed colours
	static std::uint32_t to_u32(double a_value)
	{
		if (!std::isfinite(a_value) || std::abs(a_value) >= 9.2e18) {
			return 0;
		}
		return static_cast<std::uint32_t>(static_cast<std::int64_t>(a_value));
	}

	// parts that are not objects are ignored, like RaceMenu does
	template <class T>
	static bool read_object(const std::optional<glz::raw_json>& a_raw, T& a_out)
	{
		if (!a_raw || !a_raw->str.starts_with('{')) {
			return false;
		}
		if (const auto failed = glz::read<READ>(a_out, std::string_view(a_raw->str))) {
			throw std::runtime_error(glz::format_error(failed, a_raw->str));
		}
		return true;
	}

	static std::size_t nesting(std::string_view a_bytes)
	{
		std::size_t depth{ 0 };
		std::size_t deepest{ 0 };
		bool        quoted{ false };
		for (std::size_t i = 0; i < a_bytes.size(); ++i) {
			const auto c = a_bytes[i];
			if (quoted) {
				if (c == '\\') {
					++i;
				} else if (c == '"') {
					quoted = false;
				}
			} else if (c == '"') {
				quoted = true;
			} else if (c == '{' || c == '[') {
				deepest = std::max(deepest, ++depth);
			} else if ((c == '}' || c == ']') && depth) {
				--depth;
			}
		}
		return deepest;
	}
}

template <>
struct glz::meta<openrm::presets::detail::Morphs>
{
	using T = openrm::presets::detail::Morphs;
	static constexpr auto value = object("default", &T::defaults);
};

namespace openrm::presets
{
	std::optional<std::uint32_t> Document::SkinTone() const
	{
		const auto skin = std::ranges::find(tints, 0u, &Tint::index);
		if (skin == tints.end()) {
			return std::nullopt;
		}
		return skin->color & 0xFFFFFF;
	}

	Document ParseDocument(std::string_view a_bytes)
	{
		if (a_bytes.empty() || a_bytes.size() > 32 * 1024 * 1024) {
			throw std::runtime_error("Preset exceeds the 32 MiB preview limit");
		}
		if (a_bytes.starts_with("\xEF\xBB\xBF")) {
			a_bytes.remove_prefix(3);
		}
		if (detail::nesting(a_bytes) > 64) {
			throw std::runtime_error("Preset nesting exceeds preview limit");
		}
		detail::Preset preset;
		if (const auto error = glz::read<detail::READ>(preset, a_bytes)) {
			throw std::runtime_error(glz::format_error(error, a_bytes));
		}
		if (!preset.version || preset.version->signature.value_or(0) != 0x45534b53) {
			throw std::runtime_error("Not a RaceMenu JSON preset");
		}
		const auto version = detail::to_u32(preset.version->formatVersion.value_or(0));
		if (version == 0 || version > 3) {
			throw std::runtime_error("Unsupported preset format version");
		}
		detail::Morphs   morphs;
		detail::Defaults defaults;
		if (detail::read_object(preset.morphs, morphs) && detail::read_object(morphs.defaults, defaults)) {
			if ((defaults.presets && defaults.presets->size() > 4) || (defaults.morphs && defaults.morphs->size() > 19)) {
				throw std::runtime_error("Invalid default morph array length");
			}
		}
		Document d;
		for (const auto& m : preset.mods.value_or(std::vector<detail::Mod>{})) {
			if (!m.index || !m.name) {
				throw std::runtime_error("Invalid preset plugin identity");
			}
			const auto index = detail::to_u32(*m.index);
			if (index > 0xfffff || m.name->empty()) {
				throw std::runtime_error("Invalid preset plugin identity");
			}
			d.mods[index] = *m.name;
		}
		for (const auto& p : preset.headParts.value_or(std::vector<detail::HeadPart>{})) {
			if (d.parts.size() >= 256) {
				throw std::runtime_error("Too many preset headparts");
			}
			d.parts.push_back({ p.formIdentifier.value_or(std::string{}), p.formId ? detail::to_u32(*p.formId) : 0 });
		}
		for (const auto& t : preset.tintInfo.value_or(std::vector<detail::TintInfo>{})) {
			if (d.tints.size() >= 1024) {
				throw std::runtime_error("Too many preset tint layers");
			}
			if (!t.index || !t.color) {
				throw std::runtime_error("Invalid preset tint layer");
			}
			d.tints.push_back({ detail::to_u32(*t.index), detail::to_u32(*t.color), t.texture.value_or(std::string{}) });
		}
		// only a plain non-negative integer counts as a colour
		if (detail::Actor actor; detail::read_object(preset.actor, actor) && actor.hairColor) {
			const std::string_view text = actor.hairColor->str;
			std::uint64_t          color{ 0 };
			if (const auto [end, error] = std::from_chars(text.data(), text.data() + text.size(), color); error == std::errc{} && end == text.data() + text.size()) {
				d.hairColor = static_cast<std::uint32_t>(color) & 0xFFFFFF;
			}
		}
		return d;
	}

	std::optional<std::string> PresetPath(std::string a_path)
	{
		std::ranges::replace(a_path, '\\', '/');
		const auto                 lower = openrm::text::to_lower(a_path);
		constexpr std::string_view PREFIX = "data/skse/plugins/chargen/presets/";
		if (!lower.starts_with(PREFIX) || !lower.ends_with(".jslot") || a_path.size() > 1024) {
			return std::nullopt;
		}
		for (std::size_t start = 0; start < a_path.size();) {
			auto end = a_path.find('/', start);
			if (end == std::string::npos) {
				end = a_path.size();
			}
			const auto segment = a_path.substr(start, end - start);
			if (segment.empty() || segment == "." || segment == ".." || segment.back() == ' ' || segment.back() == '.') {
				return std::nullopt;
			}
			for (unsigned char c : segment) {
				if (c < 32 || std::string_view(":*?\"<>|").contains(c)) {
					return std::nullopt;
				}
			}
			start = end + 1;
		}
		return a_path.substr(5);
	}

	ResolvedIdentity ResolveIdentity(const PartIdentity& a_part, const Document& a_doc)
	{
		ResolvedIdentity out;
		if (!a_part.identifier.empty()) {
			auto split = a_part.identifier.find('|');
			if (split == std::string::npos) {
				out.editorID = a_part.identifier;
				out.valid = true;
				return out;
			}
			auto number = std::string_view(a_part.identifier).substr(split + 1);
			out.plugin = a_part.identifier.substr(0, split);
			auto [end, error] = std::from_chars(number.data(), number.data() + number.size(), out.localID, 16);
			out.valid = !out.plugin.empty() && !number.empty() && error == std::errc{} && end == number.data() + number.size();
			return out;
		}
		const auto index = (a_part.savedFormID >> 24) == 0xfe ? a_part.savedFormID >> 12 : a_part.savedFormID >> 24;
		auto       found = a_doc.mods.find(index);
		if (!a_part.savedFormID || found == a_doc.mods.end()) {
			return out;
		}
		out.plugin = found->second;
		out.localID = a_part.savedFormID;
		out.valid = true;
		return out;
	}
}
