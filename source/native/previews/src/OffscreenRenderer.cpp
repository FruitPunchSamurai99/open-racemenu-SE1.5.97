#include "OffscreenRenderer.h"
#include "FrameCapture.h"

#include <d3dcompiler.h>
#include <format>
#include <stdexcept>
#include <string>

namespace openrm
{
	namespace
	{
		// a d3d11.dll proxy in the game folder (ENB, ReShade) must not wrap the private device
		PFN_D3D11_CREATE_DEVICE system_create_device()
		{
			static const auto create = []() -> PFN_D3D11_CREATE_DEVICE {
				wchar_t    system[MAX_PATH]{};
				const auto length = ::GetSystemDirectoryW(system, MAX_PATH);
				if (length == 0 || length >= MAX_PATH) {
					return nullptr;
				}
				const auto module = ::LoadLibraryW((std::wstring(system, length) + L"\\d3d11.dll").c_str());
				return module ? reinterpret_cast<PFN_D3D11_CREATE_DEVICE>(::GetProcAddress(module, "D3D11CreateDevice")) : nullptr;
			}();
			return create ? create : &D3D11CreateDevice;
		}
	}

	namespace detail
	{
		void check(HRESULT a_result)
		{
			if (FAILED(a_result)) {
				throw std::runtime_error(std::format("Offscreen Direct3D operation failed: {}", a_result));
			}
		}
	}

	OffscreenRenderer::OffscreenRenderer(unsigned a_size, bool a_software)
	{
		const auto createDevice = system_create_device();
		const auto create = [&](D3D_DRIVER_TYPE a_type) {
			return createDevice(nullptr, a_type, nullptr, D3D11_CREATE_DEVICE_SINGLETHREADED, nullptr, 0, D3D11_SDK_VERSION, &device, nullptr, &context);
		};
		auto result = create(a_software ? D3D_DRIVER_TYPE_WARP : D3D_DRIVER_TYPE_HARDWARE);
		if (FAILED(result) && !a_software) {
			result = create(D3D_DRIVER_TYPE_WARP);
		}
		detail::check(result);

		D3D11_TEXTURE2D_DESC td{};
		td.Width = td.Height = a_size;
		td.MipLevels = td.ArraySize = 1;
		td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
		td.SampleDesc.Count = 1;
		td.BindFlags = D3D11_BIND_RENDER_TARGET;
		detail::check(device->CreateTexture2D(&td, nullptr, &target));
		detail::check(device->CreateRenderTargetView(target.Get(), nullptr, &rtv));
		td.Format = DXGI_FORMAT_D24_UNORM_S8_UINT;
		td.BindFlags = D3D11_BIND_DEPTH_STENCIL;
		detail::check(device->CreateTexture2D(&td, nullptr, &depth));
		detail::check(device->CreateDepthStencilView(depth.Get(), nullptr, &dsv));

		D3D11_RASTERIZER_DESC rd{};
		rd.FillMode = D3D11_FILL_SOLID;
		rd.CullMode = D3D11_CULL_NONE;
		rd.DepthClipEnable = true;
		detail::check(device->CreateRasterizerState(&rd, &raster));
		D3D11_SAMPLER_DESC sd{};
		sd.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
		sd.AddressU = sd.AddressV = sd.AddressW = D3D11_TEXTURE_ADDRESS_WRAP;
		sd.MaxLOD = D3D11_FLOAT32_MAX;
		detail::check(device->CreateSamplerState(&sd, &sampler));
	}

	void OffscreenRenderer::CompileShaders(std::string_view a_source, std::span<const D3D11_INPUT_ELEMENT_DESC> a_layout)
	{
		Microsoft::WRL::ComPtr<ID3DBlob> vertex;
		Microsoft::WRL::ComPtr<ID3DBlob> pixel;
		Microsoft::WRL::ComPtr<ID3DBlob> error;
		detail::check(D3DCompile(a_source.data(), a_source.size(), nullptr, nullptr, nullptr, "VS", "vs_5_0", 0, 0, &vertex, &error));
		detail::check(D3DCompile(a_source.data(), a_source.size(), nullptr, nullptr, nullptr, "PS", "ps_5_0", 0, 0, &pixel, &error));
		detail::check(device->CreateVertexShader(vertex->GetBufferPointer(), vertex->GetBufferSize(), nullptr, &vs));
		detail::check(device->CreatePixelShader(pixel->GetBufferPointer(), pixel->GetBufferSize(), nullptr, &ps));
		detail::check(device->CreateInputLayout(a_layout.data(), static_cast<UINT>(a_layout.size()), vertex->GetBufferPointer(), vertex->GetBufferSize(), &layout));
	}

	void OffscreenRenderer::CreateConstantBuffer(std::size_t a_bytes)
	{
		D3D11_BUFFER_DESC bd{};
		bd.ByteWidth = static_cast<UINT>(a_bytes);
		bd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		detail::check(device->CreateBuffer(&bd, nullptr, &constants));
	}

	Microsoft::WRL::ComPtr<ID3D11Buffer> OffscreenRenderer::CreateBuffer(const void* a_data, std::size_t a_bytes, UINT a_bind)
	{
		D3D11_BUFFER_DESC bd{};
		bd.ByteWidth = static_cast<UINT>(a_bytes);
		bd.BindFlags = a_bind;
		const D3D11_SUBRESOURCE_DATA         data{ a_data, 0, 0 };
		Microsoft::WRL::ComPtr<ID3D11Buffer> buffer;
		detail::check(device->CreateBuffer(&bd, &data, &buffer));
		return buffer;
	}

	void OffscreenRenderer::Begin(const float (&a_clear)[4])
	{
		context->ClearRenderTargetView(rtv.Get(), a_clear);
		context->ClearDepthStencilView(dsv.Get(), D3D11_CLEAR_DEPTH, 1, 0);
		context->OMSetRenderTargets(1, rtv.GetAddressOf(), dsv.Get());
		context->RSSetState(raster.Get());
		context->IASetInputLayout(layout.Get());
		context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
		context->VSSetShader(vs.Get(), nullptr, 0);
		context->PSSetShader(ps.Get(), nullptr, 0);
		context->VSSetConstantBuffers(0, 1, constants.GetAddressOf());
		context->PSSetConstantBuffers(0, 1, constants.GetAddressOf());
		context->PSSetSamplers(0, 1, sampler.GetAddressOf());
	}

	bool OffscreenRenderer::Save(const std::filesystem::path& a_path) { return capture::Save(target.Get(), a_path); }
}
