#pragma once

#include <RE/Skyrim.h>

namespace openrm::dialogs
{
	void RegisterFunctions(RE::GFxMovieView* a_movie, RE::GFxValue* a_root);
	void Publish(RE::GFxMovieView* a_movie);
	void Cancel();
}
