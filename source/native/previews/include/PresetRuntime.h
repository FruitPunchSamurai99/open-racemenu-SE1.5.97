#pragma once

#include "PreviewScene.h"

namespace RE
{
	class GFxMovieView;
	class GFxValue;
}

namespace openrm::presets
{
	void InitializeRuntime(ReadAsset a_reader);
	void RegisterRuntime(RE::GFxMovieView* a_movie, RE::GFxValue* a_root);
	void DisplayRuntime(RE::GFxMovieView* a_movie);
	void ResetRuntime(bool a_clearCache = false);
	void PrepareForLoad();
	void ReleaseScene();
}
