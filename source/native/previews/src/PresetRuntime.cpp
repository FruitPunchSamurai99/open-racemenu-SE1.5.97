#include "PresetRuntime.h"
#include "GameData.h"
#include "PresetRuntimeState.h"

namespace openrm::presets
{
	Runtime* Runtime::GetSingleton()
	{
		static auto singleton = new Runtime();
		return singleton;
	}

	void Runtime::Initialize(ReadAsset a_reader)
	{
		read = std::move(a_reader);
		dataDirectory = game::GetDirectory() / "Data";
		previewActor->Initialize();
		session = "preset-" + std::to_string(GetCurrentProcessId()) + "-" + std::to_string(GetTickCount64());
		RunWorker();
	}

	std::uint64_t Runtime::CancelAll(bool a_clearCache)
	{
		const auto sequence = ++serial;
		if (a_clearCache) {
			++cacheEpoch;
		}
		std::optional<FrameResult> previous;
		{
			std::scoped_lock guard(resultMutex);
			completed.reset();
			rendering.reset();
			previous.swap(frame);
			requestedView.reset();
		}
		if (previous) {
			background.Retire([commands = std::move(previous->commands)] {});
		}
		background.Cancel(sequence);
		return sequence;
	}

	void Runtime::Reset(bool a_clearCache)
	{
		prefetchQueue.clear();
		userInFlight = 0;
		const auto sequence = CancelAll(a_clearCache);
		live.reset();
		SKSE::GetTaskInterface()->AddTask([this, sequence] {
			if (serial != sequence) {
				return;
			}
			captureState.reset();
			previewActor->Detach();
			prepared.reset();
		});
		SKSE::log::debug("Preset browser {}: cancelled request {}, retaining display and actor", a_clearCache ? "refresh" : "close", sequence);
	}

	void Runtime::ReleaseScene()
	{
		++serial;
		// no SKEE morphs or overlays left for the cosave
		SKSE::GetTaskInterface()->AddTask([this] {
			captureState.reset();
			previewActor->ClearAppearance();
		});
	}

	void Runtime::PrepareForLoad()
	{
		CancelAll(true);
		captureState.reset();
		prepared.reset();
		previewActor->ReleaseForLoad();
	}

	void InitializeRuntime(ReadAsset a_reader) { Runtime::GetSingleton()->Initialize(std::move(a_reader)); }
	void ResetRuntime(bool a_clearCache) { Runtime::GetSingleton()->Reset(a_clearCache); }
	void PrepareForLoad() { Runtime::GetSingleton()->PrepareForLoad(); }
	void ReleaseScene() { Runtime::GetSingleton()->ReleaseScene(); }
}
