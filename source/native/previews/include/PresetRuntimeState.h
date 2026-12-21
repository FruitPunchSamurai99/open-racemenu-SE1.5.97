#pragma once

#include "ExternalTexture.h"
#include "LatestPreviewWork.h"
#include "PresetActor.h"
#include "PresetCapture.h"
#include "PresetContext.h"
#include "PresetDocument.h"
#include "PresetFiles.h"
#include "PresetSceneCache.h"
#include "PresetTint.h"
#include "PreviewScene.h"
#include "SculptPreview.h"

#include <RE/Skyrim.h>
#include <SKSE/SKSE.h>
#include <atomic>
#include <chrono>
#include <deque>
#include <expected>
#include <filesystem>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <unordered_map>
#include <vector>

namespace openrm::presets
{
	using Microsoft::WRL::ComPtr;

	struct ContextDescription
	{
		Context     value;
		std::string label;
	};

	struct Description
	{
		Document                        document;
		ContextResult                   inference;
		std::vector<ContextDescription> contexts;
		std::string                     error;
		std::string                     warning;
		std::string                     identity;
		std::string                     presetPath;
	};

	struct DescriptionResult
	{
		std::uint64_t serial;
		double        token;
		Description   description;
	};

	class PrefetchLease
	{
	public:
		PrefetchLease(std::atomic<std::uint64_t>& a_running, std::uint64_t a_ticket) :
			running(a_running), ticket(a_ticket)
		{
			running = ticket;
		}

		// a finished older lease must not clear a newer one
		~PrefetchLease()
		{
			auto expected = ticket;
			running.compare_exchange_strong(expected, 0);
		}

		PrefetchLease(const PrefetchLease&) = delete;
		PrefetchLease& operator=(const PrefetchLease&) = delete;

	private:
		// members
		std::atomic<std::uint64_t>& running;
		std::uint64_t               ticket;
	};

	struct RenderRequest
	{
		std::uint64_t                  serial{ 0 };
		double                         token{ 0 };
		std::string                    path;
		std::string                    presetPath;
		std::string                    name;
		std::string                    key;
		std::string                    error;
		std::string                    warning;
		Context                        context{};
		std::optional<std::uint32_t>   hairColor;
		std::optional<std::uint32_t>   skinTone;
		std::shared_ptr<PrefetchLease> prefetch;
	};

	struct FrameResult
	{
		RenderRequest             request;
		ComPtr<ID3D11CommandList> commands;
		bool                      first{ false };
		ComPtr<ID3D11Query>       finished;
	};

	struct PreparedDescription
	{
		std::string path;
		Description value;
	};

	struct ViewRequest
	{
		std::uint64_t serial;
		double        token;
		SculptView    camera;
	};

	struct DisplayImage
	{
		RE::NiSourceTexturePtr  texture;
		texture::External       external;
		ComPtr<ID3D11Texture2D> target;
		std::string             url;
	};

	struct MaterialTexture
	{
		ComPtr<ID3D11ShaderResourceView> view;
		std::size_t                      bytes{ 0 };
		std::uint64_t                    used{ 0 };
	};

	struct CachedPreview
	{
		std::unique_ptr<SculptPreview> scene;
		std::string                    warning;
	};

	[[nodiscard]] Description ResolveDescription(const std::string& a_path, Description a_out);

	class Runtime
	{
	public:
		// never destroyed, the worker may still run at exit
		[[nodiscard]] static Runtime* GetSingleton();

		void Initialize(ReadAsset a_reader);
		void Reset(bool a_clearCache);
		void PrepareForLoad();
		void ReleaseScene();

		void                        Display(RE::GFxMovieView* a_movie);
		void                        NoteUserRequest(std::uint64_t a_serial);
		void                        RequestDescription(std::string a_path, double a_token);
		void                        RequestRender(std::string a_path, Context a_context, double a_token);
		void                        CancelRequest();
		void                        SetView(double a_token, const SculptView& a_camera);
		[[nodiscard]] std::uint64_t Serial() const { return serial.load(); }

		static constexpr std::uint32_t PREFETCH_QUEUE_LIMIT = 8;
		void                           SetPrefetchQueue(std::vector<std::string> a_paths);
		void                           KickPrefetch();

	private:
		static constexpr std::size_t SCENE_CACHE_ENTRIES = 8;
		static constexpr std::size_t MATERIAL_TEXTURE_BYTES = 256ull * 1024 * 1024;
		static constexpr std::size_t SCENE_CACHE_BYTES = 512ull * 1024 * 1024;

		Runtime() = default;

		std::uint64_t CancelAll(bool a_clearCache);

		template <class F>
		void                                                             OnEngine(RenderRequest a_request, const char* a_stage, F a_operation);
		void                                                             PumpEngine();
		void                                                             Ready(RenderRequest a_request);
		void                                                             DescribeAsync(std::string a_path, double a_token, std::uint64_t a_sequence, std::optional<Context> a_renderContext = {}, std::shared_ptr<PrefetchLease> a_prefetch = {});
		void                                                             StartRender(RenderRequest a_request, Description a_description);
		void                                                             LoadAppearance(RenderRequest a_request, std::string a_tint);
		void                                                             BuildStep(RenderRequest a_request);
		void                                                             CaptureStep(RenderRequest a_request);
		void                                                             PostBackground(std::uint64_t a_serial, bool a_prefetch, std::function<void()> a_job);
		[[nodiscard]] std::expected<RE::NiSourceTexturePtr, std::string> LoadGeneratedTexture(const std::string& a_name, bool a_tint) const;

		void                             RunWorker();
		void                             SyncWorkerEpoch();
		void                             PrepareScene(RenderRequest a_request, Document a_document, std::chrono::steady_clock::time_point a_posted);
		void                             BuildScene(RenderRequest a_request, std::vector<PresetMeshSnapshot> a_snapshots, ComPtr<ID3D11Device> a_device);
		ComPtr<ID3D11ShaderResourceView> LoadMaterialTexture(ID3D11Device* a_device, const std::string& a_path);
		void                             StoreMaterialTexture(const std::string& a_key, const ComPtr<ID3D11ShaderResourceView>& a_view);
		void                             RecordFrame(RenderRequest a_request, SculptView a_camera, ComPtr<ID3D11Texture2D> a_target, bool a_first);

		std::expected<void, std::string> RegisterDisplay();

		// members
		// has to be declared before the work queues
		std::atomic<std::uint64_t> serial{ 0 };
		std::atomic<std::uint64_t> cacheEpoch{ 0 };
		// serial of the user's request in flight, 0 = none
		std::atomic<std::uint64_t>       userInFlight{ 0 };
		std::atomic<std::uint64_t>       prefetchRunning{ 0 };
		std::atomic<std::uint64_t>       prefetchTickets{ 0 };
		std::atomic<std::uint64_t>       prefetchSerial{ 0 };
		LatestPreviewWork                background{ serial, true };
		LatestPreviewWork                engineWork{ serial };
		std::atomic<bool>                engineOutstanding{ false };
		std::mutex                       resultMutex;
		std::optional<DescriptionResult> completed;
		std::optional<RenderRequest>     rendering;
		std::optional<FrameResult>       frame;
		std::optional<ViewRequest>       requestedView;

		ReadAsset             read;
		std::filesystem::path dataDirectory;
		std::string           session;

		PreviewActor*                      previewActor{ new PreviewActor };
		std::optional<PreparedDescription> prepared;
		std::unique_ptr<ActorCapture>      captureState;
		std::uint64_t                      captureSerial{ 0 };

		std::optional<RenderRequest> live;
		// never unregister from a GFx callback
		DisplayImage*                         display{ nullptr };
		ComPtr<ID3D11Query>                   gpuInFlight;
		std::deque<std::string>               prefetchQueue;
		std::chrono::steady_clock::time_point lastUserActivity;

		TintRenderer                                     tintRenderer;
		SceneCache<CachedPreview>                        scenes{ SCENE_CACHE_ENTRIES, SCENE_CACHE_BYTES };
		std::shared_ptr<CachedPreview>                   activeScene;
		std::uint64_t                                    activeSerial{ 0 };
		std::uint64_t                                    workerEpoch{ 0 };
		std::unique_ptr<GeneratedFiles>                  files;
		std::unordered_map<std::string, MaterialTexture> materialTextures;
		std::size_t                                      materialBytes{ 0 };
		std::uint64_t                                    materialClock{ 0 };
	};

	template <class F>
	void Runtime::OnEngine(RenderRequest a_request, const char* a_stage, F a_operation)
	{
		const auto sequence = a_request.serial;
		const bool prefetch = a_request.prefetch != nullptr;
		auto       job = [this, request = std::move(a_request), a_stage, operation = std::move(a_operation)]() mutable {
			const auto sequence = request.serial;
			const auto started = std::chrono::steady_clock::now();
			try {
				operation();
			} catch (const std::exception& e) {
				request.error = e.what();
				Ready(std::move(request));
			} catch (...) {
				request.error = "Unknown error";
				Ready(std::move(request));
			}
			const auto ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - started).count();
			SKSE::log::debug("Preset engine slice {}: {} took {:.2f} ms", sequence, a_stage, ms);
		};
		if (prefetch) {
			engineWork.TryPost(sequence, std::move(job));
		} else {
			engineWork.Post(sequence, std::move(job));
		}
	}
}
