#pragma once

#include "PreviewScene.h"

#include <DDSTextureLoader.h>
#include <DirectXTex.h>
#include <algorithm>
#include <wrl/client.h>

namespace openrm
{
	inline constexpr std::size_t PART_TEXTURE_MAX_SIZE = 2048;
	inline constexpr std::size_t PART_TEXTURE_MAX_SOURCE = 16384;
	// without mips the whole top level is decoded, 8192² RGBA is 256 MB
	inline constexpr std::size_t PART_TEXTURE_MAX_DECODE = 8192;

	[[nodiscard]] inline HRESULT LoadPartTexture(ID3D11Device* a_device, const Bytes& a_bytes, ID3D11ShaderResourceView** a_output)
	{
		if (!a_device || !a_output) {
			return E_INVALIDARG;
		}
		*a_output = nullptr;
		DirectX::TexMetadata metadata{};
		auto                 result = DirectX::GetMetadataFromDDSMemory(a_bytes.data(), a_bytes.size(), DirectX::DDS_FLAGS_NONE, metadata);
		if (FAILED(result)) {
			return result;
		}
		if (metadata.dimension != DirectX::TEX_DIMENSION_TEXTURE2D || metadata.arraySize != 1 || metadata.IsCubemap() ||
			!metadata.width || !metadata.height || metadata.width > PART_TEXTURE_MAX_SOURCE || metadata.height > PART_TEXTURE_MAX_SOURCE) {
			return E_INVALIDARG;
		}
		if ((metadata.width <= PART_TEXTURE_MAX_SIZE && metadata.height <= PART_TEXTURE_MAX_SIZE) || metadata.mipLevels > 1) {
			result = DirectX::CreateDDSTextureFromMemory(a_device, a_bytes.data(), a_bytes.size(), nullptr, a_output, PART_TEXTURE_MAX_SIZE);
			if (SUCCEEDED(result)) {
				Microsoft::WRL::ComPtr<ID3D11Resource> resource;
				(*a_output)->GetResource(&resource);
				Microsoft::WRL::ComPtr<ID3D11Texture2D> texture;
				if (SUCCEEDED(resource.As(&texture))) {
					D3D11_TEXTURE2D_DESC desc{};
					texture->GetDesc(&desc);
					if (desc.Width <= PART_TEXTURE_MAX_SIZE && desc.Height <= PART_TEXTURE_MAX_SIZE) {
						return result;
					}
				}
				(*a_output)->Release();
				*a_output = nullptr;
			}
		}
		constexpr auto        FLAGS = DirectX::DDS_FLAGS(DirectX::DDS_FLAGS_FORCE_RGB | DirectX::DDS_FLAGS_NO_16BPP |
														 DirectX::DDS_FLAGS_EXPAND_LUMINANCE | DirectX::DDS_FLAGS_IGNORE_MIPS);
		DirectX::ScratchImage decoded;
		DirectX::ScratchImage decompressed;
		DirectX::ScratchImage resized;
		if (metadata.width > PART_TEXTURE_MAX_DECODE || metadata.height > PART_TEXTURE_MAX_DECODE) {
			return E_INVALIDARG;
		}
		result = DirectX::LoadFromDDSMemory(a_bytes.data(), a_bytes.size(), FLAGS, &metadata, decoded);
		if (FAILED(result)) {
			return result;
		}
		auto image = decoded.GetImage(0, 0, 0);
		if (metadata.width > PART_TEXTURE_MAX_SIZE || metadata.height > PART_TEXTURE_MAX_SIZE) {
			if (DirectX::IsCompressed(image->format)) {
				result = DirectX::Decompress(*image, DXGI_FORMAT_R8G8B8A8_UNORM, decompressed);
				if (FAILED(result)) {
					return result;
				}
				image = decompressed.GetImage(0, 0, 0);
			}
			const auto largest = std::max(image->width, image->height);
			result = DirectX::Resize(*image, std::max<std::size_t>(1, image->width * PART_TEXTURE_MAX_SIZE / largest),
				std::max<std::size_t>(1, image->height * PART_TEXTURE_MAX_SIZE / largest),
				DirectX::TEX_FILTER_FLAGS(DirectX::TEX_FILTER_LINEAR | DirectX::TEX_FILTER_FORCE_NON_WIC), resized);
			if (FAILED(result)) {
				return result;
			}
			return DirectX::CreateShaderResourceView(a_device, resized.GetImages(), resized.GetImageCount(), resized.GetMetadata(), a_output);
		}
		return DirectX::CreateShaderResourceView(a_device, decoded.GetImages(), decoded.GetImageCount(), metadata, a_output);
	}
}
