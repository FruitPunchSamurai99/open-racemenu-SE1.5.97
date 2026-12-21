#pragma once

#include "PaintScene.h"
#include "PreviewScene.h"
#include "Thumbnail.h"

#include <condition_variable>
#include <deque>
#include <filesystem>
#include <functional>
#include <memory>
#include <mutex>
#include <stop_token>
#include <string>
#include <string_view>
#include <thread>
#include <unordered_map>
#include <vector>

namespace openrm::paint
{
	inline constexpr std::uint32_t VERSION = 5;
	inline constexpr unsigned      MARGIN = 8;
	inline constexpr std::uint64_t FLAT_KEY = 0x9e3779b97f4a7c15ull;

	enum class OverlayType : int
	{
		kBody = 256,
		kHands = 257,
		kFeet = 258,
		kFace = 259
	};

	[[nodiscard]] constexpr Region RegionOf(int a_type)
	{
		switch (static_cast<OverlayType>(a_type)) {
		case OverlayType::kBody:
			return Region::kBody;
		case OverlayType::kHands:
			return Region::kHands;
		case OverlayType::kFeet:
			return Region::kFeet;
		default:
			return Region::kHead;
		}
	}

	bool                           Decode(const Bytes& a_dds, Pixels& a_out);
	void                           Spread(Pixels& a_paint);
	[[nodiscard]] Pixels           Prepare(const Pixels& a_texture, const Palette& a_palette);
	[[nodiscard]] thumbnail::Bytes Compose(const Pixels& a_paint, const Palette& a_palette, bool a_crop);
	[[nodiscard]] std::string      Normalize(std::string_view a_path);

	struct Request
	{
		std::string path;
		Region      region{ Region::kBody };
		bool        female{ false };
		std::string mesh;
	};

	using Report = std::function<void(const std::string&)>;

	class Cache
	{
	public:
		static constexpr std::size_t MAX_ENTRIES = 4096;

		Cache(std::filesystem::path a_directory, Palette a_palette, ReadAsset a_read, Report a_report = {});
		Cache(const Cache&) = delete;
		Cache& operator=(const Cache&) = delete;
		~Cache();

		void                                Window(const std::vector<Request>& a_requests);
		[[nodiscard]] ImageStatus           Status(Request a_request, std::uint64_t& a_key) const;
		[[nodiscard]] std::filesystem::path File(std::uint64_t a_key) const;
		[[nodiscard]] static std::string    Name(std::uint64_t a_key) { return thumbnail::FileStem(a_key); }
		void                                Stop();

	private:
		struct Entry
		{
			ImageStatus   status{ ImageStatus::kPending };
			std::uint64_t key{ 0 };
		};

		[[nodiscard]] static std::string Id(const Request& a_request);

		void        Run(std::stop_token a_stop);
		const Mesh* Load(const std::string& a_path);
		const Mesh* MeshFor(const Request& a_request);
		bool        Render(const Request& a_request, std::uint64_t& a_key);
		void        Fail(const Request& a_request, const char* a_error) const;

		// members
		std::filesystem::path                                  directory;
		Palette                                                palette;
		ReadAsset                                              read;
		Report                                                 report;
		mutable std::mutex                                     mutex;
		std::condition_variable_any                            wake;
		std::deque<Request>                                    queue;
		std::unordered_map<std::string, Entry>                 entries;
		std::string                                            active;
		std::jthread                                           worker;
		std::unique_ptr<Renderer>                              renderer;
		std::unordered_map<std::string, std::unique_ptr<Mesh>> loaded;
	};
}
