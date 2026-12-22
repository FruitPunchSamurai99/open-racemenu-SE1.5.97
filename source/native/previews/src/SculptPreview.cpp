#include "SculptPreview.h"
#include "PresetSize.h"

#include <DirectXTex.h>
#include <algorithm>
#include <cfloat>
#include <cmath>
#include <d3dcompiler.h>
#include <stdexcept>
#include <string_view>
#include <unordered_set>

namespace openrm::presets
{
	using namespace DirectX;
	using namespace openrm::cdx;

	namespace
	{
		constexpr std::size_t      MAX_MESHES = 512;
		constexpr std::size_t      MAX_VERTICES = 4000000;
		constexpr float            MAX_COORDINATE = 1000000;
		constexpr std::string_view RESOLVE_SHADER = R"(
Texture2D source : register(t0);
float4 VS(uint id:SV_VertexID):SV_POSITION {return float4(id==2?3:-1,id==1?3:-1,0,1);}
float4 PS(float4 p:SV_POSITION):SV_TARGET {float4 c=source.Load(int3(p.xy,0));return c.a>0?float4(saturate(c.rgb/c.a),c.a):0;}
)";

		// one device can hand out different interface pointers
		bool same_device(ID3D11Device* a_left, ID3D11Device* a_right)
		{
			if (!a_left || !a_right) {
				return false;
			}
			ComPtr<IUnknown> left;
			ComPtr<IUnknown> right;
			return SUCCEEDED(a_left->QueryInterface(IID_PPV_ARGS(&left))) && SUCCEEDED(a_right->QueryInterface(IID_PPV_ARGS(&right))) && left == right;
		}

		ComPtr<ID3D11DeviceContext> create_deferred(ID3D11Device* a_device)
		{
			ComPtr<ID3D11DeviceContext> context;
			Checked(a_device->CreateDeferredContext(0, &context), "Create private Sculpt context");
			return context;
		}

		ComPtr<ID3D11Device> owner_of(ID3D11DeviceContext* a_context)
		{
			ComPtr<ID3D11Device> device;
			a_context->GetDevice(&device);
			return device;
		}
	}

	bool SculptView::Valid() const
	{
		return std::isfinite(yaw) && std::isfinite(pitch) && std::isfinite(panX) && std::isfinite(panY) && std::isfinite(zoom) &&
		       std::abs(yaw) <= MAXIMUM_ANGLE && std::abs(pitch) <= MAXIMUM_ANGLE && std::abs(panX) <= MAXIMUM_PAN && std::abs(panY) <= MAXIMUM_PAN &&
		       zoom >= MINIMUM_ZOOM && zoom <= MAXIMUM_ZOOM;
	}

	struct SculptPreview::State
	{
		// ENB wraps the shaders of the game's device but not deferred contexts, which crash on them
		explicit State(ID3D11Device* a_device) : deferred(create_deferred(a_device)), device(owner_of(deferred.Get())), scene(device.Get()) {}

		// members
		ComPtr<ID3D11DeviceContext>      deferred;
		ComPtr<ID3D11Device>             device;
		ComPtr<ID3D11Texture2D>          target;
		ComPtr<ID3D11Texture2D>          depth;
		ComPtr<ID3D11Texture2D>          resolved;
		ComPtr<ID3D11RenderTargetView>   rtv;
		ComPtr<ID3D11RenderTargetView>   resolvedRTV;
		ComPtr<ID3D11DepthStencilView>   dsv;
		ComPtr<ID3D11ShaderResourceView> srv;
		ComPtr<ID3D11VertexShader>       resolveVS;
		ComPtr<ID3D11PixelShader>        resolvePS;
		CDXScene                         scene;
		XMFLOAT3                         low{ FLT_MAX, FLT_MAX, FLT_MAX };
		XMFLOAT3                         high{ -FLT_MAX, -FLT_MAX, -FLT_MAX };
		XMFLOAT3                         headLow{ FLT_MAX, FLT_MAX, FLT_MAX };
		XMFLOAT3                         headHigh{ -FLT_MAX, -FLT_MAX, -FLT_MAX };
		bool                             hasHead{ false };
		float                            radius{ 0 };
		SceneMemory                      memory{ PREVIEW_WIDTH * PREVIEW_HEIGHT * 4 * 4, {} };
	};

	SculptPreview::SculptPreview(ID3D11Device* a_device, const std::vector<CDXMeshData>& a_meshes)
	{
		if (!a_device || a_meshes.empty() || a_meshes.size() > MAX_MESHES) {
			throw std::runtime_error("Independent Sculpt scene is not ready");
		}
		state = std::make_unique<State>(a_device);
		auto&       s = *state;
		std::size_t total = 0;
		auto        extend = [](XMFLOAT3& a_low, XMFLOAT3& a_high, const XMFLOAT3& a_p) {
			a_low = { std::min(a_low.x, a_p.x), std::min(a_low.y, a_p.y), std::min(a_low.z, a_p.z) };
			a_high = { std::max(a_high.x, a_p.x), std::max(a_high.y, a_p.y), std::max(a_high.z, a_p.z) };
		};
		std::unordered_set<ID3D11Resource*> textures;
		for (const auto& mesh : a_meshes) {
			s.memory.exclusive += mesh.vertices.size() * sizeof(CDXMeshVert) + mesh.indices.size() * sizeof(std::uint16_t);
			for (const auto& srv : mesh.material.textures) {
				if (srv) {
					ComPtr<ID3D11Resource> resource;
					srv->GetResource(&resource);
					if (textures.insert(resource.Get()).second) {
						ComPtr<ID3D11Texture2D> texture;
						if (SUCCEEDED(resource.As(&texture))) {
							D3D11_TEXTURE2D_DESC d{};
							texture->GetDesc(&d);
							std::size_t bytes = 0;
							for (UINT mip = 0; mip < d.MipLevels; ++mip) {
								std::size_t row = 0;
								std::size_t slice = 0;
								Checked(ComputePitch(d.Format, std::max(1u, d.Width >> mip), std::max(1u, d.Height >> mip), row, slice), "Measure cached texture");
								bytes += slice * d.ArraySize;
							}
							s.memory.shared.push_back({ resource.Get(), bytes });
						}
					}
				}
			}
			total += mesh.vertices.size();
			if (total > MAX_VERTICES) {
				throw std::runtime_error("Preset mesh budget exceeded");
			}
			for (const auto& vertex : mesh.vertices) {
				const auto p = vertex.position;
				if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z) || std::max({ std::abs(p.x), std::abs(p.y), std::abs(p.z) }) > MAX_COORDINATE) {
					throw std::runtime_error("Invalid preset bounds");
				}
				extend(s.low, s.high, p);
				if (mesh.portrait) {
					extend(s.headLow, s.headHigh, p);
					s.hasHead = true;
				}
			}
			s.scene.AddMesh(s.device.Get(), mesh);
		}
		s.radius = std::max({ s.high.x - s.low.x, s.high.y - s.low.y, s.high.z - s.low.z }) * 0.5f;
		if (!std::isfinite(s.radius) || s.radius < 0.0001f || s.radius > 10000) {
			throw std::runtime_error("Invalid preset extent");
		}
		if (!s.hasHead) {
			s.headLow = s.low;
			s.headHigh = s.high;
			s.headLow.z = s.high.z - (s.high.z - s.low.z) * 0.22f;
		}
		D3D11_TEXTURE2D_DESC td{};
		td.Width = PREVIEW_WIDTH;
		td.Height = PREVIEW_HEIGHT;
		td.MipLevels = td.ArraySize = td.SampleDesc.Count = 1;
		td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
		td.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
		Checked(s.device->CreateTexture2D(&td, nullptr, &s.target), "Create private Sculpt target");
		Checked(s.device->CreateRenderTargetView(s.target.Get(), nullptr, &s.rtv), "Create Sculpt target view");
		Checked(s.device->CreateShaderResourceView(s.target.Get(), nullptr, &s.srv), "Create Sculpt source view");
		td.Format = DXGI_FORMAT_D24_UNORM_S8_UINT;
		td.BindFlags = D3D11_BIND_DEPTH_STENCIL;
		Checked(s.device->CreateTexture2D(&td, nullptr, &s.depth), "Create Sculpt depth");
		Checked(s.device->CreateDepthStencilView(s.depth.Get(), nullptr, &s.dsv), "Create Sculpt depth view");
		static const auto code = [](std::string_view a_source) {
			std::array<ComPtr<ID3DBlob>, 2> compiled;
			Checked(D3DCompile(a_source.data(), a_source.size(), "OpenRM/resolve", nullptr, nullptr, "VS", "vs_5_0", D3DCOMPILE_ENABLE_STRICTNESS, 0, &compiled[0], nullptr), "Compile preview resolve VS");
			Checked(D3DCompile(a_source.data(), a_source.size(), "OpenRM/resolve", nullptr, nullptr, "PS", "ps_5_0", D3DCOMPILE_ENABLE_STRICTNESS, 0, &compiled[1], nullptr), "Compile preview resolve PS");
			return compiled;
		}(RESOLVE_SHADER);
		Checked(s.device->CreateVertexShader(code[0]->GetBufferPointer(), code[0]->GetBufferSize(), nullptr, &s.resolveVS), "Create preview resolve VS");
		Checked(s.device->CreatePixelShader(code[1]->GetBufferPointer(), code[1]->GetBufferSize(), nullptr, &s.resolvePS), "Create preview resolve PS");
	}

	SculptPreview::~SculptPreview() = default;
	const SceneMemory& SculptPreview::RetainedMemory() const { return state->memory; }

	void SculptPreview::RecordScene(const SculptView& a_camera)
	{
		if (!a_camera.Valid()) {
			throw std::runtime_error("Invalid preview camera");
		}
		auto& s = *state;
		s.deferred->ClearState();
		const auto halfExtent = [&](const XMFLOAT3& a_low, const XMFLOAT3& a_high, float a_margin) {
			return std::max({ (a_high.z - a_low.z) * 0.5f, (a_high.x - a_low.x) * 0.5f / (static_cast<float>(PREVIEW_WIDTH) / PREVIEW_HEIGHT), s.radius * 0.005f }) * a_margin;
		};
		const auto midpoint = [](const XMFLOAT3& a_low, const XMFLOAT3& a_high) {
			return XMVectorSet((a_low.x + a_high.x) * 0.5f, (a_low.y + a_high.y) * 0.5f, (a_low.z + a_high.z) * 0.5f, 1);
		};
		const float bodyHalf = halfExtent(s.low, s.high, 1.08f);
		const float headHalf = halfExtent(s.headLow, s.headHigh, 1.3f);
		float       halfHeight = (a_camera.head ? headHalf : bodyHalf) / a_camera.zoom;
		auto        center = a_camera.head ? midpoint(s.headLow, s.headHigh) : midpoint(s.low, s.high);
		if (a_camera.head && a_camera.zoom < 1) {
			const float farHalf = std::max(bodyHalf, headHalf);
			const float progress = std::clamp(std::log(a_camera.zoom) / std::log(SculptView::MINIMUM_ZOOM), 0.0f, 1.0f);
			halfHeight = headHalf * std::pow(farHalf / headHalf, progress);
			const float blend = farHalf > headHalf ? (halfHeight - headHalf) / (farHalf - headHalf) : progress;
			center = XMVectorLerp(center, midpoint(s.low, s.high), std::clamp(blend, 0.0f, 1.0f));
		}
		auto direction = XMVectorSet(std::sin(a_camera.yaw) * std::cos(a_camera.pitch), std::cos(a_camera.yaw) * std::cos(a_camera.pitch), std::sin(a_camera.pitch), 0);
		auto right = XMVectorSet(-std::cos(a_camera.yaw), std::sin(a_camera.yaw), 0, 0);
		auto up = XMVector3Cross(direction, right);
		center -= right * (a_camera.panX * halfHeight * 2);
		center += up * (a_camera.panY * halfHeight * 2);
		const auto view = XMMatrixLookAtRH(center + direction * (s.radius * 4), center, up);
		const auto projection = XMMatrixOrthographicRH(halfHeight * 2 * static_cast<float>(PREVIEW_WIDTH) / PREVIEW_HEIGHT, halfHeight * 2, 0.001f, s.radius * 10);
		const auto rtv = s.rtv.Get();
		s.deferred->OMSetRenderTargets(1, &rtv, s.dsv.Get());
		D3D11_VIEWPORT viewport{ 0, 0, static_cast<float>(PREVIEW_WIDTH), static_cast<float>(PREVIEW_HEIGHT), 0, 1 };
		s.deferred->RSSetViewports(1, &viewport);
		constexpr float CLEAR[]{ 0, 0, 0, 0 };
		s.deferred->ClearRenderTargetView(rtv, CLEAR);
		s.deferred->ClearDepthStencilView(s.dsv.Get(), D3D11_CLEAR_DEPTH | D3D11_CLEAR_STENCIL, 1, 0);
		s.scene.Render(s.deferred.Get(), view, projection);
	}

	void SculptPreview::RecordPresent(ID3D11Texture2D* a_destination)
	{
		if (!a_destination) {
			throw std::runtime_error("Preview display unavailable");
		}
		auto&                s = *state;
		D3D11_TEXTURE2D_DESC desc{};
		a_destination->GetDesc(&desc);
		ComPtr<ID3D11Device> owner;
		a_destination->GetDevice(&owner);
		if (!same_device(owner.Get(), s.device.Get()) || desc.Width != PREVIEW_WIDTH || desc.Height != PREVIEW_HEIGHT || desc.SampleDesc.Count != 1 || desc.ArraySize != 1 || desc.Usage != D3D11_USAGE_DEFAULT) {
			throw std::runtime_error("Preview display texture is not writable");
		}
		DXGI_FORMAT format;
		switch (desc.Format) {
		case DXGI_FORMAT_R8G8B8A8_TYPELESS:
		case DXGI_FORMAT_R8G8B8A8_UNORM:
		case DXGI_FORMAT_R8G8B8A8_UNORM_SRGB:
			format = DXGI_FORMAT_R8G8B8A8_UNORM;
			break;
		case DXGI_FORMAT_B8G8R8A8_TYPELESS:
		case DXGI_FORMAT_B8G8R8A8_UNORM:
		case DXGI_FORMAT_B8G8R8A8_UNORM_SRGB:
			format = DXGI_FORMAT_B8G8R8A8_UNORM;
			break;
		default:
			throw std::runtime_error("Unsupported live preview texture format");
		}
		D3D11_TEXTURE2D_DESC previous{};
		if (s.resolved) {
			s.resolved->GetDesc(&previous);
		}
		if (previous.Format != format) {
			s.resolvedRTV.Reset();
			s.resolved.Reset();
			auto td = desc;
			td.Format = format;
			td.MipLevels = 1;
			td.BindFlags = D3D11_BIND_RENDER_TARGET;
			td.CPUAccessFlags = td.MiscFlags = 0;
			Checked(s.device->CreateTexture2D(&td, nullptr, &s.resolved), "Create preview display target");
			Checked(s.device->CreateRenderTargetView(s.resolved.Get(), nullptr, &s.resolvedRTV), "Create preview display view");
		}
		s.deferred->ClearState();
		const auto rtv = s.resolvedRTV.Get();
		s.deferred->OMSetRenderTargets(1, &rtv, nullptr);
		D3D11_VIEWPORT viewport{ 0, 0, static_cast<float>(PREVIEW_WIDTH), static_cast<float>(PREVIEW_HEIGHT), 0, 1 };
		s.deferred->RSSetViewports(1, &viewport);
		s.deferred->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
		s.deferred->VSSetShader(s.resolveVS.Get(), nullptr, 0);
		s.deferred->PSSetShader(s.resolvePS.Get(), nullptr, 0);
		const auto srv = s.srv.Get();
		s.deferred->PSSetShaderResources(0, 1, &srv);
		s.deferred->Draw(3, 0);
		s.deferred->OMSetRenderTargets(0, nullptr, nullptr);
		s.deferred->CopySubresourceRegion(a_destination, 0, 0, 0, 0, s.resolved.Get(), 0, nullptr);
	}

	ComPtr<ID3D11CommandList> SculptPreview::Record(const SculptView& a_camera, ID3D11Texture2D* a_destination, ID3D11Query* a_finished)
	{
		try {
			RecordScene(a_camera);
			RecordPresent(a_destination);
		} catch (...) {
			// the next frame must not inherit half a command list
			ComPtr<ID3D11CommandList> discarded;
			state->deferred->FinishCommandList(FALSE, &discarded);
			throw;
		}
		if (a_finished) {
			state->deferred->End(a_finished);
		}
		ComPtr<ID3D11CommandList> commands;
		Checked(state->deferred->FinishCommandList(FALSE, &commands), "Record Sculpt frame");
		return commands;
	}
}
