#pragma once

#include <algorithm>
#include <deque>
#include <filesystem>
#include <ranges>
#include <string>

namespace openrm::presets
{
	class GeneratedFiles
	{
	public:
		explicit GeneratedFiles(std::filesystem::path a_folder) : directory(std::move(a_folder)) {}

		void Remember(const std::string& a_name)
		{
			if (!ValidStem(a_name)) {
				return;
			}
			names.push_back(a_name);
			while (names.size() > 8) {
				Remove(names.front());
				names.pop_front();
			}
		}

		void Clear()
		{
			for (const auto& name : names) {
				Remove(name);
			}
			names.clear();
		}

		void CleanPreviousSessions()
		{
			std::error_code error;
			for (std::filesystem::directory_iterator it(directory, error), end; !error && it != end; it.increment(error)) {
				const auto path = it->path();
				if (path.extension() != L".dds") {
					continue;
				}
				auto stem = path.stem().string();
				if (stem.ends_with("-tint")) {
					stem.resize(stem.size() - 5);
				}
				if (ValidStem(stem)) {
					std::filesystem::remove(path, error);
				}
			}
		}

	private:
		[[nodiscard]] static bool ValidStem(const std::string& a_name)
		{
			return a_name.starts_with("preset-") && a_name.size() > 7 &&
			       std::ranges::all_of(a_name | std::views::drop(7), [](char a_c) { return (a_c >= '0' && a_c <= '9') || a_c == '-'; });
		}

		void Remove(const std::string& a_name)
		{
			std::error_code ignored;
			std::filesystem::remove(directory / (a_name + ".dds"), ignored);
			std::filesystem::remove(directory / (a_name + "-tint.dds"), ignored);
		}

		// members
		std::filesystem::path   directory;
		std::deque<std::string> names;
	};
}
