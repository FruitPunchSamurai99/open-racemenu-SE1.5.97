#pragma once

#include <d3d11.h>
#include <filesystem>
#include <span>
#include <string_view>
#include <vector>
#include <wrl/client.h>

namespace openrm
{
	namespace detail
	{
		void check(HRESULT a_result);
	}

	class OffscreenRenderer
	{
	public:
		OffscreenRenderer(unsigned a_size, bool a_software);

		void CompileShaders(std::string_view a_source, std::span<const D3D11_INPUT_ELEMENT_DESC> a_layout);

		template <class T>
		void CreateConstants()
		{
			static_assert(sizeof(T) % 16 == 0, "constant buffers are sized in 16-byte registers");
			CreateConstantBuffer(sizeof(T));
		}

		void Begin(const float (&a_clear)[4]);

		template <class T>
		void SetConstants(const T& a_constants)
		{
			context->UpdateSubresource(constants.Get(), 0, nullptr, &a_constants, 0, 0);
		}

		template <class T>
		Microsoft::WRL::ComPtr<ID3D11Buffer> CreateBuffer(const std::vector<T>& a_data, UINT a_bind)
		{
			return CreateBuffer(a_data.data(), a_data.size() * sizeof(T), a_bind);
		}

		bool Save(const std::filesystem::path& a_path);

		[[nodiscard]] ID3D11Device*        Device() const { return device.Get(); }
		[[nodiscard]] ID3D11DeviceContext* Context() const { return context.Get(); }

	private:
		void                                 CreateConstantBuffer(std::size_t a_bytes);
		Microsoft::WRL::ComPtr<ID3D11Buffer> CreateBuffer(const void* a_data, std::size_t a_bytes, UINT a_bind);

		// members
		Microsoft::WRL::ComPtr<ID3D11Device>           device;
		Microsoft::WRL::ComPtr<ID3D11DeviceContext>    context;
		Microsoft::WRL::ComPtr<ID3D11Texture2D>        target;
		Microsoft::WRL::ComPtr<ID3D11Texture2D>        depth;
		Microsoft::WRL::ComPtr<ID3D11RenderTargetView> rtv;
		Microsoft::WRL::ComPtr<ID3D11DepthStencilView> dsv;
		Microsoft::WRL::ComPtr<ID3D11VertexShader>     vs;
		Microsoft::WRL::ComPtr<ID3D11PixelShader>      ps;
		Microsoft::WRL::ComPtr<ID3D11InputLayout>      layout;
		Microsoft::WRL::ComPtr<ID3D11Buffer>           constants;
		Microsoft::WRL::ComPtr<ID3D11RasterizerState>  raster;
		Microsoft::WRL::ComPtr<ID3D11SamplerState>     sampler;
	};
}
