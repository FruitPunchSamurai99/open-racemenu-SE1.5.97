#pragma once

#include "ExternalTexture.h"
#include "PaintPreview.h"
#include "PreviewScene.h"
#include "Settings.h"
#include "StartupCache.h"

#include <RE/Skyrim.h>
#include <cstdint>
#include <filesystem>
#include <memory>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace openrm
{
	class PreviewTextures
	{
	public:
		static constexpr std::uint32_t WINDOW_LIMIT = 60;

		// never destroyed, workers may still run at exit
		[[nodiscard]] static PreviewTextures* GetSingleton();

		void               SetCacheDirectory(std::filesystem::path a_directory);
		void               Initialize(std::vector<Job> a_jobs, const Settings& a_settings);
		[[nodiscard]] bool Initialized() const { return thumbnails != nullptr; }
		void               StartWorker() const;

		void SetThumbnailWindow(const std::vector<RE::FormID>& a_ids);
		void SetPaintWindow(const std::vector<std::string>& a_paths, double a_type);

		void PaintLookup(RE::GFxMovieView* a_movie);
		void ThumbnailLookup(RE::GFxMovieView* a_movie);
		void ReleaseRetired();

	private:
		using Images = std::unordered_map<std::uint64_t, texture::External>;

		PreviewTextures() = default;

		std::string ThumbnailUrl(RE::FormID a_id, std::uint64_t a_key);
		std::string PaintUrl(std::uint64_t a_key);
		void        Retire(Images& a_images, const std::unordered_set<std::uint64_t>& a_keep);

		// members
		std::filesystem::path          cacheDirectory;
		StartupCache*                  thumbnails{ nullptr };
		paint::Cache*                  paints{ nullptr };
		std::unordered_set<RE::FormID> thumbnailWindow;
		Images                         thumbnailImages;
		Images                         paintImages;
		std::vector<texture::External> retired;
	};
}
