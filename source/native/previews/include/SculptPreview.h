#pragma once

#include "CDXPreview.h"
#include "PresetSceneCache.h"

#include <filesystem>
#include <memory>
#include <string>

namespace openrm::presets
{
	struct SculptView
	{
		static constexpr float MINIMUM_ZOOM = 0.15f;
		static constexpr float MAXIMUM_ZOOM = 12;
		static constexpr float MAXIMUM_ANGLE = 1000;
		static constexpr float MAXIMUM_PAN = 4;
		[[nodiscard]] bool     Valid() const;

		// members
		bool  head{ true };
		float yaw{ 0 };
		float pitch{ 0 };
		float panX{ 0 };
		float panY{ 0 };
		float zoom{ 1 };
	};

	class SculptPreview
	{
	public:
		SculptPreview(ID3D11Device* a_device, const std::vector<openrm::cdx::CDXMeshData>& a_meshes);
		~SculptPreview();
		Microsoft::WRL::ComPtr<ID3D11CommandList> Record(const SculptView& a_view, ID3D11Texture2D* a_destination, ID3D11Query* a_finished = nullptr);
		[[nodiscard]] const SceneMemory&          RetainedMemory() const;

	private:
		void RecordScene(const SculptView& a_view);
		void RecordPresent(ID3D11Texture2D* a_destination);
		struct State;

		// members
		std::unique_ptr<State> state;
	};
}
