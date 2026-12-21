#pragma once

#include "PresetSize.h"

#include <algorithm>
#include <d3d11.h>
#include <string>
#include <utility>
#include <wrl/client.h>

namespace openrm::presets
{
	[[nodiscard]] inline std::string PresetTexturePath(const std::string& a_name, bool a_tint = false)
	{
		// game only recognizes the prefix with a backslash
		return "textures\\interface\\openrm\\cache\\presets\\" + a_name + (a_tint ? "-tint.dds" : ".dds");
	}

	[[nodiscard]] inline std::pair<unsigned, unsigned> PresetTextureSize(ID3D11ShaderResourceView* a_view)
	{
		using Microsoft::WRL::ComPtr;
		if (!a_view) {
			return {};
		}
		ComPtr<ID3D11Resource> resource;
		a_view->GetResource(&resource);
		ComPtr<ID3D11Texture2D> texture;
		if (!resource || FAILED(resource.As(&texture))) {
			return {};
		}
		D3D11_SHADER_RESOURCE_VIEW_DESC srv{};
		a_view->GetDesc(&srv);
		if (srv.ViewDimension != D3D11_SRV_DIMENSION_TEXTURE2D) {
			return {};
		}
		D3D11_TEXTURE2D_DESC desc{};
		texture->GetDesc(&desc);
		const auto mip = srv.Texture2D.MostDetailedMip;
		if (mip >= desc.MipLevels || mip >= 32) {
			return {};
		}
		return { std::max(1u, desc.Width >> mip), std::max(1u, desc.Height >> mip) };
	}

	[[nodiscard]] inline bool PresetTextureMatches(ID3D11ShaderResourceView* a_view, bool a_tint = false)
	{
		const auto expected = a_tint ? std::pair{ FACE_TINT_SIZE, FACE_TINT_SIZE } : std::pair{ PREVIEW_WIDTH, PREVIEW_HEIGHT };
		return PresetTextureSize(a_view) == expected;
	}
}
