#pragma once

#include "PresetDocument.h"
#include "PreviewScene.h"

#include <filesystem>
#include <functional>
#include <memory>
#include <string>
#include <vector>

namespace openrm::presets
{
	class TintRenderer
	{
	public:
		TintRenderer();
		~TintRenderer();
		bool Prepare(const Document& a_document, const ReadAsset& a_read, const std::filesystem::path& a_output, std::string& a_error, std::vector<std::string>* a_missing = nullptr, const std::function<bool()>& a_current = {});
		void Clear();

	private:
		struct State;

		// members
		std::unique_ptr<State> state;
	};
}
