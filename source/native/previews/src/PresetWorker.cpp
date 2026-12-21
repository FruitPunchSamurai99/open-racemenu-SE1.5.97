#include "PartTexture.h"
#include "PresetRuntimeState.h"
#include "PresetSize.h"
#include "PresetTexture.h"
#include "TextUtil.h"

#include <DirectXTex.h>

namespace openrm::presets
{
	namespace
	{
		double ms_since(std::chrono::steady_clock::time_point a_from)
		{
			return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - a_from).count();
		}
	}

	void Runtime::RunWorker()
	{
		// never join from DllMain
		std::thread([this] {
			SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
			try {
				files = std::make_unique<GeneratedFiles>(dataDirectory / "textures/interface/openrm/cache/presets");
				files->CleanPreviousSessions();
				DirectX::ScratchImage blank;
				openrm::cdx::Checked(blank.Initialize2D(DXGI_FORMAT_R8G8B8A8_UNORM, PREVIEW_WIDTH, PREVIEW_HEIGHT, 1, 1), "Create preview display seed");
				std::memset(blank.GetPixels(), 0, blank.GetPixelsSize());
				const auto path = dataDirectory / PresetTexturePath(session + "-0");
				std::filesystem::create_directories(path.parent_path());
				openrm::cdx::Checked(DirectX::SaveToDDSFile(blank.GetImages(), blank.GetImageCount(), blank.GetMetadata(), DirectX::DDS_FLAGS_NONE, path.c_str()), "Write preview display seed");
			} catch (const std::exception& e) {
				SKSE::log::error("Preview display initialization: {}", e.what());
			}
			for (;;) {
				auto job = background.Wait();
				SyncWorkerEpoch();
				if (!background.Current(job)) {
					continue;
				}
				try {
					job.run();
				} catch (const std::exception& e) {
					SKSE::log::error("Preset background preparation: {}", e.what());
				} catch (...) {
					SKSE::log::error("Preset background preparation: unknown error");
				}
				SyncWorkerEpoch();
			}
		}).detach();
	}

	void Runtime::SyncWorkerEpoch()
	{
		const auto epoch = cacheEpoch.load();
		if (epoch == workerEpoch) {
			return;
		}
		activeScene.reset();
		scenes.Clear();
		tintRenderer.Clear();
		materialTextures.clear();
		materialBytes = 0;
		if (files) {
			files->Clear();
		}
		workerEpoch = epoch;
	}

	void Runtime::PrepareScene(RenderRequest a_request, Document a_document, std::chrono::steady_clock::time_point a_posted)
	{
		SKSE::log::debug("Preset preview {}: worker started after {:.0f} ms", a_request.serial, ms_since(a_posted));
		if (auto cached = scenes.Find(a_request.key)) {
			if (a_request.prefetch) {
				Ready(std::move(a_request));
				return;
			}
			activeScene = std::move(cached);
			activeSerial = a_request.serial;
			a_request.warning = activeScene->warning;
			SKSE::log::debug("Preset preview {}: warm scene {}", a_request.serial, a_request.path);
			Ready(std::move(a_request));
			return;
		}
		try {
			a_request.name = session + "-" + std::to_string(a_request.serial);
			files->Remember(a_request.name);
			const auto               tint = PresetTexturePath(a_request.name, true);
			std::vector<std::string> missing;
			const auto               current = [this, sequence = a_request.serial] { return sequence == serial; };
			const auto               tintStarted = std::chrono::steady_clock::now();
			const bool               tinted = tintRenderer.Prepare(a_document, read, dataDirectory / tint, a_request.error, &missing, current);
			SKSE::log::debug("Preset preview {}: face tint {:.0f} ms", a_request.serial, ms_since(tintStarted));
			if (!tinted) {
				if (current()) {
					Ready(std::move(a_request));
				}
				return;
			}
			if (!current()) {
				return;
			}
			if (!missing.empty()) {
				if (!a_request.warning.empty()) {
					a_request.warning += "; ";
				}
				a_request.warning += "Incomplete preview - " + std::to_string(missing.size()) + " missing makeup texture(s): " + missing.front();
			}
			LoadAppearance(a_request, tint);
		} catch (const std::exception& e) {
			a_request.error = e.what();
			Ready(std::move(a_request));
		}
	}

	ComPtr<ID3D11ShaderResourceView> Runtime::LoadMaterialTexture(ID3D11Device* a_device, const std::string& a_path)
	{
		const auto key = openrm::text::to_lower(a_path);
		const bool generated = key.contains("\\openrm\\cache\\");
		if (!generated) {
			if (auto found = materialTextures.find(key); found != materialTextures.end()) {
				found->second.used = ++materialClock;
				return found->second.view;
			}
		}
		ComPtr<ID3D11ShaderResourceView> view;
		auto                             bytes = read(a_path);
		if (bytes.empty() || FAILED(openrm::LoadPartTexture(a_device, bytes, view.GetAddressOf()))) {
			SKSE::log::warn("Preset texture not loaded: {}", a_path);
			view.Reset();
		}
		if (!generated) {
			StoreMaterialTexture(key, view);
		}
		return view;
	}

	// least recently used out once over budget
	void Runtime::StoreMaterialTexture(const std::string& a_key, const ComPtr<ID3D11ShaderResourceView>& a_view)
	{
		std::size_t bytes = 0;
		if (a_view) {
			ComPtr<ID3D11Resource> resource;
			a_view->GetResource(&resource);
			ComPtr<ID3D11Texture2D> texture;
			if (SUCCEEDED(resource.As(&texture))) {
				D3D11_TEXTURE2D_DESC desc{};
				texture->GetDesc(&desc);
				bytes = static_cast<std::size_t>(desc.Width) * desc.Height * DirectX::BitsPerPixel(desc.Format) / 8;
				if (desc.MipLevels > 1) {
					bytes += bytes / 3;
				}
			}
		}
		materialBytes += bytes;
		materialTextures[a_key] = MaterialTexture{ a_view, bytes, ++materialClock };
		while (materialBytes > MATERIAL_TEXTURE_BYTES && materialTextures.size() > 1) {
			auto oldest = std::ranges::min_element(materialTextures, {}, [](const auto& a_entry) { return a_entry.second.used; });
			materialBytes -= oldest->second.bytes;
			materialTextures.erase(oldest);
		}
	}

	void Runtime::BuildScene(RenderRequest a_request, std::vector<PresetMeshSnapshot> a_snapshots, ComPtr<ID3D11Device> a_device)
	{
		try {
			// this runs off the render thread
			if (!a_device || (a_device->GetCreationFlags() & D3D11_CREATE_DEVICE_SINGLETHREADED) != 0) {
				throw std::runtime_error("Game renderer does not allow worker threads");
			}
			const auto                            started = std::chrono::steady_clock::now();
			std::vector<openrm::cdx::CDXMeshData> meshes;
			meshes.reserve(a_snapshots.size());
			const PresetTextureLoader load = [&](const std::string& a_path) { return LoadMaterialTexture(a_device.Get(), a_path); };
			for (auto& snapshot : a_snapshots) {
				if (a_request.serial != serial) {
					return;
				}
				meshes.push_back(std::move(snapshot).Decode(load));
			}
			if (a_device->GetCreationFlags() & D3D11_CREATE_DEVICE_SINGLETHREADED) {
				throw std::runtime_error("Preview requires a multithreaded D3D device");
			}
			auto value = std::make_shared<CachedPreview>();
			value->warning = a_request.warning;
			value->scene = std::make_unique<SculptPreview>(a_device.Get(), meshes);
			if (workerEpoch != cacheEpoch) {
				return;
			}
			scenes.Put(a_request.key, value, value->scene->RetainedMemory());
			if (a_request.prefetch) {
				SKSE::log::debug("Preset prefetch {}: {} cached in {:.0f} ms", a_request.serial, a_request.path, ms_since(started));
				Ready(std::move(a_request));
				return;
			}
			if (a_request.serial != serial) {
				return;
			}
			activeScene = std::move(value);
			activeSerial = a_request.serial;
			SKSE::log::debug("Preset background scene {}: {:.2f} ms; cache {} entries / {} MiB", a_request.serial, ms_since(started), scenes.Size(), scenes.Bytes() / (1024 * 1024));
		} catch (const std::exception& e) {
			a_request.error = e.what();
		}
		Ready(std::move(a_request));
	}

	void Runtime::RecordFrame(RenderRequest a_request, SculptView a_camera, ComPtr<ID3D11Texture2D> a_target, bool a_first)
	{
		background.Post(a_request.serial, [this, request = std::move(a_request), a_camera, target = std::move(a_target), a_first]() mutable {
			FrameResult output{ request, {}, a_first };
			try {
				if (activeSerial != request.serial || !activeScene) {
					throw std::runtime_error("Preview scene was replaced");
				}
				ComPtr<ID3D11Device> device;
				target->GetDevice(&device);
				D3D11_QUERY_DESC query{ D3D11_QUERY_EVENT, 0 };
				openrm::cdx::Checked(device->CreateQuery(&query, &output.finished), "Create preview completion query");
				output.commands = activeScene->scene->Record(a_camera, target.Get(), output.finished.Get());
			} catch (const std::exception& e) {
				output.request.error = e.what();
			}
			if (request.serial != serial) {
				return;
			}
			std::optional<FrameResult> previous;
			{
				std::scoped_lock guard(resultMutex);
				if (request.serial == serial) {
					previous.swap(frame);
					frame = std::move(output);
				}
			}
		});
	}
}
