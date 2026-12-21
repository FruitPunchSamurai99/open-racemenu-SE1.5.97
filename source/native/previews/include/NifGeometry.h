#pragma once

#include "PreviewScene.h"

#include <NifFile.hpp>
#include <span>
#include <vector>

namespace openrm::detail
{
	[[nodiscard]] bool                load_nif(std::span<const std::uint8_t> a_bytes, nifly::NifFile& a_nif);
	[[nodiscard]] bool                is_hidden(nifly::NifFile& a_nif, nifly::NiShape* a_shape);
	[[nodiscard]] nifly::MatTransform skin_transform(nifly::NifFile& a_nif, nifly::NiShape* a_shape);
	[[nodiscard]] bool                read_vertices(nifly::NifFile& a_nif, nifly::NiShape* a_shape, const nifly::MatTransform& a_transform, std::vector<Vertex>& a_out);

	template <class Index>
	void append_triangles(const std::vector<nifly::Triangle>& a_triangles, bool a_faceNormals, std::vector<Vertex>& a_vertices, std::vector<Index>& a_indices)
	{
		const auto count = a_vertices.size();
		for (const auto& t : a_triangles) {
			if (t.p1 >= count || t.p2 >= count || t.p3 >= count) {
				continue;
			}
			a_indices.insert(a_indices.end(), { static_cast<Index>(t.p1), static_cast<Index>(t.p2), static_cast<Index>(t.p3) });
			if (!a_faceNormals) {
				continue;
			}
			const auto&          a = a_vertices[t.p1];
			const auto&          b = a_vertices[t.p2];
			const auto&          c = a_vertices[t.p3];
			const nifly::Vector3 normal = nifly::Vector3(b.x - a.x, b.y - a.y, b.z - a.z).cross(nifly::Vector3(c.x - a.x, c.y - a.y, c.z - a.z));
			for (const auto i : { t.p1, t.p2, t.p3 }) {
				a_vertices[i].nx += normal.x;
				a_vertices[i].ny += normal.y;
				a_vertices[i].nz += normal.z;
			}
		}
	}

	[[nodiscard]] bool needs_face_normals(nifly::NifFile& a_nif, nifly::NiShape* a_shape);
}
