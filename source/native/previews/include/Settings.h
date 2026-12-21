#pragma once

#include <array>
#include <filesystem>
#include <string>

namespace openrm
{
	struct Settings
	{
		static bool                   ParseColor(const std::string& a_value, std::array<int, 3>& a_color);
		[[nodiscard]] static Settings Load(const std::filesystem::path& a_path);
		[[nodiscard]] static bool     Save(const std::filesystem::path& a_path, const std::string& a_section, const std::string& a_key, const std::string& a_value);

		// members
		int                bottomBarWrapWidth{ 0 };
		int                bottomBarRowSpacing{ 4 };
		float              bottomBarButtonScale{ 1.0f };
		std::array<int, 3> thumbnailHead{ 204, 204, 204 };
		std::array<int, 3> thumbnailHair{ 38, 38, 38 };
		std::array<int, 3> thumbnailBackground{ 54, 54, 54 };
		bool               presetShowDate{ false };
		bool               presetShowSize{ false };
		std::string        presetSortBy{ "name" };
		std::string        presetDateFormat{ "YYYY/MM/DD" };
		bool               uppercaseCategories{ false };
		bool               uppercaseTitles{ false };
		bool               uppercaseTabs{ false };
		bool               diamondSwatches{ true };
	};

	struct ApprenticeOptions
	{
		[[nodiscard]] static ApprenticeOptions Load(const std::filesystem::path& a_path);

		// members
		bool useClass{ true };
		bool useTrait{ true };
	};
}
