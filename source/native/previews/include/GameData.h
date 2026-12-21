#pragma once

#include "PreviewScene.h"

#include <filesystem>
#include <string>
#include <vector>

namespace openrm::game
{
	[[nodiscard]] std::filesystem::path GetDirectory();
	[[nodiscard]] std::filesystem::path GetIniPath();
	[[nodiscard]] bool                  IsPlayerFemale();
	[[nodiscard]] std::string           GetRaceHeadMesh();
	[[nodiscard]] Bytes                 LoadAsset(const std::string& a_path);
	[[nodiscard]] std::vector<Job>      GetHeadPartCatalog();
}
