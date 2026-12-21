#pragma once

#include <RE/Skyrim.h>

namespace openrm::presets
{
	struct NativeNPCParts
	{
		[[nodiscard]] bool Complete() const { return prepareSkin && createHead && attachHead && attachSkin; }

		// members
		void (*prepareSkin)(RE::BipedAnim*, RE::TESRace*, RE::TESObjectARMO*, std::uint32_t);
		void (*createHead)(RE::TESNPC*, RE::NiPointer<RE::BSFaceGenNiNode>*, RE::ModelDBHandle*);
		void (*attachHead)(RE::TESNPC*, RE::Actor*, RE::NiPointer<RE::BSFaceGenNiNode>*);
		void (*attachSkin)(RE::BipedAnim*, float, bool);
	};

	enum class PartStage
	{
		kPrepareSkin,
		kCreateHead,
		kAttachHead,
		kAttachSkin
	};

	enum class AssemblyResult
	{
		kReady,
		kInvalidInput,
		kMissingHead
	};

	struct PartSubject
	{
		RE::TESNPC*        npc{ nullptr };
		RE::Actor*         actor{ nullptr };
		RE::BipedAnim*     biped{ nullptr };
		RE::TESRace*       race{ nullptr };
		RE::TESObjectARMO* skin{ nullptr };
		std::uint32_t      sex{ 0 };
	};

	inline AssemblyResult AssemblePart(const NativeNPCParts& a_api, PartStage a_stage, const PartSubject& a_subject,
		RE::NiPointer<RE::BSFaceGenNiNode>& a_head, RE::ModelDBHandle& a_resource)
	{
		if (!a_subject.npc || !a_subject.actor || !a_subject.biped || !a_subject.race || !a_subject.skin || a_subject.sex > 1 || !a_api.Complete()) {
			return AssemblyResult::kInvalidInput;
		}
		switch (a_stage) {
		case PartStage::kPrepareSkin:
			if (a_head || a_resource) {
				return AssemblyResult::kInvalidInput;
			}
			a_api.prepareSkin(a_subject.biped, a_subject.race, a_subject.skin, a_subject.sex);
			break;
		case PartStage::kCreateHead:
			if (a_head || a_resource) {
				return AssemblyResult::kInvalidInput;
			}
			a_api.createHead(a_subject.npc, &a_head, &a_resource);
			if (!a_head) {
				return AssemblyResult::kMissingHead;
			}
			break;
		case PartStage::kAttachHead:
			if (!a_head) {
				return AssemblyResult::kMissingHead;
			}
			a_api.attachHead(a_subject.npc, a_subject.actor, &a_head);
			break;
		case PartStage::kAttachSkin:
			// -1.0f is not a weight value
			a_api.attachSkin(a_subject.biped, -1.0f, false);
			break;
		}
		return AssemblyResult::kReady;
	}
}
