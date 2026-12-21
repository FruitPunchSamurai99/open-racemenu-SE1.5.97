#include "Settings.h"
#include "TextUtil.h"

#include <algorithm>
#include <charconv>
#include <cmath>
#include <fstream>
#include <vector>

namespace openrm
{
	namespace detail
	{
		std::string trim(const std::string& a_text)
		{
			const auto first = a_text.find_first_not_of(" \t\r");
			const auto last = a_text.find_last_not_of(" \t\r");
			return first == std::string::npos ? std::string{} : a_text.substr(first, last - first + 1);
		}

		bool parse_bool(const std::string& a_value)
		{
			return a_value == "1" || text::to_lower(a_value) == "true";
		}

		void skip_blanks(const char*& a_at, const char* a_end)
		{
			while (a_at < a_end && (*a_at == ' ' || *a_at == '\t')) {
				++a_at;
			}
		}
	}

	bool Settings::ParseColor(const std::string& a_value, std::array<int, 3>& a_color)
	{
		std::array<int, 3> color{};
		const char*        at = a_value.data();
		const char* const  end = at + a_value.size();
		for (std::size_t i = 0; i < 3; ++i) {
			detail::skip_blanks(at, end);
			const auto result = std::from_chars(at, end, color[i]);
			if (result.ec != std::errc{} || color[i] < 0 || color[i] > 255) {
				return false;
			}
			at = result.ptr;
			detail::skip_blanks(at, end);
			if (i < 2) {
				if (at == end || *at != ',') {
					return false;
				}
				++at;
			}
		}
		if (at != end) {
			return false;
		}
		a_color = color;
		return true;
	}

	Settings Settings::Load(const std::filesystem::path& a_path)
	{
		Settings      settings;
		std::ifstream file(a_path);
		std::string   line;
		std::string   section;
		while (std::getline(file, line)) {
			line = detail::trim(line.substr(0, line.find_first_of(";#")));
			if (line.empty()) {
				continue;
			}
			if (line.front() == '[' && line.back() == ']') {
				section = text::to_lower(detail::trim(line.substr(1, line.size() - 2)));
				continue;
			}
			const auto equals = line.find('=');
			if (equals == std::string::npos) {
				continue;
			}
			const auto key = text::to_lower(detail::trim(line.substr(0, equals)));
			const auto value = detail::trim(line.substr(equals + 1));
			if (section == "presets") {
				if (key == "ssortby") {
					const auto sort = text::to_lower(value);
					if (sort == "name" || sort == "date" || sort == "size") {
						settings.presetSortBy = sort;
					}
				} else if (key == "sdateformat") {
					if (!value.empty() && value.size() <= 32) {
						settings.presetDateFormat = value;
					}
				} else if (key == "bshowdate") {
					settings.presetShowDate = detail::parse_bool(value);
				} else if (key == "bshowsize") {
					settings.presetShowSize = detail::parse_bool(value);
				}
				continue;
			}
			if (section == "text") {
				if (key == "buppercasecategories") {
					settings.uppercaseCategories = detail::parse_bool(value);
				} else if (key == "buppercasetitles") {
					settings.uppercaseTitles = detail::parse_bool(value);
				} else if (key == "buppercasetabs") {
					settings.uppercaseTabs = detail::parse_bool(value);
				}
				continue;
			}
			if (section == "colors") {
				if (key == "bdiamondswatches") {
					settings.diamondSwatches = detail::parse_bool(value);
				}
				continue;
			}
			if (section == "thumbnails") {
				if (key == "sheadcolor") {
					ParseColor(value, settings.thumbnailHead);
				} else if (key == "shaircolor") {
					ParseColor(value, settings.thumbnailHair);
				} else if (key == "sbackgroundcolor") {
					ParseColor(value, settings.thumbnailBackground);
				}
				continue;
			}
			double     parsed = 0;
			const auto end = value.data() + value.size();
			if (const auto result = std::from_chars(value.data(), end, parsed); result.ec != std::errc{} || result.ptr != end || !std::isfinite(parsed)) {
				continue;
			}
			const auto number = static_cast<int>(std::clamp(parsed, -1e6, 1e6));
			if (section == "bottombar" && key == "iwrapwidth") {
				settings.bottomBarWrapWidth = std::max(0, number);
			} else if (section == "bottombar" && key == "irowspacing") {
				settings.bottomBarRowSpacing = std::clamp(number, 0, 100);
			} else if (section == "bottombar" && key == "fbuttonscale") {
				settings.bottomBarButtonScale = static_cast<float>(std::clamp(parsed, 0.5, 2.0));
			}
		}
		return settings;
	}

	bool Settings::Save(const std::filesystem::path& a_path, const std::string& a_section, const std::string& a_key, const std::string& a_value)
	{
		std::vector<std::string> lines;
		bool                     crlf = false;
		{
			std::ifstream file(a_path, std::ios::binary);
			std::string   line;
			while (std::getline(file, line)) {
				if (!line.empty() && line.back() == '\r') {
					line.pop_back();
					crlf = true;
				}
				lines.push_back(line);
			}
		}
		const auto  wanted = text::to_lower(a_section);
		const auto  key = text::to_lower(a_key);
		std::string section;
		std::size_t sectionEnd = std::string::npos;
		bool        done = false;
		for (std::size_t i = 0; i < lines.size() && !done; ++i) {
			const auto content = detail::trim(lines[i].substr(0, lines[i].find_first_of(";#")));
			if (!content.empty() && content.front() == '[' && content.back() == ']') {
				section = text::to_lower(detail::trim(content.substr(1, content.size() - 2)));
				if (section == wanted) {
					sectionEnd = i + 1;
				}
				continue;
			}
			if (section != wanted) {
				continue;
			}
			if (!content.empty()) {
				sectionEnd = i + 1;
			}
			const auto equals = content.find('=');
			if (equals == std::string::npos || text::to_lower(detail::trim(content.substr(0, equals))) != key) {
				continue;
			}
			const auto raw = lines[i].find('=');
			const auto comment = lines[i].find_first_of(";#", raw);
			const auto valueAt = lines[i].find_first_not_of(" \t", raw + 1);
			lines[i] = lines[i].substr(0, valueAt == std::string::npos ? raw + 1 : valueAt) + a_value + (comment == std::string::npos ? "" : " " + lines[i].substr(comment));
			done = true;
		}
		if (!done) {
			if (sectionEnd == std::string::npos) {
				if (!lines.empty() && !detail::trim(lines.back()).empty()) {
					lines.emplace_back();
				}
				lines.push_back("[" + a_section + "]");
				sectionEnd = lines.size();
			}
			lines.insert(lines.begin() + static_cast<std::ptrdiff_t>(sectionEnd), a_key + "=" + a_value);
		}
		std::string content;
		for (const auto& line : lines) {
			content += line;
			content += crlf ? "\r\n" : "\n";
		}
		// written in place, a rename inside the MO2 VFS can land in overwrite
		std::ofstream file(a_path, std::ios::binary | std::ios::trunc);
		file.write(content.data(), static_cast<std::streamsize>(content.size()));
		file.close();
		return !file.fail();
	}

	ApprenticeOptions ApprenticeOptions::Load(const std::filesystem::path& a_path)
	{
		const auto parse = [](const std::string& a_value, bool a_default) {
			const auto value = text::to_lower(a_value);
			if (value.empty()) {
				return a_default;
			}
			switch (value.front()) {
			case 't':
			case 'y':
			case '1':
				return true;
			case 'f':
			case 'n':
			case '0':
				return false;
			case 'o':
				if (value.size() > 1 && value[1] == 'n') {
					return true;
				}
				if (value.size() > 1 && value[1] == 'f') {
					return false;
				}
				return a_default;
			default:
				return a_default;
			}
		};

		ApprenticeOptions options;
		std::ifstream     file(a_path);
		std::string       line;
		while (std::getline(file, line)) {
			line = detail::trim(line);
			if (line.empty() || line.front() == ';' || line.front() == '#') {
				continue;
			}
			if (line.front() == '[') {
				break;
			}
			const auto equals = line.find('=');
			if (equals == std::string::npos) {
				continue;
			}
			const auto key = text::to_lower(detail::trim(line.substr(0, equals)));
			const auto value = detail::trim(line.substr(equals + 1));
			if (key == "bracemenuuseclass") {
				options.useClass = parse(value, true);
			} else if (key == "bracemenuusetrait") {
				options.useTrait = parse(value, true);
			}
		}
		return options;
	}
}
