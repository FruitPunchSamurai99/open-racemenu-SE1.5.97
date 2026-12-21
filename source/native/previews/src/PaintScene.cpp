#include "PaintScene.h"
#include "NifGeometry.h"
#include "OffscreenRenderer.h"
#include "Thumbnail.h"

#include <DirectXMath.h>
#include <algorithm>
#include <cmath>
#include <limits>
#include <string_view>

namespace openrm::paint
{
	using namespace DirectX;
	using Microsoft::WRL::ComPtr;

	namespace
	{
		constexpr auto FLOAT_MAX = std::numeric_limits<float>::max();
		constexpr auto FLOAT_LOWEST = std::numeric_limits<float>::lowest();

		constexpr std::string_view         SHADER = R"(
cbuffer Camera : register(b0) { row_major float4x4 camera; float4 skin; float4 light; float4 options; }
struct V { float3 p:POSITION; float3 n:NORMAL; float2 uv:TEXCOORD; };
struct P { float4 p:SV_POSITION; float3 n:NORMAL; float2 uv:TEXCOORD; };
P VS(V v) { P o;o.p=mul(float4(v.p,1),camera);o.n=v.n;o.uv=v.uv;return o; }
Texture2D paint:register(t0);SamplerState sampler0:register(s0);
float4 PS(P p):SV_TARGET {
 float4 c=options.x>0?paint.Sample(sampler0,p.uv):float4(0,0,0,0);
 float3 n=normalize(p.n);
 float shade=.45+.55*abs(dot(n,normalize(light.xyz)));
 return float4(lerp(skin.rgb,c.rgb,c.a)*shade,1);
}
)";
		constexpr D3D11_INPUT_ELEMENT_DESC LAYOUT[]{
			{ "POSITION", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "NORMAL", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 12, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 24, D3D11_INPUT_PER_VERTEX_DATA, 0 }
		};

		struct Constants
		{
			XMFLOAT4X4 camera;
			XMFLOAT4   skin;
			XMFLOAT4   light;
			XMFLOAT4   options;
		};

		constexpr float MIN_COVERAGE = 0.08f;

		float coverage(const Pixels& a_paint, float a_u, float a_v)
		{
			const auto wrap = [](float a_t) { return a_t - std::floor(a_t); };
			const auto x = std::min(a_paint.width - 1, static_cast<std::size_t>(wrap(a_u) * a_paint.width));
			const auto y = std::min(a_paint.height - 1, static_cast<std::size_t>(wrap(a_v) * a_paint.height));
			return a_paint.rgba[(y * a_paint.width + x) * 4 + 3] / 255.0f;
		}
	}

	bool LoadMesh(const Bytes& a_nif, Mesh& a_mesh)
	{
		a_mesh = {};
		if (a_nif.empty()) {
			return false;
		}
		a_mesh.digest = AssetDigest(a_nif);
		nifly::NifFile nif;
		if (!detail::load_nif(a_nif, nif)) {
			return false;
		}
		std::size_t largest = 0;
		for (const auto shape : nif.GetShapes()) {
			if (!nif.GetShader(shape) || detail::is_hidden(nif, shape)) {
				continue;
			}
			const auto                   verts = nif.GetVertsForShape(shape);
			const auto                   uv = nif.GetUvsForShape(shape);
			std::vector<nifly::Triangle> tris;
			shape->GetTriangles(tris);
			if (!verts || verts->empty() || !uv || uv->size() != verts->size() || tris.empty()) {
				continue;
			}
			MeshPart part;
			if (!detail::read_vertices(nif, shape, detail::skin_transform(nif, shape), part.vertices)) {
				return false;
			}
			detail::append_triangles(tris, detail::needs_face_normals(nif, shape), part.vertices, part.indices);
			if (part.indices.empty()) {
				continue;
			}
			if (part.vertices.size() > largest) {
				largest = part.vertices.size();
				for (auto& other : a_mesh.parts) {
					other.painted = false;
				}
				part.painted = true;
			}
			a_mesh.parts.push_back(std::move(part));
		}
		return !a_mesh.parts.empty();
	}

	struct Renderer::Impl
	{
		static constexpr unsigned SUPERSAMPLE = 4;
		static constexpr unsigned TARGET = thumbnail::SIZE * SUPERSAMPLE;

		explicit Impl(Palette a_palette) :
			offscreen(TARGET, false), palette(a_palette)
		{
			offscreen.CompileShaders(SHADER, LAYOUT);
			offscreen.CreateConstants<Constants>();
		}

		bool Save(const Mesh& a_mesh, const Pixels& a_paint, Region a_region, const std::filesystem::path& a_path)
		{
			if (a_mesh.parts.empty() || a_paint.rgba.size() != a_paint.width * a_paint.height * 4 || !a_paint.width) {
				return false;
			}
			struct Candidate
			{
				XMFLOAT3 direction;
				int      half{ 0 };
				float    lo[2]{ FLOAT_MAX, FLOAT_MAX };
				float    hi[2]{ FLOAT_LOWEST, FLOAT_LOWEST };
				float    paintLo[2]{ FLOAT_MAX, FLOAT_MAX };
				float    paintHi[2]{ FLOAT_LOWEST, FLOAT_LOWEST };
				float    nearest{ FLOAT_LOWEST };
				float    farthest{ FLOAT_MAX };
				bool     painted{ false };
			};
			std::vector<Candidate> candidates;
			if (a_region == Region::kBody) {
				candidates = { { { 0, 1, 0 } }, { { 0, -1, 0 } } };
			} else if (a_region == Region::kHands) {
				candidates = { { { -1, 0, 0 }, -1 }, { { 1, 0, 0 }, 1 } };
			} else {
				candidates = { { { 0, 1, 0 } } };
			}
			const auto right = [](const Candidate& a_c) { return XMFLOAT3(-a_c.direction.y, a_c.direction.x, 0); };
			const auto project = [&](const Candidate& a_c, const Vertex& a_v) {
				const auto r = right(a_c);
				return std::array<float, 3>{ a_v.x * r.x + a_v.y * r.y, a_v.z, a_v.x * a_c.direction.x + a_v.y * a_c.direction.y + a_v.z * a_c.direction.z };
			};
			const auto onHalf = [](const Candidate& a_c, float a_x) { return a_c.half == 0 || (a_c.half < 0) == (a_x < 0); };
			for (auto& c : candidates) {
				for (const auto& part : a_mesh.parts) {
					for (const auto& v : part.vertices) {
						const auto p = project(c, v);
						c.nearest = std::max(c.nearest, p[2]);
						c.farthest = std::min(c.farthest, p[2]);
						if (!onHalf(c, v.x)) {
							continue;
						}
						for (int i = 0; i < 2; ++i) {
							c.lo[i] = std::min(c.lo[i], p[i]);
							c.hi[i] = std::max(c.hi[i], p[i]);
						}
					}
				}
			}
			for (const auto& part : a_mesh.parts) {
				if (!part.painted) {
					continue;
				}
				for (std::size_t t = 0; t + 2 < part.indices.size(); t += 3) {
					const auto& a = part.vertices[part.indices[t]];
					const auto& b = part.vertices[part.indices[t + 1]];
					const auto& c = part.vertices[part.indices[t + 2]];
					const float cover = std::max({ coverage(a_paint, a.u, a.v), coverage(a_paint, b.u, b.v), coverage(a_paint, c.u, c.v),
						coverage(a_paint, (a.u + b.u + c.u) / 3, (a.v + b.v + c.v) / 3) });
					if (cover < MIN_COVERAGE) {
						continue;
					}
					Candidate* best = nullptr;
					float      facing = FLOAT_LOWEST;
					for (auto& candidate : candidates) {
						if (!onHalf(candidate, (a.x + b.x + c.x) / 3)) {
							continue;
						}
						const auto& d = candidate.direction;
						const float f = (a.nx + b.nx + c.nx) * d.x + (a.ny + b.ny + c.ny) * d.y + (a.nz + b.nz + c.nz) * d.z;
						if (f > facing) {
							facing = f;
							best = &candidate;
						}
					}
					if (!best) {
						continue;
					}
					best->painted = true;
					for (const auto v : { &a, &b, &c }) {
						const auto p = project(*best, *v);
						for (int i = 0; i < 2; ++i) {
							best->paintLo[i] = std::min(best->paintLo[i], p[i]);
							best->paintHi[i] = std::max(best->paintHi[i], p[i]);
						}
					}
				}
			}
			std::vector<const Candidate*> shown;
			for (const auto& c : candidates) {
				if (c.painted && a_region != Region::kHead) {
					shown.push_back(&c);
				}
			}
			if (shown.empty()) {
				for (const auto& c : candidates) {
					shown.push_back(&c);
				}
			}
			struct View
			{
				D3D11_VIEWPORT viewport;
				XMFLOAT4X4     camera;
				XMFLOAT4       light;
			};
			std::vector<View> views;
			const float       size = static_cast<float>(thumbnail::SIZE);
			const float       aspect = shown.size() > 1 ? 2.0f : 1.0f;
			for (std::size_t i = 0; i < shown.size(); ++i) {
				const auto&  c = *shown[i];
				const bool   whole = !c.painted || a_region == Region::kHead;
				const float* lo = whole ? c.lo : c.paintLo;
				const float* hi = whole ? c.hi : c.paintHi;
				const float  minimum = whole ? 0 : std::max(c.hi[0] - c.lo[0], c.hi[1] - c.lo[1]) * 0.18f;
				const float  margin = whole ? 1.03f : 1.12f;
				const float  w = std::max({ (hi[0] - lo[0]) * margin, (hi[1] - lo[1]) * margin / aspect, minimum / aspect });
				const float  h = w * aspect;
				const float  cx = (lo[0] + hi[0]) * 0.5f;
				const float  cy = (lo[1] + hi[1]) * 0.5f;
				if (!(w > 1e-4f && w < 1e5f)) {
					return false;
				}
				const float range = c.nearest - c.farthest + 2;
				const auto  r = right(c);
				const auto& d = c.direction;
				View        view;
				const float width = size / static_cast<float>(shown.size());
				view.viewport = { i * width * SUPERSAMPLE, 0, width * SUPERSAMPLE, static_cast<float>(TARGET), 0, 1 };
				XMStoreFloat4x4(&view.camera, XMMatrixSet(r.x * 2 / w, 0, -d.x / range, 0,
												  r.y * 2 / w, 0, -d.y / range, 0,
												  0, 2 / h, -d.z / range, 0,
												  -2 * cx / w, -2 * cy / h, (c.nearest + 1) / range, 1));
				view.light = XMFLOAT4(d.x - 0.3f * r.x, d.y - 0.3f * r.y, 0.6f, 0);
				views.push_back(view);
			}
			const auto           device = offscreen.Device();
			const auto           context = offscreen.Context();
			D3D11_TEXTURE2D_DESC td{};
			td.Width = static_cast<UINT>(a_paint.width);
			td.Height = static_cast<UINT>(a_paint.height);
			td.MipLevels = td.ArraySize = 1;
			td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
			td.SampleDesc.Count = 1;
			td.BindFlags = D3D11_BIND_SHADER_RESOURCE;
			const D3D11_SUBRESOURCE_DATA     data{ a_paint.rgba.data(), static_cast<UINT>(a_paint.width * 4), 0 };
			ComPtr<ID3D11Texture2D>          texture;
			ComPtr<ID3D11ShaderResourceView> image;
			detail::check(device->CreateTexture2D(&td, &data, &texture));
			detail::check(device->CreateShaderResourceView(texture.Get(), nullptr, &image));

			const float clear[4]{ palette.background[0], palette.background[1], palette.background[2], 1 };
			offscreen.Begin(clear);
			context->PSSetShaderResources(0, 1, image.GetAddressOf());
			Constants cb;
			cb.skin = XMFLOAT4(palette.head[0], palette.head[1], palette.head[2], 1);
			for (const auto& part : a_mesh.parts) {
				const auto vb = offscreen.CreateBuffer(part.vertices, D3D11_BIND_VERTEX_BUFFER);
				const auto ib = offscreen.CreateBuffer(part.indices, D3D11_BIND_INDEX_BUFFER);
				const UINT stride = sizeof(Vertex);
				const UINT offset = 0;
				context->IASetVertexBuffers(0, 1, vb.GetAddressOf(), &stride, &offset);
				context->IASetIndexBuffer(ib.Get(), DXGI_FORMAT_R32_UINT, 0);
				cb.options = XMFLOAT4(part.painted ? 1.0f : 0.0f, 0, 0, 0);
				for (const auto& view : views) {
					cb.camera = view.camera;
					cb.light = view.light;
					context->RSSetViewports(1, &view.viewport);
					offscreen.SetConstants(cb);
					context->DrawIndexed(static_cast<UINT>(part.indices.size()), 0, 0);
				}
			}
			return offscreen.Save(a_path);
		}

		// members
		OffscreenRenderer offscreen;
		Palette           palette;
	};

	Renderer::Renderer(Palette a_palette) :
		impl(std::make_unique<Impl>(a_palette))
	{
	}

	Renderer::~Renderer() = default;
	bool Renderer::Save(const Mesh& a_mesh, const Pixels& a_paint, Region a_region, const std::filesystem::path& a_path) { return impl->Save(a_mesh, a_paint, a_region, a_path); }
}
