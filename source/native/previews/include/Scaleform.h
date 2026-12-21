#pragma once

#include <RE/Skyrim.h>
#include <optional>

// names are used by the swf
namespace openrm::scaleform
{
	[[nodiscard]] bool Register(RE::GFxMovieView* a_movie, RE::GFxValue* a_root);

	[[nodiscard]] std::optional<RE::FormID> ToFormID(double a_number);
	[[nodiscard]] double                    GetNumber(RE::GFxMovieView* a_movie, const char* a_path);
	void                                    SetNumber(RE::GFxMovieView* a_movie, const char* a_path, double a_number);

	// CreateFunction takes its own reference
	template <class Handler>
	void AddFunction(RE::GFxMovieView* a_movie, RE::GFxValue* a_root, const char* a_name)
	{
		const auto   handler = new Handler;
		RE::GFxValue function;
		a_movie->CreateFunction(&function, handler);
		handler->Release();
		a_root->SetMember(a_name, function);
	}
}
