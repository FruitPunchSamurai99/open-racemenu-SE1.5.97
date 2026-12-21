#pragma once

#include <REL/Relocation.h>
#include <cstddef>

namespace RE
{
	class NiAVObject;
	class TESNPC;
	class TESObjectREFR;
}

namespace openrm::presets
{
	// TESNPC::Clone3D, CommonLib has the wrong index
	inline constexpr std::ptrdiff_t NPC_CLONE3D_SLOT = 0x4A;
	using NativeNPCClone3D = RE::NiAVObject*(RE::TESNPC*, RE::TESObjectREFR*);

	[[nodiscard]] inline RE::NiAVObject* ClonePreviewNpcModel(RE::TESNPC* a_npc, RE::TESObjectREFR* a_reference)
	{
		if (!a_npc || !a_reference) {
			return nullptr;
		}
		return REL::RelocateVirtual<NativeNPCClone3D>(NPC_CLONE3D_SLOT, NPC_CLONE3D_SLOT, a_npc, a_reference);
	}
}
