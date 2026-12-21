#pragma once

#include "PresetSnapshot.h"

#include <memory>
#include <string>
#include <vector>

namespace RE
{
	class NiAVObject;
}

namespace openrm::presets
{
	class ActorCapture
	{
	public:
		explicit ActorCapture(RE::NiAVObject* a_model);
		~ActorCapture();
		bool                            Step(std::string& a_error);
		std::vector<PresetMeshSnapshot> Take();

	private:
		struct State;

		// members
		std::unique_ptr<State> state;
	};
}
