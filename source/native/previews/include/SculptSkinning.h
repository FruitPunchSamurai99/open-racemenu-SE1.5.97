#pragma once

#include <DirectXMath.h>
#include <array>
#include <cmath>
#include <cstdint>
#include <optional>
#include <span>
#include <stdexcept>
#include <string>

namespace openrm::presets
{
	using SculptBone = std::optional<DirectX::XMFLOAT4X4>;

	namespace detail
	{
		// NiSkinData bones, not partition bones
		template <class Resolve>
		DirectX::XMFLOAT3 skin_vertex(const DirectX::XMFLOAT3& a_position,
			const std::array<float, 4>& a_weights, const std::array<std::uint8_t, 4>& a_indices,
			Resolve a_resolve)
		{
			using namespace DirectX;
			XMVECTOR result = XMVectorZero();
			float    sum = 0;
			for (unsigned j = 0; j < 4; ++j) {
				if (!std::isfinite(a_weights[j]) || a_weights[j] < 0 || a_weights[j] > 1.01f) {
					throw std::runtime_error("Invalid preview skin weight");
				}
				if (a_weights[j] == 0) {
					continue;
				}
				const auto& bone = a_resolve(a_indices[j]);
				result = XMVectorAdd(result, XMVectorScale(XMVector3TransformCoord(XMLoadFloat3(&a_position), XMLoadFloat4x4(&bone)), a_weights[j]));
				sum += a_weights[j];
			}
			if (sum < 0.001f || sum > 1.05f) {
				throw std::runtime_error("Invalid preview skin weight total");
			}
			XMFLOAT3 output;
			XMStoreFloat3(&output, XMVectorScale(result, 1 / sum));
			return output;
		}
	}

	inline DirectX::XMFLOAT3 SculptSkinVertex(const DirectX::XMFLOAT3& a_position,
		const std::array<float, 4>& a_weights, const std::array<std::uint8_t, 4>& a_indices,
		std::span<const DirectX::XMFLOAT4X4> a_bones)
	{
		return detail::skin_vertex(a_position, a_weights, a_indices, [&](unsigned a_index) -> const DirectX::XMFLOAT4X4& {
			if (a_index >= a_bones.size()) {
				throw std::runtime_error("Invalid preview skin bone");
			}
			return a_bones[a_index];
		});
	}

	inline DirectX::XMFLOAT3 SculptSkinVertex(const DirectX::XMFLOAT3& a_position,
		const std::array<float, 4>& a_weights, const std::array<std::uint8_t, 4>& a_indices,
		std::span<const SculptBone> a_bones)
	{
		return detail::skin_vertex(a_position, a_weights, a_indices, [&](unsigned a_index) -> const DirectX::XMFLOAT4X4& {
			if (a_index >= a_bones.size()) {
				throw std::runtime_error("Invalid preview skin bone " + std::to_string(a_index));
			}
			if (!a_bones[a_index]) {
				throw std::runtime_error("Missing weighted preview bone " + std::to_string(a_index));
			}
			return *a_bones[a_index];
		});
	}
}
