#include "PreviewTextures.h"
#include "GameData.h"
#include "Scaleform.h"
#include "TextureRegistration.h"
#include "Thumbnail.h"

#include <utility>

using Microsoft::WRL::ComPtr;

namespace openrm
{
	namespace
	{
		constexpr std::uint32_t LOOKUP_BATCH_LIMIT = 4;
		constexpr double        THUMBNAIL_PROTOCOL_VERSION = 4;
		constexpr DWORD         LOADING_TIMEOUT_MS = 60'000;

		std::uint32_t session_seed()
		{
			return static_cast<std::uint32_t>(GetTickCount64());
		}

		paint::Request paint_request(std::string a_path, double a_type)
		{
			const auto region = paint::RegionOf(std::isfinite(a_type) && std::abs(a_type) < 1000 ? static_cast<int>(a_type) : -1);
			return { std::move(a_path), region, game::IsPlayerFemale(), region == paint::Region::kHead ? game::GetRaceHeadMesh() : std::string{} };
		}

		// a missing file loads the engine's placeholder
		bool has_preview_size(const RE::NiSourceTexture& a_texture)
		{
			const auto             view = reinterpret_cast<ID3D11ShaderResourceView*>(a_texture.rendererTexture->resourceView);
			ComPtr<ID3D11Resource> resource;
			view->GetResource(&resource);
			ComPtr<ID3D11Texture2D> image;
			if (FAILED(resource.As(&image))) {
				return false;
			}
			D3D11_TEXTURE2D_DESC desc{};
			image->GetDesc(&desc);
			return desc.Width == thumbnail::SIZE && desc.Height == thumbnail::SIZE;
		}

		texture::External register_image(const std::string& a_path)
		{
			const auto manager = RE::BSScaleformManager::GetSingleton();
			const auto loader = manager ? manager->imageLoader.get() : nullptr;
			if (!loader) {
				return nullptr;
			}
			const RE::NiPointer<RE::BSShaderTextureSet> set{ RE::BSShaderTextureSet::Create() };
			if (!set) {
				return nullptr;
			}
			set->SetTexturePath(RE::BSTextureSet::Texture::kDiffuse, a_path.c_str());
			RE::NiSourceTexturePtr texture;
			set->SetTexture(RE::BSTextureSet::Texture::kDiffuse, texture);
			if (!texture || !texture->rendererTexture || !texture->rendererTexture->resourceView) {
				SKSE::log::warn("DDS load unavailable: {}", a_path);
				return nullptr;
			}
			if (!has_preview_size(*texture)) {
				SKSE::log::warn("DDS preview has the wrong size: {}", a_path);
				return nullptr;
			}
			auto external = texture::MakeExternal();
			if (!texture::Attach(*external, texture.get(), loader->textures)) {
				SKSE::log::warn("DDS registration unavailable: {}", a_path);
				return nullptr;
			}
			return external;
		}

		std::string image_url(const RE::BSScaleformExternalTexture& a_image)
		{
			return "img://" + std::string(a_image.gamebryoTexture->name.c_str());
		}

		RE::GFxValue make_reply(RE::GFxMovieView* a_movie, const char* a_keyName, const RE::GFxValue& a_key, ImageStatus a_status, const std::string& a_url)
		{
			if (a_status == ImageStatus::kReady && a_url.empty()) {
				a_status = ImageStatus::kFailed;
			}
			RE::GFxValue reply;
			RE::GFxValue url;
			a_movie->CreateObject(&reply);
			a_movie->CreateString(&url, a_url.c_str());
			reply.SetMember(a_keyName, a_key);
			reply.SetMember("status", RE::GFxValue(static_cast<double>(std::to_underlying(a_status))));
			reply.SetMember("url", url);
			return reply;
		}
	}

	PreviewTextures* PreviewTextures::GetSingleton()
	{
		static auto singleton = new PreviewTextures();
		return singleton;
	}

	void PreviewTextures::SetCacheDirectory(std::filesystem::path a_directory)
	{
		cacheDirectory = std::move(a_directory);
	}

	void PreviewTextures::Initialize(std::vector<Job> a_jobs, const Settings& a_settings)
	{
		Palette palette;
		for (std::size_t i = 0; i < 3; ++i) {
			palette.head[i] = a_settings.thumbnailHead[i] / 255.0f;
			palette.hairTint[i] = a_settings.thumbnailHair[i] / 255.0f;
			palette.background[i] = a_settings.thumbnailBackground[i] / 255.0f;
		}
		thumbnails = new StartupCache(cacheDirectory, session_seed(), std::move(a_jobs), palette);
		paints = new paint::Cache(cacheDirectory, palette, game::LoadAsset, [](const std::string& a_message) { SKSE::log::warn("Paint preview {}", a_message); });
	}

	void PreviewTextures::StartWorker() const
	{
		// other plugins still read archives on this thread and may release our streams, it ends after loading
		const auto loading = ::OpenThread(SYNCHRONIZE, FALSE, ::GetCurrentThreadId());
		std::thread([cache = thumbnails, loading] {
			if (loading) {
				::WaitForSingleObject(loading, LOADING_TIMEOUT_MS);
				::CloseHandle(loading);
			}
			SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
			SKSE::log::info("{}", StartupCache::Describe(cache->Run(game::LoadAsset)));
		}).detach();
	}

	void PreviewTextures::SetThumbnailWindow(const std::vector<RE::FormID>& a_ids)
	{
		thumbnailWindow.clear();
		std::unordered_set<std::uint64_t> keep;
		const bool                        female = game::IsPlayerFemale();
		if (thumbnails) {
			for (const auto id : a_ids) {
				thumbnailWindow.insert(id);
				keep.insert(thumbnails->Key(id, female));
			}
			thumbnails->Prioritize(a_ids, female);
		}
		Retire(thumbnailImages, keep);
	}

	void PreviewTextures::SetPaintWindow(const std::vector<std::string>& a_paths, double a_type)
	{
		std::vector<paint::Request> requests;
		requests.reserve(a_paths.size());
		for (const auto& path : a_paths) {
			requests.push_back(paint_request(path, a_type));
		}
		std::unordered_set<std::uint64_t> keep;
		if (paints) {
			paints->Window(requests);
			for (const auto& request : requests) {
				std::uint64_t key = 0;
				if (paints->Status(request, key) == ImageStatus::kReady) {
					keep.insert(key);
				}
			}
		}
		Retire(paintImages, keep);
	}

	// unregistering inside a GFx callback frees a texture the movie still draws
	void PreviewTextures::Retire(Images& a_images, const std::unordered_set<std::uint64_t>& a_keep)
	{
		for (auto it = a_images.begin(); it != a_images.end();) {
			if (a_keep.contains(it->first)) {
				++it;
			} else {
				retired.push_back(std::move(it->second));
				it = a_images.erase(it);
			}
		}
	}

	void PreviewTextures::ReleaseRetired()
	{
		retired.clear();
	}

	void PreviewTextures::PaintLookup(RE::GFxMovieView* a_movie)
	{
		const auto token = scaleform::GetNumber(a_movie, "_root.ormPaintLookupToken");
		if (!paints || token <= 0 || scaleform::GetNumber(a_movie, "_root.ormPaintReplyToken") == token) {
			return;
		}
		RE::GFxValue paths;
		RE::GFxValue replies;
		a_movie->CreateArray(&replies);
		const auto type = scaleform::GetNumber(a_movie, "_root.ormPaintLookupType");
		if (a_movie->GetVariable(&paths, "_root.ormPaintLookupPaths") && paths.IsArray()) {
			for (std::uint32_t i = 0; i < paths.GetArraySize() && i < LOOKUP_BATCH_LIMIT; ++i) {
				RE::GFxValue path;
				paths.GetElement(i, &path);
				std::uint64_t key = 0;
				const auto    status = path.IsString() ? paints->Status(paint_request(path.GetString(), type), key) : ImageStatus::kFailed;
				const auto    url = status == ImageStatus::kReady ? PaintUrl(key) : std::string{};
				replies.PushBack(make_reply(a_movie, "path", path, status, url));
			}
		}
		a_movie->SetVariable("_root.ormPaintReplies", replies);
		scaleform::SetNumber(a_movie, "_root.ormPaintReplyToken", token);
	}

	void PreviewTextures::ThumbnailLookup(RE::GFxMovieView* a_movie)
	{
		scaleform::SetNumber(a_movie, "_root.ormThumbVersion", THUMBNAIL_PROTOCOL_VERSION);
		scaleform::SetNumber(a_movie, "_root.ormThumbSession", thumbnails->Session());
		const auto token = scaleform::GetNumber(a_movie, "_root.ormThumbLookupToken");
		if (token <= 0 || scaleform::GetNumber(a_movie, "_root.ormThumbReplyToken") == token) {
			return;
		}
		RE::GFxValue ids;
		RE::GFxValue replies;
		a_movie->CreateArray(&replies);
		const bool female = game::IsPlayerFemale();
		if (a_movie->GetVariable(&ids, "_root.ormThumbLookupIds") && ids.IsArray()) {
			for (std::uint32_t i = 0; i < ids.GetArraySize() && i < LOOKUP_BATCH_LIMIT; ++i) {
				RE::GFxValue id;
				ids.GetElement(i, &id);
				const auto form = scaleform::ToFormID(id.IsNumber() ? id.GetNumber() : 0);
				const auto status = form ? thumbnails->Status(*form, female) : ImageStatus::kFailed;
				const auto url = status == ImageStatus::kReady ? ThumbnailUrl(*form, thumbnails->Key(*form, female)) : std::string{};
				replies.PushBack(make_reply(a_movie, "id", id, status, url));
			}
		}
		a_movie->SetVariable("_root.ormThumbReplies", replies);
		scaleform::SetNumber(a_movie, "_root.ormThumbReplyToken", token);
	}

	std::string PreviewTextures::ThumbnailUrl(RE::FormID a_id, std::uint64_t a_key)
	{
		if (!thumbnailWindow.contains(a_id)) {
			return {};
		}
		if (const auto found = thumbnailImages.find(a_key); found != thumbnailImages.end()) {
			return image_url(*found->second);
		}
		if (thumbnailImages.size() >= WINDOW_LIMIT) {
			return {};
		}
		auto external = register_image("textures\\interface\\openrm\\cache\\objects\\" + thumbnail::FileStem(a_key) + ".dds");
		if (!external) {
			return {};
		}
		SKSE::log::debug("DDS preview registered: form {:08X}, {}", a_id, external->gamebryoTexture->name.c_str());
		auto url = image_url(*external);
		thumbnailImages.emplace(a_key, std::move(external));
		return url;
	}

	std::string PreviewTextures::PaintUrl(std::uint64_t a_key)
	{
		if (const auto found = paintImages.find(a_key); found != paintImages.end()) {
			return image_url(*found->second);
		}
		if (paintImages.size() >= WINDOW_LIMIT) {
			return {};
		}
		auto external = register_image("textures\\interface\\openrm\\cache\\paints\\" + paint::Cache::Name(a_key) + ".dds");
		if (!external) {
			return {};
		}
		auto url = image_url(*external);
		paintImages.emplace(a_key, std::move(external));
		return url;
	}
}
