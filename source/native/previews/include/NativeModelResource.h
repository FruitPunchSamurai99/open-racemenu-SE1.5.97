#pragma once

#include <RE/Skyrim.h>

namespace openrm::presets
{
	template <class ReleaseEntry>
	void ReleaseModelResource(RE::ModelDBHandle& a_handle, ReleaseEntry a_releaseEntry)
	{
		if (!a_handle) {
			return;
		}
		a_releaseEntry(a_handle.get());
		a_handle = {};
	}
}
