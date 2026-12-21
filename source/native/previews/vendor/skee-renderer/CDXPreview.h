// Adapted from SKEE CDX native renderer, expired6978 and contributors.
// SPDX-License-Identifier: GPL-3.0-only -- see README.md and LICENSE.
#pragma once
#include <DirectXMath.h>
#include <array>
#include <cstdint>
#include <d3d11.h>
#include <span>
#include <string_view>
#include <unordered_map>
#include <vector>
#include <wrl/client.h>

namespace openrm::cdx
{
	using Microsoft::WRL::ComPtr;
	struct CDXMeshVert
	{
		DirectX::XMFLOAT3 position;
		DirectX::XMFLOAT2 tex;
		DirectX::XMFLOAT3 normal;
		DirectX::XMFLOAT4 color{ 1, 1, 1, 1 };
		// Normal-map frame in preview space (see PackedSculptMesh.h).
		DirectX::XMFLOAT3 tangent{ 0, 0, 0 };
		DirectX::XMFLOAT3 bitangent{ 0, 0, 0 };
	};
	static_assert(sizeof(CDXMeshVert) == 72);
	struct CDXMaterial
	{
		std::array<ComPtr<ID3D11ShaderResourceView>, 5> textures;
		DirectX::XMFLOAT4                               tintColor{};
		// Native BSLightingShader feature: FaceGen=4, RGB skin=5, hair=6.
		int           feature = 0;
		float         opacity = 1;
		std::uint16_t alphaFlags = 0;
		std::uint8_t  alphaThreshold = 0;
		bool          doubleSided = false;
		bool          decal = false;
		bool          modelSpaceNormals = false;
		bool          Blended() const { return (alphaFlags & 1) != 0 || opacity < 1; }
	};
	struct CDXMeshData
	{
		std::vector<CDXMeshVert>   vertices;
		std::vector<std::uint16_t> indices;
		CDXMaterial                material;
		bool                       portrait = false;
	};
	class CDXShader
	{
	public:
		struct VertexBuffer
		{
			DirectX::XMMATRIX world, view, projection;
			DirectX::XMVECTOR viewport;
		};
		struct TransformBuffer
		{
			DirectX::XMMATRIX transform;
		};
		struct MaterialBuffer
		{
			DirectX::XMFLOAT4 wireColor{}, tintColor{};
			int               hasNormal = 0, hasSpecular = 0, hasDetailMap = 0, hasTintMask = 0;
			float             alphaThreshold = 0;
			int               alphaBlended = 0;
			float             opacity = 1;
			int               feature = 0;
			int               modelSpaceNormals = 0, pad[3]{};
		};
		explicit CDXShader(ID3D11Device* a_device);
		void VSSetShaderBuffer(ID3D11DeviceContext* a_context, VertexBuffer a_params);
		void RenderShader(ID3D11DeviceContext* a_context, const CDXMaterial& a_material);

	private:
		// members
		ComPtr<ID3D11Device>                                   device;
		ComPtr<ID3D11VertexShader>                             vertexShader;
		ComPtr<ID3D11PixelShader>                              pixelShader;
		ComPtr<ID3D11InputLayout>                              layout;
		ComPtr<ID3D11SamplerState>                             sampler;
		ComPtr<ID3D11Buffer>                                   matrices, transform, material;
		std::array<ComPtr<ID3D11RasterizerState>, 4>           raster;
		std::array<ComPtr<ID3D11DepthStencilState>, 2>         depth;
		std::unordered_map<unsigned, ComPtr<ID3D11BlendState>> blends;
	};
	class CDXMesh
	{
	public:
		CDXMesh(ID3D11Device* a_device, const CDXMeshData& a_source);
		void              Render(ID3D11DeviceContext* a_context, CDXShader& a_shader) const;
		bool              Blended() const { return material.Blended(); }
		DirectX::XMFLOAT3 center{};

	private:
		// members
		ComPtr<ID3D11Buffer> vertices, indices;
		UINT                 indexCount = 0;
		CDXMaterial          material;
	};
	class CDXScene
	{
	public:
		explicit CDXScene(ID3D11Device* a_device) : shader(a_device) {}
		void AddMesh(ID3D11Device* a_device, const CDXMeshData& a_mesh);
		void Render(ID3D11DeviceContext* a_context, const DirectX::XMMATRIX& a_view, const DirectX::XMMATRIX& a_projection);

	private:
		// members
		CDXShader            shader;
		std::vector<CDXMesh> meshes;
	};
	// Throws std::runtime_error("<operation>: 0x<HRESULT>") for a failed call.
	void Checked(HRESULT a_result, std::string_view a_operation);
}
