#pragma once

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <string>
#include <string_view>

namespace openrm::text
{
	[[nodiscard]] inline std::string to_lower(std::string_view a_text)
	{
		std::string out(a_text);
		std::ranges::transform(out, out.begin(), [](unsigned char a_c) { return static_cast<char>(std::tolower(a_c)); });
		return out;
	}

	[[nodiscard]] inline bool iequals(std::string_view a_left, std::string_view a_right)
	{
		return a_left.size() == a_right.size() &&
		       std::ranges::equal(a_left, a_right, [](unsigned char a_l, unsigned char a_r) { return std::tolower(a_l) == std::tolower(a_r); });
	}

	[[nodiscard]] inline bool istarts_with(std::string_view a_text, std::string_view a_prefix)
	{
		return a_text.size() >= a_prefix.size() && iequals(a_text.substr(0, a_prefix.size()), a_prefix);
	}

	[[nodiscard]] inline std::string asset_path(std::string_view a_path, std::string_view a_root)
	{
		std::string out(a_path);
		std::ranges::replace(out, '/', '\\');
		while (!out.empty() && out.front() == '\\') {
			out.erase(0, 1);
		}
		if (istarts_with(out, "data\\")) {
			out.erase(0, 5);
		}
		if (!out.empty() && !istarts_with(out, a_root)) {
			out.insert(0, a_root);
		}
		return out;
	}

	struct RGB
	{
		float red{ 0 };
		float green{ 0 };
		float blue{ 0 };
	};

	[[nodiscard]] constexpr RGB unpack_rgb(std::uint32_t a_color)
	{
		return { ((a_color >> 16) & 255) / 255.0f, ((a_color >> 8) & 255) / 255.0f, (a_color & 255) / 255.0f };
	}
}
