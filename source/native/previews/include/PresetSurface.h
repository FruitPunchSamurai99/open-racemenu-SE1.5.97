#pragma once

namespace openrm::presets
{
	enum class PresetSurface
	{
		kSkip,
		kCapture
	};

	[[nodiscard]] inline PresetSurface ClassifySurface(bool a_hasShader, bool a_lightingMaterial, float a_alpha)
	{
		if (!a_hasShader || !a_lightingMaterial || a_alpha <= 0) {
			return PresetSurface::kSkip;
		}
		return PresetSurface::kCapture;
	}
}
