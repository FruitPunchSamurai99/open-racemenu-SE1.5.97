#pragma once

#include "PresetContext.h"
#include "skee/Appearance.h"

#include <RE/Skyrim.h>

namespace openrm::presets
{
	class PreviewActor
	{
	public:
		void Initialize();
		bool Load(const std::string& a_path, const std::string& a_tint, Context a_context, std::string& a_error);
		bool BuildStep(RE::NiPointer<RE::NiAVObject>& a_model, std::string& a_error);
		// wait a frame for SKEE's queued overlay tasks
		[[nodiscard]] bool NeedsFrame() const { return buildPhase == BuildPhase::kFinish; }
		void               Detach();
		void               PinForExit();
		void               ReleaseForLoad();
		void               ClearAppearance();

	private:
		enum class BuildPhase
		{
			kCloneModel,
			kPrepareSkin,
			kCreateHead,
			kAttachHead,
			kAttachSkin,
			kApplyAppearance,
			kFinish,
			kDone
		};

		bool               Create(std::string& a_error);
		[[nodiscard]] bool Isolated() const;
		void               Close();

		// members
		RE::NiPointer<RE::Actor>           actor;
		RE::ModelDBHandle                  faceResource{};
		RE::NiPointer<RE::NiAVObject>      buildNode;
		RE::NiPointer<RE::BSFaceGenNiNode> buildHead;
		BuildPhase                         buildPhase{ BuildPhase::kCloneModel };
		RE::TESNPC*                        base{ nullptr };
		RE::FormID                         baseID{ 0 };
		RE::FormID                         actorID{ 0 };
		bool                               faulted{ false };
		openrm::skee::Appearance           appearance;
	};
}
