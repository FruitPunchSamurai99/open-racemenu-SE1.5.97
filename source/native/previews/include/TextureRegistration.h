#pragma once

namespace openrm::texture
{
	// SetTexture can return false on success
	template <class External, class Texture, class Registry>
	[[nodiscard]] bool Attach(External& a_external, Texture* a_texture, const Registry& a_registry)
	{
		a_external.SetTexture(a_texture);
		for (const auto& entry : a_registry) {
			if (entry.second.sourceTexture == a_texture && entry.second.texture) {
				return true;
			}
		}
		return false;
	}
}
