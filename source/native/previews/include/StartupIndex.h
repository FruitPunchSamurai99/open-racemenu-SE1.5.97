#pragma once

#include "PreviewScene.h"

#include <filesystem>
#include <fstream>
#include <list>
#include <map>
#include <unordered_map>
#include <unordered_set>

namespace openrm
{
	class StartupAssets
	{
	public:
		static constexpr std::size_t DEFAULT_BUDGET = 96 * 1024 * 1024;

		explicit StartupAssets(ReadAsset a_source, std::size_t a_budget = DEFAULT_BUDGET);
		Bytes         Read(const std::string& a_path);
		std::uint64_t Digest(const std::string& a_path);

	private:
		struct Entry
		{
			Bytes                            data;
			std::list<std::string>::iterator position;
		};

		// members
		ReadAsset                                      source;
		std::size_t                                    budget;
		std::size_t                                    used{ 0 };
		std::list<std::string>                         order;
		std::unordered_map<std::string, Entry>         bytes;
		std::unordered_map<std::string, std::uint64_t> digests;
	};

	struct StartupEntry
	{
		std::uint64_t                        key{ 0 };
		std::map<std::string, std::uint64_t> assets;
	};

	class StartupIndex
	{
	public:
		explicit StartupIndex(const std::filesystem::path& a_path);
		[[nodiscard]] static std::uint64_t Recipe(const Job& a_job);
		[[nodiscard]] const StartupEntry*  Find(std::uint64_t a_recipe) const;
		void                               Remember(std::uint64_t a_recipe, StartupEntry a_entry);
		std::unordered_set<std::uint64_t>  Compact(const std::unordered_set<std::uint64_t>& a_keep);
		[[nodiscard]] std::size_t          Unreadable() const { return unreadable; }
		[[nodiscard]] const std::string&   Error() const { return error; }

	private:
		[[nodiscard]] static std::string Record(std::uint64_t a_recipe, const StartupEntry& a_entry);
		[[nodiscard]] static bool        EndsMidLine(const std::filesystem::path& a_path);

		// members
		std::filesystem::path                           path;
		std::unordered_map<std::uint64_t, StartupEntry> entries;
		std::ofstream                                   output;
		std::size_t                                     unreadable{ 0 };
		std::string                                     error;
	};
}
