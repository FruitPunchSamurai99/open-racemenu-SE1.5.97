#pragma once

#include "PreviewScene.h"
#include "Thumbnail.h"

#include <chrono>
#include <cstdint>
#include <filesystem>
#include <mutex>
#include <optional>
#include <string>
#include <unordered_map>
#include <vector>

namespace openrm
{
	struct StartupSummary
	{
		std::size_t jobs{ 0 };
		std::size_t parts{ 0 };
		std::size_t variants{ 0 };
		std::size_t rendered{ 0 };
		std::size_t reused{ 0 };
		std::size_t failed{ 0 };
		std::size_t partial{ 0 };
		double      totalMs{ 0 };
		double      indexMs{ 0 };
		double      loadMs{ 0 };
		double      renderMs{ 0 };
		double      idleMs{ 0 };
		bool        aborted{ false };
		std::string error;
	};

	class StartupCache
	{
	public:
		static constexpr std::size_t               MAX_PRIORITY = 60;
		static constexpr std::chrono::milliseconds PACING{ 1 };

		StartupCache(std::filesystem::path a_directory, std::uint32_t a_session, std::vector<Job> a_jobs, Palette a_palette = {});
		[[nodiscard]] std::uint32_t      Session() const { return sessionID; }
		[[nodiscard]] ImageStatus        Status(std::uint32_t a_id, bool a_female = false) const;
		[[nodiscard]] std::uint64_t      Key(std::uint32_t a_id, bool a_female = false) const;
		void                             Prioritize(const std::vector<std::uint32_t>& a_ids, bool a_female = false);
		StartupSummary                   Run(const ReadAsset& a_read, bool a_software = false) noexcept;
		[[nodiscard]] static std::string Describe(const StartupSummary& a_summary);

	private:
		struct Pass;

		[[nodiscard]] std::optional<std::uint64_t> Resolve(std::uint32_t a_id, bool a_female) const;
		void                                       Publish(std::uint64_t a_slot, ImageStatus a_status, std::uint64_t a_key = 0);
		[[nodiscard]] ImageStatus                  StatusOf(std::uint64_t a_slot) const;
		[[nodiscard]] std::filesystem::path        ObjectPath(std::uint64_t a_key) const;
		[[nodiscard]] std::uint64_t                Recipe(const Job& a_job) const;

		void LogCatalog(Pass& a_pass) const;
		void LogProgress(Pass& a_pass) const;
		bool TryWarm(Pass& a_pass, const Job& a_job);
		void Prepare(Pass& a_pass, const Job& a_job);
		void DrainPriority(Pass& a_pass);
		void PruneIndex(Pass& a_pass);
		void Abort(StartupSummary& a_summary, std::string a_error);

		// members
		std::filesystem::path                            directory;
		std::uint32_t                                    sessionID;
		Palette                                          palette;
		std::vector<Job>                                 jobs;
		mutable std::mutex                               mutex;
		std::unordered_map<std::uint64_t, ImageStatus>   states;
		std::unordered_map<std::uint64_t, std::uint64_t> keys;
		std::vector<std::uint64_t>                       priority;
	};
}
