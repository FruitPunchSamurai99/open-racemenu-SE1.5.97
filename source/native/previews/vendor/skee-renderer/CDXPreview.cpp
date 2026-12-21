// Solid CDXScene/CDXMesh/CDXShader/CDXMaterial path adapted from SKEE.
// SPDX-License-Identifier: GPL-3.0-only -- see README.md and LICENSE.
#include "CDXPreview.h"
#include "CDXShaders.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <d3dcompiler.h>
#include <format>
#include <stdexcept>
#include <string>

namespace openrm::cdx
{
	using namespace DirectX;
	void Checked(HRESULT a_result, std::string_view a_operation)
	{
		if (FAILED(a_result)) {
			throw std::runtime_error(std::format("{}: 0x{:08X}", a_operation, static_cast<std::uint32_t>(a_result)));
		}
	}
	namespace
	{
		ComPtr<ID3DBlob> Compile(const char* a_source, const char* a_entry, const char* a_profile)
		{
			ComPtr<ID3DBlob> code, errors;
			const auto       hr = D3DCompile(a_source, std::strlen(a_source), "SKEE/CDX", nullptr, nullptr, a_entry, a_profile,
			                                 D3DCOMPILE_ENABLE_STRICTNESS | D3DCOMPILE_OPTIMIZATION_LEVEL3, 0, &code, &errors);
			if (FAILED(hr) && errors) {
				throw std::runtime_error(std::string(static_cast<const char*>(errors->GetBufferPointer()), errors->GetBufferSize()));
			}
			Checked(hr, "Compile Sculpt shader");
			return code;
		}
		ComPtr<ID3D11Buffer> ConstantBuffer(ID3D11Device* a_device, UINT a_size)
		{
			D3D11_BUFFER_DESC desc{};
			desc.ByteWidth = a_size;
			desc.Usage = D3D11_USAGE_DYNAMIC;
			desc.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
			desc.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
			ComPtr<ID3D11Buffer> buffer;
			Checked(a_device->CreateBuffer(&desc, nullptr, &buffer), "Create Sculpt constants");
			return buffer;
		}
		template <class T>
		void Write(ID3D11DeviceContext* a_context, ID3D11Buffer* a_buffer, const T& a_value)
		{
			D3D11_MAPPED_SUBRESOURCE mapped{};
			Checked(a_context->Map(a_buffer, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped), "Map Sculpt constants");
			std::memcpy(mapped.pData, &a_value, sizeof(a_value));
			a_context->Unmap(a_buffer, 0);
		}
		D3D11_BLEND Blend(unsigned a_mode)
		{
			static constexpr D3D11_BLEND VALUES[]{ D3D11_BLEND_ONE, D3D11_BLEND_ZERO, D3D11_BLEND_SRC_COLOR,
			                                       D3D11_BLEND_INV_SRC_COLOR, D3D11_BLEND_DEST_COLOR, D3D11_BLEND_INV_DEST_COLOR, D3D11_BLEND_SRC_ALPHA,
			                                       D3D11_BLEND_INV_SRC_ALPHA, D3D11_BLEND_DEST_ALPHA, D3D11_BLEND_INV_DEST_ALPHA, D3D11_BLEND_SRC_ALPHA_SAT };
			return a_mode < std::size(VALUES) ? VALUES[a_mode] : D3D11_BLEND_ZERO;
		}
	}
	CDXShader::CDXShader(ID3D11Device* a_device) : device(a_device)
	{
		// Bytecode is immutable and device independent. Per-scene constant
		// buffers remain private; never compile again for another hovered preset.
		static const auto vs = Compile(vertexSource, "LightVertexShader", "vs_5_0");
		static const auto ps = Compile(pixelSource, "LightPixelShader", "ps_5_0");
		Checked(a_device->CreateVertexShader(vs->GetBufferPointer(), vs->GetBufferSize(), nullptr, &vertexShader), "Create Sculpt VS");
		Checked(a_device->CreatePixelShader(ps->GetBufferPointer(), ps->GetBufferSize(), nullptr, &pixelShader), "Create Sculpt PS");
		const D3D11_INPUT_ELEMENT_DESC elements[]{
			{ "POSITION", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 12, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "NORMAL", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 20, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "COLOR", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 32, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "TANGENT", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 48, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "BINORMAL", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 60, D3D11_INPUT_PER_VERTEX_DATA, 0 }
		};
		Checked(a_device->CreateInputLayout(elements, 6, vs->GetBufferPointer(), vs->GetBufferSize(), &layout), "Create Sculpt layout");
		D3D11_SAMPLER_DESC samplerDesc{};
		samplerDesc.Filter = D3D11_FILTER_ANISOTROPIC;
		samplerDesc.MaxAnisotropy = 16;
		samplerDesc.AddressU = samplerDesc.AddressV = samplerDesc.AddressW = D3D11_TEXTURE_ADDRESS_WRAP;
		samplerDesc.ComparisonFunc = D3D11_COMPARISON_ALWAYS;
		samplerDesc.MaxLOD = D3D11_FLOAT32_MAX;
		Checked(a_device->CreateSamplerState(&samplerDesc, &sampler), "Create Sculpt sampler");
		matrices = ConstantBuffer(a_device, sizeof(VertexBuffer));
		transform = ConstantBuffer(a_device, sizeof(TransformBuffer));
		material = ConstantBuffer(a_device, sizeof(MaterialBuffer));
		for (unsigned i = 0; i < 4; ++i) {
			D3D11_RASTERIZER_DESC rasterDesc{};
			rasterDesc.FillMode = D3D11_FILL_SOLID;
			rasterDesc.CullMode = (i & 1) ? D3D11_CULL_NONE : D3D11_CULL_BACK;
			rasterDesc.DepthClipEnable = TRUE;
			// Overlay copies share the skin surface; offset only explicit decals.
			if (i & 2) {
				rasterDesc.DepthBias = -2;
				rasterDesc.SlopeScaledDepthBias = -1;
			}
			// Our camera preserves Skyrim world coordinates with a RH projection.
			// Upstream's editor camera uses the opposite winding convention.
			rasterDesc.FrontCounterClockwise = TRUE;
			Checked(a_device->CreateRasterizerState(&rasterDesc, &raster[i]), "Create Sculpt rasterizer");
			if (i >= 2) {
				continue;
			}
			D3D11_DEPTH_STENCIL_DESC depthDesc{};
			depthDesc.DepthEnable = TRUE;
			depthDesc.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
			depthDesc.DepthWriteMask = i ? D3D11_DEPTH_WRITE_MASK_ZERO : D3D11_DEPTH_WRITE_MASK_ALL;
			Checked(a_device->CreateDepthStencilState(&depthDesc, &depth[i]), "Create Sculpt depth state");
		}
	}
	void CDXShader::VSSetShaderBuffer(ID3D11DeviceContext* a_context, VertexBuffer a_params)
	{
		a_params.world = XMMatrixTranspose(a_params.world);
		a_params.view = XMMatrixTranspose(a_params.view);
		a_params.projection = XMMatrixTranspose(a_params.projection);
		Write(a_context, matrices.Get(), a_params);
		TransformBuffer identity{ XMMatrixIdentity() };
		Write(a_context, transform.Get(), identity);
		ID3D11Buffer* buffers[]{ matrices.Get(), transform.Get() };
		a_context->VSSetConstantBuffers(0, 2, buffers);
	}
	void CDXShader::RenderShader(ID3D11DeviceContext* a_context, const CDXMaterial& a_material)
	{
		MaterialBuffer params{};
		params.tintColor = a_material.tintColor;
		params.hasNormal = a_material.textures[1] != nullptr;
		params.hasSpecular = a_material.textures[2] != nullptr;
		params.hasDetailMap = a_material.textures[3] != nullptr;
		params.hasTintMask = a_material.textures[4] != nullptr;
		params.alphaThreshold = (a_material.alphaFlags & 0x200) ? a_material.alphaThreshold / 255.f : 0.f;
		params.alphaBlended = a_material.Blended();
		params.opacity = a_material.opacity;
		params.feature = a_material.feature;
		params.modelSpaceNormals = a_material.modelSpaceNormals;
		Write(a_context, material.Get(), params);
		auto* buffer = material.Get();
		a_context->PSSetConstantBuffers(0, 1, &buffer);
		D3D11_BLEND_DESC desc{};
		auto&            target = desc.RenderTarget[0];
		target.BlendEnable = a_material.Blended();
		target.SrcBlend = Blend((a_material.alphaFlags >> 1) & 15);
		target.DestBlend = Blend((a_material.alphaFlags >> 5) & 15);
		if (!(a_material.alphaFlags & 1) && a_material.opacity < 1) {
			target.SrcBlend = D3D11_BLEND_SRC_ALPHA;
			target.DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
		}
		target.BlendOp = target.BlendOpAlpha = D3D11_BLEND_OP_ADD;
		target.SrcBlendAlpha = D3D11_BLEND_ONE;
		target.DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
		target.RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
		const unsigned key = unsigned(a_material.alphaFlags) | (unsigned(a_material.opacity < 1) << 16);
		auto&          blending = blends[key];
		if (!blending) {
			Checked(device->CreateBlendState(&desc, &blending), "Create Sculpt blend state");
		}
		a_context->OMSetBlendState(blending.Get(), nullptr, 0xffffffff);
		a_context->OMSetDepthStencilState(depth[a_material.Blended()].Get(), 0);
		a_context->RSSetState(raster[unsigned(a_material.doubleSided) | (a_material.decal ? 2 : 0)].Get());
		a_context->IASetInputLayout(layout.Get());
		a_context->VSSetShader(vertexShader.Get(), nullptr, 0);
		a_context->PSSetShader(pixelShader.Get(), nullptr, 0);
		a_context->GSSetShader(nullptr, nullptr, 0);
		a_context->HSSetShader(nullptr, nullptr, 0);
		a_context->DSSetShader(nullptr, nullptr, 0);
		ID3D11ShaderResourceView* textures[5]{};
		for (unsigned i = 0; i < 5; ++i) {
			textures[i] = a_material.textures[i].Get();
		}
		a_context->PSSetShaderResources(0, 5, textures);
		auto* state = sampler.Get();
		a_context->PSSetSamplers(0, 1, &state);
	}
	CDXMesh::CDXMesh(ID3D11Device* a_device, const CDXMeshData& a_source) : material(a_source.material)
	{
		if (a_source.vertices.empty() || a_source.vertices.size() > 65536 || a_source.indices.empty() || a_source.indices.size() > 6000000 || a_source.indices.size() % 3) {
			throw std::runtime_error("Invalid Sculpt mesh size");
		}
		for (const auto index : a_source.indices) {
			if (index >= a_source.vertices.size()) {
				throw std::runtime_error("Invalid Sculpt triangle index");
			}
		}
		for (const auto& vertex : a_source.vertices) {
			for (const auto value : { vertex.position.x, vertex.position.y, vertex.position.z, vertex.tex.x, vertex.tex.y }) {
				if (!std::isfinite(value) || std::abs(value) > 1000000) {
					throw std::runtime_error("Invalid Sculpt vertex");
				}
			}
		}
		for (const auto& vertex : a_source.vertices) {
			center.x += vertex.position.x;
			center.y += vertex.position.y;
			center.z += vertex.position.z;
		}
		const float count = static_cast<float>(a_source.vertices.size());
		center.x /= count;
		center.y /= count;
		center.z /= count;
		D3D11_BUFFER_DESC desc{};
		desc.Usage = D3D11_USAGE_IMMUTABLE;
		desc.BindFlags = D3D11_BIND_VERTEX_BUFFER;
		desc.ByteWidth = static_cast<UINT>(a_source.vertices.size() * sizeof(CDXMeshVert));
		D3D11_SUBRESOURCE_DATA data{ a_source.vertices.data(), 0, 0 };
		Checked(a_device->CreateBuffer(&desc, &data, &vertices), "Create Sculpt vertices");
		indexCount = static_cast<UINT>(a_source.indices.size());
		desc.ByteWidth = indexCount * sizeof(std::uint16_t);
		desc.BindFlags = D3D11_BIND_INDEX_BUFFER;
		data.pSysMem = a_source.indices.data();
		Checked(a_device->CreateBuffer(&desc, &data, &indices), "Create Sculpt indices");
	}
	void CDXMesh::Render(ID3D11DeviceContext* a_context, CDXShader& a_shader) const
	{
		UINT  stride = sizeof(CDXMeshVert), offset = 0;
		auto* buffer = vertices.Get();
		a_context->IASetVertexBuffers(0, 1, &buffer, &stride, &offset);
		a_context->IASetIndexBuffer(indices.Get(), DXGI_FORMAT_R16_UINT, 0);
		a_context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
		a_shader.RenderShader(a_context, material);
		a_context->DrawIndexed(indexCount, 0, 0);
	}
	void CDXScene::AddMesh(ID3D11Device* a_device, const CDXMeshData& a_mesh) { meshes.emplace_back(a_device, a_mesh); }
	void CDXScene::Render(ID3D11DeviceContext* a_context, const XMMATRIX& a_view, const XMMATRIX& a_projection)
	{
		CDXShader::VertexBuffer params{ XMMatrixIdentity(), a_view, a_projection, XMVectorSet(1024, 576, 0, 0) };
		shader.VSSetShaderBuffer(a_context, params);
		std::vector<const CDXMesh*> ordered;
		for (const auto& mesh : meshes) {
			ordered.push_back(&mesh);
		}
		std::stable_sort(ordered.begin(), ordered.end(), [&](const auto* a_a, const auto* a_b) {
			if (a_a->Blended() != a_b->Blended()) {
				return !a_a->Blended();
			}
			return a_a->Blended() && XMVectorGetZ(XMVector3TransformCoord(XMLoadFloat3(&a_a->center), a_view)) < XMVectorGetZ(XMVector3TransformCoord(XMLoadFloat3(&a_b->center), a_view));
		});
		for (const auto* mesh : ordered) {
			mesh->Render(a_context, shader);
		}
	}
}
