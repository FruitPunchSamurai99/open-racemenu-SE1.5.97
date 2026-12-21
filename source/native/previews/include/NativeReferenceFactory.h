#pragma once

#include <RE/Skyrim.h>

namespace openrm::presets
{
	// CommonLib declaration adds a hidden return argument
	using NativeCreateReference = RE::ObjectRefHandle* (*)(RE::ObjectRefHandle*, RE::FormType, bool);

	[[nodiscard]] inline RE::ObjectRefHandle CreateUnplacedActorHandle(NativeCreateReference a_create)
	{
		RE::ObjectRefHandle handle;
		a_create(&handle, RE::FormType::ActorCharacter, false);
		return handle;
	}
}
