#pragma once

#include "Thumbnail.h"

#include <DirectXTex.h>
#include <d3d11.h>

namespace openrm::thumbnail
{
	[[nodiscard]] inline Bytes Encode(std::span<const std::uint8_t> a_rgba, ID3D11Device* a_device = nullptr)
	{
		if (a_rgba.size() != SIZE * SIZE * 4) {
			throw std::invalid_argument("thumbnail dimensions");
		}
		// never use the game's device
		DirectX::Image        source{ SIZE, SIZE, DXGI_FORMAT_R8G8B8A8_UNORM, SIZE * 4, SIZE * SIZE * 4, const_cast<std::uint8_t*>(a_rgba.data()) };
		DirectX::ScratchImage compressed;
		HRESULT               result = E_FAIL;
		if (a_device) {
			result = DirectX::Compress(a_device, source, DXGI_FORMAT_BC7_UNORM, DirectX::TEX_COMPRESS_DEFAULT, DirectX::TEX_ALPHA_WEIGHT_DEFAULT, compressed);
		}
		if (FAILED(result)) {
			compressed.Release();
			result = DirectX::Compress(source, DXGI_FORMAT_BC7_UNORM, DirectX::TEX_COMPRESS_BC7_QUICK, DirectX::TEX_THRESHOLD_DEFAULT, compressed);
		}
		if (FAILED(result)) {
			throw std::runtime_error("BC7 thumbnail compression failed");
		}
		const auto image = compressed.GetImage(0, 0, 0);
		if (!image || image->slicePitch != PAYLOAD_BYTES) {
			throw std::runtime_error("Invalid BC7 thumbnail output");
		}
		Bytes out;
		out.reserve(FILE_BYTES);
		for (const auto word : HEADER) {
			detail::put_u32(out, word);
		}
		out.insert(out.end(), image->pixels, image->pixels + image->slicePitch);
		return out;
	}
}
