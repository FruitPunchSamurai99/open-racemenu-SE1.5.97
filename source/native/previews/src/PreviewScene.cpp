#include "PreviewScene.h"
#include "NifGeometry.h"
#include "OffscreenRenderer.h"
#include "PartTexture.h"
#include "TextUtil.h"
#include "Thumbnail.h"

#include <DirectXMath.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <stdexcept>
#include <string_view>
#include <unordered_map>

namespace openrm
{
	using namespace DirectX;
	using Microsoft::WRL::ComPtr;

	namespace
	{
		constexpr auto        FLOAT_MAX = std::numeric_limits<float>::max();
		constexpr auto        FLOAT_LOWEST = std::numeric_limits<float>::lowest();
		constexpr const char* HEAD_BONE = "NPC Head [Head]";

		constexpr std::string_view         SHADER = R"(
cbuffer Camera : register(b0) { row_major float4x4 camera; float4 material; float4 options; }
struct V { float3 p:POSITION; float3 n:NORMAL; float2 uv:TEXCOORD; float4 c:COLOR; };
struct P { float4 p:SV_POSITION; float3 n:NORMAL; float2 uv:TEXCOORD; float4 c:COLOR; };
P VS(V v) { P o;o.p=mul(float4(v.p,1),camera);o.n=v.n;o.uv=v.uv;o.c=v.c;return o; }
Texture2D image:register(t0);SamplerState sampler0:register(s0);
float4 PS(P p):SV_TARGET {
 float4 tex=image.Sample(sampler0,p.uv)*p.c;clip(tex.a-material.w);
 float3 n=normalize(p.n);
 float light=.42+.58*saturate(dot(n,normalize(float3(-.35,.8,.8))));
 return float4(tex.rgb*material.rgb*light,options.x>0?tex.a:1);
}
)";
		constexpr D3D11_INPUT_ELEMENT_DESC LAYOUT[]{
			{ "POSITION", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "NORMAL", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 12, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 24, D3D11_INPUT_PER_VERTEX_DATA, 0 },
			{ "COLOR", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 32, D3D11_INPUT_PER_VERTEX_DATA, 0 }
		};

		struct Constants
		{
			XMFLOAT4X4 camera;
			XMFLOAT4   material;
			XMFLOAT4   options;
		};

		void hash(Scene& a_scene, const void* a_data, std::size_t a_size)
		{
			for (const auto byte : std::span(static_cast<const std::uint8_t*>(a_data), a_size)) {
				a_scene.fingerprint = detail::fnv(a_scene.fingerprint, byte);
			}
			a_scene.fingerprint = detail::fnv(a_scene.fingerprint, 255);
		}

		nifly::MatTransform head_transform(nifly::NifFile& a_nif, nifly::NiShape* a_shape)
		{
			nifly::MatTransform skin;
			if (a_nif.GetShapeTransformSkinToBone(a_shape, HEAD_BONE, skin)) {
				return skin;
			}
			auto                transform = detail::skin_transform(a_nif, a_shape);
			nifly::MatTransform head;
			if (a_nif.GetNodeTransformToGlobal(HEAD_BONE, head)) {
				transform = head.InverseTransform().ComposeTransforms(transform);
			}
			return transform;
		}
	}

	std::uint64_t AssetDigest(std::span<const std::uint8_t> a_bytes)
	{
		auto value = FNV_OFFSET;
		for (const auto byte : a_bytes) {
			value = detail::fnv(value, byte);
		}
		return value;
	}

	std::uint64_t Palette::Mix(std::uint64_t a_key) const
	{
		const float values[]{ head[0], head[1], head[2], hairTint[0], hairTint[1], hairTint[2], background[0], background[1], background[2] };
		for (const float value : values) {
			const auto quantized = static_cast<std::uint32_t>(std::lround(value * 255.0f));
			for (int i = 0; i < 4; ++i) {
				a_key = detail::fnv(a_key, (quantized >> (i * 8)) & 255);
			}
		}
		return a_key;
	}

	Scene LoadScene(const Job& a_job, const ReadAsset& a_read, const ReadDigest& a_digest)
	{
		Scene scene;
		hash(scene, RENDERER_VERSION, sizeof(RENDERER_VERSION));
		scene.kind = a_job.kind;
		struct Asset
		{
			std::shared_ptr<const Bytes> bytes;
			std::uint64_t                digest;
		};
		std::unordered_map<std::string, Asset> resources;
		const auto                             resource = [&](std::string a_path, std::string_view a_prefix) {
			std::ranges::replace(a_path, '/', '\\');
			if (!openrm::text::istarts_with(a_path, a_prefix)) {
				a_path.insert(0, a_prefix);
			}
			auto found = resources.find(a_path);
			if (found == resources.end()) {
				auto bytes = std::make_shared<const Bytes>(a_read(a_path));
				auto value = a_digest ? a_digest(a_path) : AssetDigest(*bytes);
				found = resources.emplace(a_path, Asset{ std::move(bytes), value }).first;
			}
			hash(scene, a_path.data(), a_path.size());
			hash(scene, &found->second.digest, sizeof(found->second.digest));
			return found->second.bytes;
		};
		hash(scene, &a_job.kind, sizeof(a_job.kind));
		bool targetLoaded = false;
		for (const auto& model : a_job.models) {
			const auto bytes = resource(model.path, "meshes\\");
			if (bytes->empty()) {
				scene.missing.push_back(model.path);
				continue;
			}
			nifly::NifFile nif;
			if (!detail::load_nif(*bytes, nif)) {
				scene.missing.push_back(model.path + " (unsupported NIF)");
				continue;
			}
			for (const auto shape : nif.GetShapes()) {
				// skip SMP collision shapes
				const auto material = nif.GetShader(shape);
				if (!material || material->GetAlpha() <= 0 || detail::is_hidden(nif, shape)) {
					continue;
				}
				const auto                   verts = nif.GetVertsForShape(shape);
				const auto                   colors = nif.GetColorsForShape(shape);
				std::vector<nifly::Triangle> tris;
				shape->GetTriangles(tris);
				if (!verts || verts->empty() || verts->size() > std::numeric_limits<std::uint16_t>::max() || tris.empty()) {
					continue;
				}
				Surface surface;
				surface.mannequin = model.mannequin;
				if (const auto alpha = nif.GetAlphaProperty(shape)) {
					surface.blend = (alpha->flags & 1) != 0;
					const bool test = (alpha->flags & (1 << 9)) != 0;
					surface.cutoff = test ? alpha->threshold / 255.0f : surface.blend ? 1 / 255.0f :
					                                                                    -1.0f;
				}
				if (!detail::read_vertices(nif, shape, head_transform(nif, shape), surface.vertices)) {
					throw std::runtime_error("Nonfinite mesh coordinates");
				}
				if (colors) {
					for (std::size_t i = 0; i < std::min(colors->size(), surface.vertices.size()); ++i) {
						const auto& c = (*colors)[i];
						auto&       vertex = surface.vertices[i];
						if (material->HasVertexColors()) {
							vertex.r = c.r;
							vertex.g = c.g;
							vertex.b = c.b;
						}
						if (material->HasVertexAlpha()) {
							vertex.a = c.a;
						}
					}
				}
				detail::append_triangles(tris, detail::needs_face_normals(nif, shape), surface.vertices, surface.indices);
				std::string texture;
				nif.GetTextureSlot(shape, texture, 0);
				if (!model.diffuse.empty()) {
					texture = model.diffuse;
				}
				for (const auto& [name, path] : model.textureSwaps) {
					if (name == shape->name.get()) {
						texture = path;
					}
				}
				if (!model.mannequin && !texture.empty()) {
					surface.diffuse = resource(texture, "textures\\");
					if (surface.diffuse->empty()) {
						scene.missing.push_back(texture);
						surface.diffuse.reset();
					}
				}
				hash(scene, &model.mannequin, sizeof(model.mannequin));
				if (!surface.indices.empty()) {
					targetLoaded |= !model.mannequin;
					scene.surfaces.push_back(std::move(surface));
				}
			}
		}
		if (scene.surfaces.empty() || (!targetLoaded && std::ranges::any_of(a_job.models, [](const auto& a_model) { return !a_model.mannequin; }))) {
			throw std::runtime_error("No head-part geometry");
		}
		return scene;
	}

	struct Renderer::Impl
	{
		static constexpr unsigned SUPERSAMPLE = 4;
		static constexpr float    SIZE = static_cast<float>(thumbnail::SIZE);
		static constexpr unsigned TARGET = thumbnail::SIZE * SUPERSAMPLE;
		static constexpr float    EYE_GAP = SIZE / 64;
		static constexpr float    EYE_STRIP = (SIZE - EYE_GAP) / 2;

		explicit Impl(bool a_software, Palette a_palette) :
			offscreen(TARGET, a_software), palette(a_palette)
		{
			offscreen.CompileShaders(SHADER, LAYOUT);
			offscreen.CreateConstants<Constants>();
			const auto       device = offscreen.Device();
			D3D11_BLEND_DESC bld{};
			auto&            rt = bld.RenderTarget[0];
			rt.BlendEnable = TRUE;
			rt.SrcBlend = D3D11_BLEND_SRC_ALPHA;
			rt.DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
			rt.BlendOp = D3D11_BLEND_OP_ADD;
			rt.SrcBlendAlpha = D3D11_BLEND_ZERO;
			rt.DestBlendAlpha = D3D11_BLEND_ONE;
			rt.BlendOpAlpha = D3D11_BLEND_OP_ADD;
			rt.RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
			detail::check(device->CreateBlendState(&bld, &blend));
			D3D11_DEPTH_STENCIL_DESC dsd{};
			dsd.DepthEnable = TRUE;
			dsd.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
			dsd.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
			detail::check(device->CreateDepthStencilState(&dsd, &depthWrite));
			dsd.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ZERO;
			detail::check(device->CreateDepthStencilState(&dsd, &depthRead));
			const std::uint32_t  pixel = 0xffffffff;
			D3D11_TEXTURE2D_DESC td{};
			td.Width = td.Height = 1;
			td.MipLevels = td.ArraySize = 1;
			td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
			td.SampleDesc.Count = 1;
			td.BindFlags = D3D11_BIND_SHADER_RESOURCE;
			const D3D11_SUBRESOURCE_DATA data{ &pixel, 4, 0 };
			ComPtr<ID3D11Texture2D>      texture;
			detail::check(device->CreateTexture2D(&td, &data, &texture));
			detail::check(device->CreateShaderResourceView(texture.Get(), nullptr, &white));
		}

		bool Save(const Scene& a_scene, const std::filesystem::path& a_path)
		{
			const auto kind = a_scene.kind;
			auto       view = XMMatrixLookAtRH(XMVectorSet(kind == PartKind::kHair ? 0.28f : kind == PartKind::kBeard ? 0.16f :
																														0,
												   1, kind == PartKind::kHair ? 0.08f : 0, 0),
				XMVectorZero(), XMVectorSet(0, 0, 1, 0));
			XMFLOAT3   lo{ FLOAT_MAX, FLOAT_MAX, FLOAT_MAX };
			XMFLOAT3   hi{ FLOAT_LOWEST, FLOAT_LOWEST, FLOAT_LOWEST };
			XMFLOAT3   featureLo = lo;
			XMFLOAT3   featureHi = hi;
			XMFLOAT3   headLo = lo;
			XMFLOAT3   headHi = hi;
			bool       feature = false;
			for (const auto& s : a_scene.surfaces) {
				for (const auto& v : s.vertices) {
					XMFLOAT3 p;
					XMStoreFloat3(&p, XMVector3TransformCoord(XMVectorSet(v.x, v.y, v.z, 1), view));
					lo.x = std::min(lo.x, p.x);
					lo.y = std::min(lo.y, p.y);
					lo.z = std::min(lo.z, p.z);
					hi.x = std::max(hi.x, p.x);
					hi.y = std::max(hi.y, p.y);
					hi.z = std::max(hi.z, p.z);
					if (s.mannequin) {
						headLo.x = std::min(headLo.x, p.x);
						headLo.y = std::min(headLo.y, p.y);
						headHi.x = std::max(headHi.x, p.x);
						headHi.y = std::max(headHi.y, p.y);
					} else {
						feature = true;
						featureLo.x = std::min(featureLo.x, p.x);
						featureLo.y = std::min(featureLo.y, p.y);
						featureHi.x = std::max(featureHi.x, p.x);
						featureHi.y = std::max(featureHi.y, p.y);
					}
				}
			}
			float extent = std::max(hi.x - lo.x, hi.y - lo.y) * 1.12f;
			float cx = (lo.x + hi.x) * 0.5f;
			float cy = (lo.y + hi.y) * 0.5f;
			if (kind == PartKind::kScar && headHi.x > headLo.x) {
				extent = std::max(headHi.x - headLo.x, headHi.y - headLo.y) * 1.02f;
				cx = (headLo.x + headHi.x) * 0.5f;
				cy = (headLo.y + headHi.y) * 0.5f;
			} else if (feature && kind != PartKind::kHair && kind != PartKind::kFace) {
				const float share = kind == PartKind::kEyes ? 0.30f : kind == PartKind::kBrows ? 0.42f :
				                                                  kind == PartKind::kBeard     ? 0.75f :
				                                                                                 0.65f;
				const float margin = kind == PartKind::kEyes ? 1.06f : kind == PartKind::kBrows ? 1.12f :
				                                                                                  1.22f;
				extent = std::max(extent * share, std::max(featureHi.x - featureLo.x, featureHi.y - featureLo.y) * margin);
				cx = (featureLo.x + featureHi.x) * 0.5f;
				cy = (featureLo.y + featureHi.y) * 0.5f;
				if (kind == PartKind::kEyes) {
					extent = std::max((featureHi.x - featureLo.x) * 1.12f, (featureHi.y - featureLo.y) * 1.3f);
				}
			}
			if (!(extent > 0.01f && extent < 10000)) {
				return false;
			}
			auto camera = [&](float a_x, float a_y, float a_width, float a_height) {
				return view * XMMatrixSet(2 / a_width, 0, 0, 0, 0, 2 / a_height, 0, 0, 0, 0, -1 / (hi.z - lo.z + 2), 0, -2 * a_x / a_width, -2 * a_y / a_height, (hi.z + 1) / (hi.z - lo.z + 2), 1);
			};
			struct View
			{
				D3D11_VIEWPORT viewport;
				XMFLOAT4X4     camera;
			};
			std::array<View, 2> views{};
			unsigned            viewCount = 1;
			views[0].viewport = { 0, 0, SIZE, SIZE, 0, 1 };
			XMStoreFloat4x4(&views[0].camera, camera(cx, cy, extent, extent));
			if (feature && kind == PartKind::kEyes && featureHi.x - featureLo.x > (featureHi.y - featureLo.y) * 2.2f) {
				std::array<XMFLOAT2, 2> eyeLo{ { { FLOAT_MAX, FLOAT_MAX }, { FLOAT_MAX, FLOAT_MAX } } };
				std::array<XMFLOAT2, 2> eyeHi{ { { FLOAT_LOWEST, FLOAT_LOWEST }, { FLOAT_LOWEST, FLOAT_LOWEST } } };
				for (const auto& s : a_scene.surfaces) {
					if (s.mannequin) {
						continue;
					}
					for (const auto& v : s.vertices) {
						XMFLOAT3 p;
						XMStoreFloat3(&p, XMVector3TransformCoord(XMVectorSet(v.x, v.y, v.z, 1), view));
						const unsigned side = p.x < cx ? 0 : 1;
						eyeLo[side].x = std::min(eyeLo[side].x, p.x);
						eyeLo[side].y = std::min(eyeLo[side].y, p.y);
						eyeHi[side].x = std::max(eyeHi[side].x, p.x);
						eyeHi[side].y = std::max(eyeHi[side].y, p.y);
					}
				}
				float width = 0;
				bool  valid = eyeLo[1].x - eyeHi[0].x > (featureHi.x - featureLo.x) * 0.05f;
				for (unsigned i = 0; i < 2; ++i) {
					const float w = eyeHi[i].x - eyeLo[i].x;
					const float h = eyeHi[i].y - eyeLo[i].y;
					valid &= w > 0.01f && h > 0.01f;
					width = std::max(width, std::max(w * 1.18f, h * 1.3f * SIZE / EYE_STRIP));
				}
				if (valid && width > 0.01f && width < 10000) {
					viewCount = 2;
					for (unsigned i = 0; i < 2; ++i) {
						views[i].viewport = { 0, i * (EYE_STRIP + EYE_GAP), SIZE, EYE_STRIP, 0, 1 };
						XMStoreFloat4x4(&views[i].camera, camera((eyeLo[i].x + eyeHi[i].x) * 0.5f, (eyeLo[i].y + eyeHi[i].y) * 0.5f, width, width * EYE_STRIP / SIZE));
					}
				}
			}
			for (auto& v : views) {
				v.viewport.TopLeftX *= SUPERSAMPLE;
				v.viewport.TopLeftY *= SUPERSAMPLE;
				v.viewport.Width *= SUPERSAMPLE;
				v.viewport.Height *= SUPERSAMPLE;
			}
			// opaque first, then blended from far to near
			std::vector<std::pair<float, const Surface*>> order;
			for (const auto& s : a_scene.surfaces) {
				float depth = 0;
				if (s.blend) {
					XMVECTOR sum = XMVectorZero();
					for (const auto& v : s.vertices) {
						sum = XMVectorAdd(sum, XMVectorSet(v.x, v.y, v.z, 0));
					}
					sum = XMVectorScale(sum, 1.0f / static_cast<float>(s.vertices.size()));
					depth = XMVectorGetZ(XMVector3TransformCoord(XMVectorSetW(sum, 1), view));
				}
				order.emplace_back(depth, &s);
			}
			std::ranges::stable_sort(order, [](const auto& a_l, const auto& a_r) {
				if (a_l.second->blend != a_r.second->blend) {
					return !a_l.second->blend;
				}
				return a_l.first < a_r.first;
			});
			const float clear[4]{ palette.background[0], palette.background[1], palette.background[2], 1 };
			offscreen.Begin(clear);
			const auto                                                         context = offscreen.Context();
			const bool                                                         hairTint = kind == PartKind::kHair || kind == PartKind::kBeard || kind == PartKind::kBrows;
			Constants                                                          cb;
			std::unordered_map<const Bytes*, ComPtr<ID3D11ShaderResourceView>> textures;
			for (const auto& [unused, surface] : order) {
				const auto& s = *surface;
				const float blendFactor[4]{};
				context->OMSetBlendState(s.blend ? blend.Get() : nullptr, blendFactor, 0xffffffff);
				context->OMSetDepthStencilState(s.blend && s.cutoff < 0.25f ? depthRead.Get() : depthWrite.Get(), 0);
				cb.options = XMFLOAT4(s.blend ? 1.0f : 0.0f, 0, 0, 0);
				const auto                       vb = offscreen.CreateBuffer(s.vertices, D3D11_BIND_VERTEX_BUFFER);
				const auto                       ib = offscreen.CreateBuffer(s.indices, D3D11_BIND_INDEX_BUFFER);
				ComPtr<ID3D11ShaderResourceView> image = white;
				if (s.diffuse) {
					auto& shared = textures[s.diffuse.get()];
					if (!shared) {
						detail::check(LoadPartTexture(offscreen.Device(), *s.diffuse, shared.GetAddressOf()));
					}
					image = shared;
				}
				const auto& p = palette;
				cb.material = s.mannequin ? XMFLOAT4(p.head[0], p.head[1], p.head[2], 0) : hairTint ? XMFLOAT4(p.hairTint[0], p.hairTint[1], p.hairTint[2], s.cutoff) :
				                                                                                      XMFLOAT4(1, 1, 1, s.cutoff);
				const UINT stride = sizeof(Vertex);
				const UINT offset = 0;
				context->IASetVertexBuffers(0, 1, vb.GetAddressOf(), &stride, &offset);
				context->IASetIndexBuffer(ib.Get(), DXGI_FORMAT_R16_UINT, 0);
				context->PSSetShaderResources(0, 1, image.GetAddressOf());
				for (unsigned i = 0; i < viewCount; ++i) {
					cb.camera = views[i].camera;
					context->RSSetViewports(1, &views[i].viewport);
					offscreen.SetConstants(cb);
					context->DrawIndexed(static_cast<UINT>(s.indices.size()), 0, 0);
				}
			}
			return offscreen.Save(a_path);
		}

		// members
		OffscreenRenderer                offscreen;
		Palette                          palette;
		ComPtr<ID3D11ShaderResourceView> white;
		ComPtr<ID3D11BlendState>         blend;
		ComPtr<ID3D11DepthStencilState>  depthWrite;
		ComPtr<ID3D11DepthStencilState>  depthRead;
	};

	Renderer::Renderer(bool a_software, Palette a_palette) :
		impl(std::make_unique<Impl>(a_software, a_palette))
	{
	}

	Renderer::~Renderer() = default;
	bool Renderer::Save(const Scene& a_scene, const std::filesystem::path& a_path) { return impl->Save(a_scene, a_path); }
}
