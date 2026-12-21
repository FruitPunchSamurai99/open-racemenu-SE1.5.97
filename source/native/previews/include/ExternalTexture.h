#pragma once

#include <RE/Skyrim.h>
#include <SKSE/SKSE.h>

#include <memory>
#include <new>

namespace openrm::texture
{
	// BSScaleformExternalTexture::ReleaseTexture: 82317 up to 1.6.659, CommonLib only knows 443440 (1.6.1130+)
	inline void Release(RE::BSScaleformExternalTexture* a_texture)
	{
		using func_t = void(RE::BSScaleformExternalTexture*);
		static REL::Relocation<func_t*> func{ REL::ID(REL::Module::get().version() >= SKSE::RUNTIME_SSE_1_6_1130 ? 443440 : 82317) };
		func(a_texture);
	}

	// CommonLib's destructor without its ReleaseTexture
	struct ExternalDeleter
	{
		void operator()(RE::BSScaleformExternalTexture* a_texture) const
		{
			Release(a_texture);
			std::destroy_at(&a_texture->filePath);
			std::destroy_at(&a_texture->gamebryoTexture);
			::operator delete(a_texture);
		}
	};

	using External = std::unique_ptr<RE::BSScaleformExternalTexture, ExternalDeleter>;

	[[nodiscard]] inline External MakeExternal()
	{
		return External{ ::new (::operator new(sizeof(RE::BSScaleformExternalTexture))) RE::BSScaleformExternalTexture() };
	}
}
