#pragma once

#include "CacheFile.h"
#include "ThumbnailEncoder.h"

#include <Windows.h>
#include <d3d11.h>
#include <filesystem>
#include <fstream>
#include <wrl/client.h>

namespace openrm::capture
{
	using Microsoft::WRL::ComPtr;

	[[nodiscard]] inline bool Save(ID3D11Texture2D* a_texture, const std::filesystem::path& a_path)
	{
		if (!a_texture) {
			return false;
		}
		D3D11_TEXTURE2D_DESC desc{};
		a_texture->GetDesc(&desc);
		if (desc.Width == 0 || desc.Height == 0 || desc.Width > 8192 || desc.Height > 8192 || desc.SampleDesc.Count != 1 ||
			(desc.Format != DXGI_FORMAT_R8G8B8A8_UNORM && desc.Format != DXGI_FORMAT_R8G8B8A8_UNORM_SRGB)) {
			return false;
		}
		ComPtr<ID3D11Device> device;
		a_texture->GetDevice(&device);
		ComPtr<ID3D11DeviceContext> context;
		device->GetImmediateContext(&context);
		const auto width = desc.Width;
		const auto height = desc.Height;
		desc.Usage = D3D11_USAGE_STAGING;
		desc.BindFlags = 0;
		desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
		desc.MiscFlags = 0;
		ComPtr<ID3D11Texture2D> staging;
		if (FAILED(device->CreateTexture2D(&desc, nullptr, &staging))) {
			return false;
		}
		context->CopyResource(staging.Get(), a_texture);
		D3D11_MAPPED_SUBRESOURCE mapped{};
		if (FAILED(context->Map(staging.Get(), 0, D3D11_MAP_READ, 0, &mapped))) {
			return false;
		}
		constexpr unsigned SIZE = thumbnail::SIZE;
		thumbnail::Bytes   pixels(SIZE * SIZE * 4);
		for (unsigned y = 0; y < SIZE; ++y) {
			for (unsigned x = 0; x < SIZE; ++x) {
				std::uint64_t sums[4]{};
				unsigned      samples = 0;
				for (unsigned sy = y * height / SIZE; sy < std::max(y * height / SIZE + 1, (y + 1) * height / SIZE); ++sy) {
					for (unsigned sx = x * width / SIZE; sx < std::max(x * width / SIZE + 1, (x + 1) * width / SIZE); ++sx) {
						const auto p = static_cast<std::uint8_t*>(mapped.pData) + sy * mapped.RowPitch + sx * 4;
						for (int c = 0; c < 4; ++c) {
							sums[c] += p[c];
						}
						++samples;
					}
				}
				for (int c = 0; c < 4; ++c) {
					pixels[(y * SIZE + x) * 4 + c] = static_cast<std::uint8_t>(sums[c] / samples);
				}
			}
		}
		context->Unmap(staging.Get(), 0);
		return cache::Write(a_path, thumbnail::Encode(pixels, device.Get()));
	}
}
