#pragma once

#include "CDXPreview.h"
#include "SculptSkinning.h"

#include <DirectXPackedVector.h>
#include <cstring>
#include <limits>
#include <unordered_map>

namespace openrm::presets
{
	[[nodiscard]] inline unsigned PackedSculptStride(std::uint64_t a_desc) { return static_cast<unsigned>(a_desc & 15) * 4; }
	[[nodiscard]] inline unsigned PackedSculptOffset(std::uint64_t a_desc, unsigned a_attribute) { return static_cast<unsigned>((a_desc >> (4 * a_attribute + 2)) & 0x3C); }
	[[nodiscard]] inline bool     PackedSculptFlag(std::uint64_t a_desc, unsigned a_attribute) { return (a_desc & (1ull << (44 + a_attribute))) != 0; }

	namespace detail
	{
		template <class T>
		T packed_read(const std::uint8_t* a_raw)
		{
			T value;
			std::memcpy(&value, a_raw, sizeof(T));
			return value;
		}
	}

	inline void SmoothSculptNormals(openrm::cdx::CDXMeshData& a_mesh)
	{
		using namespace DirectX;
		struct Key
		{
			std::uint32_t x;
			std::uint32_t y;
			std::uint32_t z;
			bool          operator==(const Key&) const = default;
		};
		struct Hash
		{
			std::size_t operator()(const Key& a_k) const { return (static_cast<std::size_t>(a_k.x) * 73856093u) ^ (static_cast<std::size_t>(a_k.y) * 19349663u) ^ (static_cast<std::size_t>(a_k.z) * 83492791u); }
		};
		const auto key = [](const XMFLOAT3& a_p) {
			Key k;
			std::memcpy(&k.x, &a_p.x, 4);
			std::memcpy(&k.y, &a_p.y, 4);
			std::memcpy(&k.z, &a_p.z, 4);
			return k;
		};
		std::unordered_map<Key, unsigned, Hash> groups;
		std::vector<unsigned>                   group(a_mesh.vertices.size());
		for (std::size_t i = 0; i < a_mesh.vertices.size(); ++i) {
			group[i] = groups.try_emplace(key(a_mesh.vertices[i].position), static_cast<unsigned>(groups.size())).first->second;
		}
		std::vector<XMFLOAT3> sum(groups.size(), XMFLOAT3{ 0, 0, 0 });
		for (std::size_t t = 0; t + 2 < a_mesh.indices.size(); t += 3) {
			const auto a = XMLoadFloat3(&a_mesh.vertices[a_mesh.indices[t]].position);
			const auto b = XMLoadFloat3(&a_mesh.vertices[a_mesh.indices[t + 1]].position);
			const auto c = XMLoadFloat3(&a_mesh.vertices[a_mesh.indices[t + 2]].position);
			const auto face = XMVector3Cross(b - a, c - a);
			for (unsigned i = 0; i < 3; ++i) {
				auto& s = sum[group[a_mesh.indices[t + i]]];
				XMStoreFloat3(&s, XMLoadFloat3(&s) + face);
			}
		}
		for (std::size_t i = 0; i < a_mesh.vertices.size(); ++i) {
			const auto n = XMLoadFloat3(&sum[group[i]]);
			if (XMVectorGetX(XMVector3LengthSq(n)) > 1e-20f) {
				XMStoreFloat3(&a_mesh.vertices[i].normal, XMVector3Normalize(n));
			} else {
				a_mesh.vertices[i].normal = { 0, 0, 1 };
			}
		}
	}

	inline void CapturePackedSculptMesh(openrm::cdx::CDXMeshData& a_mesh,
		std::span<const std::uint8_t> a_data, unsigned a_count, std::uint64_t a_desc,
		std::span<const DirectX::XMFLOAT4> a_dynamicPositions,
		std::span<const SculptBone> a_bones, bool a_skinned, const DirectX::XMFLOAT4X4& a_world)
	{
		using namespace DirectX;
		const auto stride = PackedSculptStride(a_desc);
		const auto uv = PackedSculptOffset(a_desc, 1);
		const auto skin = PackedSculptOffset(a_desc, 6);
		const auto color = PackedSculptOffset(a_desc, 5);
		const auto normalAt = PackedSculptOffset(a_desc, 3);
		const auto tangentAt = PackedSculptOffset(a_desc, 4);
		// T = (position.w, normal.w, tangent.w)
		const bool modelSpace = a_mesh.material.modelSpaceNormals;
		const bool tangentFrame = !modelSpace && PackedSculptFlag(a_desc, 3) && PackedSculptFlag(a_desc, 4) && normalAt + 4 <= stride && tangentAt + 4 <= stride;
		if (!modelSpace && !tangentFrame) {
			a_mesh.material.textures[1].Reset();
		}
		const bool fullPrecision = PackedSculptFlag(a_desc, 10);
		if (!a_count || a_count > 65536 || !stride || a_data.size() < static_cast<std::size_t>(a_count) * stride ||
			!PackedSculptFlag(a_desc, 1) || uv + 4 > stride ||
			(a_skinned && (!PackedSculptFlag(a_desc, 6) || skin + 12 > stride)) ||
			(PackedSculptFlag(a_desc, 5) && color + 4 > stride)) {
			throw std::runtime_error("Invalid packed preset vertex layout");
		}
		if (a_dynamicPositions.empty()) {
			if (!PackedSculptFlag(a_desc, 0) || stride < 12) {
				throw std::runtime_error("Preset positions unavailable");
			}
		} else if (a_dynamicPositions.size() < a_count) {
			throw std::runtime_error("Preset morph data truncated");
		}
		if (a_mesh.indices.empty() || a_mesh.indices.size() % 3) {
			throw std::runtime_error("Invalid preset triangles");
		}
		std::vector<unsigned> remap(a_count, std::numeric_limits<unsigned>::max());
		a_mesh.vertices.clear();
		a_mesh.vertices.reserve(a_count);
		for (auto& index : a_mesh.indices) {
			if (index >= a_count) {
				throw std::runtime_error("Invalid preset vertex index " + std::to_string(index));
			}
			if (remap[index] == std::numeric_limits<unsigned>::max()) {
				const auto               raw = a_data.data() + static_cast<std::size_t>(index) * stride;
				openrm::cdx::CDXMeshVert vertex{};
				if (!a_dynamicPositions.empty()) {
					const auto& p = a_dynamicPositions[index];
					vertex.position = { p.x, p.y, p.z };
				} else {
					vertex.position = detail::packed_read<XMFLOAT3>(raw);
				}
				XMMATRIX rotation = XMLoadFloat4x4(&a_world);
				if (a_skinned) {
					std::array<float, 4>        weights{};
					std::array<std::uint8_t, 4> indices{};
					for (unsigned b = 0; b < 4; ++b) {
						weights[b] = PackedVector::XMConvertHalfToFloat(detail::packed_read<std::uint16_t>(raw + skin + b * 2));
						indices[b] = raw[skin + 8 + b];
					}
					try {
						vertex.position = SculptSkinVertex(vertex.position, weights, indices, a_bones);
					} catch (const std::exception& e) {
						throw std::runtime_error(std::string(e.what()) + " at vertex " + std::to_string(index));
					}
					XMMATRIX blended{ XMVectorZero(), XMVectorZero(), XMVectorZero(), XMVectorZero() };
					for (unsigned b = 0; b < 4; ++b) {
						if (weights[b] > 0) {
							blended += XMLoadFloat4x4(&*a_bones[indices[b]]) * weights[b];
						}
					}
					rotation = blended;
				} else {
					XMStoreFloat3(&vertex.position, XMVector3TransformCoord(XMLoadFloat3(&vertex.position), XMLoadFloat4x4(&a_world)));
				}
				vertex.tex = { PackedVector::XMConvertHalfToFloat(detail::packed_read<std::uint16_t>(raw + uv)), PackedVector::XMConvertHalfToFloat(detail::packed_read<std::uint16_t>(raw + uv + 2)) };
				vertex.normal = { 0, 0, 1 };
				const auto direction = [&](XMVECTOR a_v) {
					XMFLOAT3 out;
					XMStoreFloat3(&out, XMVector3Normalize(XMVector3TransformNormal(a_v, rotation)));
					return out;
				};
				if (modelSpace) {
					vertex.tangent = direction(XMVectorSet(1, 0, 0, 0));
					vertex.bitangent = direction(XMVectorSet(0, 1, 0, 0));
				} else if (tangentFrame) {
					const auto  unorm = [&](unsigned a_at) { return raw[a_at] / 255.0f * 2 - 1; };
					const float tx = !a_dynamicPositions.empty() ? a_dynamicPositions[index].w : fullPrecision ? detail::packed_read<float>(raw + 12) :
					                                                                                             PackedVector::XMConvertHalfToFloat(detail::packed_read<std::uint16_t>(raw + 6));
					vertex.tangent = direction(XMVectorSet(tx, unorm(normalAt + 3), unorm(tangentAt + 3), 0));
					vertex.bitangent = direction(XMVectorSet(unorm(tangentAt), unorm(tangentAt + 1), unorm(tangentAt + 2), 0));
				}
				if (PackedSculptFlag(a_desc, 5)) {
					vertex.color = { raw[color] / 255.0f, raw[color + 1] / 255.0f, raw[color + 2] / 255.0f, raw[color + 3] / 255.0f };
				}
				remap[index] = static_cast<unsigned>(a_mesh.vertices.size());
				a_mesh.vertices.push_back(vertex);
			}
			index = static_cast<std::uint16_t>(remap[index]);
		}
		SmoothSculptNormals(a_mesh);
	}
}
