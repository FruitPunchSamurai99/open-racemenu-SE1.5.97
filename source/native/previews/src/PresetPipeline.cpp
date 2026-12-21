#include "PresetFraming.h"
#include "PresetRuntimeState.h"
#include "PresetTexture.h"
#include "TextUtil.h"

namespace openrm::presets
{
	namespace
	{
		constexpr auto                            ENGINE_FRAME_BUDGET = std::chrono::milliseconds(4);
		constexpr std::array<std::string_view, 2> OVERLAY_NAME_MARKERS{ "[Ovl", "[SOvl" };

		bool is_overlay(const std::string& a_shapeName)
		{
			return std::ranges::any_of(OVERLAY_NAME_MARKERS, [&](std::string_view a_marker) { return a_shapeName.contains(a_marker); });
		}

		void recolour_snapshots(std::vector<PresetMeshSnapshot>& a_snapshots, const RenderRequest& a_request)
		{
			const auto tint = PresetTexturePath(a_request.name, true);
			for (auto& s : a_snapshots) {
				auto&      material = s.mesh.material;
				const auto feature = static_cast<std::uint32_t>(material.feature);
				if (feature == FACE_TINT_FEATURE) {
					s.texturePaths[4] = tint;
				}
				if (feature == SKIN_TINT_FEATURE && a_request.skinTone && !is_overlay(s.name)) {
					const auto c = openrm::text::unpack_rgb(*a_request.skinTone);
					material.tintColor = { c.red, c.green, c.blue, 1 };
				}
				if (feature == static_cast<std::uint32_t>(RE::BSShaderMaterial::Feature::kHairTint) && a_request.hairColor) {
					const auto c = openrm::text::unpack_rgb(*a_request.hairColor);
					material.tintColor = { c.red * 2, c.green * 2, c.blue * 2, 1 };
				}
			}
		}
	}

	// prefetch never displaces waiting user work
	void Runtime::PostBackground(std::uint64_t a_serial, bool a_prefetch, std::function<void()> a_job)
	{
		if (a_prefetch) {
			background.TryPost(a_serial, std::move(a_job));
		} else {
			background.Post(a_serial, std::move(a_job));
		}
	}

	void Runtime::Ready(RenderRequest a_request)
	{
		if (a_request.prefetch) {
			return;
		}
		auto expected = a_request.serial;
		userInFlight.compare_exchange_strong(expected, 0);
		if (a_request.serial != serial) {
			return;
		}
		std::scoped_lock guard(resultMutex);
		if (a_request.serial == serial) {
			rendering = std::move(a_request);
		}
	}

	void Runtime::PumpEngine()
	{
		if (engineOutstanding.exchange(true)) {
			return;
		}
		auto job = engineWork.Poll();
		if (!job) {
			engineOutstanding = false;
			return;
		}
		SKSE::GetTaskInterface()->AddTask([this, job = std::move(*job)] {
			struct Finished
			{
				~Finished() { outstanding = false; }

				// members
				std::atomic<bool>& outstanding;
			} finished{ engineOutstanding };
			if (engineWork.Current(job)) {
				job.run();
			}
		});
	}

	std::expected<RE::NiSourceTexturePtr, std::string> Runtime::LoadGeneratedTexture(const std::string& a_name, bool a_tint) const
	{
		const auto                            path = PresetTexturePath(a_name, a_tint);
		RE::NiPointer<RE::BSShaderTextureSet> set{ RE::BSShaderTextureSet::Create() };
		if (!set) {
			return std::unexpected("Preset texture loader unavailable");
		}
		set->SetTexturePath(RE::BSTextureSet::Texture::kDiffuse, path.c_str());
		RE::NiSourceTexturePtr texture;
		set->SetTexture(RE::BSTextureSet::Texture::kDiffuse, texture);
		const auto view = texture && texture->rendererTexture ? reinterpret_cast<ID3D11ShaderResourceView*>(texture->rendererTexture->resourceView) : nullptr;
		const auto [width, height] = PresetTextureSize(view);
		SKSE::log::debug("Preset texture: requested '{}', loaded '{}', GPU {}x{}", path, texture ? texture->name.c_str() : "<none>", width, height);
		// returns a purple texture on failure
		if (!PresetTextureMatches(view, a_tint)) {
			return std::unexpected(std::format("{} did not load ({}x{})", a_tint ? "Preset face tint" : "Preset image", width, height));
		}
		return texture;
	}

	void Runtime::DescribeAsync(std::string a_path, double a_token, std::uint64_t a_sequence, std::optional<Context> a_renderContext, std::shared_ptr<PrefetchLease> a_prefetch)
	{
		const bool prefetching = a_prefetch != nullptr;
		PostBackground(a_sequence, prefetching, [this, path = std::move(a_path), a_token, a_sequence, a_renderContext, prefetch = std::move(a_prefetch)]() mutable {
			Description out;
			try {
				auto normalized = PresetPath(path);
				if (!normalized) {
					throw std::runtime_error("Independent previews require a .jslot inside the preset folder");
				}
				auto bytes = read(*normalized);
				if (a_sequence != serial) {
					return;
				}
				const std::string_view content(reinterpret_cast<const char*>(bytes.data()), bytes.size());
				out.document = ParseDocument(content);
				out.identity = PresetIdentity(*normalized, content);
				out.presetPath = std::move(*normalized);
			} catch (const std::exception& e) {
				out.error = e.what();
			}
			RenderRequest request;
			request.serial = a_sequence;
			request.token = a_token;
			request.path = path;
			request.prefetch = std::move(prefetch);
			OnEngine(request, "resolve context", [this, request, out = std::move(out), a_renderContext]() mutable {
				if (out.error.empty()) {
					out = ResolveDescription(request.path, std::move(out));
				}
				if (request.serial != serial) {
					return;
				}
				prepared = PreparedDescription{ request.path, out };
				if (request.prefetch) {
					if (out.error.empty() && !out.contexts.empty()) {
						request.context = out.contexts.front().value;
						StartRender(std::move(request), std::move(out));
					}
					return;
				}
				if (a_renderContext) {
					request.context = *a_renderContext;
					StartRender(std::move(request), std::move(out));
				} else {
					std::scoped_lock guard(resultMutex);
					completed = DescriptionResult{ request.serial, request.token, std::move(out) };
					auto expected = request.serial;
					userInFlight.compare_exchange_strong(expected, 0);
				}
			});
		});
	}

	void Runtime::StartRender(RenderRequest a_request, Description a_description)
	{
		a_request.key = SceneKey(a_description.identity, a_request.context.race, a_request.context.sex);
		a_request.presetPath = a_description.presetPath;
		a_request.warning = a_description.warning;
		a_request.error = a_description.error;
		a_request.hairColor = a_description.document.hairColor;
		a_request.skinTone = a_description.document.SkinTone();
		if (a_request.error.empty() && !std::ranges::contains(a_description.inference.candidates, a_request.context)) {
			a_request.error = "Preset is incompatible with this race / sex";
		}
		if (!a_request.error.empty()) {
			Ready(std::move(a_request));
			return;
		}
		const auto posted = std::chrono::steady_clock::now();
		const auto sequence = a_request.serial;
		const bool prefetching = a_request.prefetch != nullptr;
		PostBackground(sequence, prefetching, [this, request = std::move(a_request), document = std::move(a_description.document), posted]() mutable {
			PrepareScene(std::move(request), std::move(document), posted);
		});
	}

	void Runtime::LoadAppearance(RenderRequest a_request, std::string a_tint)
	{
		OnEngine(a_request, "SKEE appearance", [this, request = a_request, tint = std::move(a_tint)]() mutable {
			captureState.reset();
			if (auto texture = LoadGeneratedTexture(request.name, true); !texture) {
				request.error = std::move(texture.error());
			} else {
				previewActor->Load(request.presetPath, tint, request.context, request.error);
			}
			if (!request.error.empty()) {
				Ready(std::move(request));
				return;
			}
			BuildStep(std::move(request));
		});
	}

	void Runtime::BuildStep(RenderRequest a_request)
	{
		OnEngine(a_request, "assemble actor", [this, a_request]() mutable {
			RE::NiPointer<RE::NiAVObject> model;
			const auto                    started = std::chrono::steady_clock::now();
			while (!previewActor->BuildStep(model, a_request.error)) {
				if (previewActor->NeedsFrame() || std::chrono::steady_clock::now() - started >= ENGINE_FRAME_BUDGET) {
					BuildStep(std::move(a_request));
					return;
				}
			}
			if (!a_request.error.empty()) {
				previewActor->Detach();
				Ready(std::move(a_request));
				return;
			}
			// wait for SKEE's queued overlay tasks
			try {
				captureState = std::make_unique<ActorCapture>(model.get());
			} catch (...) {
				previewActor->Detach();
				throw;
			}
			captureSerial = a_request.serial;
			CaptureStep(std::move(a_request));
		});
	}

	void Runtime::CaptureStep(RenderRequest a_request)
	{
		OnEngine(a_request, "snapshot", [this, a_request]() mutable {
			if (!captureState || captureSerial != a_request.serial) {
				return;
			}
			const auto started = std::chrono::steady_clock::now();
			while (!captureState->Step(a_request.error)) {
				if (std::chrono::steady_clock::now() - started >= ENGINE_FRAME_BUDGET) {
					CaptureStep(std::move(a_request));
					return;
				}
			}
			if (!a_request.error.empty()) {
				captureState.reset();
				previewActor->Detach();
				Ready(std::move(a_request));
				return;
			}
			auto snapshots = captureState->Take();
			captureState.reset();
			previewActor->Detach();
			recolour_snapshots(snapshots, a_request);
			const auto           renderer = RE::BSGraphics::Renderer::GetRendererDataSingleton();
			ComPtr<ID3D11Device> device{ reinterpret_cast<ID3D11Device*>(renderer->forwarder) };
			const auto           sequence = a_request.serial;
			const bool           prefetching = a_request.prefetch != nullptr;
			PostBackground(sequence, prefetching, [this, request = std::move(a_request), snapshots = std::move(snapshots), device = std::move(device)]() mutable {
				BuildScene(std::move(request), std::move(snapshots), std::move(device));
			});
		});
	}
}
