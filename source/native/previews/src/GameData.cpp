#include "GameData.h"
#include "HeadPartCatalog.h"
#include "ResourceStream.h"
#include "TextUtil.h"

namespace openrm::game
{
	namespace
	{
		constexpr std::uint64_t MAX_ASSET_BYTES = 256 * 1024 * 1024;

		std::string diffuse(const RE::BGSTextureSet* a_textures)
		{
			return a_textures ? a_textures->textures[0].textureName.c_str() : "";
		}

		Model model_of(const RE::BGSHeadPart* a_part, bool a_mannequin)
		{
			Model model;
			model.path = a_part->model.c_str();
			model.diffuse = diffuse(a_part->textureSet);
			model.mannequin = a_mannequin;
			for (std::uint32_t i = 0; i < a_part->numAlternateTextures; ++i) {
				const auto& alternate = a_part->alternateTextures[i];
				model.textureSwaps.emplace_back(alternate.name3D.c_str(), diffuse(alternate.textureSet));
			}
			return model;
		}
	}

	std::filesystem::path GetDirectory()
	{
		// file dialogs may change the working directory later
		static const auto path = std::filesystem::current_path();
		return path;
	}

	std::filesystem::path GetIniPath()
	{
		return GetDirectory() / "Data/interface/openrm/openrm.ini";
	}

	bool IsPlayerFemale()
	{
		const auto player = RE::PlayerCharacter::GetSingleton();
		const auto base = player ? player->GetActorBase() : nullptr;
		return base && base->GetSex() == RE::SEX::kFemale;
	}

	std::string GetRaceHeadMesh()
	{
		const auto player = RE::PlayerCharacter::GetSingleton();
		const auto race = player ? player->GetRace() : nullptr;
		const auto face = race ? race->faceRelatedData[IsPlayerFemale() ? RE::SEXES::kFemale : RE::SEXES::kMale] : nullptr;
		if (!face || !face->headParts) {
			return {};
		}
		for (const auto part : *face->headParts) {
			if (!part || part->type.get() != RE::BGSHeadPart::HeadPartType::kFace) {
				continue;
			}
			std::string model = part->model.c_str();
			if (model.empty()) {
				continue;
			}
			std::ranges::replace(model, '/', '\\');
			if (!text::istarts_with(model, "meshes\\")) {
				model.insert(0, "meshes\\");
			}
			return text::to_lower(model);
		}
		return {};
	}

	Bytes LoadAsset(const std::string& a_path)
	{
		// CommonLib's wrapper releases the stream twice
		static REL::Relocation<ResourceStream::Open>  open{ REL::ID(71014) };
		static REL::Relocation<ResourceStream::Close> close{ REL::ID(71016) };
		const ResourceStream                          file(open.get(), close.get(), a_path.c_str());
		const auto                                    stream = static_cast<RE::BSResource::Stream*>(file.Borrowed());
		if (!stream) {
			return {};
		}
		const auto size = stream->totalSize;
		if (size == 0 || size > MAX_ASSET_BYTES) {
			return {};
		}
		Bytes         bytes(size);
		std::uint64_t done = 0;
		while (done < size) {
			std::uint64_t got = 0;
			const auto    status = stream->DoRead(bytes.data() + done, size - done, got);
			if (status != RE::BSResource::ErrorCode::kNone || !got || got > size - done) {
				return {};
			}
			done += got;
		}
		return bytes;
	}

	std::vector<Job> GetHeadPartCatalog()
	{
		const auto data = RE::TESDataHandler::GetSingleton();
		if (!data) {
			return {};
		}
		std::vector<HeadPart> parts;
		for (const auto record : data->GetFormArray<RE::BGSHeadPart>()) {
			if (!record) {
				continue;
			}
			HeadPart part;
			part.id = record->formID;
			part.kind = static_cast<PartKind>(record->type.underlying());
			part.name = record->formEditorID.c_str();
			part.model = model_of(record, false);
			part.male = record->flags.any(RE::BGSHeadPart::Flag::kMale);
			part.female = record->flags.any(RE::BGSHeadPart::Flag::kFemale);
			part.extra = record->flags.any(RE::BGSHeadPart::Flag::kIsExtraPart);
			part.deleted = record->IsDeleted();
			part.playable = record->flags.any(RE::BGSHeadPart::Flag::kPlayable);
			if (record->validRaces) {
				for (const auto race : record->validRaces->forms) {
					if (race) {
						part.races.push_back(race->formID);
					}
				}
			}
			for (const auto extra : record->extraParts) {
				if (extra) {
					part.extras.push_back(extra->formID);
				}
			}
			parts.push_back(std::move(part));
		}
		return MakeCatalog(parts);
	}
}
