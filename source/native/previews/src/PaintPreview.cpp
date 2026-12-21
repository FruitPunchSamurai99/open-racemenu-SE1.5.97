#include "PaintPreview.h"
#include "CacheFile.h"
#include "TextUtil.h"
#include "ThumbnailEncoder.h"

#include <DirectXTex.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <format>

namespace openrm::paint
{
	namespace
	{
		constexpr std::size_t PREVIEW_MIP_SIZE = 512;
		constexpr std::size_t MAX_SOURCE_SIZE = 16384;
		constexpr std::size_t MAX_DECODE_SIZE = 8192;

		std::uint8_t to_unorm8(float a_value) { return static_cast<std::uint8_t>(std::lround(std::clamp(a_value, 0.0f, 1.0f) * 255.0f)); }
	}

	bool Decode(const Bytes& a_dds, Pixels& a_out)
	{
		constexpr auto        FLAGS = DirectX::DDS_FLAGS(DirectX::DDS_FLAGS_FORCE_RGB | DirectX::DDS_FLAGS_NO_16BPP | DirectX::DDS_FLAGS_EXPAND_LUMINANCE);
		DirectX::TexMetadata  metadata{};
		DirectX::ScratchImage loaded;
		// check the header before anything is decoded
		if (a_dds.empty() || FAILED(DirectX::GetMetadataFromDDSMemory(a_dds.data(), a_dds.size(), FLAGS, metadata)) ||
			metadata.width > MAX_SOURCE_SIZE || metadata.height > MAX_SOURCE_SIZE ||
			(metadata.mipLevels <= 1 && (metadata.width > MAX_DECODE_SIZE || metadata.height > MAX_DECODE_SIZE))) {
			return false;
		}
		if (FAILED(DirectX::LoadFromDDSMemory(a_dds.data(), a_dds.size(), FLAGS, &metadata, loaded))) {
			return false;
		}
		if (metadata.dimension != DirectX::TEX_DIMENSION_TEXTURE2D || metadata.IsCubemap() || !metadata.width || !metadata.height ||
			metadata.width > MAX_SOURCE_SIZE || metadata.height > MAX_SOURCE_SIZE) {
			return false;
		}
		std::size_t level = 0;
		while (level + 1 < metadata.mipLevels && std::max(metadata.width >> (level + 1), metadata.height >> (level + 1)) >= PREVIEW_MIP_SIZE) {
			++level;
		}
		auto image = loaded.GetImage(level, 0, 0);
		if (!image) {
			return false;
		}
		DirectX::ScratchImage converted;
		if (DirectX::IsCompressed(image->format)) {
			if (FAILED(DirectX::Decompress(*image, DXGI_FORMAT_R8G8B8A8_UNORM, converted))) {
				return false;
			}
			image = converted.GetImage(0, 0, 0);
		} else if (image->format != DXGI_FORMAT_R8G8B8A8_UNORM) {
			if (FAILED(DirectX::Convert(*image, DXGI_FORMAT_R8G8B8A8_UNORM, DirectX::TEX_FILTER_DEFAULT, DirectX::TEX_THRESHOLD_DEFAULT, converted))) {
				return false;
			}
			image = converted.GetImage(0, 0, 0);
		}
		a_out.width = image->width;
		a_out.height = image->height;
		a_out.rgba.resize(a_out.width * a_out.height * 4);
		for (std::size_t y = 0; y < a_out.height; ++y) {
			std::copy_n(image->pixels + y * image->rowPitch, a_out.width * 4, a_out.rgba.data() + y * a_out.width * 4);
		}
		return true;
	}

	void Spread(Pixels& a_paint)
	{
		const auto count = a_paint.width * a_paint.height;
		if (!count) {
			return;
		}
		std::array<std::size_t, 256> histogram{};
		for (std::size_t i = 0; i < count; ++i) {
			++histogram[a_paint.rgba[i * 4 + 3]];
		}
		std::size_t seen = 0;
		std::size_t low = 0;
		std::size_t median = 0;
		std::size_t high = 0;
		for (std::size_t v = 0; v < histogram.size(); ++v) {
			if (seen < count / 20 && seen + histogram[v] >= count / 20) {
				low = v;
			}
			if (seen < count / 2 && seen + histogram[v] >= count / 2) {
				median = v;
			}
			seen += histogram[v];
			if (histogram[v]) {
				high = v;
			}
		}
		if (median < 128 || high <= low + 8) {
			return;
		}
		for (std::size_t i = 0; i < count; ++i) {
			auto& a = a_paint.rgba[i * 4 + 3];
			a = static_cast<std::uint8_t>(std::clamp<long>((static_cast<long>(a) - static_cast<long>(low)) * 255 / static_cast<long>(high - low), 0, 255));
		}
	}

	Pixels Prepare(const Pixels& a_texture, const Palette& a_palette)
	{
		Pixels     out{ a_texture.width, a_texture.height, std::vector<std::uint8_t>(a_texture.rgba.size()) };
		const auto count = a_texture.width * a_texture.height;
		const auto src = a_texture.rgba.data();
		bool       transparent = false;
		for (std::size_t i = 0; i < count && !transparent; ++i) {
			transparent = src[i * 4 + 3] < 250;
		}
		const auto ink = [&](std::uint8_t* a_px, float a_shade) {
			for (int c = 0; c < 3; ++c) {
				a_px[c] = to_unorm8(a_palette.hairTint[c] * a_shade);
			}
		};
		if (!transparent) {
			for (std::size_t i = 0; i < count; ++i) {
				const float luminance = (0.2126f * src[i * 4] + 0.7152f * src[i * 4 + 1] + 0.0722f * src[i * 4 + 2]) / 255.0f;
				ink(&out.rgba[i * 4], 1);
				out.rgba[i * 4 + 3] = to_unorm8(luminance);
			}
			Spread(out);
			return out;
		}
		double weight = 0;
		double saturation = 0;
		double brightness = 0;
		for (std::size_t i = 0; i < count; ++i) {
			const float a = src[i * 4 + 3] / 255.0f;
			if (a < 0.1f) {
				continue;
			}
			const float high = std::max({ src[i * 4], src[i * 4 + 1], src[i * 4 + 2] }) / 255.0f;
			const float low = std::min({ src[i * 4], src[i * 4 + 1], src[i * 4 + 2] }) / 255.0f;
			weight += a;
			saturation += a * (high > 0 ? (high - low) / high : 0);
			brightness += a * high;
		}
		const bool uncoloured = weight > 0 && saturation / weight < 0.12 && brightness / weight > 0.55;
		for (std::size_t i = 0; i < count; ++i) {
			if (uncoloured) {
				ink(&out.rgba[i * 4], std::max({ src[i * 4], src[i * 4 + 1], src[i * 4 + 2] }) / 255.0f);
			} else {
				std::copy_n(src + i * 4, 3, out.rgba.data() + i * 4);
			}
			out.rgba[i * 4 + 3] = src[i * 4 + 3];
		}
		Spread(out);
		return out;
	}

	thumbnail::Bytes Compose(const Pixels& a_paint, const Palette& a_palette, bool a_crop)
	{
		const auto w = a_paint.width;
		const auto h = a_paint.height;
		if (!w || !h || a_paint.rgba.size() != w * h * 4) {
			return {};
		}
		const auto  cover = [&](std::size_t a_i) { return a_paint.rgba[a_i * 4 + 3] / 255.0f; };
		std::size_t x0 = w;
		std::size_t y0 = h;
		std::size_t x1 = 0;
		std::size_t y1 = 0;
		for (std::size_t y = 0; y < h; ++y) {
			for (std::size_t x = 0; x < w; ++x) {
				if (cover(y * w + x) > 8.0f / 255.0f) {
					x0 = std::min(x0, x);
					y0 = std::min(y0, y);
					x1 = std::max(x1, x);
					y1 = std::max(y1, y);
				}
			}
		}
		if (x0 > x1) {
			return {};
		}
		// float rounds across pixel borders
		double left;
		double top;
		double side;
		if (a_crop) {
			const auto bw = static_cast<double>(x1 - x0 + 1);
			const auto bh = static_cast<double>(y1 - y0 + 1);
			side = std::max({ bw, bh, 16.0 }) * 1.16;
			left = x0 + bw / 2 - side / 2;
			top = y0 + bh / 2 - side / 2;
		} else {
			side = static_cast<double>(std::max(w, h));
			left = (static_cast<double>(w) - side) / 2;
			top = (static_cast<double>(h) - side) / 2;
		}
		constexpr unsigned SIZE = thumbnail::SIZE;
		constexpr unsigned INNER = SIZE - 2 * MARGIN;
		thumbnail::Bytes   out(SIZE * SIZE * 4);
		const double       scale = side / INNER;
		for (unsigned y = 0; y < SIZE; ++y) {
			for (unsigned x = 0; x < SIZE; ++x) {
				const auto px = out.data() + (y * SIZE + x) * 4;
				float      color[3]{ a_palette.background[0], a_palette.background[1], a_palette.background[2] };
				if (x >= MARGIN && y >= MARGIN && x < MARGIN + INNER && y < MARGIN + INNER) {
					const double sx0 = left + (x - MARGIN) * scale;
					const double sy0 = top + (y - MARGIN) * scale;
					const auto   ix0 = static_cast<long long>(std::floor(sx0));
					const auto   iy0 = static_cast<long long>(std::floor(sy0));
					const auto   ix1 = std::max(ix0 + 1, static_cast<long long>(std::ceil(sx0 + scale)));
					const auto   iy1 = std::max(iy0 + 1, static_cast<long long>(std::ceil(sy0 + scale)));
					float        a = 0;
					float        rgb[3]{};
					float        n = 0;
					for (auto sy = iy0; sy < iy1; ++sy) {
						for (auto sx = ix0; sx < ix1; ++sx) {
							n += 1;
							if (sx < 0 || sy < 0 || sx >= static_cast<long long>(w) || sy >= static_cast<long long>(h)) {
								continue;
							}
							const auto  i = static_cast<std::size_t>(sy) * w + static_cast<std::size_t>(sx);
							const float c = cover(i);
							a += c;
							for (int k = 0; k < 3; ++k) {
								rgb[k] += c * a_paint.rgba[i * 4 + k] / 255.0f;
							}
						}
					}
					const float coverage = a / n;
					for (int c = 0; c < 3; ++c) {
						color[c] = a_palette.head[c] * (1 - coverage) + rgb[c] / n;
					}
				}
				px[0] = to_unorm8(color[0]);
				px[1] = to_unorm8(color[1]);
				px[2] = to_unorm8(color[2]);
				px[3] = 255;
			}
		}
		return out;
	}

	std::string Normalize(std::string_view a_path)
	{
		return openrm::text::to_lower(openrm::text::asset_path(a_path, "textures\\"));
	}

	Cache::Cache(std::filesystem::path a_directory, Palette a_palette, ReadAsset a_read, Report a_report) :
		directory(std::move(a_directory)), palette(a_palette), read(std::move(a_read)), report(std::move(a_report))
	{
	}

	Cache::~Cache() { Stop(); }

	void Cache::Window(const std::vector<Request>& a_requests)
	{
		std::unique_lock lock(mutex);
		queue.clear();
		// finished entries are only bookkeeping, their files stay
		if (entries.size() > MAX_ENTRIES) {
			std::erase_if(entries, [](const auto& a_entry) { return a_entry.second.status != ImageStatus::kPending; });
		}
		for (auto request : a_requests) {
			request.path = Normalize(request.path);
			if (request.path.empty()) {
				continue;
			}
			const auto id = Id(request);
			if (entries[id].status == ImageStatus::kPending && id != active) {
				queue.push_back(request);
			}
		}
		if (!queue.empty() && !worker.joinable() && !worker.get_stop_token().stop_requested()) {
			worker = std::jthread([this](std::stop_token a_stop) { Run(a_stop); });
		}
		lock.unlock();
		wake.notify_all();
	}

	ImageStatus Cache::Status(Request a_request, std::uint64_t& a_key) const
	{
		a_request.path = Normalize(a_request.path);
		std::scoped_lock lock(mutex);
		const auto       found = entries.find(Id(a_request));
		if (found == entries.end()) {
			return ImageStatus::kFailed;
		}
		a_key = found->second.key;
		return found->second.status;
	}

	std::filesystem::path Cache::File(std::uint64_t a_key) const { return directory / "paints" / (Name(a_key) + ".dds"); }

	void Cache::Stop()
	{
		{
			std::scoped_lock lock(mutex);
			queue.clear();
		}
		worker.request_stop();
		if (worker.joinable()) {
			worker.join();
		}
	}

	std::string Cache::Id(const Request& a_request)
	{
		return std::format("{}|{}{}|{}", a_request.path, static_cast<int>(a_request.region), a_request.female ? "f" : "m", a_request.mesh);
	}

	void Cache::Run(std::stop_token a_stop)
	{
		for (;;) {
			Request request;
			{
				std::unique_lock lock(mutex);
				if (!wake.wait(lock, a_stop, [&] { return !queue.empty(); }) || a_stop.stop_requested()) {
					return;
				}
				request = queue.front();
				queue.pop_front();
				active = Id(request);
			}
			std::uint64_t key = 0;
			bool          ready = false;
			try {
				ready = Render(request, key);
			} catch (...) {
				if (report) {
					report("render failed: " + request.path);
				}
			}
			std::scoped_lock lock(mutex);
			auto&            entry = entries[active];
			entry.key = key;
			entry.status = ready ? ImageStatus::kReady : ImageStatus::kFailed;
			active.clear();
		}
	}

	const Mesh* Cache::Load(const std::string& a_path)
	{
		auto [it, added] = loaded.try_emplace(a_path);
		if (added) {
			auto mesh = std::make_unique<Mesh>();
			if (LoadMesh(read(a_path), *mesh)) {
				it->second = std::move(mesh);
			}
		}
		return it->second.get();
	}

	const Mesh* Cache::MeshFor(const Request& a_request)
	{
		const Mesh* own = a_request.mesh.empty() ? nullptr : Load(a_request.mesh);
		return own ? own : Load(MeshPath(a_request.region, a_request.female));
	}

	bool Cache::Render(const Request& a_request, std::uint64_t& a_key)
	{
		try {
			const auto bytes = read(a_request.path);
			if (bytes.empty()) {
				return false;
			}
			const auto mesh = MeshFor(a_request);
			auto       key = AssetDigest(bytes) ^ (static_cast<std::uint64_t>(VERSION) << 56);
			key = detail::fnv(key, mesh ? mesh->digest : 0);
			key = detail::fnv(key, static_cast<std::uint64_t>(a_request.region) * 2 + (a_request.female ? 1 : 0));
			a_key = palette.Mix(key);
			const auto file = File(a_key);
			if (cache::Valid(file)) {
				return true;
			}
			Pixels texture;
			if (!Decode(bytes, texture)) {
				return false;
			}
			const auto paint = Prepare(texture, palette);
			if (mesh) {
				try {
					if (!renderer) {
						renderer = std::make_unique<Renderer>(palette);
					}
					if (renderer->Save(*mesh, paint, a_request.region, file)) {
						return true;
					}
				} catch (const std::exception& e) {
					Fail(a_request, e.what());
					renderer.reset();
				}
			}
			a_key = palette.Mix(key ^ FLAT_KEY);
			const auto rgba = Compose(paint, palette, a_request.region != Region::kHead);
			return !rgba.empty() && cache::Write(File(a_key), thumbnail::Encode(rgba));
		} catch (const std::exception& e) {
			Fail(a_request, e.what());
			return false;
		}
	}

	void Cache::Fail(const Request& a_request, const char* a_error) const
	{
		if (report) {
			report(std::format("{}: {}", a_request.path, a_error));
		}
	}
}
